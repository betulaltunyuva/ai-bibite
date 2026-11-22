import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../services/supabase_helper.dart';
import '../../services/nutrition_calculator_service.dart';
import '../../theme/app_colors.dart';

class AnalysisTab extends StatefulWidget {
  const AnalysisTab({super.key});

  @override
  State<AnalysisTab> createState() => _AnalysisTabState();
}

class _AnalysisTabState extends State<AnalysisTab> {
  final supabase = Supabase.instance.client;
  final SupabaseHelper _supabaseHelper = SupabaseHelper();
  Map<String, dynamic>? _profileData;
  bool _loading = true;
  int _waterCount = 0; // Bugün içilen su miktarı (bardak)
  int _targetWater = 8; // Günlük hedef su (bardak)

  @override
  void initState() {
    super.initState();
    _loadProfile();
    _loadWaterCount();
  }

  Future<void> _loadProfile() async {
    setState(() => _loading = true);

    try {
      final user = supabase.auth.currentUser;
      if (user == null) {
        setState(() => _loading = false);
        return;
      }

      final result = await _supabaseHelper.executeQuerySilent(
        () => supabase
            .from('profiles')
            .select()
            .eq('id', user.id)
            .maybeSingle(),
      );

      if (result != null && mounted) {
        setState(() {
          _profileData = Map<String, dynamic>.from(result);
          _loading = false;
        });
      } else {
        setState(() => _loading = false);
      }
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  String _getValue(String key) {
    if (_profileData == null) return 'Bilgi Yok';
    final value = _profileData![key];
    if (value == null) return 'Bilgi Yok';
    return value.toString();
  }

  int? _getIntValue(String key) {
    if (_profileData == null) return null;
    final value = _profileData![key];
    if (value == null) return null;
    return value is int ? value : int.tryParse(value.toString());
  }

  double? _calculateTDEE() {
    final height = _getIntValue('height');
    final weight = _getIntValue('weight');
    final birthYear = _getIntValue('birth_year');
    final age = NutritionCalculatorService.calculateAge(birthYear);
    final gender = _getValue('gender');
    final activityLevel = _getValue('activity_level');
    final goal = _getValue('goal');

    if (height == null || weight == null || age == null || gender == 'Bilgi Yok') {
      return null;
    }

    // NutritionCalculatorService kullanarak TDEE hesapla
    final tdee = NutritionCalculatorService.calculateTDEE(
      gender: gender,
      age: age,
      height: height,
      weight: weight,
      activityLevel: activityLevel,
      goal: goal,
    );

    return tdee.toDouble();
  }

  double? _getRecommendedWater() {
    final weight = _getIntValue('weight');

    if (weight == null) return null;

    // Su ihtiyacı: kilo × 0.033 litre
    double waterInLiters = weight * 0.033;
    
    return waterInLiters;
  }

  Future<void> _loadWaterCount() async {
    try {
      final user = supabase.auth.currentUser;
      if (user == null) return;

      final today = DateTime.now();
      final todayStr = '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';

      final result = await _supabaseHelper.executeQuerySilent(
        () => supabase
            .from('water_tracking')
            .select()
            .eq('user_id', user.id)
            .eq('date', todayStr)
            .maybeSingle(),
      );

      if (result != null && mounted) {
        final recordDate = result['date'] as String?;
        if (recordDate == todayStr) {
          setState(() {
            _waterCount = (result['count'] as num?)?.toInt() ?? 0;
          });
        }
      }

      // Su hedefini kilo bazında hesapla (NutritionCalculatorService kullanarak)
      final weight = _getIntValue('weight');
      if (mounted) {
        setState(() {
          _targetWater = NutritionCalculatorService.calculateWaterTarget(weight);
        });
      }
    } catch (e) {
      // Sessiz mod: hata loglanmaz
    }
  }

  // ---- Tema renkleri ----
  Color get _text => AppColors.getPrimaryText(context);
  Color get _sub => AppColors.getSecondaryText(context);
  Color get _border => AppColors.getBorderDivider(context);
  Color get _brand => AppColors.primaryGreen;

  double? _bmi() {
    final h = _getIntValue('height');
    final w = _getIntValue('weight');
    if (h == null || w == null || h <= 0) return null;
    final m = h / 100;
    return w / (m * m);
  }

  ({String label, Color color}) _bmiCategory(double bmi) {
    if (bmi < 18.5) return (label: 'Zayıf', color: const Color(0xFF3B8DBD));
    if (bmi < 25) return (label: 'Normal', color: const Color(0xFF4CAF50));
    if (bmi < 30) return (label: 'Fazla kilolu', color: const Color(0xFFF5A623));
    return (label: 'Obez', color: const Color(0xFFD94F5C));
  }

  Widget _card({
    required Widget child,
    Color? color,
    Color? borderColor,
    EdgeInsets padding = const EdgeInsets.all(16),
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? AppColors.getCardBackground(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor ?? _border),
      ),
      child: child,
    );
  }

  Widget _cardTitle(IconData icon, String title, Color color, {String? trailing}) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withOpacity(0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: color, size: 18),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w700, color: _text),
          ),
        ),
        if (trailing != null)
          Text(
            trailing,
            style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w600, color: color),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    final tdee = _calculateTDEE();
    final weight = _getIntValue('weight');
    final bmi = _bmi();
    final age = NutritionCalculatorService.calculateAge(_getIntValue('birth_year'));
    final recommendedWater = _getRecommendedWater();
    final hasProfile = _profileData != null;

    return RefreshIndicator(
      color: _brand,
      onRefresh: () async {
        await _loadProfile();
        await _loadWaterCount();
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          // Üst özet kartı
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [_brand, Color.lerp(_brand, Colors.black, 0.25)!],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.insights_rounded, color: Colors.white, size: 26),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Profil Analizi',
                        style: GoogleFonts.inter(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        hasProfile
                            ? 'Bilgilerine göre hesaplanan hedeflerin'
                            : 'Profilini doldurunca hedeflerin burada görünür',
                        style: GoogleFonts.inter(
                          fontSize: 12.5,
                          color: Colors.white.withOpacity(0.85),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Vücut kitle indeksi
          if (bmi != null) _buildBmiCard(bmi),

          // Günlük kalori hedefi + makro hedefleri
          if (tdee != null) _buildCalorieTargetCard(tdee.toInt(), weight),

          // Su takibi
          if (recommendedWater != null) _buildWaterCard(recommendedWater),

          // Profil özeti
          _buildProfileGrid(age),

          // Diyet tipi
          if (_getValue('diet_type') != 'Bilgi Yok')
            _card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _cardTitle(Icons.restaurant_menu_rounded, 'Diyet Tipi', _brand,
                      trailing: _getValue('diet_type')),
                  const SizedBox(height: 10),
                  Text(
                    'Seçtiğin diyet tipine uygun öneriler sunulur.',
                    style: GoogleFonts.inter(fontSize: 13, color: _sub, height: 1.5),
                  ),
                ],
              ),
            ),

          // Alerji ve hastalıklar
          if (_getValue('allergies') != 'Bilgi Yok' || _getValue('diseases') != 'Bilgi Yok')
            _buildNotesCard(),
        ],
      ),
    );
  }

  Widget _buildBmiCard(double bmi) {
    final cat = _bmiCategory(bmi);
    // Ölçek: 15 - 35 arası
    final pos = ((bmi - 15) / 20).clamp(0.0, 1.0);

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardTitle(Icons.monitor_weight_outlined, 'Vücut Kitle İndeksi', cat.color,
              trailing: cat.label),
          const SizedBox(height: 14),
          Text(
            bmi.toStringAsFixed(1),
            style: GoogleFonts.inter(
              fontSize: 34,
              fontWeight: FontWeight.w800,
              height: 1.0,
              color: _text,
            ),
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, c) {
              final w = c.maxWidth;
              return SizedBox(
                height: 22,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      top: 8,
                      left: 0,
                      right: 0,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Row(
                          children: [
                            Expanded(flex: 35, child: Container(height: 6, color: const Color(0xFF3B8DBD))),
                            Expanded(flex: 65, child: Container(height: 6, color: const Color(0xFF4CAF50))),
                            Expanded(flex: 50, child: Container(height: 6, color: const Color(0xFFF5A623))),
                            Expanded(flex: 50, child: Container(height: 6, color: const Color(0xFFD94F5C))),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      left: (w * pos - 8).clamp(0.0, w - 16),
                      top: 3,
                      child: Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(color: cat.color, width: 3),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: ['Zayıf', 'Normal', 'Fazla', 'Obez']
                .map((e) => Text(e, style: GoogleFonts.inter(fontSize: 11, color: _sub)))
                .toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildCalorieTargetCard(int tdee, int? weight) {
    final protein = NutritionCalculatorService.calculateProtein(weight);
    final fat = NutritionCalculatorService.calculateFat(tdee);
    final carbs = NutritionCalculatorService.calculateCarbs(tdee, protein, fat);

    Widget macro(String label, int grams, Color color, IconData icon) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: color.withOpacity(0.10),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(height: 6),
              Text(
                '$grams g',
                style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w800, color: _text),
              ),
              Text(label, style: GoogleFonts.inter(fontSize: 11.5, color: _sub)),
            ],
          ),
        ),
      );
    }

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardTitle(Icons.local_fire_department_rounded, 'Günlük Kalori Hedefi',
              const Color(0xFFF5A623)),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$tdee',
                style: GoogleFonts.inter(
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                  height: 1.0,
                  color: _text,
                ),
              ),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('kcal / gün', style: GoogleFonts.inter(fontSize: 13, color: _sub)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Aktivite düzeyin ve hedefine göre hesaplandı.',
            style: GoogleFonts.inter(fontSize: 12.5, color: _sub),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              macro('Protein', protein, const Color(0xFF4A90D9), Icons.fitness_center_rounded),
              const SizedBox(width: 8),
              macro('Karbonhidrat', carbs, const Color(0xFFF5A623), Icons.grain_rounded),
              const SizedBox(width: 8),
              macro('Yağ', fat, const Color(0xFF8E6FD8), Icons.water_drop_rounded),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWaterCard(double liters) {
    const blue = Color(0xFF3B8DBD);
    final progress = _targetWater > 0 ? (_waterCount / _targetWater).clamp(0.0, 1.0) : 0.0;

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardTitle(Icons.water_drop_rounded, 'Su Takibi', blue,
              trailing: '$_waterCount / $_targetWater bardak'),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 10,
              backgroundColor: blue.withOpacity(0.12),
              valueColor: const AlwaysStoppedAnimation<Color>(blue),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Kilona göre günlük su ihtiyacın ${liters.toStringAsFixed(1)} litre '
            '(yaklaşık $_targetWater bardak).',
            style: GoogleFonts.inter(fontSize: 12.5, color: _sub, height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _buildProfileGrid(int? age) {
    final items = <({IconData icon, String label, String value})>[
      (icon: Icons.person_outline_rounded, label: 'Cinsiyet', value: _getValue('gender')),
      (icon: Icons.cake_outlined, label: 'Yaş', value: age?.toString() ?? '-'),
      (icon: Icons.height_rounded, label: 'Boy',
        value: _getValue('height') == 'Bilgi Yok' ? '-' : '${_getValue('height')} cm'),
      (icon: Icons.scale_outlined, label: 'Kilo',
        value: _getValue('weight') == 'Bilgi Yok' ? '-' : '${_getValue('weight')} kg'),
      (icon: Icons.flag_outlined, label: 'Hedef', value: _getValue('goal')),
      (icon: Icons.bolt_rounded, label: 'Aktivite', value: _getValue('activity_level')),
    ];

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardTitle(Icons.person_rounded, 'Profil Özeti', _brand),
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 2.6,
            children: items
                .map(
                  (e) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: _border.withOpacity(0.35),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        Icon(e.icon, size: 18, color: _brand),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(e.label,
                                  style: GoogleFonts.inter(fontSize: 11, color: _sub)),
                              Text(
                                e.value,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.inter(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: _text,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildNotesCard() {
    const red = Color(0xFFD94F5C);
    Widget line(String label, String value) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 84,
                child: Text(label, style: GoogleFonts.inter(fontSize: 12.5, color: _sub)),
              ),
              Expanded(
                child: Text(
                  value,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: _text,
                  ),
                ),
              ),
            ],
          ),
        );

    return _card(
      color: red.withOpacity(0.06),
      borderColor: red.withOpacity(0.25),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardTitle(Icons.warning_amber_rounded, 'Önemli Notlar', red),
          if (_getValue('allergies') != 'Bilgi Yok') line('Alerjiler', _getValue('allergies')),
          if (_getValue('diseases') != 'Bilgi Yok') line('Hastalıklar', _getValue('diseases')),
        ],
      ),
    );
  }
}
