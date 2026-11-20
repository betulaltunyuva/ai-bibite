import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Yapay zekâ çıktılarını kullanıcı + gün + tür bazında günde bir kez saklar.
class AiDailyCache {
  static const String _prefix = 'ai_cache|';

  String _today() => DateFormat('yyyy-MM-dd').format(DateTime.now());

  String? _key(String kind) {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return null;
    return '$_prefix$userId|${_today()}|$kind';
  }

  Future<String?> get(String kind) async {
    try {
      final key = _key(kind);
      if (key == null) return null;
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(key);
    } catch (_) {
      return null;
    }
  }

  Future<void> set(String kind, String value) async {
    try {
      final key = _key(kind);
      if (key == null) return;
      final prefs = await SharedPreferences.getInstance();

      // Önceki günlere ait kayıtları temizle
      final today = _today();
      for (final k in prefs.getKeys().toList()) {
        if (!k.startsWith(_prefix)) continue;
        final parts = k.split('|');
        if (parts.length < 4 || parts[2] != today) {
          await prefs.remove(k);
        }
      }

      await prefs.setString(key, value);
    } catch (_) {
      // Önbellek yazılamazsa sessizce devam et
    }
  }
}
