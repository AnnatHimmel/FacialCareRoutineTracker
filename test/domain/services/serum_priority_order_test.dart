import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:skincare_tracker/data/cache/master_content_serializer.dart';
import 'package:skincare_tracker/domain/entities/master_product.dart';
import 'package:skincare_tracker/domain/entities/sub_category.dart';
import 'package:skincare_tracker/domain/enums/slot.dart';
import 'package:skincare_tracker/domain/services/product_sorter.dart';

/// MOD-DEC-SORT-002: the serum sub-category priorities in
/// supabase/06_serum_priority_order.sql must make the recommended order equal
/// a real, hand-curated routine. The migration's values are applied on top of
/// the bundled sub-categories, so this holds before and after the bundle is
/// regenerated from Supabase.
void main() {
  final bundle = jsonDecode(
    File('assets/data/master_products.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  List<Map<String, dynamic>> rows(String key) =>
      (bundle[key] as List<dynamic>).cast<Map<String, dynamic>>();

  final categories =
      rows('categories').map(MasterContentSerializer.parseCategory).toList();
  final bundledSubs = rows('subcategories')
      .map(MasterContentSerializer.parseSubCategory)
      .toList();
  final masterById = {
    for (final p in rows('products').map(MasterContentSerializer.parseProduct))
      p.id: p,
  };

  final migration = File('supabase/06_serum_priority_order.sql');

  /// `('sub-x', n)` rows: the new priority of each serum sub-category.
  Map<String, int> migrationOrders() => {
        for (final m in RegExp(r"\('(sub-[a-z0-9-]+)',\s*(\d+)\)")
            .allMatches(migration.readAsStringSync()))
          m.group(1)!: int.parse(m.group(2)!),
      };

  /// `('sub-x', 'he', 'en', 'cat-y', n, TRUE)` rows: new sub-categories.
  List<SubCategory> insertedSubs() => [
        for (final m in RegExp(
                r"\('(sub-[a-z0-9-]+)',\s*'([^']+)',\s*'([^']+)',\s*'(cat-[a-z]+)',\s*(\d+),\s*TRUE\)")
            .allMatches(migration.readAsStringSync()))
          SubCategory(
            id: m.group(1)!,
            name: m.group(2)!,
            nameEn: m.group(3)!,
            categoryId: m.group(4)!,
            order: int.parse(m.group(5)!),
          ),
      ];

  List<SubCategory> migratedSubs() {
    final orders = migrationOrders();
    final bundledIds = bundledSubs.map((s) => s.id).toSet();
    return [
      for (final s in [
        ...bundledSubs,
        ...insertedSubs().where((s) => !bundledIds.contains(s.id)),
      ])
        SubCategory(
          id: s.id,
          name: s.name,
          nameEn: s.nameEn,
          categoryId: s.categoryId,
          order: orders[s.id] ?? s.order,
        ),
    ];
  }

  // Custom products carry no admin slot order: UserCustomProduct uses 999.
  MasterProduct custom(String id, String name, String cat, String sub) {
    const config = SlotConfig(order: 999, frequencyRule: DailyRule());
    return MasterProduct(
      id: id,
      name: name,
      categoryId: cat,
      subCategoryId: sub,
      isDeprecated: false,
      morningConfig: config,
      eveningConfig: config,
    );
  }

  final glutathione = masterById['prod-022']!;
  final argireline = masterById['prod-037']!;
  final azelaic = masterById['prod-020']!;
  final niacinamide = masterById['prod-021']!;
  final spf = masterById['prod-012']!;
  final brighteningLotion = custom('c-lotion',
      'Luminous And Brightening Whitening Lotion', 'cat-serum', 'sub-resorcinol');
  final vitaminC =
      custom('c-vitc', 'Vitamin C 30% Serum', 'cat-serum', 'sub-vitamin-c');
  final txaCream = custom('c-txa', '8B/mL L-Glutathione TXA Capsule Cream',
      'cat-serum', 'sub-tranexamic');
  final licorice =
      custom('c-licorice', 'Licorice serum', 'cat-serum', 'sub-licorice');
  final matrixyl = custom(
      'c-pep-1', 'MATRIXYL 3000 Serum', 'cat-serum', 'sub-peptides');
  final peptides = custom(
      'c-pep-2', 'Advanced Peptides Serum', 'cat-serum', 'sub-peptides');
  final nad = custom('c-nad', 'No.9 NAD Essence', 'cat-serum', 'sub-nad');
  final hyaluronic = custom('c-ha', 'Hyaluronic Acid Serum',
      'cat-moisturizer', 'sub-moisture-serum');
  final liftingCream = custom(
      'c-lift', 'Lifting Cream', 'cat-moisturizer', 'sub-moisturizer');

  List<String> sorted(List<MasterProduct> products, Slot slot) =>
      (products.reversed.toList()
            ..sort(ProductSorter.adminComparator(
              categories: categories,
              subcategories: migratedSubs(),
              slot: slot,
            )))
          .map((p) => p.name)
          .toList();

  group('serum priority order (MOD-DEC-SORT-002)', () {
    test('morning: recommended order equals the curated routine', () {
      final curated = [
        glutathione,
        brighteningLotion,
        vitaminC,
        txaCream,
        azelaic,
        licorice,
        matrixyl,
        peptides,
        niacinamide,
        nad,
        hyaluronic,
        liftingCream,
        spf,
      ];
      expect(sorted(curated, Slot.morning), curated.map((p) => p.name));
    });

    test('evening: serum and moisturizer order equals the curated routine',
        () {
      final curated = [
        glutathione,
        brighteningLotion,
        argireline,
        txaCream,
        azelaic,
        licorice,
        matrixyl,
        niacinamide,
        nad,
        hyaluronic,
        liftingCream,
      ];
      expect(sorted(curated, Slot.evening), curated.map((p) => p.name));
    });

    test('migration adds a bilingual Resorcinol serum sub-category', () {
      final added = insertedSubs().single;
      expect(added.id, 'sub-resorcinol');
      expect(added.categoryId, 'cat-serum');
      expect(added.localizedName('he'), 'רזורצינול');
      expect(added.localizedName('en'), 'Resorcinol');
    });

    test('migration ranks every serum sub-category exactly once, 1..n', () {
      final serumIds = migratedSubs()
          .where((s) =>
              s.categoryId == 'cat-serum' && s.id != 'sub-unclassified')
          .map((s) => s.id)
          .toSet();
      final orders = migrationOrders();
      expect(orders.keys.toSet(), serumIds);
      expect(orders.values.toList()..sort(),
          List.generate(serumIds.length, (i) => i + 1));
    });
  });
}
