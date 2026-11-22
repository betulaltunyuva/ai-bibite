import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fl_chart/fl_chart.dart';
import '../services/chat_service.dart';
import '../services/nutrition_calculator_service.dart';
import '../services/supabase_helper.dart';
import '../theme/app_colors.dart';

class FoodAnalysisScreen extends StatefulWidget {
  final Map<String, dynamic> foodData;
  final File? imageFile;
  final String source; // 'camera', 'gallery', 'barcode', 'manual'

  const FoodAnalysisScreen({
    super.key,
    required this.foodData,
    this.imageFile,
    required this.source,
  });

  @override
  State<FoodAnalysisScreen> createState() => _FoodAnalysisScreenState();
}

class _FoodAnalysisScreenState extends State<FoodAnalysisScreen> {
  final supabase = Supabase.instance.client;
  final ChatService _chatService = ChatService();
  bool _saving = false;
  // ignore: unused_field
  bool _loadingFunnyComment = false; // Esprili yorum yükleniyor mu
  final Color _mintColor = const Color(0xFF4CAF50); // Daha açık yeşil
  int _dailyCalorieTarget = 2000; // Varsayılan, gerçekte Supabase'den gelecek
  int _targetWater = 8; // Günlük su hedefi (bardak)
  final SupabaseHelper _supabaseHelper = SupabaseHelper();

  @override
  void initState() {
    super.initState();
    _loadUserProfile();
  }

  Future<void> _loadUserProfile() async {
    try {
      final userId = supabase.auth.currentUser?.id;
      if (userId == null) return;

      final profile = await _supabaseHelper.executeQuerySilent(
        () => supabase
            .from('profiles')
            .select()
            .eq('id', userId)
            .maybeSingle(),
      );

      // Profil verisi olsun veya olmasın, hesaplama yap
      final weight = profile?['weight'] as int?;
      final gender = profile?['gender'] as String?;
      final birthYear = profile?['birth_year'] as int?;
      final height = profile?['height'] as int?;
      final activityLevel = profile?['activity_level'] as String?;
      final goal = profile?['goal'] as String?;

      // Yaş hesapla
      final age = NutritionCalculatorService.calculateAge(birthYear);

      // TDEE hesapla (profil bilgileri eksik olsa bile hesaplama yapılır, varsayılan değerler kullanılır)
      final targetCalories = NutritionCalculatorService.calculateTDEE(
        gender: gender,
        age: age,
        height: height,
        weight: weight,
        activityLevel: activityLevel,
        goal: goal,
      );

      // Su hedefini hesapla (profil bilgileri eksik olsa bile hesaplama yapılır)
      final calculatedWaterTarget = NutritionCalculatorService.calculateWaterTarget(weight);

      if (mounted) {
        setState(() {
          _dailyCalorieTarget = targetCalories;
          _targetWater = calculatedWaterTarget;
        });
      }
    } catch (e) {
      // Hata durumunda varsayılan değerler kullanılır
    }
  }

  Future<void> addToDiary() async {
    setState(() => _saving = true);

    try {
      // analysisResult yerine widget.foodData kullanıyoruz
      final analysisResult = widget.foodData;
      
      final client = Supabase.instance.client;
      final basic = {
        'user_id': client.auth.currentUser!.id,
        'food_name': analysisResult['name'] ?? 'Bilinmeyen',
        'calories': (analysisResult['calories'] ?? 0) is int
            ? (analysisResult['calories'] ?? 0)
            : ((analysisResult['calories'] ?? 0) as num).toInt(),
        'allergens': analysisResult['allergens'] ?? [],
        'summary': analysisResult['ai_summary'] ?? '',
        'created_at': DateTime.now().toIso8601String(),
      };

      // Detay alanları (supabase_diary_extended_columns.sql çalıştırıldıysa kaydedilir).
      // Sütunlar yoksa eski kısa kayıt biçimine geri dönülür.
      final extended = {
        ...basic,
        'protein': (analysisResult['protein'] as num?)?.toDouble(),
        'carbs': (analysisResult['carbs'] as num?)?.toDouble(),
        'fat': (analysisResult['fat'] as num?)?.toDouble(),
        'fiber': (analysisResult['fiber'] as num?)?.toDouble(),
        'sugar': (analysisResult['sugar'] as num?)?.toDouble(),
        'health_score': (analysisResult['health_score'] as num?)?.toInt(),
        'portion': analysisResult['portion']?.toString(),
        'ingredients': [
          ...(analysisResult['main_ingredients'] as List? ?? []),
          ...(analysisResult['topping_ingredients'] as List? ?? []),
        ],
        'healthier_alternative': analysisResult['healthier_alternative']?.toString(),
      };

      try {
        await client.from('diary').insert(extended);
      } on PostgrestException {
        await client.from('diary').insert(basic);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Günlüğe eklendi')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Hata: $e')),
        );
      }
    }

    setState(() => _saving = false);
  }

  Color _getHealthScoreColor(int score) {
    if (score >= 80) return const Color(0xFF66BB6A); // Yumuşak yeşil
    if (score >= 60) return const Color(0xFFFFB74D); // Yumuşak turuncu
    return const Color(0xFFEF5350); // Yumuşak kırmızı
  }

  double _getCaloriePercentage() {
    final calories = (widget.foodData['calories'] ?? 0) as num;
    return (calories.toDouble() / _dailyCalorieTarget * 100).clamp(0.0, 100.0);
  }

  // ---- Tema renkleri (açık/koyu uyumlu) ----
  Color get _bg => AppColors.getBackground(context);
  Color get _cardBg => AppColors.getCardBackground(context);
  Color get _text => AppColors.getPrimaryText(context);
  Color get _sub => AppColors.getSecondaryText(context);
  Color get _border => AppColors.getBorderDivider(context);
  Color get _brand => AppColors.primaryGreen;

  Widget _card({
    required Widget child,
    Color? color,
    Color? borderColor,
    EdgeInsets padding = const EdgeInsets.all(16),
  }) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? _cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor ?? _border),
      ),
      child: child,
    );
  }

  Widget _pill(String text, {Color? bg, Color? fg}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: bg ?? _brand.withOpacity(0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: GoogleFonts.inter(
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          color: fg ?? _brand,
        ),
      ),
    );
  }

  Widget _sectionTitle(String title, {IconData? icon, Color? color}) {
    return Row(
      children: [
        if (icon != null) ...[
          Icon(icon, size: 18, color: color ?? _brand),
          const SizedBox(width: 8),
        ],
        Text(
          title,
          style: GoogleFonts.inter(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: color ?? _text,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final confidence = ((widget.foodData['confidence'] ?? 0.8) as num).toDouble();
    final healthScore = (widget.foodData['health_score'] ?? 50) as num;
    final alternatives = widget.foodData['alternatives'] as List? ?? [];
    final allergens = widget.foodData['allergens'] as List? ?? [];
    final mainIngredients = widget.foodData['main_ingredients'] as List? ?? [];
    final toppingIngredients = widget.foodData['topping_ingredients'] as List? ?? [];
    final portion = widget.foodData['portion']?.toString() ?? '1 porsiyon';
    final healthierAlternative = widget.foodData['healthier_alternative']?.toString() ?? '';
    final aiSummary = widget.foodData['ai_summary']?.toString() ?? '';

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: _text, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Besin Analizi',
          style: GoogleFonts.inter(
            color: _text,
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Fotoğraf
            if (widget.imageFile != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: SizedBox(
                  height: 180,
                  width: double.infinity,
                  child: Image.file(widget.imageFile!, fit: BoxFit.cover),
                ),
              ),
              const SizedBox(height: 16),
            ],

            // Yemek adı + güven + alternatifler
            _buildFoodNameSection(
              widget.foodData['name']?.toString() ?? 'Bilinmeyen Yemek',
              confidence,
              alternatives,
            ),
            const SizedBox(height: 16),

            // Özet: sağlık skoru + kalori + porsiyon + su
            _buildSummaryCard(healthScore.toInt(), portion),
            const SizedBox(height: 12),

            // Besin değerleri + makro dağılımı
            _buildNutritionCard(),
            const SizedBox(height: 12),

            // Malzemeler
            if (mainIngredients.isNotEmpty || toppingIngredients.isNotEmpty) ...[
              _buildIngredientsSection(mainIngredients, toppingIngredients),
              const SizedBox(height: 12),
            ],

            // Alerjenler
            if (allergens.isNotEmpty) ...[
              _buildAllergenWarnings(allergens),
              const SizedBox(height: 12),
            ],

            // Daha sağlıklı alternatif
            if (healthierAlternative.isNotEmpty) ...[
              _buildInsightCard(
                title: 'Daha Sağlıklı Alternatif',
                icon: Icons.lightbulb_outline_rounded,
                color: _brand,
                text: healthierAlternative,
              ),
              const SizedBox(height: 12),
            ],

            // AI özeti
            if (aiSummary.isNotEmpty) ...[
              _buildInsightCard(
                title: 'AI Özet Yorumu',
                icon: Icons.auto_awesome_rounded,
                color: const Color(0xFF3B8DBD),
                text: aiSummary,
              ),
              const SizedBox(height: 12),
            ],

            // "Yemeğimle Dalga Geç" butonu şimdilik kapalı
            // Material(
            //   color: Colors.transparent,
            //   child: InkWell(
            //     onTap: _loadingFunnyComment ? null : () => _showFunnyComment(context),
            //     borderRadius: BorderRadius.circular(18),
            //     child: Container(
            //       width: double.infinity,
            //       padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
            //       decoration: BoxDecoration(
            //         color: _mintColor,
            //         borderRadius: BorderRadius.circular(18),
            //       ),
            //       child: Row(
            //         mainAxisAlignment: MainAxisAlignment.center,
            //         children: [
            //           if (_loadingFunnyComment)
            //             const SizedBox(
            //               width: 18,
            //               height: 18,
            //               child: CircularProgressIndicator(
            //                 strokeWidth: 2,
            //                 valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
            //               ),
            //             )
            //           else
            //             const Text('😄', style: TextStyle(fontSize: 22)),
            //           const SizedBox(width: 12),
            //           Text(
            //             _loadingFunnyComment ? 'Yorum hazırlanıyor...' : 'Yemeğimle Dalga Geç 😄',
            //             style: GoogleFonts.inter(
            //               fontSize: 16,
            //               fontWeight: FontWeight.w600,
            //               color: Colors.white,
            //             ),
            //           ),
            //         ],
            //       ),
            //     ),
            //   ),
            // ),
          ],
        ),
      ),
      // Günlüğe Ekle butonu her zaman görünür
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: _bg,
          border: Border(top: BorderSide(color: _border)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _saving ? null : addToDiary,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _brand,
                  disabledBackgroundColor: Colors.grey.shade300,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
                child: _saving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.5,
                        ),
                      )
                    : Text(
                        'Günlüğe Ekle',
                        style: GoogleFonts.inter(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFoodNameSection(String name, double confidence, List alternatives) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                name,
                style: GoogleFonts.inter(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                  height: 1.2,
                  color: _text,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: _brand.withOpacity(0.10),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.verified_rounded, color: _brand, size: 14),
                  const SizedBox(width: 4),
                  Text(
                    '${(confidence * 100).toInt()}%',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _brand,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (alternatives.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Benzer:',
                style: GoogleFonts.inter(fontSize: 12.5, color: _sub),
              ),
              ...alternatives.take(3).map(
                    (alt) => _pill(
                      alt.toString(),
                      bg: _border.withOpacity(0.6),
                      fg: _text,
                    ),
                  ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildSummaryCard(int score, String portion) {
    final scoreColor = _getHealthScoreColor(score);
    final percentage = _getCaloriePercentage();
    final calories = (widget.foodData['calories'] ?? 0) as num;

    // Yaklaşık su içeriği (bardak) - mevcut hesaplama korunuyor
    final protein = ((widget.foodData['protein'] ?? 0) as num).toDouble();
    final carbs = ((widget.foodData['carbs'] ?? 0) as num).toDouble();
    final fat = ((widget.foodData['fat'] ?? 0) as num).toDouble();
    final estimatedWeight = (protein + carbs + fat) * 1.5;
    final waterInCups = (estimatedWeight * 0.6 / 250).clamp(0.0, 5.0);
    final waterPercentage =
        _targetWater > 0 ? (waterInCups / _targetWater * 100).clamp(0.0, 100.0) : 0.0;

    return _card(
      child: Column(
        children: [
          Row(
            children: [
              // Sağlık skoru halkası
              SizedBox(
                width: 76,
                height: 76,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: score / 100,
                        strokeWidth: 7,
                        strokeCap: StrokeCap.round,
                        backgroundColor: scoreColor.withOpacity(0.15),
                        valueColor: AlwaysStoppedAnimation<Color>(scoreColor),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$score',
                          style: GoogleFonts.inter(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: scoreColor,
                            height: 1.0,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Sağlık',
                          style: GoogleFonts.inter(fontSize: 10, color: _sub),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${calories.toInt()}',
                          style: GoogleFonts.inter(
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            height: 1.0,
                            color: _text,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 3),
                          child: Text(
                            'kcal',
                            style: GoogleFonts.inter(fontSize: 13, color: _sub),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: percentage / 100,
                        minHeight: 6,
                        backgroundColor: _brand.withOpacity(0.12),
                        valueColor: AlwaysStoppedAnimation<Color>(_brand),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Günlük hedefin %${percentage.toStringAsFixed(0)}',
                      style: GoogleFonts.inter(fontSize: 12, color: _sub),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: _border),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _infoTile(
                  Icons.restaurant_menu_rounded,
                  _brand,
                  'Porsiyon',
                  portion,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _infoTile(
                  Icons.water_drop_rounded,
                  const Color(0xFF3B8DBD),
                  'Su içeriği',
                  '~${waterInCups.toStringAsFixed(1)} bardak · %${waterPercentage.toStringAsFixed(0)}',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _infoTile(IconData icon, Color color, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: color.withOpacity(0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: color, size: 16),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: GoogleFonts.inter(fontSize: 11, color: _sub)),
              const SizedBox(height: 1),
              Text(
                value,
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: _text,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildNutritionCard() {
    final proteinG = ((widget.foodData['protein'] ?? 0) as num).toDouble();
    final carbsG = ((widget.foodData['carbs'] ?? 0) as num).toDouble();
    final fatG = ((widget.foodData['fat'] ?? 0) as num).toDouble();
    final fiber = widget.foodData['fiber'] ?? 0;
    final sugar = widget.foodData['sugar'] ?? 0;

    // Kalori katkısı (1g protein/karb = 4 kcal, 1g yağ = 9 kcal)
    final proteinK = proteinG * 4;
    final carbsK = carbsG * 4;
    final fatK = fatG * 9;
    final total = proteinK + carbsK + fatK;

    const proteinColor = Color(0xFF4A90D9);
    const carbsColor = Color(0xFFF5A623);
    const fatColor = Color(0xFF8E6FD8);

    PieChartSectionData section(double v, Color c) => PieChartSectionData(
          value: v,
          color: c,
          radius: 16,
          showTitle: false,
        );

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle('Besin Değerleri'),
          const SizedBox(height: 14),
          if (total > 0)
            Row(
              children: [
                SizedBox(
                  width: 112,
                  height: 112,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      PieChart(
                        PieChartData(
                          sections: [
                            section(proteinK, proteinColor),
                            section(carbsK, carbsColor),
                            section(fatK, fatColor),
                          ],
                          sectionsSpace: 2,
                          centerSpaceRadius: 38,
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${widget.foodData['calories'] ?? 0}',
                            style: GoogleFonts.inter(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: _text,
                              height: 1.0,
                            ),
                          ),
                          Text('kcal', style: GoogleFonts.inter(fontSize: 10, color: _sub)),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    children: [
                      _macroRow('Protein', proteinG, proteinK / total, proteinColor),
                      const SizedBox(height: 12),
                      _macroRow('Karbonhidrat', carbsG, carbsK / total, carbsColor),
                      const SizedBox(height: 12),
                      _macroRow('Yağ', fatG, fatK / total, fatColor),
                    ],
                  ),
                ),
              ],
            ),
          if (total > 0) ...[
            const SizedBox(height: 14),
            Divider(height: 1, color: _border),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              Expanded(child: _miniStat(Icons.eco_rounded, 'Lif', '$fiber g')),
              const SizedBox(width: 10),
              Expanded(child: _miniStat(Icons.cake_rounded, 'Şeker', '$sugar g')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _macroRow(String label, double grams, double ratio, Color color) {
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(label, style: GoogleFonts.inter(fontSize: 13, color: _text)),
        ),
        Text(
          '${grams.toStringAsFixed(0)} g',
          style: GoogleFonts.inter(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: _text,
          ),
        ),
        SizedBox(
          width: 40,
          child: Text(
            '${(ratio * 100).toStringAsFixed(0)}%',
            textAlign: TextAlign.right,
            style: GoogleFonts.inter(fontSize: 12, color: _sub),
          ),
        ),
      ],
    );
  }

  Widget _miniStat(IconData icon, String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: _border.withOpacity(0.35),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: _sub),
          const SizedBox(width: 8),
          Expanded(
            child: Text(label, style: GoogleFonts.inter(fontSize: 12.5, color: _sub)),
          ),
          Text(
            value,
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: _text,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIngredientsSection(List mainIngredients, List toppingIngredients) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle('Malzemeler'),
          if (mainIngredients.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Ana', style: GoogleFonts.inter(fontSize: 11.5, color: _sub)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: mainIngredients.map((e) => _pill(e.toString())).toList(),
            ),
          ],
          if (toppingIngredients.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Üzeri', style: GoogleFonts.inter(fontSize: 11.5, color: _sub)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: toppingIngredients
                  .map((e) => _pill(e.toString(), bg: _border.withOpacity(0.6), fg: _text))
                  .toList(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAllergenWarnings(List allergens) {
    const red = Color(0xFFD94F5C);
    return _card(
      color: red.withOpacity(0.07),
      borderColor: red.withOpacity(0.25),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle('Alerjen Uyarıları', icon: Icons.warning_amber_rounded, color: red),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: allergens
                .map((a) => _pill(a.toString(), bg: red.withOpacity(0.12), fg: red))
                .toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildInsightCard({
    required String title,
    required IconData icon,
    required Color color,
    required String text,
  }) {
    return _card(
      color: color.withOpacity(0.07),
      borderColor: color.withOpacity(0.2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle(title, icon: icon, color: color),
          const SizedBox(height: 10),
          Text(
            text,
            style: GoogleFonts.inter(fontSize: 13.5, color: _text, height: 1.55),
          ),
        ],
      ),
    );
  }

  // Esprili yorum göster (buton şimdilik kapalı)
  // ignore: unused_element
  Future<void> _showFunnyComment(BuildContext context) async {
    setState(() => _loadingFunnyComment = true);
    
    try {
      // Yemek bilgilerini hazırla
      final foodName = widget.foodData['name']?.toString() ?? 'Yemek';
      final calories = (widget.foodData['calories'] as num?)?.toInt() ?? 0;
      final healthScore = (widget.foodData['health_score'] as num?)?.toInt() ?? 50;
      final protein = (widget.foodData['protein'] as num?)?.toDouble() ?? 0;
      final carbs = (widget.foodData['carbs'] as num?)?.toDouble() ?? 0;
      final fat = (widget.foodData['fat'] as num?)?.toDouble() ?? 0;
      final summary = widget.foodData['ai_summary']?.toString() ?? '';
      final mainIngredients = widget.foodData['main_ingredients'] as List? ?? [];
      
      // Gemini API'den esprili yorum üret
      final prompt = '''Sen eğlenceli ama saygılı bir sağlıklı yaşam asistanısın. Kullanıcının yemeği hakkında kısa, komik ama kırıcı olmayan bir yorum yap.

Yemek bilgileri:
- İsim: $foodName
- Kalori: $calories kcal
- Sağlık Skoru: $healthScore/100
- Protein: ${protein.toStringAsFixed(1)}g, Karbonhidrat: ${carbs.toStringAsFixed(1)}g, Yağ: ${fat.toStringAsFixed(1)}g
- Ana Malzemeler: ${mainIngredients.isNotEmpty ? mainIngredients.take(5).join(', ') : 'Bilinmiyor'}
- Özet: ${summary.isNotEmpty ? summary.substring(0, summary.length > 100 ? 100 : summary.length) : 'Yok'}

Maksimum 2 cümle, 1 emoji kullan. Hafif mizah, tatlı laf sokma şeklinde olsun. Asla kırıcı, aşağılayıcı veya suçlayıcı olmasın. Türkçe yaz.

Sadece yorumu yaz, başlık veya açıklama ekleme.''';

      final response = await _chatService.sendMessage(prompt);
      final comment = response.trim();
      
      if (mounted) {
        setState(() => _loadingFunnyComment = false);
        _showFunnyCommentDialog(context, comment);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loadingFunnyComment = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Yorum üretilirken hata oluştu: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
  
  // Esprili yorum dialog'u göster
  // ignore: unused_element
  void _showFunnyCommentDialog(BuildContext context, String comment) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(24),
            topRight: Radius.circular(24),
          ),
        ),
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Drag handle
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            // Başlık
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        _mintColor.withOpacity(0.2),
                        _mintColor.withOpacity(0.1),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    '😄',
                    style: TextStyle(fontSize: 24),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Yemeğimle Dalga Geç',
                    style: GoogleFonts.inter(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            // Yorum
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _mintColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _mintColor.withOpacity(0.3),
                  width: 1,
                ),
              ),
              child: Text(
                comment,
                style: GoogleFonts.inter(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: Colors.black87,
                  height: 1.6,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 24),
            // Kapat butonu
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _mintColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                child: Text(
                  'Tamam',
                  style: GoogleFonts.inter(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
            SizedBox(height: MediaQuery.of(context).viewInsets.bottom),
          ],
        ),
      ),
    );
  }
}
