import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../theme/app_colors.dart';

enum MealKind { breakfast, main, snack }

/// Öğün türüne göre malzeme seçme paneli.
/// Kullanıcı "tarif öner" derse sohbete gönderilecek mesaj metnini döndürür;
/// vazgeçerse null döner. Bu panel Gemini'ye istek atmaz.
Future<String?> showIngredientPickerSheet(
  BuildContext context, {
  required String? userId,
  String allergies = '',
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _IngredientPickerSheet(userId: userId, allergies: allergies),
  );
}

class _IngredientPickerSheet extends StatefulWidget {
  final String? userId;
  final String allergies;

  const _IngredientPickerSheet({required this.userId, required this.allergies});

  @override
  State<_IngredientPickerSheet> createState() => _IngredientPickerSheetState();
}

class _IngredientPickerSheetState extends State<_IngredientPickerSheet> {
  // Öğüne göre grup başlıklı hazır malzemeler
  static const Map<MealKind, Map<String, List<String>>> _catalog = {
    MealKind.breakfast: {
      'Protein': ['Yumurta', 'Peynir', 'Yoğurt', 'Süt'],
      'Sebze / Meyve': ['Domates', 'Salatalık', 'Biber', 'Muz', 'Çilek'],
      'Diğer': ['Ekmek', 'Yulaf', 'Zeytin', 'Bal', 'Fıstık ezmesi'],
    },
    MealKind.main: {
      'Protein': ['Tavuk', 'Kıyma', 'Balık', 'Mercimek', 'Nohut', 'Yumurta'],
      'Sebze': ['Domates', 'Biber', 'Soğan', 'Ispanak', 'Kabak', 'Patlıcan', 'Brokoli'],
      'Diğer': ['Makarna', 'Bulgur', 'Pirinç', 'Patates', 'Yoğurt'],
    },
    MealKind.snack: {
      'Protein': ['Yoğurt', 'Peynir', 'Ceviz', 'Badem'],
      'Sebze / Meyve': ['Elma', 'Muz', 'Havuç', 'Salatalık'],
      'Diğer': ['Yulaf', 'Bal', 'Kuru meyve', 'Bitter çikolata'],
    },
  };

  // Alerji anahtar kelimesi -> ilgili malzemeler (küçük harfle)
  static const Map<String, List<String>> _allergyMap = {
    'süt': ['peynir', 'yoğurt', 'süt'],
    'laktoz': ['peynir', 'yoğurt', 'süt'],
    'gluten': ['ekmek', 'makarna', 'bulgur', 'yulaf'],
    'buğday': ['ekmek', 'makarna', 'bulgur', 'yulaf'],
    'fındık': ['ceviz', 'badem', 'fıstık ezmesi'],
    'fıstık': ['ceviz', 'badem', 'fıstık ezmesi'],
    'ceviz': ['ceviz'],
    'badem': ['badem'],
    'kuruyemiş': ['ceviz', 'badem', 'fıstık ezmesi'],
    'yumurta': ['yumurta'],
    'balık': ['balık'],
  };

  late MealKind _meal;
  final Map<MealKind, Set<String>> _selected = {
    for (final m in MealKind.values) m: <String>{},
  };
  final Map<MealKind, List<String>> _extras = {
    for (final m in MealKind.values) m: <String>[],
  };
  final TextEditingController _extraController = TextEditingController();
  bool _showEmptyHint = false;

  @override
  void initState() {
    super.initState();
    _meal = _defaultMealForNow();
    _loadSaved();
  }

  @override
  void dispose() {
    _extraController.dispose();
    super.dispose();
  }

  /// 05:00-10:59 Kahvaltı, 11:00-20:59 Öğle / Akşam, diğer saatler Atıştırmalık
  MealKind _defaultMealForNow() {
    final h = DateTime.now().hour;
    if (h >= 5 && h < 11) return MealKind.breakfast;
    if (h >= 11 && h < 21) return MealKind.main;
    return MealKind.snack;
  }

  String _prefKey(MealKind m) => 'chat_ingredients_${widget.userId ?? 'anon'}_${m.name}';

  Future<void> _loadSaved() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final m in MealKind.values) {
        final raw = prefs.getString(_prefKey(m));
        if (raw == null) continue;
        final data = jsonDecode(raw) as Map<String, dynamic>;
        _selected[m] = {...((data['selected'] as List?) ?? []).map((e) => e.toString())};
        _extras[m] = [...((data['extras'] as List?) ?? []).map((e) => e.toString())];
      }
      if (mounted) setState(() {});
    } catch (_) {
      // Kayıt okunamazsa boş başla
    }
  }

  Future<void> _save(MealKind m) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefKey(m),
        jsonEncode({'selected': _selected[m]!.toList(), 'extras': _extras[m]}),
      );
    } catch (_) {}
  }

  String _lower(String s) => s.replaceAll('I', 'ı').replaceAll('İ', 'i').toLowerCase();

  String _capitalize(String s) =>
      s.isEmpty ? s : '${s[0].replaceAll('i', 'İ').toUpperCase()}${s.substring(1)}';

  void _toggle(String item, bool value) {
    setState(() {
      _showEmptyHint = false;
      if (value) {
        _selected[_meal]!.add(item);
      } else {
        _selected[_meal]!.remove(item);
      }
    });
    _save(_meal);
  }

  void _addExtra() {
    final raw = _extraController.text.trim();
    if (raw.isEmpty) return;
    final name = _capitalize(raw);

    // Hazır listede ya da eklenenlerde zaten varsa tekrar ekleme
    final existing = <String>{
      ..._catalog[_meal]!.values.expand((e) => e),
      ..._extras[_meal]!,
    }.map(_lower);
    if (existing.contains(_lower(name))) {
      _extraController.clear();
      return;
    }

    setState(() {
      _extras[_meal]!.add(name);
      _selected[_meal]!.add(name);
      _showEmptyHint = false;
    });
    _extraController.clear();
    _save(_meal);
  }

  /// Seçili malzemeler (katalog sırasıyla, sonra eklenenler)
  List<String> _orderedSelection() {
    final sel = _selected[_meal]!;
    final result = <String>[];
    for (final group in _catalog[_meal]!.values) {
      for (final item in group) {
        if (sel.contains(item) && !result.contains(item)) result.add(item);
      }
    }
    for (final item in _extras[_meal]!) {
      if (sel.contains(item) && !result.contains(item)) result.add(item);
    }
    return result;
  }

  /// Basit alerji eşleştirmesi: büyük/küçük harf duyarsız, "içerir" kontrolü.
  bool _hasAllergyMatch(List<String> items) {
    final allergyText = _lower(widget.allergies);
    if (allergyText.trim().isEmpty) return false;

    final tokens = allergyText
        .split(RegExp(r'[,;\n/]'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    for (final item in items.map(_lower)) {
      for (final t in tokens) {
        if (item.contains(t) || t.contains(item)) return true;
      }
      for (final entry in _allergyMap.entries) {
        if (allergyText.contains(entry.key) && entry.value.contains(item)) return true;
      }
    }
    return false;
  }

  String _mealLabel() {
    switch (_meal) {
      case MealKind.breakfast:
        return 'Kahvaltı';
      case MealKind.main:
        final h = DateTime.now().hour;
        return (h >= 11 && h < 16) ? 'Öğle yemeği' : 'Akşam yemeği';
      case MealKind.snack:
        return 'Atıştırmalık';
    }
  }

  void _submit() {
    final items = _orderedSelection();
    if (items.isEmpty) {
      setState(() => _showEmptyHint = true);
      return;
    }
    final list = items.map(_lower).join(', ');
    Navigator.pop(
      context,
      '${_mealLabel()} için elimde şunlar var: $list. Bunlarla bir tarif önerir misin?',
    );
  }

  @override
  Widget build(BuildContext context) {
    final brand = AppColors.primaryGreen;
    final text = AppColors.getPrimaryText(context);
    final sub = AppColors.getSecondaryText(context);
    final border = AppColors.getBorderDivider(context);
    final selectedItems = _orderedSelection();
    final warn = _hasAllergyMatch(selectedItems);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.92;

    return Padding(
      // Klavye açılınca metin alanı klavyenin altında kalmasın
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        constraints: BoxConstraints(maxHeight: maxHeight),
        decoration: BoxDecoration(
          color: AppColors.getCardBackground(context),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Elinde neler var?',
                      style: GoogleFonts.inter(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                        color: text,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Seçtiklerinle sana uygun bir tarif önerelim.',
                      style: GoogleFonts.inter(fontSize: 13.5, color: sub),
                    ),
                    const SizedBox(height: 16),

                    // Öğün seçici
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final entry in const {
                          MealKind.breakfast: 'Kahvaltı',
                          MealKind.main: 'Öğle / Akşam',
                          MealKind.snack: 'Atıştırmalık',
                        }.entries)
                          ChoiceChip(
                            label: Text(entry.value),
                            selected: _meal == entry.key,
                            showCheckmark: false,
                            selectedColor: brand,
                            backgroundColor: AppColors.getBackground(context),
                            side: BorderSide(color: _meal == entry.key ? brand : border),
                            labelStyle: GoogleFonts.inter(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _meal == entry.key ? Colors.white : text,
                            ),
                            onSelected: (_) => setState(() {
                              _meal = entry.key;
                              _showEmptyHint = false;
                            }),
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),

                    // Gruplar
                    for (final group in _catalog[_meal]!.entries) ...[
                      _groupTitle(group.key, sub),
                      _chips(group.value, brand, text, border),
                      const SizedBox(height: 14),
                    ],
                    if (_extras[_meal]!.isNotEmpty) ...[
                      _groupTitle('Eklediklerin', sub),
                      _chips(_extras[_meal]!, brand, text, border),
                      const SizedBox(height: 14),
                    ],

                    // Başka malzeme ekle
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _extraController,
                            textCapitalization: TextCapitalization.sentences,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _addExtra(),
                            style: GoogleFonts.inter(fontSize: 14, color: text),
                            decoration: InputDecoration(
                              hintText: 'Başka malzeme ekle',
                              hintStyle: GoogleFonts.inter(fontSize: 14, color: sub),
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide(color: border),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide(color: border),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide(color: brand, width: 1.5),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Material(
                          color: brand,
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: _addExtra,
                            child: const SizedBox(
                              width: 46,
                              height: 46,
                              child: Icon(Icons.add_rounded, color: Colors.white),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),

            // Alt kısım: uyarılar + ana buton
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (warn)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.orange.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.orange.withOpacity(0.4)),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.warning_amber_rounded,
                                size: 18, color: Colors.orange),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Profilindeki alerjin: ${widget.allergies.trim()}. '
                                'Seçtiğin malzemelerden biri bununla ilgili olabilir.',
                                style: GoogleFonts.inter(
                                  fontSize: 12.5,
                                  height: 1.4,
                                  color: text,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (_showEmptyHint)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          'En az bir malzeme seç',
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Colors.orange.shade700,
                          ),
                        ),
                      ),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton(
                        onPressed: _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor:
                              selectedItems.isEmpty ? brand.withOpacity(0.55) : brand,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Text(
                          '${selectedItems.length} malzemeyle tarif öner',
                          style: GoogleFonts.inter(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _groupTitle(String title, Color color) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          title,
          style: GoogleFonts.inter(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.3,
            color: color,
          ),
        ),
      );

  Widget _chips(List<String> items, Color brand, Color text, Color border) {
    final sel = _selected[_meal]!;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final item in items)
          FilterChip(
            label: Text(item),
            selected: sel.contains(item),
            onSelected: (v) => _toggle(item, v),
            selectedColor: brand.withOpacity(0.15),
            checkmarkColor: brand,
            backgroundColor: AppColors.getBackground(context),
            side: BorderSide(color: sel.contains(item) ? brand : border),
            labelStyle: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: sel.contains(item) ? FontWeight.w700 : FontWeight.w500,
              color: sel.contains(item) ? brand : text,
            ),
          ),
      ],
    );
  }
}
