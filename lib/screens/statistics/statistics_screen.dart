import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import '../../widgets/weekly_calorie_chart.dart';
import '../../widgets/weekly_macro_chart.dart';
import '../../services/supabase_helper.dart';
import '../../services/nutrition_calculator_service.dart';

/// İstatistik sayfası - Haftalık kalori ve makro besin grafikleri
class StatisticsScreen extends StatefulWidget {
  const StatisticsScreen({super.key});

  @override
  State<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends State<StatisticsScreen> {
  final supabase = Supabase.instance.client;
  final SupabaseHelper _supabaseHelper = SupabaseHelper();
  final Color _mintColor = const Color(0xFF2E7D32);

  // Haftalık veriler
  List<Map<String, dynamic>> _weeklyCalorieData = [];
  List<Map<String, dynamic>> _weeklyMacroData = [];
  bool _loading = true;
  int? _targetCalories;

  @override
  void initState() {
    super.initState();
    _initializeLocale();
  }

  /// Türkçe locale verilerini başlat
  Future<void> _initializeLocale() async {
    await initializeDateFormatting('tr_TR', null);
    _loadProfileAndCalculate();
    _loadWeeklyData();
  }

  /// Profil verilerini yükle ve hedef kaloriyi hesapla
  Future<void> _loadProfileAndCalculate() async {
    try {
      final user = supabase.auth.currentUser;
      if (user == null) return;

      final profile = await _supabaseHelper.executeQuerySilent(
        () => supabase
            .from('profiles')
            .select()
            .eq('id', user.id)
            .maybeSingle(),
      );

      if (profile != null && mounted) {
        final gender = profile['gender'] as String?;
        final birthYear = profile['birth_year'] as int?;
        final height = profile['height'] as int?;
        final weight = profile['weight'] as int?;
        final activityLevel = profile['activity_level'] as String?;
        final goal = profile['goal'] as String?;

        if (weight != null && height != null && birthYear != null) {
          final age = NutritionCalculatorService.calculateAge(birthYear);
          final targetCalories = NutritionCalculatorService.calculateTDEE(
            gender: gender ?? 'Erkek',
            age: age,
            height: height,
            weight: weight,
            activityLevel: activityLevel ?? 'Hafif',
            goal: goal ?? 'Kilo Koruma',
          );

          setState(() {
            _targetCalories = targetCalories;
          });
        }
      }
    } catch (e) {
      // Sessiz hata yönetimi
    }
  }

  /// Son 7 günün verilerini yükle
  Future<void> _loadWeeklyData() async {
    setState(() => _loading = true);

    try {
      final user = supabase.auth.currentUser;
      if (user == null) {
        setState(() {
          _weeklyCalorieData = [];
          _weeklyMacroData = [];
          _loading = false;
        });
        return;
      }

      // Son 7 günün tarihlerini oluştur
      final now = DateTime.now();
      final List<DateTime> weekDates = [];
      for (int i = 6; i >= 0; i--) {
        final date = DateTime(now.year, now.month, now.day).subtract(Duration(days: i));
        weekDates.add(date);
      }

      final List<Map<String, dynamic>> calorieData = [];
      final List<Map<String, dynamic>> macroData = [];

      // Son 7 günün kayıtlarını tek sorguda çek.
      // meals_history.date sütunu 'yyyy-MM-dd' biçiminde metindir; bu yüzden
      // saat içeren ('T00:00:00Z') karşılaştırma yerine düz tarih aralığı kullanılır.
      final fmt = DateFormat("yyyy-MM-dd");
      final startStr = fmt.format(weekDates.first);
      final endStr = fmt.format(weekDates.last);

      final result = await _supabaseHelper.executeQuerySilent(
        () => supabase
            .from('meals_history')
            .select('date, calories, protein, carbs, fat')
            .eq('user_id', user.id)
            .gte('date', startStr)
            .lte('date', endStr),
      );

      // Gün gün toplamlar
      final Map<String, Map<String, num>> totals = {};
      if (result != null) {
        for (final meal in (result as List<dynamic>)) {
          final m = meal as Map<String, dynamic>;
          final key = m['date']?.toString().split('T').first;
          if (key == null) continue;
          final day = totals.putIfAbsent(
            key,
            () => {'calories': 0, 'protein': 0.0, 'carbs': 0.0, 'fat': 0.0},
          );
          day['calories'] = day['calories']! + ((m['calories'] as num?)?.toInt() ?? 0);
          day['protein'] = day['protein']! + ((m['protein'] as num?)?.toDouble() ?? 0);
          day['carbs'] = day['carbs']! + ((m['carbs'] as num?)?.toDouble() ?? 0);
          day['fat'] = day['fat']! + ((m['fat'] as num?)?.toDouble() ?? 0);
        }
      }

      for (final date in weekDates) {
        final day = totals[fmt.format(date)];
        calorieData.add({
          'date': date,
          'calories': (day?['calories'] ?? 0).toInt(),
        });
        macroData.add({
          'date': date,
          'protein': (day?['protein'] ?? 0).toDouble(),
          'carbohydrate': (day?['carbs'] ?? 0).toDouble(),
          'fat': (day?['fat'] ?? 0).toDouble(),
        });
      }

      if (mounted) {
        setState(() {
          _weeklyCalorieData = calorieData;
          _weeklyMacroData = macroData;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _weeklyCalorieData = [];
          _weeklyMacroData = [];
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F8F8),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: _mintColor),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'İstatistik',
          style: GoogleFonts.inter(
            color: Colors.black87,
            fontWeight: FontWeight.w600,
            fontSize: 20,
          ),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: Icon(Icons.refresh, color: _mintColor),
            onPressed: () {
              _loadProfileAndCalculate();
              _loadWeeklyData();
            },
            tooltip: 'Yenile',
          ),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF2E7D32)),
              ),
            )
          : RefreshIndicator(
              onRefresh: () async {
                await _loadProfileAndCalculate();
                await _loadWeeklyData();
              },
              color: _mintColor,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Haftalık Kalori Grafiği
                    WeeklyCalorieChart(
                      weeklyData: _weeklyCalorieData,
                      targetCalories: _targetCalories,
                    ),
                    const SizedBox(height: 20),
                    // Haftalık Makro Grafiği
                    WeeklyMacroChart(
                      weeklyData: _weeklyMacroData,
                    ),
                    const SizedBox(height: 20),
                    // Bilgi kartı
                    _buildInfoCard(),
                  ],
                ),
              ),
            ),
    );
  }

  /// Bilgi kartı widget'ı
  Widget _buildInfoCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            spreadRadius: 2,
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _mintColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.info_outline,
                  color: _mintColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                'Bilgi',
                style: GoogleFonts.inter(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Colors.black87,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '• Grafikler son 7 günün verilerini gösterir.\n'
            '• Kalori grafiğinde yeşil çubuklar günlük hedefi gösterir.\n'
            '• Makro grafiğinde protein (pembe), karbonhidrat (sarı) ve yağ (mavi) gösterilir.\n'
            '• Veriler yemek kayıtlarınızdan otomatik olarak hesaplanır.',
            style: GoogleFonts.inter(
              fontSize: 12,
              color: Colors.grey.shade600,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }
}

