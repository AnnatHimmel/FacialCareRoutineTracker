import '../entities/category.dart';
import '../entities/incompatibility_rule.dart';
import '../entities/master_product.dart';
import '../enums/rule_scope.dart';
import '../enums/slot.dart';

class ConflictInfo {
  final String ruleId;
  final MasterProduct productA;
  final MasterProduct productB;
  final RuleScope scope;
  final bool isMuted;
  final String? reason;
  final String? reasonEn;

  const ConflictInfo({
    required this.ruleId,
    required this.productA,
    required this.productB,
    required this.scope,
    required this.isMuted,
    this.reason,
    this.reasonEn,
  });

  String? localizedReason(String locale) =>
      locale == 'en' ? (reasonEn ?? reason) : reason;
}

class IncompatibilityChecker {
  /// [categoryOverrides] / [subCategoryOverrides] remap productId → effective
  /// category/sub-category for rule matching, mirroring
  /// [ProductSorter.adminComparator] — conflict detection must agree with the
  /// category the user sees after reassigning a product.
  List<ConflictInfo> getConflictsForDay({
    required List<MasterProduct> morningProducts,
    required List<MasterProduct> eveningProducts,
    required List<IncompatibilityRule> rules,
    required List<Category> categories,
    required Set<String> mutedRuleIds,
    Map<String, String>? categoryOverrides,
    Map<String, String>? subCategoryOverrides,
  }) {
    final ctx = _MatchContext(categoryOverrides, subCategoryOverrides);
    final conflicts = <ConflictInfo>[];
    for (final rule in rules) {
      switch (rule.scope) {
        case RuleScope.withinSlot:
          _checkPairs(morningProducts, rule, ctx, mutedRuleIds, conflicts);
          _checkPairs(eveningProducts, rule, ctx, mutedRuleIds, conflicts);
        case RuleScope.sameDayAcrossBoth:
          // PRD UC-4b: "one appears in either slot and the other in either
          // slot on the same day" — any same-day co-occurrence conflicts,
          // including two products within the same slot.
          _checkPairs([...morningProducts, ...eveningProducts], rule, ctx,
              mutedRuleIds, conflicts);
      }
    }
    return conflicts;
  }

  /// Conflicts for selection screen (S1): scope-aware check.
  /// [activeSlot] is the tab the user is currently on.
  /// [otherSlotProducts] are already-selected products in the other slot.
  List<ConflictInfo> getConflictsForSelection({
    required Slot activeSlot,
    required List<MasterProduct> slotProducts,
    required List<MasterProduct> otherSlotProducts,
    required List<IncompatibilityRule> rules,
    required List<Category> categories,
    required Set<String> mutedRuleIds,
    Map<String, String>? categoryOverrides,
    Map<String, String>? subCategoryOverrides,
  }) {
    final ctx = _MatchContext(categoryOverrides, subCategoryOverrides);
    final conflicts = <ConflictInfo>[];
    for (final rule in rules) {
      switch (rule.scope) {
        case RuleScope.withinSlot:
          _checkPairs(slotProducts, rule, ctx, mutedRuleIds, conflicts);
        case RuleScope.sameDayAcrossBoth:
          _checkPairs([...slotProducts, ...otherSlotProducts], rule, ctx,
              mutedRuleIds, conflicts);
      }
    }
    return conflicts;
  }

  bool _matches(MasterProduct p, RuleTarget target, _MatchContext ctx) =>
      switch (target.type) {
        RuleTargetType.product => p.id == target.id,
        RuleTargetType.category => ctx.categoryOf(p) == target.id,
        RuleTargetType.subCategory => ctx.subCategoryOf(p) == target.id,
      };

  /// Emits one [ConflictInfo] per unordered product pair matching [rule]
  /// within [products]. productA is the entityA-matching product when the
  /// match is directional.
  void _checkPairs(
    List<MasterProduct> products,
    IncompatibilityRule rule,
    _MatchContext ctx,
    Set<String> muted,
    List<ConflictInfo> out,
  ) {
    final seenPairs = <String>{};
    for (final a in products) {
      for (final b in products) {
        if (a.id == b.id) continue;

        final MasterProduct first;
        final MasterProduct second;
        if (_matches(a, rule.entityA, ctx) && _matches(b, rule.entityB, ctx)) {
          first = a;
          second = b;
        } else if (_matches(b, rule.entityA, ctx) &&
            _matches(a, rule.entityB, ctx)) {
          first = b;
          second = a;
        } else {
          continue;
        }

        final pairKey = ([a.id, b.id]..sort()).join('|');
        if (!seenPairs.add(pairKey)) continue;

        out.add(ConflictInfo(
          ruleId: rule.id,
          productA: first,
          productB: second,
          scope: rule.scope,
          isMuted: muted.contains(rule.id),
          reason: rule.reason,
          reasonEn: rule.reasonEn,
        ));
      }
    }
  }
}

/// Resolves the effective (user-override-aware) category / sub-category of a
/// product for rule matching.
class _MatchContext {
  final Map<String, String>? _categoryOverrides;
  final Map<String, String>? _subCategoryOverrides;

  const _MatchContext(this._categoryOverrides, this._subCategoryOverrides);

  String categoryOf(MasterProduct p) =>
      _categoryOverrides?[p.id] ?? p.categoryId;

  String? subCategoryOf(MasterProduct p) =>
      _subCategoryOverrides?[p.id] ?? p.subCategoryId;
}
