import { createClient } from 'npm:@supabase/supabase-js@2';

const GEMINI_URL =
  'https://generativelanguage.googleapis.com/v1/models/gemini-2.5-flash:generateContent';
const MAX_BODY_BYTES = 10 * 1024 * 1024;
const DAILY_LIMIT = 50;
const RETRY_STATUSES = [429, 500, 503];
const RETRY_DELAYS_MS = [1000, 2000];

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers':
    'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
}

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }
  if (req.method !== 'POST') {
    return json({ error: 'method_not_allowed' }, 405);
  }

  // --- Authentication ---
  const authHeader = req.headers.get('Authorization') ?? '';
  const jwt = authHeader.startsWith('Bearer ') ? authHeader.slice(7).trim() : '';
  if (!jwt) return json({ error: 'unauthorized' }, 401);

  const supabaseUrl = Deno.env.get('SUPABASE_URL');
  const anonKey = Deno.env.get('SUPABASE_ANON_KEY');
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  const geminiKey = Deno.env.get('GEMINI_API_KEY');
  if (!supabaseUrl || !anonKey || !serviceKey || !geminiKey) {
    return json({ error: 'server_misconfigured' }, 500);
  }

  const authClient = createClient(supabaseUrl, anonKey);
  const { data: userData, error: userError } = await authClient.auth.getUser(jwt);
  if (userError || !userData?.user) return json({ error: 'unauthorized' }, 401);
  const userId = userData.user.id;

  // --- Body validation ---
  const declaredLength = Number(req.headers.get('content-length') ?? '0');
  if (declaredLength > MAX_BODY_BYTES) return json({ error: 'payload_too_large' }, 413);

  const raw = await req.arrayBuffer();
  if (raw.byteLength > MAX_BODY_BYTES) return json({ error: 'payload_too_large' }, 413);

  let parsed: { contents?: unknown; generationConfig?: unknown };
  try {
    parsed = JSON.parse(new TextDecoder().decode(raw));
  } catch {
    return json({ error: 'invalid_body' }, 400);
  }
  if (!parsed || typeof parsed !== 'object') return json({ error: 'invalid_body' }, 400);
  const { contents, generationConfig } = parsed;
  if (!Array.isArray(contents) || contents.length === 0) {
    return json({ error: 'invalid_contents' }, 400);
  }

  // --- Daily limit ---
  const admin = createClient(supabaseUrl, serviceKey);
  const { data: allowed, error: rpcError } = await admin.rpc('increment_ai_usage', {
    p_user_id: userId,
    p_limit: DAILY_LIMIT,
  });
  if (rpcError) return json({ error: 'usage_check_failed' }, 500);
  if (allowed === false) return json({ error: 'daily_limit' }, 429);

  // --- Gemini call with retry ---
  const payload: Record<string, unknown> = { contents };
  if (generationConfig !== undefined) payload.generationConfig = generationConfig;
  const payloadStr = JSON.stringify(payload);

  let lastStatus = 0;
  for (let attempt = 0; attempt <= RETRY_DELAYS_MS.length; attempt++) {
    try {
      const res = await fetch(GEMINI_URL, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'x-goog-api-key': geminiKey,
        },
        body: payloadStr,
      });
      if (res.ok) {
        return new Response(await res.text(), {
          status: 200,
          headers: { ...corsHeaders, 'Content-Type': 'application/json' },
        });
      }
      lastStatus = res.status;
      await res.body?.cancel();
      if (!RETRY_STATUSES.includes(res.status)) break;
    } catch {
      lastStatus = 502;
    }
    if (attempt < RETRY_DELAYS_MS.length) await sleep(RETRY_DELAYS_MS[attempt]);
  }

  const errorCode = lastStatus === 429 || lastStatus === 503 ? 'gemini_busy' : 'gemini_error';
  const outStatus = lastStatus === 429 || lastStatus === 503 ? lastStatus : 502;
  return json({ error: errorCode, status: lastStatus }, outStatus);
});
