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

  static const Map<String, String> _emoji = {
    'Yumurta': '🥚', 'Peynir': '🧀', 'Yoğurt': '🥣', 'Süt': '🥛',
    'Domates': '🍅', 'Salatalık': '🥒', 'Biber': '🫑', 'Muz': '🍌', 'Çilek': '🍓',
    'Ekmek': '🍞', 'Yulaf': '🌾', 'Zeytin': '🫒', 'Bal': '🍯', 'Fıstık ezmesi': '🥜',
    'Tavuk': '🍗', 'Kıyma': '🥩', 'Balık': '🐟', 'Mercimek': '🫘', 'Nohut': '🫘',
    'Soğan': '🧅', 'Ispanak': '🥬', 'Kabak': '🥒', 'Patlıcan': '🍆', 'Brokoli': '🥦',
    'Makarna': '🍝', 'Bulgur': '🌾', 'Pirinç': '🍚', 'Patates': '🥔',
    'Ceviz': '🌰', 'Badem': '🌰', 'Elma': '🍎', 'Havuç': '🥕',
    'Kuru meyve': '🍇', 'Bitter çikolata': '🍫',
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

  void _clearSelection() {
    setState(() {
      _selected[_meal]!.clear();
      _showEmptyHint = false;
    });
    _save(_meal);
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
    final message =
        '${_mealLabel()} için elimde şunlar var: $list. Bunlarla bir tarif önerir misin?';

    // Gönderildikten sonra bu öğünün seçimleri temizlenir
    // (elle eklenen malzemeler listede seçilmemiş olarak kalır)
    _selected[_meal]!.clear();
    _save(_meal);

    Navigator.pop(context, message);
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
    final dark = Color.lerp(brand, Colors.black, 0.25)!;

    return Padding(
      // Klavye açılınca metin alanı klavyenin altında kalmasın
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        constraints: BoxConstraints(maxHeight: maxHeight),
        decoration: BoxDecoration(
          color: AppColors.getBackground(context),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Gradyanlı başlık
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 10, 12, 18),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [brand, dark],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Column(
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.5),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Text('🍳', style: TextStyle(fontSize: 26)),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Elinde neler var?',
                              style: GoogleFonts.inter(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Seçtiklerinle sana uygun bir tarif önerelim.',
                              style: GoogleFonts.inter(
                                fontSize: 12.5,
                                color: Colors.white.withOpacity(0.88),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded, color: Colors.white),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Öğün seçici (segment)
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: AppColors.getCardBackground(context),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: border),
                      ),
                      child: Row(
                        children: [
                          _mealTab(MealKind.breakfast, '🌅', 'Kahvaltı', brand, text),
                          _mealTab(MealKind.main, '🍽️', 'Öğle / Akşam', brand, text),
                          _mealTab(MealKind.snack, '🍎', 'Atıştırmalık', brand, text),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Gruplar (kart içinde)
                    for (final group in _catalog[_meal]!.entries) ...[
                      _groupCard(
                        title: group.key,
                        items: group.value,
                        brand: brand,
                        text: text,
                        border: border,
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (_extras[_meal]!.isNotEmpty) ...[
                      _groupCard(
                        title: 'Eklediklerin',
                        items: _extras[_meal]!,
                        brand: brand,
                        text: text,
                        border: border,
                      ),
                      const SizedBox(height: 10),
                    ],

                    // Başka malzeme ekle
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.getCardBackground(context),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: border),
                      ),
                      child: Row(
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
                                prefixIcon: Icon(Icons.edit_outlined, size: 18, color: sub),
                                isDense: true,
                                filled: true,
                                fillColor: AppColors.getBackground(context),
                                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  borderSide: BorderSide.none,
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  borderSide: BorderSide.none,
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
                    ),
                    const SizedBox(height: 6),
                  ],
                ),
              ),
            ),

            // Alt kısım: uyarılar + ana buton
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              decoration: BoxDecoration(
                color: AppColors.getCardBackground(context),
                border: Border(top: BorderSide(color: border)),
              ),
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
                    Row(
                      children: [
                        if (selectedItems.isNotEmpty) ...[
                          TextButton(
                            onPressed: _clearSelection,
                            child: Text(
                              'Temizle',
                              style: GoogleFonts.inter(
                                fontWeight: FontWeight.w600,
                                color: sub,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          child: SizedBox(
                            height: 52,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: selectedItems.isEmpty
                                      ? [brand.withOpacity(0.5), brand.withOpacity(0.45)]
                                      : [brand, dark],
                                ),
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: selectedItems.isEmpty
                                    ? null
                                    : [
                                        BoxShadow(
                                          color: brand.withOpacity(0.3),
                                          blurRadius: 10,
                                          offset: const Offset(0, 4),
                                        ),
                                      ],
                              ),
                              child: Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: _submit,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(Icons.auto_awesome_rounded,
                                          color: Colors.white, size: 20),
                                      const SizedBox(width: 8),
                                      Text(
                                        '${selectedItems.length} malzemeyle tarif öner',
                                        style: GoogleFonts.inter(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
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

  Widget _mealTab(MealKind kind, String emoji, String label, Color brand, Color text) {
    final active = _meal == kind;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() {
          _meal = kind;
          _showEmptyHint = false;
        }),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: active ? brand : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              Text(emoji, style: const TextStyle(fontSize: 18)),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.inter(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: active ? Colors.white : text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _groupCard({
    required String title,
    required List<String> items,
    required Color brand,
    required Color text,
    required Color border,
  }) {
    final sel = _selected[_meal]!;
    final count = items.where(sel.contains).length;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: AppColors.getCardBackground(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                title,
                style: GoogleFonts.inter(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: text,
                ),
              ),
              const Spacer(),
              if (count > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: brand.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$count seçili',
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: brand,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final item in items) _ingredientChip(item, brand, text, border),
            ],
          ),
        ],
      ),
    );
  }

  Widget _ingredientChip(String item, Color brand, Color text, Color border) {
    final selected = _selected[_meal]!.contains(item);
    return GestureDetector(
      onTap: () => _toggle(item, !selected),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? brand : AppColors.getBackground(context),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: selected ? brand : border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_emoji[item] ?? '🍽️', style: const TextStyle(fontSize: 15)),
            const SizedBox(width: 6),
            Text(
              item,
              style: GoogleFonts.inter(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? Colors.white : text,
              ),
            ),
            if (selected) ...[
              const SizedBox(width: 4),
              const Icon(Icons.check_rounded, size: 16, color: Colors.white),
            ],
          ],
        ),
      ),
    );
  }
}
