import 'package:flutter_test/flutter_test.dart';
import 'package:skincare_tracker/domain/entities/category.dart';
import 'package:skincare_tracker/domain/entities/incompatibility_rule.dart';
import 'package:skincare_tracker/domain/entities/master_product.dart';
import 'package:skincare_tracker/domain/enums/rule_scope.dart';
import 'package:skincare_tracker/domain/enums/slot.dart';
import 'package:skincare_tracker/domain/services/incompatibility_checker.dart';

// ── Helpers ──────────────────────────────────────────────────────────────────

MasterProduct _prod(String id, {String? subCategoryId}) => MasterProduct(
      id: id,
      name: id,
      categoryId: 'cat-1',
      subCategoryId: subCategoryId,
      isDeprecated: false,
      morningConfig: null,
      eveningConfig: null,
    );

IncompatibilityRule _rule(
  String entityASubCat,
  String entityBSubCat, {
  RuleScope scope = RuleScope.sameDayAcrossBoth,
}) =>
    IncompatibilityRule(
      id: 'rule-$entityASubCat-$entityBSubCat',
      entityA: RuleTarget(type: RuleTargetType.subCategory, id: entityASubCat),
      entityB: RuleTarget(type: RuleTargetType.subCategory, id: entityBSubCat),
      scope: scope,
    );

const _noCategories = <Category>[];
const _noMuted = <String>{};

// ── Tests ────────────────────────────────────────────────────────────────────

void main() {
  final checker = IncompatibilityChecker();

  group('getConflictsForDay — sameDayAcrossBoth', () {
    test(
        'returns a conflict for EACH retinoid product when 2 retinoids × 1 acid',
        () {
      // Regression: previously the checker returned `return` after the first
      // matching pair, so retinoid-B never got a conflict entry.
      final acid = _prod('acid-1', subCategoryId: 'subcat-acid');
      final retinoidA = _prod('retinoid-A', subCategoryId: 'subcat-retinoid');
      final retinoidB = _prod('retinoid-B', subCategoryId: 'subcat-retinoid');

      final rule = _rule('subcat-acid', 'subcat-retinoid');

      final conflicts = checker.getConflictsForDay(
        morningProducts: [acid],
        eveningProducts: [retinoidA, retinoidB],
        rules: [rule],
        categories: _noCategories,
        mutedRuleIds: _noMuted,
      );

      // Expect both retinoid products to have a conflict entry.
      final involvedIds = conflicts.map((c) => c.productB.id).toSet();
      expect(conflicts, hasLength(2));
      expect(involvedIds, containsAll(['retinoid-A', 'retinoid-B']));
    });

    test('conflict pair ordering: productA=acid, productB=retinoid for each', () {
      final acid = _prod('acid-1', subCategoryId: 'subcat-acid');
      final retinoidA = _prod('retinoid-A', subCategoryId: 'subcat-retinoid');
      final retinoidB = _prod('retinoid-B', subCategoryId: 'subcat-retinoid');

      final rule = _rule('subcat-acid', 'subcat-retinoid');

      final conflicts = checker.getConflictsForDay(
        morningProducts: [acid],
        eveningProducts: [retinoidA, retinoidB],
        rules: [rule],
        categories: _noCategories,
        mutedRuleIds: _noMuted,
      );

      for (final c in conflicts) {
        expect(c.productA.id, equals('acid-1'));
        expect(c.productB.subCategoryId, equals('subcat-retinoid'));
      }
    });
  });

  group('getConflictsForDay — withinSlot', () {
    test(
        'returns a conflict for EACH second product when 1 product × 2 products in same slot',
        () {
      // Same regression but within a single slot: if we have 3 products
      // A, B, C where rule is A-subcat × B-subcat, and B and C share subcat,
      // both (A×B) and (A×C) should be reported.
      final base = _prod('base-1', subCategoryId: 'subcat-base');
      final targetA = _prod('target-A', subCategoryId: 'subcat-target');
      final targetB = _prod('target-B', subCategoryId: 'subcat-target');

      final rule = _rule('subcat-base', 'subcat-target',
          scope: RuleScope.withinSlot);

      final conflicts = checker.getConflictsForDay(
        morningProducts: [base, targetA, targetB],
        eveningProducts: [],
        rules: [rule],
        categories: _noCategories,
        mutedRuleIds: _noMuted,
      );

      expect(conflicts, hasLength(2));
      final involvedIds = conflicts.map((c) => c.productB.id).toSet();
      expect(involvedIds, containsAll(['target-A', 'target-B']));
    });
  });

  group('getConflictsForDay — sameDayAcrossBoth includes same-slot pairs', () {
    test(
        'PRD §UC-4b: "one appears in either slot and the other in either slot" '
        '— two conflicting products both in Morning still conflict', () {
      final acid = _prod('acid-1', subCategoryId: 'subcat-acid');
      final retinoid = _prod('retinoid-A', subCategoryId: 'subcat-retinoid');
      final rule = _rule('subcat-acid', 'subcat-retinoid');

      final conflicts = checker.getConflictsForDay(
        morningProducts: [acid, retinoid],
        eveningProducts: [],
        rules: [rule],
        categories: _noCategories,
        mutedRuleIds: _noMuted,
      );

      expect(conflicts, hasLength(1),
          reason: 'same-day scope covers co-occurrence within one slot too');
    });
  });

  group('getConflictsForDay — pair dedupe', () {
    test('self-conflicting target (X × X rule) reports each pair exactly once',
        () {
      final acidA = _prod('acid-A', subCategoryId: 'subcat-acid');
      final acidB = _prod('acid-B', subCategoryId: 'subcat-acid');
      final rule = _rule('subcat-acid', 'subcat-acid',
          scope: RuleScope.withinSlot);

      final conflicts = checker.getConflictsForDay(
        morningProducts: [acidA, acidB],
        eveningProducts: [],
        rules: [rule],
        categories: _noCategories,
        mutedRuleIds: _noMuted,
      );

      expect(conflicts, hasLength(1),
          reason: 'the (acid-A, acid-B) pair must not be emitted twice as '
              '(A,B) and (B,A)');
    });

    test(
        'sameDay rule with both products scheduled in BOTH slots reports the '
        'logical pair once, not 4 times', () {
      final acid = _prod('acid-1', subCategoryId: 'subcat-acid');
      final retinoid = _prod('retinoid-A', subCategoryId: 'subcat-retinoid');
      final rule = _rule('subcat-acid', 'subcat-retinoid');

      final conflicts = checker.getConflictsForDay(
        morningProducts: [acid, retinoid],
        eveningProducts: [acid, retinoid],
        rules: [rule],
        categories: _noCategories,
        mutedRuleIds: _noMuted,
      );

      expect(conflicts, hasLength(1));
      expect(conflicts.single.productA.id, 'acid-1',
          reason: 'productA should be the entityA-matching product');
    });
  });

  group('getConflictsForDay — category overrides', () {
    MasterProduct catProd(String id, String categoryId) => MasterProduct(
          id: id,
          name: id,
          categoryId: categoryId,
          isDeprecated: false,
          morningConfig: null,
          eveningConfig: null,
        );

    IncompatibilityRule catRule(String catA, String catB) =>
        IncompatibilityRule(
          id: 'rule-$catA-$catB',
          entityA: RuleTarget(type: RuleTargetType.category, id: catA),
          entityB: RuleTarget(type: RuleTargetType.category, id: catB),
          scope: RuleScope.withinSlot,
        );

    test('a product moved INTO a rule-targeted category via override conflicts',
        () {
      // p1 is natively cat-neutral but the user reassigned it to cat-acid.
      final p1 = catProd('p1', 'cat-neutral');
      final p2 = catProd('p2', 'cat-retinoid');
      final rule = catRule('cat-acid', 'cat-retinoid');

      final conflicts = checker.getConflictsForDay(
        morningProducts: [p1, p2],
        eveningProducts: [],
        rules: [rule],
        categories: _noCategories,
        mutedRuleIds: _noMuted,
        categoryOverrides: {'p1': 'cat-acid'},
      );

      expect(conflicts, hasLength(1),
          reason: 'the override-assigned category must participate in '
              'conflict matching, same as it does in sorting');
    });

    test(
        'a product moved OUT of a rule-targeted category via override no '
        'longer conflicts', () {
      final p1 = catProd('p1', 'cat-acid');
      final p2 = catProd('p2', 'cat-retinoid');
      final rule = catRule('cat-acid', 'cat-retinoid');

      final conflicts = checker.getConflictsForDay(
        morningProducts: [p1, p2],
        eveningProducts: [],
        rules: [rule],
        categories: _noCategories,
        mutedRuleIds: _noMuted,
        categoryOverrides: {'p1': 'cat-neutral'},
      );

      expect(conflicts, isEmpty);
    });

    test('sub-category overrides participate in subCategory rule matching',
        () {
      // p1 has no subcategory natively; the user's override classifies it.
      final p1 = _prod('p1');
      final p2 = _prod('p2', subCategoryId: 'subcat-retinoid');
      final rule = _rule('subcat-acid', 'subcat-retinoid',
          scope: RuleScope.withinSlot);

      final conflicts = checker.getConflictsForDay(
        morningProducts: [p1, p2],
        eveningProducts: [],
        rules: [rule],
        categories: _noCategories,
        mutedRuleIds: _noMuted,
        subCategoryOverrides: {'p1': 'subcat-acid'},
      );

      expect(conflicts, hasLength(1));
    });

    test('getConflictsForSelection also honors category overrides', () {
      final p1 = catProd('p1', 'cat-neutral');
      final p2 = catProd('p2', 'cat-retinoid');
      final rule = catRule('cat-acid', 'cat-retinoid');

      final conflicts = checker.getConflictsForSelection(
        activeSlot: Slot.morning,
        slotProducts: [p1, p2],
        otherSlotProducts: [],
        rules: [rule],
        categories: _noCategories,
        mutedRuleIds: _noMuted,
        categoryOverrides: {'p1': 'cat-acid'},
      );

      expect(conflicts, hasLength(1));
    });
  });

  group('getConflictsForDay — muting', () {
    test('muted conflicts are still returned but isMuted=true', () {
      final acid = _prod('acid-1', subCategoryId: 'subcat-acid');
      final retinoid = _prod('retinoid-A', subCategoryId: 'subcat-retinoid');
      final rule = _rule('subcat-acid', 'subcat-retinoid');

      final conflicts = checker.getConflictsForDay(
        morningProducts: [acid],
        eveningProducts: [retinoid],
        rules: [rule],
        categories: _noCategories,
        mutedRuleIds: {rule.id},
      );

      expect(conflicts, hasLength(1));
      expect(conflicts.first.isMuted, isTrue);
    });
  });
}
