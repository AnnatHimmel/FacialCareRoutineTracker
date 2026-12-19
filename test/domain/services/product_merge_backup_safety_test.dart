import 'dart:typed_data';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skincare_tracker/data/local/database/app_database.dart';
import 'package:skincare_tracker/data/local/preferences/settings_repository_impl.dart';
import 'package:skincare_tracker/data/repositories_impl/user_data_repository_impl.dart';
import 'package:skincare_tracker/domain/entities/day_record.dart';
import 'package:skincare_tracker/domain/entities/master_list_manifest.dart';
import 'package:skincare_tracker/domain/entities/master_product.dart';
import 'package:skincare_tracker/domain/entities/product_selection.dart';
import 'package:skincare_tracker/domain/entities/user_custom_product.dart';
import 'package:skincare_tracker/domain/entities/user_data_export.dart';
import 'package:skincare_tracker/domain/enums/slot.dart';
import 'package:skincare_tracker/domain/repositories/master_content_repository.dart';
import 'package:skincare_tracker/domain/repositories/photo_repository.dart';
import 'package:skincare_tracker/domain/services/export_import_service.dart';
import 'package:skincare_tracker/domain/services/routine_service.dart';

class _Photos implements PhotoRepository {
  final values = <String, Uint8List>{
    'photo': Uint8List.fromList([1]),
  };
  @override
  Future<void> savePhoto(String k, Uint8List v) async {
    values[k] = v;
  }

  @override
  Future<Uint8List?> readPhoto(String k) async => values[k];
  @override
  Future<void> deletePhoto(String k) async {
    values.remove(k);
  }

  @override
  Future<List<String>> listAllKeys() async => values.keys.toList();
}

final time = DateTime(2026, 11, 1, 12);
const content = MasterContent(
  products: [
    MasterProduct(
      id: 'm',
      name: 'Serum',
      categoryId: 'c',
      morningConfig: SlotConfig(order: 1, frequencyRule: DailyRule()),
      isDeprecated: false,
    ),
  ],
  categories: [],
  subcategories: [],
  rules: [],
  manifest: MasterListManifest(
    contentVersion: '1',
    appVersion: '1',
    changelog: [],
  ),
);
DayRecord record(List<String> ids) => DayRecord(
  id: 'history',
  date: '2026-10-01',
  slot: Slot.morning,
  resolvedProductIds: ids,
  recordedProductIds: ['x'],
  resolvedAtMasterVersion: '1',
  lastModified: time,
);
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late UserDataRepositoryImpl repo;
  late RoutineService routine;
  late ExportImportService backup;
  late _Photos photos;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase(NativeDatabase.memory());
    repo = UserDataRepositoryImpl(db);
    routine = RoutineService(repo);
    photos = _Photos();
    backup = ExportImportService(repo, photos, SettingsRepositoryImpl());
    await repo.upsertCustomProduct(
      UserCustomProduct(
        id: 'x',
        name: 'Serum',
        categoryId: 'c',
        inMorning: true,
        inEvening: false,
        isDaily: true,
        photoKey: 'photo',
        lastModified: time,
      ),
    );
    await repo.upsertSelection(
      ProductSelection(
        id: 'selection',
        productId: 'x',
        slot: Slot.morning,
        isSelected: true,
        lastModified: time,
      ),
    );
  });
  tearDown(() => db.close());
  Future<void> merge() => routine.mergeCustomProduct(
    master: content,
    customProductId: 'x',
    masterProductId: 'm',
    now: time,
  );
  Future<void> import(UserDataExport data, bool archive) async {
    final session = await backup.startMerge(
      ArchiveValidationResult(isValid: true, data: data),
    );
    for (var i = 0; i < session.conflicts.length; i++) {
      session.resolveConflict(index: i, useArchive: archive);
    }
    await session.complete();
  }

  for (final localMerged in [false, true]) {
    for (final useArchive in [false, true]) {
      test(
        'A1 product and marker resolve together localMerged=$localMerged archive=$useArchive',
        () async {
          final active = await repo.exportAllData();
          await merge();
          final hidden = await repo.exportAllData();
          await repo.replaceAllData(localMerged ? hidden : active);
          await import(localMerged ? active : hidden, useArchive);
          final result = await repo.exportAllData();
          final shouldBeMerged = useArchive ? !localMerged : localMerged;
          expect(result.customProducts.single.isDeprecated, shouldBeMerged);
          expect(result.productMerges.length, shouldBeMerged ? 1 : 0);
        },
      );
    }
  }
  test('A1 cleanup refuses active copy even when marker exists', () async {
    await merge();
    final data = await repo.exportAllData();
    await repo.replaceAllData(
      data.copyWith(
        customProducts: [
          data.customProducts.single.copyWith(isDeprecated: false),
        ],
      ),
    );
    await routine.cleanupMergedProducts(
      photos: photos,
      now: DateTime(2026, 12, 2, 12),
    );
    expect((await repo.exportAllData()).customProducts, hasLength(1));
    expect(photos.values, contains('photo'));
  });
  test('A1 cleanup refuses hidden copy still referenced in history', () async {
    await merge();
    await repo.updateDayRecord(record(['x']));
    await routine.cleanupMergedProducts(
      photos: photos,
      now: DateTime(2026, 12, 2, 12),
    );
    expect((await repo.exportAllData()).customProducts, hasLength(1));
    expect(photos.values, contains('photo'));
  });
  for (final kind in [
    'selections',
    'schedules',
    'overrides',
    'collectionItems',
    'categoryOverrides',
  ]) {
    test('A1 cleanup protects a hidden copy referenced by $kind', () async {
      await merge();
      final json = (await repo.exportAllData()).toJson();
      final modified = time.toIso8601String();
      json[kind] = [
        switch (kind) {
          'selections' => {
            'id': 'ref',
            'productId': 'x',
            'slot': 'morning',
            'isSelected': false,
            'lastModified': modified,
          },
          'schedules' => {
            'id': 'ref',
            'productId': 'x',
            'slot': 'morning',
            'weekdays': [1],
            'lastModified': modified,
          },
          'overrides' => {
            'id': 'ref',
            'slot': 'morning',
            'weekday': 2,
            'orderedProductIds': ['x'],
            'lastModified': modified,
          },
          'collectionItems' => {
            'id': 'ref',
            'productId': 'x',
            'status': 'sealed',
            'paoMonths': 12,
            'lastModified': modified,
          },
          _ => {
            'id': 'ref',
            'productId': 'x',
            'categoryId': 'c',
            'lastModified': modified,
          },
        },
      ];
      await repo.replaceAllData(UserDataExport.fromJson(json));
      await routine.cleanupMergedProducts(
        photos: photos,
        now: DateTime(2026, 12, 2, 12),
      );
      expect((await repo.exportAllData()).customProducts, hasLength(1));
    });
  }
  for (final both in [false, true]) {
    test(
      'A2 imported hidden references normalize and undo exactly both=$both',
      () async {
        if (both) {
          await repo.upsertSelection(
            ProductSelection(
              id: 'master',
              productId: 'm',
              slot: Slot.morning,
              isSelected: true,
              lastModified: time,
            ),
          );
        }
        final archive = (await repo.exportAllData()).copyWith(
          dayRecords: [
            record(['x', if (both) 'm']),
          ],
        );
        await merge();
        await import(archive, false);
        final moved = (await repo.exportAllData()).dayRecords.single;
        expect(moved.resolvedProductIds, ['m']);
        expect(moved.recordedProductIds, ['m']);
        expect(moved.plannedCount, both ? 2 : 1);
        await routine.undoProductMerge(
          customProductId: 'x',
          now: time.add(const Duration(days: 1)),
        );
        final restored = (await repo.exportAllData()).dayRecords.single;
        expect(restored.resolvedProductIds, ['x', if (both) 'm']);
        expect(restored.recordedProductIds, ['x']);
      },
    );
  }
  for (final merged in [false, true]) {
    test(
      'A3 old backup replacement retains missing custom catalogue merged=$merged',
      () async {
        final oldJson =
            (await repo.exportAllData())
                .copyWith(
                  dayRecords: [
                    record(['x']),
                  ],
                )
                .toJson()
              ..remove('customProducts')
              ..remove('productMerges');
        if (merged) await merge();
        await backup.replaceAll(
          ArchiveValidationResult(
            isValid: true,
            data: UserDataExport.fromJson(oldJson),
          ),
        );
        final restored = await repo.exportAllData();
        expect(restored.customProducts, hasLength(1));
        expect(restored.customProducts.single.isDeprecated, false);
        expect(restored.productMerges, isEmpty);
        expect(photos.values, contains('photo'));
      },
    );
  }
  test('C1 normal removal clears merge-only shelf ownership', () async {
    await routine.removeProduct(productId: 'x', slot: Slot.morning);
    await merge();
    expect(
      (await repo.exportAllData()).collectionItems.any(
        (c) => c.id.startsWith('merge-shelf-'),
      ),
      true,
    );
    await routine.removeProduct(productId: 'm', slot: Slot.morning);
    await routine.removeProduct(productId: 'm', slot: Slot.evening);
    expect(
      (await repo.exportAllData()).collectionItems.any(
        (c) => c.id.startsWith('merge-shelf-'),
      ),
      false,
    );
  });
  test('A3 explicit empty catalogue still replaces local catalogue', () async {
    final data = (await repo.exportAllData()).copyWith(customProducts: []);
    await backup.replaceAll(ArchiveValidationResult(isValid: true, data: data));
    expect((await repo.exportAllData()).customProducts, isEmpty);
  });
}
