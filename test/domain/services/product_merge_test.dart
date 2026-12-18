import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skincare_tracker/data/local/database/app_database.dart';
import 'package:skincare_tracker/data/repositories_impl/user_data_repository_impl.dart';
import 'package:skincare_tracker/domain/entities/category_override.dart';
import 'package:skincare_tracker/domain/entities/collection_item.dart';
import 'package:skincare_tracker/domain/entities/day_record.dart';
import 'package:skincare_tracker/domain/entities/master_list_manifest.dart';
import 'package:skincare_tracker/domain/entities/master_product.dart';
import 'package:skincare_tracker/domain/entities/muted_conflict.dart';
import 'package:skincare_tracker/domain/entities/order_override.dart';
import 'package:skincare_tracker/domain/entities/product_selection.dart';
import 'package:skincare_tracker/domain/entities/user_custom_product.dart';
import 'package:skincare_tracker/domain/entities/user_data_export.dart';
import 'package:skincare_tracker/domain/entities/weekday_schedule.dart';
import 'package:skincare_tracker/domain/enums/collection_status.dart';
import 'package:skincare_tracker/domain/enums/slot.dart';
import 'package:skincare_tracker/domain/repositories/master_content_repository.dart';
import 'package:skincare_tracker/domain/repositories/photo_repository.dart';
import 'package:skincare_tracker/domain/services/day_boundary_service.dart';
import 'package:skincare_tracker/domain/services/calendar_stats.dart';
import 'package:skincare_tracker/domain/services/routine_service.dart';
import 'package:skincare_tracker/domain/services/streak_calculator.dart';

final _time = DateTime(2026, 11, 1, 12);
const _customId = 'custom-serum';
const _masterId = 'master-serum';
const _master = MasterProduct(
  id: _masterId,
  name: 'Vitamin C Serum',
  categoryId: 'master-category',
  subCategoryId: 'master-subcategory',
  morningConfig: SlotConfig(order: 1, frequencyRule: WeeklyMaxRule(2)),
  eveningConfig: SlotConfig(order: 1, frequencyRule: DailyRule()),
  isDeprecated: false,
);

MasterContent _content({
  MasterProduct product = _master,
  String version = '2',
}) => MasterContent(
  products: [product],
  categories: const [],
  subcategories: const [],
  rules: const [],
  manifest: MasterListManifest(
    contentVersion: version,
    appVersion: '1',
    changelog: const [],
  ),
);

UserCustomProduct _custom() => UserCustomProduct(
  id: _customId,
  name: 'Vitamin C Serum',
  photoKey: 'private-photo',
  categoryId: 'personal-category',
  subCategoryId: 'personal-subcategory',
  inMorning: true,
  inEvening: true,
  isDaily: true,
  comment: const {'en': 'Keep my notes', 'he': 'הערות שלי'},
  ingredients: 'Water',
  lastModified: _time,
);

DayRecord _record(String date, List<String> planned, List<String> done) =>
    DayRecord(
      id: '${date}_morning',
      date: date,
      slot: Slot.morning,
      resolvedProductIds: planned,
      recordedProductIds: done,
      resolvedAtMasterVersion: '1',
      lastModified: _time,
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
  late AppDatabase db;
  late UserDataRepositoryImpl repo;
  late RoutineService service;
  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = UserDataRepositoryImpl(db);
    service = RoutineService(repo);
  });
  tearDown(() async {
    await db.close();
  });

  Future<void> seed({bool both = false, bool explicit = true}) async {
    await repo.upsertCustomProduct(_custom());
    for (final slot in Slot.values) {
      for (final id in [_customId, if (both) _masterId]) {
        await repo.upsertSelection(
          ProductSelection(
            id: '$id-${slot.name}',
            productId: id,
            slot: slot,
            isSelected: true,
            lastModified: _time,
          ),
        );
        if (explicit) {
          await repo.upsertSchedule(
            WeekdaySchedule(
              id: 'days-$id-${slot.name}',
              productId: id,
              slot: slot,
              weekdays: id == _customId ? {0, 3} : {1, 3},
              lastModified: _time,
            ),
          );
        }
      }
      for (final day in <int?>[null, 0, 1, 2, 3, 4, 5, 6]) {
        await repo.upsertOrderOverride(
          OrderOverride(
            id: 'order-${slot.name}-$day',
            slot: slot,
            weekday: day,
            orderedProductIds: ['a', 'b', _customId, 'z', if (both) _masterId],
            lastModified: _time,
          ),
        );
      }
    }
    await repo.updateDayRecord(
      _record('2026-10-30', ['a', _customId, if (both) _masterId], [_customId]),
    );
    await repo.updateDayRecord(_record('2026-10-31', [_customId], []));
    await repo.upsertCollectionItem(
      CollectionItem(
        id: 'bottle',
        productId: _customId,
        status: CollectionStatus.inUse,
        openedDate: DateTime(2026, 10, 1),
        paoMonths: 6,
        notificationsEnabled: false,
        lastModified: _time,
      ),
    );
    await repo.upsertCategoryOverride(
      CategoryOverride(
        id: 'correction',
        productId: _customId,
        categoryId: 'corrected',
        subCategoryId: 'corrected-sub',
        lastModified: _time,
      ),
    );
    await repo.muteConflict(
      MutedConflict(id: 'mute', ruleId: 'rule', mutedAt: _time),
    );
  }

  Future<void> merge({MasterContent? master, bool confirm = false}) async {
    await service.mergeCustomProduct(
      master: master ?? _content(),
      customProductId: _customId,
      masterProductId: _masterId,
      confirmRemovedSlots: confirm,
      now: _time,
    );
  }

  Future<Map<String, dynamic>> state() async {
    final json = (await repo.exportAllData()).toJson();
    // Export wall-clock metadata is not user data.
    json.remove('exportDate');
    return json;
  }

  test(
    'moves every reference, keeps Sunday Wednesday and third position in every order',
    () async {
      await seed();
      final before = await repo.exportAllData();
      final timestamps = await db
          .customSelect('SELECT * FROM product_use_timestamps')
          .get();
      await merge();
      final after = await repo.exportAllData();
      expect(
        after.selections.where((s) => s.isSelected).map((s) => s.productId),
        everyElement(_masterId),
      );
      expect(after.schedules.map((s) => s.productId), everyElement(_masterId));
      expect(after.schedules.map((s) => s.weekdays), everyElement({0, 3}));
      expect(after.overrides, hasLength(16));
      for (final order in after.overrides) {
        expect(order.orderedProductIds, ['a', 'b', _masterId, 'z']);
      }
      expect(after.dayRecords.first.resolvedProductIds, ['a', _masterId]);
      expect(after.dayRecords.first.recordedProductIds, [_masterId]);
      expect(after.collectionItems.single.productId, _masterId);
      expect(
        after.collectionItems.single.openedDate,
        before.collectionItems.single.openedDate,
      );
      expect(after.collectionItems.single.notificationsEnabled, false);
      expect(after.categoryOverrides, isEmpty);
      expect(after.mutedConflicts, before.mutedConflicts);
      final moved = await db
          .customSelect('SELECT * FROM product_use_timestamps')
          .get();
      expect(moved.single.data['product_id'], _masterId);
      expect(
        moved.single.data['first_used_at_ms'],
        timestamps.single.data['first_used_at_ms'],
      );
      expect(
        moved.single.data['last_used_at_ms'],
        timestamps.single.data['last_used_at_ms'],
      );
      final calculator = StreakCalculator();
      final previous = calculator.compute(
        allRecords: before.dayRecords,
        asOf: _time,
        boundary: DayBoundaryService(),
      );
      final current = calculator.compute(
        allRecords: after.dayRecords,
        asOf: _time,
        boundary: DayBoundaryService(),
      );
      expect(
        [current.currentStreak, current.longestStreak, current.missesThisWeek],
        [
          previous.currentStreak,
          previous.longestStreak,
          previous.missesThisWeek,
        ],
      );
      expect(
        after.dayRecords.map((r) => r.recordedProductIds.isNotEmpty),
        before.dayRecords.map((r) => r.recordedProductIds.isNotEmpty),
      );
      expect(await service.matchSuggestions(master: _content()), isEmpty);
    },
  );

  test(
    'materializes implicit daily days even when master weekly cap is two',
    () async {
      await seed(explicit: false);
      await merge();
      final schedules = await repo.watchAllSchedules().first;
      expect(schedules, hasLength(2));
      expect(
        schedules.map((s) => s.weekdays),
        everyElement({0, 1, 2, 3, 4, 5, 6}),
      );
    },
  );

  test(
    'both products combine days and keep earliest order and recorded union once',
    () async {
      await seed(both: true);
      final before = await repo.exportAllData();
      await merge();
      final after = await repo.exportAllData();
      expect(
        computeMonthAvg(after.dayRecords, today: '2026-11-01'),
        computeMonthAvg(before.dayRecords, today: '2026-11-01'),
      );
      expect(after.selections.where((s) => s.isSelected), hasLength(2));
      expect(after.schedules, hasLength(2));
      expect(after.schedules.map((s) => s.weekdays), everyElement({0, 1, 3}));
      for (final order in after.overrides) {
        expect(order.orderedProductIds, ['a', 'b', _masterId, 'z']);
      }
      expect(after.dayRecords.first.resolvedProductIds, ['a', _masterId]);
      expect(after.dayRecords.first.recordedProductIds, [_masterId]);
    },
  );

  test(
    'missing evening requires confirmation; cancellation changes nothing',
    () async {
      await seed();
      final morningOnly = _content(
        product: const MasterProduct(
          id: _masterId,
          name: 'Vitamin C Serum',
          categoryId: 'master-category',
          isDeprecated: false,
          morningConfig: SlotConfig(order: 1, frequencyRule: DailyRule()),
        ),
      );
      final preview = await service.previewProductMerge(
        master: morningOnly,
        customProductId: _customId,
        masterProductId: _masterId,
      );
      expect(preview.removedSlots, {Slot.evening});
      final before = await state();
      await expectLater(merge(master: morningOnly), throwsA(anything));
      expect(await state(), before);
      await merge(master: morningOnly, confirm: true);
      expect(
        (await repo.watchSelections(Slot.evening).first).where(
          (s) => s.isSelected,
        ),
        isEmpty,
      );
    },
  );

  test('no shared used slot forbids merge even with confirmation', () async {
    await repo.upsertCustomProduct(_custom().copyWith(inEvening: false));
    await repo.upsertSelection(
      ProductSelection(
        id: 's',
        productId: _customId,
        slot: Slot.morning,
        isSelected: true,
        lastModified: _time,
      ),
    );
    final eveningOnly = _content(
      product: const MasterProduct(
        id: _masterId,
        name: 'Vitamin C Serum',
        categoryId: 'cat',
        isDeprecated: false,
        eveningConfig: SlotConfig(order: 1, frequencyRule: DailyRule()),
      ),
    );
    await expectLater(
      merge(master: eveningOnly, confirm: true),
      throwsA(anything),
    );
  });

  for (final both in [false, true]) {
    test(
      'Undo restores exact original rows and attributes (both=$both)',
      () async {
        await seed(both: both);
        final before = await state();
        await merge();
        await service.undoProductMerge(
          customProductId: _customId,
          now: _time.add(const Duration(days: 1)),
        );
        expect(await state(), before);
      },
    );
    test(
      'Undo assigns later records to ${both ? 'existing master' : 'restored custom'}',
      () async {
        await seed(both: both);
        await merge();
        await repo.updateDayRecord(
          _record('2026-11-02', [_masterId, 'unrelated'], [_masterId]),
        );
        await service.undoProductMerge(
          customProductId: _customId,
          now: _time.add(const Duration(days: 2)),
        );
        final record = (await repo
            .watchDayRecord('2026-11-02', Slot.morning)
            .first)!;
        expect(record.resolvedProductIds, [
          both ? _masterId : _customId,
          'unrelated',
        ]);
        expect(record.recordedProductIds, [both ? _masterId : _customId]);
      },
    );
  }

  test('failure while changing history rolls back every earlier write', () async {
    await seed();
    final before = await state();
    await db.customStatement(
      "CREATE TRIGGER reject_history BEFORE UPDATE ON day_records BEGIN SELECT RAISE(ABORT, 'injected mid-merge failure'); END",
    );
    await db.customStatement(
      "CREATE TRIGGER reject_history_insert BEFORE INSERT ON day_records BEGIN SELECT RAISE(ABORT, 'injected mid-merge failure'); END",
    );
    await expectLater(merge(), throwsA(anything));
    expect(await state(), before);
  });

  test(
    'cleanup waits 30 effective days and 6am, deleting only merged copy and its photo',
    () async {
      await seed();
      await repo.upsertCustomProduct(
        _custom().copyWith(
          id: 'removed-normally',
          isDeprecated: true,
          photoKey: 'retained-photo',
        ),
      );
      final photos = _Photos();
      await photos.savePhoto('private-photo', Uint8List.fromList([1]));
      await photos.savePhoto('retained-photo', Uint8List.fromList([2]));
      await merge();
      for (final now in [
        DateTime(2026, 11, 30, 12),
        DateTime(2026, 12, 1, 5, 59),
      ]) {
        await service.cleanupMergedProducts(photos: photos, now: now);
        expect(await photos.readPhoto('private-photo'), isNotNull);
        expect(
          await db
              .customSelect(
                "SELECT id FROM user_custom_products WHERE id = 'custom-serum'",
              )
              .get(),
          hasLength(1),
        );
      }
      final history = (await repo.exportAllData()).dayRecords;
      await service.cleanupMergedProducts(
        photos: photos,
        now: DateTime(2026, 12, 1, 6),
      );
      expect(await photos.readPhoto('private-photo'), isNull);
      expect(await photos.readPhoto('retained-photo'), isNotNull);
      expect(
        await db
            .customSelect(
              "SELECT id FROM user_custom_products WHERE id = 'custom-serum'",
            )
            .get(),
        isEmpty,
      );
      expect(
        await db
            .customSelect(
              "SELECT id FROM user_custom_products WHERE id = 'removed-normally'",
            )
            .get(),
        hasLength(1),
      );
      expect((await repo.exportAllData()).dayRecords, history);
    },
  );

  for (final different in [false, true]) {
    test(
      '${different ? 'Different product' : 'Not now'} survives service recreation and backup',
      () async {
        await seed();
        expect(await service.matchSuggestions(master: _content()), isNotEmpty);
        await service.answerProductMatch(
          customProductId: _customId,
          masterProductId: _masterId,
          differentProduct: different,
          master: _content(),
        );
        final backup = UserDataExport.fromJson(
          (await repo.exportAllData()).toJson(),
        );
        await repo.replaceAllData(backup);
        final reopened = RoutineService(repo);
        expect(await reopened.matchSuggestions(master: _content()), isEmpty);
        final nextVersion = await reopened.matchSuggestions(
          master: _content(version: '3'),
        );
        expect(nextVersion, different ? isEmpty : isNotEmpty);
      },
    );
  }

  test(
    'shelf-only custom products are suggested and can merge without selection',
    () async {
      await repo.upsertCustomProduct(
        _custom().copyWith(inMorning: false, inEvening: false),
      );
      expect(await service.matchSuggestions(master: _content()), isNotEmpty);
      await merge();
      final result = await repo.exportAllData();
      expect(result.selections.where((s) => s.isSelected), isEmpty);
      expect(
        result.collectionItems.map((item) => item.productId),
        contains(_masterId),
        reason:
            'A shelf-only product stays owned after its hidden copy expires',
      );
    },
  );

  test(
    'backup keeps hidden copy, photo key, notes and enough data for exact Undo',
    () async {
      await seed(both: true);
      final before = await state();
      await merge();
      final backup = UserDataExport.fromJson(
        (await repo.exportAllData()).toJson(),
      );
      final restoredDb = AppDatabase(NativeDatabase.memory());
      try {
        final restored = UserDataRepositoryImpl(restoredDb);
        await restored.replaceAllData(backup);
        await RoutineService(restored).undoProductMerge(
          customProductId: _customId,
          now: _time.add(const Duration(days: 1)),
        );
        final result = (await restored.exportAllData()).toJson()
          ..remove('exportDate');
        expect(result, before);
      } finally {
        await restoredDb.close();
      }
    },
  );
}
