import 'dart:convert';

import 'package:skincare_tracker/domain/entities/master_list_manifest.dart';
import 'package:skincare_tracker/domain/entities/master_product.dart';
import 'package:skincare_tracker/domain/entities/user_custom_product.dart';
import 'package:skincare_tracker/domain/repositories/master_content_repository.dart';
import 'package:skincare_tracker/domain/enums/slot.dart';

MasterContent matchContent({
  int count = 1,
  bool updated = false,
  bool renamed = false,
}) => MasterContent(
  products: List.generate(
    count,
    (index) => MasterProduct(
      id: 'master-$index',
      name: renamed ? 'Completely different moisturizer' : 'Vitamin C Serum',
      categoryId: 'cat',
      comment: updated ? 'Updated ingredients and instructions' : null,
      isDeprecated: false,
      morningConfig: const SlotConfig(order: 1, frequencyRule: DailyRule()),
    ),
  ),
  categories: const [],
  subcategories: const [],
  rules: const [],
  manifest: MasterListManifest(
    contentVersion: updated ? '3' : '2',
    appVersion: updated ? '2' : '1',
    changelog: const [],
  ),
);

UserCustomProduct matchCustom(String id) => UserCustomProduct(
  id: id,
  name: 'Vitamin C Serum',
  categoryId: 'cat',
  inMorning: true,
  inEvening: false,
  isDaily: true,
  lastModified: DateTime(2026, 12, 19, 12),
);

// Frozen schema-18 deferral protocol. Keep independent of production code:
// this creates a previously hidden pair whose old fingerprint still matches.
String legacyMatchFingerprint(MasterContent content) => jsonEncode({
  'version': content.manifest.contentVersion,
  'products': content.products
      .map(
        (product) => [
          product.id,
          product.name,
          product.brand,
          product.imageAsset,
          product.categoryId,
          product.subCategoryId,
          product.comment,
          product.commentEn,
          product.ingredients,
          product.barcodes,
          product.isDeprecated,
          for (final slot in Slot.values)
            [
              product.configForSlot(slot)?.order,
              product.configForSlot(slot)?.frequencyRule is DailyRule
                  ? 'daily'
                  : null,
            ],
        ],
      )
      .toList(),
});
