import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../app/env.dart';
import '../data/models.dart';

/// Starter foods: always available offline. Typical values per serving.
const _starter = <(String, String, String, double, double, double, double)>[
  ('oats', 'Rolled oats', '50 g', 190, 7, 32, 3.5),
  ('whey', 'Whey protein', '1 scoop · 30 g', 120, 24, 3, 1.5),
  ('banana', 'Banana', '1 medium', 105, 1.3, 27, 0.4),
  ('pb', 'Peanut butter', '1 tbsp · 16 g', 95, 3.5, 3, 8),
  ('chicken', 'Chicken breast', '150 g cooked', 248, 46, 0, 5.4),
  ('rice', 'White rice', '1 cup cooked', 205, 4.3, 45, 0.4),
  ('avocado', 'Avocado', '½ fruit', 120, 1.5, 6, 11),
  ('greens', 'Mixed salad greens', '1 bowl', 20, 1.5, 3.5, 0.3),
  ('yogurt', 'Greek yogurt 2%', '170 g', 150, 17, 8, 4),
  ('berries', 'Mixed berries', '1 cup', 70, 1, 17, 0.5),
  ('honey', 'Honey', '1 tsp', 21, 0, 6, 0),
  ('salmon', 'Salmon fillet', '150 g', 312, 34, 0, 19),
  ('sweetpotato', 'Sweet potato', '1 medium', 112, 2, 26, 0.1),
  ('broccoli', 'Broccoli', '1 cup', 31, 2.5, 6, 0.3),
  ('eggs', 'Whole eggs', '2 large', 143, 12.6, 0.7, 9.5),
  ('toast', 'Wholegrain toast', '1 slice', 80, 4, 14, 1),
  ('paneer', 'Paneer', '100 g', 265, 18, 1.2, 21),
  ('dal', 'Dal (lentil curry)', '1 cup', 230, 13, 32, 6),
  ('roti', 'Roti / chapati', '1 piece', 120, 3, 18, 3.7),
  ('milk', 'Milk 2%', '250 ml', 122, 8, 12, 4.8),
  ('almonds', 'Almonds', '28 g', 164, 6, 6, 14),
  ('apple', 'Apple', '1 medium', 95, 0.5, 25, 0.3),
  ('pasta', 'Pasta', '1 cup cooked', 220, 8, 43, 1.3),
  ('beef', 'Lean beef mince', '150 g cooked', 330, 39, 0, 19),
  ('tofu', 'Firm tofu', '150 g', 215, 23, 5, 12),
  ('oil', 'Olive oil', '1 tbsp', 119, 0, 0, 13.5),
];

final starterFoods = [for (final s in _starter) Food(source: 'local', ref: s.$1, name: s.$2, serving: s.$3, kcal: s.$4, protein: s.$5, carbs: s.$6, fat: s.$7)];

Food starterFood(String ref) => starterFoods.firstWhere((f) => f.ref == ref);

List<Food> searchStarter(String q) {
  final s = q.trim().toLowerCase();
  return s.isEmpty ? starterFoods : starterFoods.where((f) => f.name.toLowerCase().contains(s)).toList();
}

double _num(Object? v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
double _r1(double v) => (v * 10).round() / 10;

Map<String, String> get _offHeaders => kIsWeb ? const {} : {'User-Agent': Env.offUserAgent};
const _offFields = 'code,product_name,brands,serving_size,nutriments';

/// Maps an Open Food Facts product; per serving when the label gives it, else per 100 g.
@visibleForTesting
Food? mapOffProduct(Map<String, dynamic> p, {String? code}) {
  final n = (p['nutriments'] as Map?)?.cast<String, dynamic>() ?? const {};
  final brand = (p['brands'] as String?)?.split(',').first.trim();
  final name = [p['product_name'], brand].whereType<String>().where((s) => s.trim().isNotEmpty).join(' · ');
  if (name.isEmpty) return null;
  final perServing = _num(n['energy-kcal_serving']) > 0;
  final per = perServing ? '_serving' : '_100g';
  var kcal = _num(n['energy-kcal$per']);
  if (kcal == 0) kcal = _num(n['energy$per']) / 4.184;
  if (kcal <= 0) return null;
  return Food(
    source: 'off',
    ref: code ?? p['code'] as String?,
    name: name,
    serving: perServing ? ((p['serving_size'] as String?) ?? '1 serving') : '100 g',
    kcal: kcal.roundToDouble(),
    protein: _r1(_num(n['proteins$per'])),
    carbs: _r1(_num(n['carbohydrates$per'])),
    fat: _r1(_num(n['fat$per'])),
  );
}

Future<Food?> lookupBarcode(String code) async {
  final res = await http
      .get(Uri.parse('https://world.openfoodfacts.org/api/v2/product/${Uri.encodeComponent(code)}.json?fields=$_offFields'), headers: _offHeaders)
      .timeout(const Duration(seconds: 12));
  if (res.statusCode != 200) return null;
  final j = jsonDecode(res.body) as Map<String, dynamic>;
  if (j['status'] != 1 || j['product'] == null) return null;
  return mapOffProduct((j['product'] as Map).cast<String, dynamic>(), code: code);
}

Future<List<Food>> _searchOff(String q) async {
  final uri = Uri.parse(
    'https://world.openfoodfacts.org/cgi/search.pl?search_terms=${Uri.encodeQueryComponent(q)}'
    '&search_simple=1&action=process&json=1&page_size=15&fields=$_offFields',
  );
  final res = await http.get(uri, headers: _offHeaders).timeout(const Duration(seconds: 12));
  if (res.statusCode != 200) return [];
  final products = ((jsonDecode(res.body) as Map)['products'] as List?) ?? [];
  return products.map((p) => mapOffProduct((p as Map).cast<String, dynamic>())).whereType<Food>().toList();
}

Future<List<Food>> _searchUsda(String q) async {
  if (Env.usdaKey.isEmpty) return [];
  final uri = Uri.parse(
    'https://api.nal.usda.gov/fdc/v1/foods/search?api_key=${Env.usdaKey}'
    '&query=${Uri.encodeQueryComponent(q)}&pageSize=15&dataType=Foundation,SR%20Legacy',
  );
  final res = await http.get(uri).timeout(const Duration(seconds: 12));
  if (res.statusCode != 200) return [];
  final foods = ((jsonDecode(res.body) as Map)['foods'] as List?) ?? [];
  return foods
      .map((raw) {
        final f = (raw as Map).cast<String, dynamic>();
        final nutrients = ((f['foodNutrients'] as List?) ?? []).cast<Map>();
        double get(String name, [String? unit]) =>
            _num(nutrients.firstWhere((x) => x['nutrientName'] == name && (unit == null || x['unitName'] == unit), orElse: () => const {})['value']);
        final kcal = get('Energy', 'KCAL');
        if (kcal <= 0) return null;
        final d = f['description'] as String;
        return Food(
          source: 'usda',
          ref: '${f['fdcId']}',
          name: d[0] + d.substring(1).toLowerCase(),
          serving: '100 g',
          kcal: kcal.roundToDouble(),
          protein: _r1(get('Protein')),
          carbs: _r1(get('Carbohydrate, by difference')),
          fat: _r1(get('Total lipid (fat)')),
        );
      })
      .whereType<Food>()
      .toList();
}

/// USDA (generic foods) + Open Food Facts (packaged). Never throws.
Future<List<Food>> searchOnline(String q) async {
  if (q.trim().length < 2) return [];
  final r = await Future.wait([_searchUsda(q).catchError((_) => <Food>[]), _searchOff(q).catchError((_) => <Food>[])]);
  return [...r[0], ...r[1]];
}
