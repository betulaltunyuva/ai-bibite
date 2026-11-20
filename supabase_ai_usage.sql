-- Per-user daily AI usage counter. Safe to re-run.

create table if not exists public.ai_usage (
  user_id uuid not null references auth.users(id) on delete cascade,
  day date not null default current_date,
  count int not null default 0,
  primary key (user_id, day)
);

-- RLS on with no policies: only the service role (which bypasses RLS) can access.
alter table public.ai_usage enable row level security;

create or replace function public.increment_ai_usage(p_user_id uuid, p_limit int)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  new_count int;
begin
  insert into public.ai_usage as u (user_id, day, count)
  values (p_user_id, current_date, 1)
  on conflict (user_id, day) do update set count = u.count + 1
  returning u.count into new_count;

  return new_count <= p_limit;
end;
$$;

revoke execute on function public.increment_ai_usage(uuid, int) from public, anon, authenticated;
grant execute on function public.increment_ai_usage(uuid, int) to service_role;
