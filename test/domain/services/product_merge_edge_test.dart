import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skincare_tracker/data/local/database/app_database.dart';
import 'package:skincare_tracker/data/local/preferences/settings_repository_impl.dart';
import 'package:skincare_tracker/data/repositories_impl/user_data_repository_impl.dart';
import 'package:skincare_tracker/domain/entities/collection_item.dart';
import 'package:skincare_tracker/domain/entities/day_record.dart';
import 'package:skincare_tracker/domain/entities/master_list_manifest.dart';
import 'package:skincare_tracker/domain/entities/master_product.dart';
import 'package:skincare_tracker/domain/entities/order_override.dart';
import 'package:skincare_tracker/domain/entities/product_selection.dart';
import 'package:skincare_tracker/domain/entities/user_custom_product.dart';
import 'package:skincare_tracker/domain/enums/collection_status.dart';
import 'package:skincare_tracker/domain/enums/slot.dart';
import 'package:skincare_tracker/domain/repositories/master_content_repository.dart';
import 'package:skincare_tracker/domain/repositories/photo_repository.dart';
import 'package:skincare_tracker/domain/services/export_import_service.dart';
import 'package:skincare_tracker/domain/services/routine_service.dart';

final _mergedAt = DateTime(2026, 11, 1, 12);
MasterProduct _master(String id) => MasterProduct(
  id: id,
  name: 'Vitamin C Serum',
  categoryId: 'cat',
  isDeprecated: false,
  morningConfig: const SlotConfig(order: 1, frequencyRule: DailyRule()),
);
MasterContent _content({bool several = false}) => MasterContent(
  products: [_master('master'), if (several) _master('other-master')],
  categories: const [],
  subcategories: const [],
  rules: const [],
  manifest: const MasterListManifest(
    contentVersion: '2',
    appVersion: '1',
    changelog: [],
  ),
);
UserCustomProduct _custom(String id) => UserCustomProduct(
  id: id,
  name: 'Vitamin C Serum',
  categoryId: 'cat',
  inMorning: true,
  inEvening: false,
  isDaily: true,
  photoKey: 'photo-$id',
  comment: const {'en': 'Private note'},
  lastModified: _mergedAt,
);
DayRecord _record(String date, List<String> planned, List<String> done) =>
    DayRecord(
      id: date,
      date: date,
      slot: Slot.morning,
      resolvedProductIds: planned,
      recordedProductIds: done,
      resolvedAtMasterVersion: '1',
      lastModified: _mergedAt,
    );

class _Photos implements PhotoRepository {
  final values = <String, Uint8List>{};
  @override
  Future<void> savePhoto(String key, Uint8List bytes) async {
    values[key] = bytes;
  }

  @override
  Future<Uint8List?> readPhoto(String key) async => values[key];
  @override
  Future<void> deletePhoto(String key) async {
    values.remove(key);
  }

  @override
  Future<List<String>> listAllKeys() async => values.keys.toList();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late UserDataRepositoryImpl repo;
  late RoutineService service;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase(NativeDatabase.memory());
    repo = UserDataRepositoryImpl(db);
    service = RoutineService(repo);
  });
  tearDown(() => db.close());

  Future<void> seed({bool both = false}) async {
    await repo.upsertCustomProduct(_custom('custom'));
    for (final id in ['custom', if (both) 'master']) {
      await repo.upsertSelection(
        ProductSelection(
          id: 'selection-$id',
          productId: id,
          slot: Slot.morning,
          isSelected: true,
          lastModified: _mergedAt,
        ),
      );
    }
    await repo.updateDayRecord(
      _record('2026-10-31', ['custom', 'unrelated'], ['custom']),
    );
  }

  Future<void> merge() async {
    await service.mergeCustomProduct(
      master: _content(),
      customProductId: 'custom',
      masterProductId: 'master',
      now: _mergedAt,
    );
  }

  test(
    'Undo metadata does not retain another custom product photo or notes',
    () async {
      await seed();
      await repo.upsertCustomProduct(_custom('unrelated-private'));
      await merge();
      final marker = (await repo.exportAllData()).productMerges.single;
      for (final snapshot in [marker.before, marker.after]) {
        final products = (snapshot['customProducts'] as List)
            .cast<Map<String, dynamic>>();
        expect(products.map((p) => p['id']), ['custom']);
        expect(
          products.map((p) => p['photoKey']),
          isNot(contains('photo-unrelated-private')),
        );
      }
    },
  );

  test(
    'out-of-order Undo preserves a second merge into the same master',
    () async {
      await seed();
      await repo.upsertCustomProduct(_custom('second'));
      await repo.upsertSelection(
        ProductSelection(
          id: 'selection-second',
          productId: 'second',
          slot: Slot.morning,
          isSelected: true,
          lastModified: _mergedAt,
        ),
      );
      await repo.updateDayRecord(
        _record('2026-10-31', ['custom', 'second'], ['custom']),
      );
      await merge();
      await service.mergeCustomProduct(
        master: _content(),
        customProductId: 'second',
        masterProductId: 'master',
        now: _mergedAt.add(const Duration(minutes: 1)),
      );
      await repo.updateDayRecord(_record('2026-11-02', ['master'], ['master']));
      await service.undoProductMerge(
        customProductId: 'custom',
        now: DateTime(2026, 11, 3, 12),
      );
      expect(
        (await repo.watchSelections(Slot.morning).first)
            .where((s) => s.isSelected)
            .map((s) => s.productId),
        unorderedEquals(['custom', 'master']),
      );
      final firstUndo = (await repo
          .watchDayRecord('2026-10-31', Slot.morning)
          .first)!;
      expect(firstUndo.resolvedProductIds, ['custom', 'master']);
      expect(firstUndo.recordedProductIds, ['custom']);
      await service.undoProductMerge(
        customProductId: 'second',
        now: DateTime(2026, 11, 3, 12),
      );
      expect(
        (await repo.watchSelections(Slot.morning).first)
            .where((s) => s.isSelected)
            .map((s) => s.productId),
        unorderedEquals(['custom', 'second']),
      );
      final restored = (await repo
          .watchDayRecord('2026-10-31', Slot.morning)
          .first)!;
      expect(restored.resolvedProductIds, ['custom', 'second']);
      expect(restored.recordedProductIds, ['custom']);
      expect(
        (await repo.watchDayRecord('2026-11-02', Slot.morning).first)!
            .recordedProductIds,
        ['second'],
      );
    },
  );

  Future<void> undo({DateTime? now}) async {
    await service.undoProductMerge(
      customProductId: 'custom',
      now: now ?? DateTime(2026, 11, 2, 12),
    );
  }

  test(
    'master earlier order wins and either or both recorded become one recording',
    () async {
      await seed(both: true);
      await repo.upsertOrderOverride(
        OrderOverride(
          id: 'general',
          slot: Slot.morning,
          orderedProductIds: ['a', 'master', 'b', 'custom'],
          lastModified: _mergedAt,
        ),
      );
      await repo.updateDayRecord(
        _record('2026-10-29', ['custom', 'master'], ['master']),
      );
      await repo.updateDayRecord(
        _record('2026-10-30', ['master', 'custom'], ['custom', 'master']),
      );
      await merge();
      expect(
        (await repo.watchOrderOverride(Slot.morning).first)!.orderedProductIds,
        ['a', 'master', 'b'],
      );
      for (final date in ['2026-10-29', '2026-10-30']) {
        final record = (await repo.watchDayRecord(date, Slot.morning).first)!;
        expect(record.resolvedProductIds, ['master']);
        expect(record.recordedProductIds, ['master']);
      }
    },
  );

  test(
    'distinct lifecycle entries retain their details and undo exact identities',
    () async {
      await seed(both: true);
      final customBottle = CollectionItem(
        id: 'custom-bottle',
        productId: 'custom',
        status: CollectionStatus.inUse,
        openedDate: DateTime(2026, 9, 1),
        paoMonths: 6,
        notificationsEnabled: false,
        lastModified: _mergedAt,
      );
      final masterBottle = CollectionItem(
        id: 'master-bottle',
        productId: 'master',
        status: CollectionStatus.sealed,
        paoMonths: 12,
        lastModified: _mergedAt,
      );
      await repo.upsertCollectionItem(customBottle);
      await repo.upsertCollectionItem(masterBottle);
      await merge();
      final combined = await repo.watchCollectionItems().first;
      expect(combined, hasLength(2));
      expect(combined.map((p) => p.productId), everyElement('master'));
      expect(
        combined.singleWhere((p) => p.id == 'custom-bottle').openedDate,
        customBottle.openedDate,
      );
      await undo();
      expect(
        await repo.watchCollectionItems().first,
        unorderedEquals([customBottle, masterBottle]),
      );
    },
  );

  test('undo preserves unrelated new history added after merge', () async {
    await seed();
    await merge();
    final later = _record('2026-11-02', ['unrelated'], ['unrelated']);
    await repo.updateDayRecord(later);
    await undo();
    expect(await repo.watchDayRecord('2026-11-02', Slot.morning).first, later);
  });

  test(
    'undo retains unrelated completion added to an existing merged day record',
    () async {
      await seed();
      await merge();
      final merged = (await repo
          .watchDayRecord('2026-10-31', Slot.morning)
          .first)!;
      await repo.updateDayRecord(
        merged.copyWith(
          recordedProductIds: ['master', 'unrelated'],
          lastModified: DateTime(2026, 11, 2, 10),
        ),
      );
      await undo();
      final restored = (await repo
          .watchDayRecord('2026-10-31', Slot.morning)
          .first)!;
      expect(restored.resolvedProductIds, ['custom', 'unrelated']);
      expect(restored.recordedProductIds, ['custom', 'unrelated']);
    },
  );

  test(
    'Undo is available before the thirtieth 6am transition and rejected at it',
    () async {
      await seed();
      await merge();
      await undo(now: DateTime(2026, 12, 1, 5, 59));
      expect((await repo.exportAllData()).productMerges, isEmpty);
      await merge();
      final before = (await repo.exportAllData()).toJson()
        ..remove('exportDate');
      await expectLater(undo(now: DateTime(2026, 12, 1, 6)), throwsA(anything));
      expect(
        (await repo.exportAllData()).toJson()..remove('exportDate'),
        before,
      );
    },
  );

  test(
    'a remembered Different answer never prevents manually requested merge',
    () async {
      await seed();
      await service.answerProductMatch(
        customProductId: 'custom',
        masterProductId: 'master',
        differentProduct: true,
        master: _content(),
      );
      expect(await service.matchSuggestions(master: _content()), isEmpty);
      await merge();
      expect((await repo.exportAllData()).productMerges, hasLength(1));
      expect(
        (await repo.watchSelections(Slot.morning).first)
            .where((s) => s.isSelected)
            .map((s) => s.productId),
        ['master'],
      );
    },
  );

  test(
    'multiple likely master candidates remain choices and never merge automatically',
    () async {
      await seed();
      final suggestions = await service.matchSuggestions(
        master: _content(several: true),
      );
      expect(
        suggestions.map((s) => s.masterProduct.id),
        unorderedEquals(['master', 'other-master']),
      );
      expect((await repo.exportAllData()).productMerges, isEmpty);
      expect(
        (await repo.watchSelections(Slot.morning).first).single.productId,
        'custom',
      );
    },
  );

  test(
    'ZIP replace carries hidden photo, Undo data and remembered answers',
    () async {
      await seed();
      await repo.upsertCustomProduct(_custom('different'));
      await service.answerProductMatch(
        customProductId: 'different',
        masterProductId: 'master',
        differentProduct: true,
        master: _content(),
      );
      await merge();
      final photos = _Photos();
      await photos.savePhoto('photo-custom', Uint8List.fromList([7, 8, 9]));
      final exports = ExportImportService(
        repo,
        photos,
        SettingsRepositoryImpl(),
      );
      final archive = exports.validateArchive(await exports.exportToArchive());
      expect(archive.isValid, isTrue);
      expect(archive.photos['photo-custom'], [7, 8, 9]);
      final otherDb = AppDatabase(NativeDatabase.memory());
      try {
        final otherRepo = UserDataRepositoryImpl(otherDb);
        final otherPhotos = _Photos();
        await ExportImportService(
          otherRepo,
          otherPhotos,
          SettingsRepositoryImpl(),
        ).replaceAll(archive);
        expect(await otherPhotos.readPhoto('photo-custom'), [7, 8, 9]);
        final otherService = RoutineService(otherRepo);
        expect(
          await otherService.matchSuggestions(master: _content()),
          isEmpty,
        );
        await otherService.undoProductMerge(
          customProductId: 'custom',
          now: DateTime(2026, 11, 2, 12),
        );
        final product = (await otherRepo.exportAllData()).customProducts
            .singleWhere((p) => p.id == 'custom');
        expect(product.comment, {'en': 'Private note'});
        expect(product.photoKey, 'photo-custom');
        expect(
          (await otherRepo.watchDayRecord('2026-10-31', Slot.morning).first)!
              .recordedProductIds,
          ['custom'],
        );
        expect(
          (await otherRepo.exportAllData()).productMatchDecisions,
          hasLength(1),
        );
      } finally {
        await otherDb.close();
      }
    },
  );

  test(
    'replacing with premerge backup restores custom and permits suggestion again',
    () async {
      await seed();
      final original = await repo.exportAllData();
      await merge();
      await repo.replaceAllData(original);
      expect((await repo.exportAllData()).productMerges, isEmpty);
      expect(
        await RoutineService(repo).matchSuggestions(master: _content()),
        isNotEmpty,
      );
      expect(
        (await repo.watchSelections(Slot.morning).first).single.productId,
        'custom',
      );
    },
  );
}
