import '../enums/slot.dart';
import 'master_product.dart';
import 'user_custom_product.dart';

class ProductMatchSuggestion {
  final UserCustomProduct customProduct;
  final MasterProduct masterProduct;
  const ProductMatchSuggestion(this.customProduct, this.masterProduct);
  String get customProductId => customProduct.id;
  String get masterProductId => masterProduct.id;
}

class ProductMergePreview {
  final bool canMerge;
  final Set<Slot> removedSlots;
  const ProductMergePreview({
    required this.canMerge,
    required this.removedSlots,
  });
}

/// What merging would not carry over. Undo restores all of it.
class ProductMergeLosses {
  final bool canMerge;
  final Set<Slot> removedSlots;
  final bool notes;
  final bool ownPhoto;
  final bool categoryCorrection;
  const ProductMergeLosses({
    required this.canMerge,
    this.removedSlots = const {},
    this.notes = false,
    this.ownPhoto = false,
    this.categoryCorrection = false,
  });

  bool get isEmpty =>
      removedSlots.isEmpty && !notes && !ownPhoto && !categoryCorrection;
}

/// A manual-picker row, including products that cannot share an active slot.
class ManualMergeProduct {
  final MasterProduct product;
  final bool isBestMatch;
  final bool canMerge;

  const ManualMergeProduct({
    required this.product,
    required this.isBestMatch,
    required this.canMerge,
  });
}

class ProductMerge {
  final String customProductId;
  final String masterProductId;
  final DateTime mergedAt;
  final String mergeEffectiveDate;
  final bool masterWasPresent;
  final Map<String, dynamic> before;
  final Map<String, dynamic> after;
  const ProductMerge({
    required this.customProductId,
    required this.masterProductId,
    required this.mergedAt,
    required this.mergeEffectiveDate,
    required this.masterWasPresent,
    required this.before,
    required this.after,
  });
  Map<String, dynamic> toJson() => {
    'customProductId': customProductId,
    'masterProductId': masterProductId,
    'mergedAt': mergedAt.toIso8601String(),
    'mergeEffectiveDate': mergeEffectiveDate,
    'masterWasPresent': masterWasPresent,
    'snapshotVersion': before.containsKey('_positions') ? 2 : 1,
    'before': before,
    'after': after,
  };
  factory ProductMerge.fromJson(Map<String, dynamic> j) => ProductMerge(
    customProductId: j['customProductId'] as String,
    masterProductId: j['masterProductId'] as String,
    mergedAt: DateTime.parse(j['mergedAt'] as String),
    mergeEffectiveDate: j['mergeEffectiveDate'] as String,
    masterWasPresent: j['masterWasPresent'] as bool,
    before: Map<String, dynamic>.from(j['before'] as Map),
    after: Map<String, dynamic>.from(j['after'] as Map),
  );
}

class ProductMatchDecision {
  final String customProductId;
  final String masterProductId;
  final bool differentProduct;
  const ProductMatchDecision({
    required this.customProductId,
    required this.masterProductId,
    this.differentProduct = true,
  });
  Map<String, dynamic> toJson() => {
    'customProductId': customProductId,
    'masterProductId': masterProductId,
    'differentProduct': differentProduct,
  };
  factory ProductMatchDecision.fromJson(Map<String, dynamic> j) =>
      ProductMatchDecision(
        customProductId: j['customProductId'] as String,
        masterProductId: j['masterProductId'] as String,
        // Legacy schema-18 false rows are unanswered, not rejected pairs.
        differentProduct: j['differentProduct'] as bool? ?? true,
      );
}

/// The new pair answers owned by one action, used by its message's Undo.
class ProductMatchAnswerUndo {
  final String customProductId;
  final List<String> masterProductIds;

  ProductMatchAnswerUndo({
    required this.customProductId,
    required Iterable<String> masterProductIds,
  }) : masterProductIds = List.unmodifiable(masterProductIds);
}
