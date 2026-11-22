import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'nutrition_calculator_service.dart';
import 'supabase_helper.dart';

/// Bugün tüketilen kalori ve günlük hedef kalori hesabı.
/// Yalnızca Supabase okur; Gemini'ye istek atmaz.
class DailyCalorieService {
  final SupabaseHelper _supabaseHelper = SupabaseHelper();
  SupabaseClient get _supabase => Supabase.instance.client;

  /// Profilden günlük hedef kalori (TDEE).
  /// Profil bilgileri eksik olsa bile varsayılan değerlerle hesaplanır.
  static int targetFromProfile(Map<String, dynamic>? profile) {
    final gender = profile?['gender'] as String?;
    final birthYear = profile?['birth_year'] as int?;
    final height = profile?['height'] as int?;
    final weight = profile?['weight'] as int?;
    final activityLevel = profile?['activity_level'] as String?;
    final goal = profile?['goal'] as String?;

    final age = NutritionCalculatorService.calculateAge(birthYear);

    return NutritionCalculatorService.calculateTDEE(
      gender: gender,
      age: age,
      height: height,
      weight: weight,
      activityLevel: activityLevel,
      goal: goal,
    );
  }

  /// Bugün tüketilen toplam kalori.
  /// SADECE öğünler (daily_meals) tablosundan, sadece fotoğrafı olan öğünler sayılır.
  ///
  /// [strict] false iken hata/eksik veri durumunda 0 döner (ana sayfanın davranışı).
  /// [strict] true iken hata durumunda istisna fırlatır.
  Future<int> getConsumed({
    String? userId,
    String? date,
    bool strict = false,
  }) async {
    try {
      final uid = userId ?? _supabase.auth.currentUser?.id;
      if (uid == null) {
        if (strict) throw StateError('Kullanıcı yok');
        return 0;
      }
      final day = date ?? DateFormat('yyyy-MM-dd').format(DateTime.now());

      int total = 0;

      // Sadece image_url null olmayan kayıtların kalorilerini say (fotoğrafı olan öğünler)
      final dailyMealsResult = await _supabaseHelper.executeQuerySilent(
        () => _supabase
            .from('daily_meals')
            .select('calorie, image_url')
            .eq('user_id', uid)
            .eq('date', day),
      );

      if (dailyMealsResult == null && strict) {
        throw StateError('Öğünler okunamadı');
      }

      if (dailyMealsResult != null) {
        final meals = dailyMealsResult as List<dynamic>? ?? [];
        for (var item in meals) {
          final mealMap = item as Map<String, dynamic>?;
          if (mealMap == null) continue;

          final imageUrl = mealMap['image_url'] as String?;
          if (imageUrl != null && imageUrl.isNotEmpty) {
            final calorie = mealMap['calorie'] as num?;
            total += calorie?.toInt() ?? 0;
          }
        }
      }

      return total;
    } catch (e) {
      if (strict) rethrow;
      return 0;
    }
  }

  /// Bugünkü tüketim ve hedef. Veri alınamazsa istisna fırlatır.
  Future<({int consumed, int target})> getToday() async {
    final uid = _supabase.auth.currentUser?.id;
    if (uid == null) throw StateError('Kullanıcı yok');

    final profile = await _supabaseHelper.executeQuerySilent(
      () => _supabase.from('profiles').select().eq('id', uid).maybeSingle(),
    );
    if (profile == null) throw StateError('Profil okunamadı');

    final target = targetFromProfile(Map<String, dynamic>.from(profile));
    final consumed = await getConsumed(userId: uid, strict: true);
    return (consumed: consumed, target: target);
  }
}
