import 'dart:convert';
import 'package:http/http.dart' as http;

class ProductNotFoundException implements Exception {
  @override
  String toString() => 'Bu barkod için ürün bulunamadı.';
}

/// Open Food Facts (ücretsiz, anahtar gerektirmez) ile barkoddan ürün bilgisi getirir.
/// Dönen Map, FoodAnalysisScreen'in beklediği formattadır (100 g başına değerler).
class BarcodeProductService {
  Future<Map<String, dynamic>> lookup(String barcode) async {
    final uri = Uri.https(
      'world.openfoodfacts.org',
      '/api/v2/product/$barcode.json',
      {
        'fields':
            'product_name,product_name_tr,brands,nutriments,ingredients_text,allergens_tags,nutriscore_grade,quantity',
      },
    );

    final response = await http
        .get(uri, headers: {'User-Agent': 'AIBiBite/1.0'})
        .timeout(const Duration(seconds: 15));

    if (response.statusCode == 404) throw ProductNotFoundException();
    if (response.statusCode != 200) {
      throw Exception('Ürün servisi hatası (${response.statusCode})');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
    final product = data['product'];
    if (data['status'] != 1 || product is! Map) throw ProductNotFoundException();

    final n = (product['nutriments'] as Map?) ?? {};
    num num100(String key) {
      final v = n['${key}_100g'];
      if (v is num) return v;
      return num.tryParse(v?.toString() ?? '') ?? 0;
    }

    var kcal = num100('energy-kcal');
    if (kcal == 0) {
      final kj = num100('energy');
      if (kj > 0) kcal = kj / 4.184;
    }

    final nameTr = (product['product_name_tr'] ?? '').toString().trim();
    final nameRaw = (product['product_name'] ?? '').toString().trim();
    final brand = (product['brands'] ?? '').toString().split(',').first.trim();
    var name = nameTr.isNotEmpty ? nameTr : nameRaw;
    if (name.isEmpty) name = 'Bilinmeyen ürün';
    if (brand.isNotEmpty && !name.toLowerCase().contains(brand.toLowerCase())) {
      name = '$brand $name';
    }

    final ingredients = (product['ingredients_text'] ?? '')
        .toString()
        .split(RegExp(r'[,;]'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .take(12)
        .toList();

    final allergens = ((product['allergens_tags'] as List?) ?? [])
        .map((e) => e.toString().replaceFirst(RegExp(r'^[a-z]{2}:'), ''))
        .toList();

    const scores = {'a': 90, 'b': 75, 'c': 60, 'd': 40, 'e': 25};
    final healthScore =
        scores[(product['nutriscore_grade'] ?? '').toString().toLowerCase()] ?? 50;

    return {
      'name': name,
      'confidence': 1.0,
      'alternatives': [],
      'calories': kcal.round(),
      'protein': num100('proteins').round(),
      'carbs': num100('carbohydrates').round(),
      'fat': num100('fat').round(),
      'fiber': num100('fiber').round(),
      'sugar': num100('sugars').round(),
      'portion': '100 g',
      'portion_multiplier': 1.0,
      'main_ingredients': ingredients,
      'topping_ingredients': [],
      'allergens': allergens,
      'health_score': healthScore,
      'healthier_alternative': '',
      'ai_summary': 'Değerler 100 g ürün başına gösterilmektedir (Open Food Facts).',
      'ingredients': ingredients,
      'barcode': barcode,
    };
  }
}
