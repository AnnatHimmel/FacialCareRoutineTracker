import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:skincare_tracker/domain/entities/collection_item.dart';
import 'package:skincare_tracker/domain/entities/day_record.dart';
import 'package:skincare_tracker/domain/entities/master_list_manifest.dart';
import 'package:skincare_tracker/domain/entities/master_product.dart';
import 'package:skincare_tracker/domain/entities/order_override.dart';
import 'package:skincare_tracker/domain/entities/product_selection.dart';
import 'package:skincare_tracker/domain/entities/user_custom_product.dart';
import 'package:skincare_tracker/domain/entities/user_data_export.dart';
import 'package:skincare_tracker/domain/enums/slot.dart';
import 'package:skincare_tracker/domain/enums/collection_status.dart';
import 'package:skincare_tracker/domain/repositories/master_content_repository.dart';
import 'package:skincare_tracker/domain/services/product_merge_engine.dart';

final stamp = DateTime(2026, 12, 1, 12);
const content = MasterContent(
  products: [
    MasterProduct(
      id: 'M',
      name: 'Serum',
      categoryId: 'cat',
      isDeprecated: false,
      morningConfig: SlotConfig(order: 1, frequencyRule: DailyRule()),
    ),
  ],
  categories: [],
  subcategories: [],
  rules: [],
  manifest: MasterListManifest(
    contentVersion: '1',
    appVersion: '',
    changelog: [],
  ),
);
DayRecord record(String id, List<String> planned, List<String> done) =>
    DayRecord(
      id: id,
      date: '2026-12-01',
      slot: Slot.morning,
      resolvedProductIds: planned,
      recordedProductIds: done,
      resolvedAtMasterVersion: '1',
      lastModified: stamp,
    );
UserDataExport seed({bool both = false, int unrelated = 0}) => UserDataExport(
  schemaVersion: '1',
  exportDate: '',
  appVersion: '',
  masterContentVersion: '',
  customProducts: [
    UserCustomProduct(
      id: 'X',
      name: 'Serum',
      categoryId: 'cat',
      inMorning: true,
      inEvening: false,
      isDaily: true,
      lastModified: stamp,
    ),
  ],
  selections: [
    for (final id in ['X', if (both) 'M'])
      ProductSelection(
        id: 'sel-$id',
        productId: id,
        slot: Slot.morning,
        isSelected: true,
        lastModified: stamp,
      ),
  ],
  schedules: const [],
  overrides: [
    OrderOverride(
      id: 'order',
      slot: Slot.morning,
      orderedProductIds: ['unrelated'],
      lastModified: stamp,
    ),
  ],
  dayRecords: [
    record('today', ['X'], []),
    for (var i = 0; i < unrelated; i++)
      record('old-$i', ['unrelated'], ['unrelated']),
  ],
  skinLogs: const [],
  mutedConflicts: const [],
);
UserDataExport merge(UserDataExport data) =>
    ProductMergeEngine.merge(data, content, 'X', 'M', false, stamp);
void main() {
  test(
    'legacy master lifecycle is history, not current ownership for Undo',
    () {
      final legacy = CollectionItem(
        id: 'legacy-master-bottle',
        productId: 'M',
        status: CollectionStatus.inUse,
        paoMonths: 12,
        lastModified: stamp,
      );
      final oldMasterHistory = record('old-master', ['M'], ['M']);
      final original = seed().copyWith(
        collectionItems: [legacy],
        dayRecords: [
          record('today', ['X'], []),
          oldMasterHistory,
        ],
      );
      final merged = merge(original);
      final edited = merged.copyWith(
        dayRecords: [
          merged.dayRecords.first.copyWith(recordedProductIds: ['M']),
          merged.dayRecords.last,
          record('later', ['M'], ['M']),
        ],
      );
      final restored = ProductMergeEngine.undo(edited, 'X', stamp);
      final today = restored.dayRecords.singleWhere((r) => r.id == 'today');
      final later = restored.dayRecords.singleWhere((r) => r.id == 'later');
      expect(today.resolvedProductIds, ['X']);
      expect(today.recordedProductIds, ['X']);
      expect(later.resolvedProductIds, ['X']);
      expect(later.recordedProductIds, ['X']);
      expect(
        restored.dayRecords.singleWhere((r) => r.id == 'old-master'),
        oldMasterHistory,
      );
      expect(restored.collectionItems, [legacy]);
      expect(
        restored.selections.where((s) => s.isSelected).map((s) => s.productId),
        ['X'],
      );
    },
  );
  test(
    'shelf-only merge has removable explicit ownership despite legacy lifecycle',
    () {
      final original = seed().copyWith(
        selections: [],
        collectionItems: [
          CollectionItem(
            id: 'legacy-bottle',
            productId: 'X',
            status: CollectionStatus.inUse,
            paoMonths: 12,
            lastModified: stamp,
          ),
        ],
      );
      final merged = merge(original);
      expect(
        merged.collectionItems.where(
          (c) => c.id.startsWith('merge-shelf-') && c.productId == 'M',
        ),
        hasLength(1),
      );
      expect(
        merged.collectionItems
            .singleWhere((c) => c.id == 'legacy-bottle')
            .status,
        CollectionStatus.inUse,
      );
      final restored = ProductMergeEngine.undo(merged, 'X', stamp);
      expect(restored.collectionItems, original.collectionItems);
    },
  );
  test('backup normalization adds source usage to an already captured row', () {
    final merged = merge(seed(both: true));
    final imported = merged.copyWith(
      dayRecords: [
        record('today', ['X'], ['X']),
      ],
    );
    final normalized = ProductMergeEngine.normalizeMergedReferences(imported);
    expect(normalized.dayRecords.single.recordedProductIds, ['M']);
    final restored = ProductMergeEngine.undo(normalized, 'X', stamp);
    expect(restored.dayRecords.single.recordedProductIds, ['X']);
  });
  test('imported inverse positions never discard an existing row', () {
    final merged = merge(seed());
    final imported = merged.copyWith(
      dayRecords: [
        record('imported', ['X'], ['X']),
        ...merged.dayRecords,
      ],
    );
    final normalized = ProductMergeEngine.normalizeMergedReferences(imported);
    final restored = ProductMergeEngine.undo(normalized, 'X', stamp);
    expect(
      restored.dayRecords.map((r) => r.id),
      unorderedEquals(['today', 'imported']),
    );
    expect(
      restored.dayRecords
          .singleWhere((r) => r.id == 'imported')
          .recordedProductIds,
      ['X'],
    );
  });
  for (final both in [false, true]) {
    test(
      'Undo preserves ownership of later list additions in existing rows (both=$both)',
      () {
        final merged = merge(seed(both: both));
        final edited = merged.copyWith(
          dayRecords: [
            merged.dayRecords.single.copyWith(recordedProductIds: ['M']),
          ],
          overrides: [
            merged.overrides.single.copyWith(
              orderedProductIds: ['unrelated', 'M'],
            ),
          ],
        );
        final restored = ProductMergeEngine.undo(edited, 'X', stamp);
        expect(restored.dayRecords.single.resolvedProductIds, ['X']);
        expect(restored.dayRecords.single.recordedProductIds, [
          both ? 'M' : 'X',
        ]);
        expect(restored.overrides.single.orderedProductIds, [
          'unrelated',
          both ? 'M' : 'X',
        ]);
      },
    );
  }
  test(
    'Undo metadata stores only changed rows with thousands of unrelated records',
    () {
      final small = merge(seed());
      final large = merge(seed(unrelated: 3000));
      final marker = large.productMerges.single;
      expect(marker.before['dayRecords'], hasLength(1));
      expect(marker.after['dayRecords'], hasLength(1));
      expect(
        jsonEncode(marker.toJson()).length,
        lessThan(jsonEncode(small.productMerges.single.toJson()).length + 1000),
      );
      final restored = ProductMergeEngine.undo(large, 'X', stamp);
      expect(restored.dayRecords, seed(unrelated: 3000).dayRecords);
    },
  );
}
