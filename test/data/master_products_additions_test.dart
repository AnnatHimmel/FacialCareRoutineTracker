import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:skincare_tracker/data/cache/master_content_serializer.dart';
import 'package:skincare_tracker/domain/enums/slot.dart';
import 'package:skincare_tracker/domain/services/product_sorter.dart';

/// MOD-DEC-PROD-001: products added to the live master list by
/// supabase/07_add_products.sql, as they reach the generated bundle.
void main() {
  final bundle = jsonDecode(
    File('assets/data/master_products.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  List<Map<String, dynamic>> rows(String key) =>
      (bundle[key] as List<dynamic>).cast<Map<String, dynamic>>();
  final products = {for (final p in rows('products')) p['id'] as String: p};

  const expectedSubCategories = {
    'prod-040': 'sub-resorcinol',
    'prod-041': 'sub-vitamin-c',
    'prod-042': 'sub-tranexamic',
    'prod-043': 'sub-licorice',
    'prod-044': 'sub-peptides',
    'prod-045': 'sub-peptides',
    'prod-046': 'sub-nad',
    'prod-047': 'sub-moisture-serum',
    'prod-048': 'sub-moisturizer',
    'prod-049': 'sub-aha-lactic',
    'prod-050': 'sub-aha-lactic',
    'prod-051': 'sub-retinoid',
  };

  test('every added product is in the bundle, filed and complete', () {
    expectedSubCategories.forEach((id, sub) {
      final p = products[id];
      expect(p, isNotNull, reason: '$id is missing');
      expect(p!['subCategoryId'], sub, reason: id);
      expect(p['ingredients'], isNotEmpty, reason: id);
      expect(p['imageAsset'], startsWith('https://'), reason: id);
    });
  });

  test('exfoliants and tretinoin are evening-only with a weekly limit', () {
    for (final id in ['prod-049', 'prod-050', 'prod-051']) {
      expect(products[id]?['morningConfig'], isNull, reason: id);
      final evening = products[id]?['eveningConfig'] as Map<String, dynamic>?;
      expect(evening?['frequency'], {'type': 'weeklyMax', 'maxPerWeek': 2},
          reason: id);
    }
  });

  test('tretinoin is labelled as a prescription medicine in both languages',
      () {
    final comment = products['prod-051']?['comment'] as Map<String, dynamic>?;
    expect(comment?['he'], contains('מרשם'));
    expect(comment?['en'], contains('Prescription'));
  });

  test('every product sits in a sub-category of its own category', () {
    final categoryOfSub = {
      for (final s in rows('subcategories')) s['id']: s['categoryId'],
    };
    for (final p in products.values) {
      expect(categoryOfSub[p['subCategoryId']], p['categoryId'],
          reason: p['id'] as String);
    }
  });

  test('the curated morning routine holds with the real master products', () {
    const curated = [
      'prod-022', 'prod-040', 'prod-041', 'prod-042', 'prod-020', 'prod-043', //
      'prod-044', 'prod-045', 'prod-021', 'prod-046', 'prod-047', 'prod-048',
      'prod-012',
    ];
    final sorted = [
      for (final p
          in rows('products').map(MasterContentSerializer.parseProduct))
        if (curated.contains(p.id)) p,
    ]..sort(ProductSorter.adminComparator(
        categories:
            rows('categories').map(MasterContentSerializer.parseCategory).toList(),
        subcategories: rows('subcategories')
            .map(MasterContentSerializer.parseSubCategory)
            .toList(),
        slot: Slot.morning,
      ));
    expect(sorted.map((p) => p.id), curated);
  });
}
