import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'package:fl_chart/fl_chart.dart';
import '../theme/app_colors.dart';

class DiaryDetailScreen extends StatefulWidget {
  final Map<String, dynamic> diaryData;

  const DiaryDetailScreen({
    super.key,
    required this.diaryData,
  });

  @override
  State<DiaryDetailScreen> createState() => _DiaryDetailScreenState();
}

class _DiaryDetailScreenState extends State<DiaryDetailScreen> {
  // Günlük kaydında olmayan alanlar (görsel, makrolar) meals_history'den tamamlanır
  Map<String, dynamic> _extra = {};
  bool _deleting = false;

  static const _proteinColor = Color(0xFF4A90D9);
  static const _carbsColor = Color(0xFFF5A623);
  static const _fatColor = Color(0xFF8E6FD8);

  @override
  void initState() {
    super.initState();
    _loadExtra();
  }

  dynamic _field(String key) => widget.diaryData[key] ?? _extra[key];

  Future<void> _loadExtra() async {
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      final name = widget.diaryData['food_name']?.toString();
      if (userId == null || name == null) return;

      final rows = await Supabase.instance.client
          .from('meals_history')
          .select()
          .eq('user_id', userId)
          .eq('meal_name', name)
          .order('created_at', ascending: false)
          .limit(1);

      if (rows.isNotEmpty && mounted) {
        setState(() => _extra = Map<String, dynamic>.from(rows.first));
      }
    } catch (_) {
      // Tamamlayıcı veri alınamazsa mevcut bilgilerle devam et
    }
  }

  Future<void> _confirmDelete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Kaydı sil?', style: GoogleFonts.inter(fontWeight: FontWeight.w700)),
        content: Text(
          'Bu yemek günlüğünden kalıcı olarak silinecek.',
          style: GoogleFonts.inter(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sil', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (ok == true) _deleteDiaryEntry();
  }

  Future<void> _deleteDiaryEntry() async {
    setState(() => _deleting = true);
    try {
      final diaryId = widget.diaryData['id'];
      await Supabase.instance.client.from('diary').delete().eq('id', diaryId);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kayıt silindi')),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _deleting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Silinirken bir hata oluştu: $e')),
      );
    }
  }

  double? _num(String key) {
    final v = _field(key);
    if (v is num) return v.toDouble();
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final brand = AppColors.primaryGreen;
    final text = AppColors.getPrimaryText(context);
    final sub = AppColors.getSecondaryText(context);

    final foodName = widget.diaryData['food_name']?.toString() ?? 'Bilinmeyen';
    final calories = (widget.diaryData['calories'] as num?)?.toInt() ?? 0;
    final protein = _num('protein');
    final carbs = _num('carbs');
    final fat = _num('fat');
    final fiber = _num('fiber');
    final sugar = _num('sugar');
    final healthScore = _num('health_score')?.toInt();
    final portion = _field('portion')?.toString();
    final imageUrl = _field('image_url')?.toString();
    final allergens = widget.diaryData['allergens'];
    final ingredients = _field('ingredients');
    final healthier = _field('healthier_alternative')?.toString() ?? '';
    final summary = widget.diaryData['summary']?.toString() ?? '';
    final createdAt = widget.diaryData['created_at']?.toString();

    String dateText = 'Tarih bilgisi yok';
    String timeText = '';
    if (createdAt != null) {
      try {
        // Kayıt saati yerel saat olarak yazıldığından olduğu gibi gösterilir
        final date = DateTime.parse(createdAt);
        dateText = DateFormat('d MMMM yyyy', 'tr_TR').format(date);
        timeText = DateFormat('HH:mm').format(date);
      } catch (_) {
        dateText = createdAt;
      }
    }

    final hasMacros = protein != null && carbs != null && fat != null &&
        (protein + carbs + fat) > 0;

    return Scaffold(
      backgroundColor: AppColors.getBackground(context),
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: imageUrl != null && imageUrl.isNotEmpty ? 240 : 0,
            backgroundColor: AppColors.getBackground(context),
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            leading: Padding(
              padding: const EdgeInsets.all(8),
              child: CircleAvatar(
                backgroundColor: AppColors.getCardBackground(context).withOpacity(0.92),
                child: IconButton(
                  icon: Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: text),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
            ),
            flexibleSpace: imageUrl != null && imageUrl.isNotEmpty
                ? FlexibleSpaceBar(
                    background: Image.network(
                      imageUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(color: brand.withOpacity(0.1)),
                    ),
                  )
                : null,
            title: imageUrl == null || imageUrl.isEmpty
                ? Text(
                    'Yemek Detayı',
                    style: GoogleFonts.inter(
                      color: text,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  )
                : null,
            centerTitle: true,
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    foodName,
                    style: GoogleFonts.inter(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                      height: 1.2,
                      color: text,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _chip(Icons.calendar_today_rounded, dateText, sub),
                      if (timeText.isNotEmpty) _chip(Icons.schedule_rounded, timeText, sub),
                      if (portion != null && portion.isNotEmpty)
                        _chip(Icons.restaurant_menu_rounded, portion, brand),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Kalori + sağlık skoru
                  _card(
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Kalori', style: GoogleFonts.inter(fontSize: 13, color: sub)),
                              const SizedBox(height: 4),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '$calories',
                                    style: GoogleFonts.inter(
                                      fontSize: 36,
                                      fontWeight: FontWeight.w800,
                                      height: 1.0,
                                      color: text,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: Text('kcal',
                                        style: GoogleFonts.inter(fontSize: 14, color: sub)),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        if (healthScore != null) _scoreRing(healthScore),
                      ],
                    ),
                  ),

                  // Makrolar
                  if (hasMacros) ...[
                    const SizedBox(height: 12),
                    _buildMacroCard(protein, carbs, fat, fiber, sugar),
                  ] else if (protein != null || carbs != null || fat != null) ...[
                    const SizedBox(height: 12),
                    _card(
                      child: Row(
                        children: [
                          if (protein != null)
                            Expanded(child: _statTile('Protein', '${protein.toStringAsFixed(0)} g', _proteinColor)),
                          if (carbs != null)
                            Expanded(child: _statTile('Karb.', '${carbs.toStringAsFixed(0)} g', _carbsColor)),
                          if (fat != null)
                            Expanded(child: _statTile('Yağ', '${fat.toStringAsFixed(0)} g', _fatColor)),
                        ],
                      ),
                    ),
                  ],

                  // Malzemeler
                  if (ingredients is List && ingredients.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _card(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _title('Malzemeler', Icons.shopping_basket_outlined, brand),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: ingredients
                                .map((e) => _pill(e.toString(), brand.withOpacity(0.10), brand))
                                .toList(),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // Alerjenler
                  if (allergens is List && allergens.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _card(
                      color: const Color(0xFFD94F5C).withOpacity(0.07),
                      borderColor: const Color(0xFFD94F5C).withOpacity(0.25),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _title('Alerjenler', Icons.warning_amber_rounded, const Color(0xFFD94F5C)),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: allergens
                                .map((e) => _pill(
                                      e.toString(),
                                      const Color(0xFFD94F5C).withOpacity(0.12),
                                      const Color(0xFFD94F5C),
                                    ))
                                .toList(),
                          ),
                        ],
                      ),
                    ),
                  ],

                  if (healthier.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _insight('Daha Sağlıklı Alternatif', Icons.lightbulb_outline_rounded, brand, healthier),
                  ],
                  if (summary.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _insight('AI Özet Yorumu', Icons.auto_awesome_rounded, const Color(0xFF3B8DBD), summary),
                  ],

                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: OutlinedButton.icon(
                      onPressed: _deleting ? null : _confirmDelete,
                      icon: _deleting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.delete_outline_rounded, size: 20),
                      label: const Text('Bu Kaydı Sil'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFD94F5C),
                        side: const BorderSide(color: Color(0xFFD94F5C)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        textStyle: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---- Yardımcı widget'lar ----

  Widget _card({required Widget child, Color? color, Color? borderColor}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color ?? AppColors.getCardBackground(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor ?? AppColors.getBorderDivider(context)),
      ),
      child: child,
    );
  }

  Widget _chip(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w500, color: color),
          ),
        ],
      ),
    );
  }

  Widget _pill(String text, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(
        text,
        style: GoogleFonts.inter(fontSize: 12.5, fontWeight: FontWeight.w500, color: fg),
      ),
    );
  }

  Widget _title(String title, IconData icon, Color color) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Text(
          title,
          style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w700, color: color),
        ),
      ],
    );
  }

  Widget _insight(String title, IconData icon, Color color, String body) {
    return _card(
      color: color.withOpacity(0.07),
      borderColor: color.withOpacity(0.2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _title(title, icon, color),
          const SizedBox(height: 10),
          Text(
            body,
            style: GoogleFonts.inter(
              fontSize: 13.5,
              height: 1.55,
              color: AppColors.getPrimaryText(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _scoreRing(int score) {
    final color = score >= 80
        ? const Color(0xFF66BB6A)
        : score >= 60
            ? const Color(0xFFFFB74D)
            : const Color(0xFFEF5350);
    return SizedBox(
      width: 72,
      height: 72,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.expand(
            child: CircularProgressIndicator(
              value: score / 100,
              strokeWidth: 7,
              strokeCap: StrokeCap.round,
              backgroundColor: color.withOpacity(0.15),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$score',
                style: GoogleFonts.inter(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: color,
                  height: 1.0,
                ),
              ),
              Text('Sağlık',
                  style: GoogleFonts.inter(
                      fontSize: 10, color: AppColors.getSecondaryText(context))),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statTile(String label, String value, Color color) {
    return Column(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(height: 8),
        Text(
          value,
          style: GoogleFonts.inter(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: AppColors.getPrimaryText(context),
          ),
        ),
        Text(label,
            style: GoogleFonts.inter(fontSize: 12, color: AppColors.getSecondaryText(context))),
      ],
    );
  }

  Widget _buildMacroCard(double protein, double carbs, double fat, double? fiber, double? sugar) {
    final pk = protein * 4;
    final ck = carbs * 4;
    final fk = fat * 9;
    final total = pk + ck + fk;
    final text = AppColors.getPrimaryText(context);
    final sub = AppColors.getSecondaryText(context);

    PieChartSectionData section(double v, Color c) =>
        PieChartSectionData(value: v, color: c, radius: 16, showTitle: false);

    Widget row(String label, double grams, double kcal, Color color) {
      return Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(label, style: GoogleFonts.inter(fontSize: 13, color: text))),
          Text('${grams.toStringAsFixed(0)} g',
              style: GoogleFonts.inter(fontSize: 13, fontWeight: FontWeight.w700, color: text)),
          SizedBox(
            width: 40,
            child: Text(
              '${(kcal / total * 100).toStringAsFixed(0)}%',
              textAlign: TextAlign.right,
              style: GoogleFonts.inter(fontSize: 12, color: sub),
            ),
          ),
        ],
      );
    }

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Makro Dağılımı',
              style: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w700, color: text)),
          const SizedBox(height: 14),
          Row(
            children: [
              SizedBox(
                width: 104,
                height: 104,
                child: PieChart(
                  PieChartData(
                    sections: [
                      section(pk, _proteinColor),
                      section(ck, _carbsColor),
                      section(fk, _fatColor),
                    ],
                    sectionsSpace: 2,
                    centerSpaceRadius: 34,
                  ),
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  children: [
                    row('Protein', protein, pk, _proteinColor),
                    const SizedBox(height: 12),
                    row('Karbonhidrat', carbs, ck, _carbsColor),
                    const SizedBox(height: 12),
                    row('Yağ', fat, fk, _fatColor),
                  ],
                ),
              ),
            ],
          ),
          if (fiber != null || sugar != null) ...[
            const SizedBox(height: 14),
            Divider(height: 1, color: AppColors.getBorderDivider(context)),
            const SizedBox(height: 12),
            Row(
              children: [
                if (fiber != null)
                  Expanded(child: _miniStat(Icons.eco_rounded, 'Lif', '${fiber.toStringAsFixed(0)} g')),
                if (fiber != null && sugar != null) const SizedBox(width: 10),
                if (sugar != null)
                  Expanded(child: _miniStat(Icons.cake_rounded, 'Şeker', '${sugar.toStringAsFixed(0)} g')),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _miniStat(IconData icon, String label, String value) {
    final sub = AppColors.getSecondaryText(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.getBorderDivider(context).withOpacity(0.35),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: sub),
          const SizedBox(width: 8),
          Expanded(child: Text(label, style: GoogleFonts.inter(fontSize: 12.5, color: sub))),
          Text(
            value,
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.getPrimaryText(context),
            ),
          ),
        ],
      ),
    );
  }
}
