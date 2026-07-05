// REQ (audit 2.3/2.4): characterization tests pinning repository behavior
// through the atomicity/performance refactor:
//  - deleteOrderOverride deletes ONLY the global row (per-day rows survive);
//  - deletePerDayOrderOverride deletes ONLY its weekday row;
//  - deleteCustomProduct soft-deletes (isDeprecated=true, all fields kept);
//  - replaceAllData rebuilds product-use timestamps from the imported records.

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skincare_tracker/data/local/database/app_database.dart';
import 'package:skincare_tracker/data/repositories_impl/user_data_repository_impl.dart';
import 'package:skincare_tracker/domain/entities/day_record.dart';
import 'package:skincare_tracker/domain/entities/order_override.dart';
import 'package:skincare_tracker/domain/entities/user_custom_product.dart';
import 'package:skincare_tracker/domain/entities/user_data_export.dart';
import 'package:skincare_tracker/domain/enums/slot.dart';

void main() {
  late AppDatabase db;
  late UserDataRepositoryImpl repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = UserDataRepositoryImpl(db);
  });

  tearDown(() async {
    await db.close();
  });

  group('order override deletes are targeted', () {
    test('deleteOrderOverride removes the global row, keeps per-day rows',
        () async {
      await repo.upsertOrderOverride(OrderOverride(
        id: 'global',
        slot: Slot.morning,
        orderedProductIds: ['a', 'b'],
        lastModified: DateTime(2026),
      ));
      await repo.upsertOrderOverride(OrderOverride(
        id: 'monday',
        slot: Slot.morning,
        weekday: 1,
        orderedProductIds: ['b', 'a'],
        lastModified: DateTime(2026),
      ));

      await repo.deleteOrderOverride(Slot.morning);

      expect(await repo.watchOrderOverride(Slot.morning).first, isNull);
      final perDay = await repo.watchPerDayOrderOverrides(Slot.morning).first;
      expect(perDay.map((o) => o.id), ['monday']);
    });

    test('deletePerDayOrderOverride removes only its weekday row', () async {
      await repo.upsertOrderOverride(OrderOverride(
        id: 'monday',
        slot: Slot.morning,
        weekday: 1,
        orderedProductIds: ['b', 'a'],
        lastModified: DateTime(2026),
      ));
      await repo.upsertOrderOverride(OrderOverride(
        id: 'wednesday',
        slot: Slot.morning,
        weekday: 3,
        orderedProductIds: ['a', 'b'],
        lastModified: DateTime(2026),
      ));

      await repo.deletePerDayOrderOverride(Slot.morning, 1);

      final perDay = await repo.watchPerDayOrderOverrides(Slot.morning).first;
      expect(perDay.map((o) => o.id), ['wednesday']);
    });
  });

  group('deleteCustomProduct soft-delete', () {
    test('sets isDeprecated and preserves every other field', () async {
      await repo.upsertCustomProduct(UserCustomProduct(
        id: 'cp-1',
        name: 'My Serum',
        brand: 'ACME',
        categoryId: 'cat-serum',
        subCategoryId: 'sub-vitamin-c',
        inMorning: true,
        inEvening: false,
        isDaily: false,
        maxTimesPerWeek: 3,
        lastModified: DateTime(2026),
      ));

      await repo.deleteCustomProduct('cp-1');

      final rows = await repo.watchCustomProducts().first;
      final row = rows.single;
      expect(row.isDeprecated, isTrue);
      expect(row.name, 'My Serum');
      expect(row.brand, 'ACME');
      expect(row.subCategoryId, 'sub-vitamin-c');
      expect(row.maxTimesPerWeek, 3);
    });

    test('deleting a non-existent id is a no-op', () async {
      await repo.deleteCustomProduct('missing');
      expect(await repo.watchCustomProducts().first, isEmpty);
    });
  });

  group('replaceAllData product-use rebuild', () {
    DayRecord dr(String id, String date, List<String> recorded) => DayRecord(
          id: id,
          date: date,
          slot: Slot.morning,
          resolvedProductIds: recorded,
          recordedProductIds: recorded,
          resolvedAtMasterVersion: '1.0.0',
          lastModified: DateTime(2026),
        );

    test('rebuilds first/last-used timestamps from imported day records',
        () async {
      final export = UserDataExport(
        schemaVersion: '1',
        exportDate: '',
        appVersion: 'x',
        masterContentVersion: 'y',
        selections: const [],
        schedules: const [],
        overrides: const [],
        dayRecords: [
          dr('r1', '2026-03-01', ['p1']),
          dr('r2', '2026-03-05', ['p1', 'p2']),
          dr('r3', '2026-03-03', ['p1']),
        ],
        skinLogs: const [],
        mutedConflicts: const [],
      );

      await repo.replaceAllData(export);

      final p1 = await db.productUseTimestampsDao.getByProductId('p1');
      expect(p1, isNotNull);
      expect(
        DateTime.fromMillisecondsSinceEpoch(p1!.firstUsedAtMs),
        DateTime.parse('2026-03-01'),
      );
      expect(
        DateTime.fromMillisecondsSinceEpoch(p1.lastUsedAtMs),
        DateTime.parse('2026-03-05'),
      );

      final p2 = await db.productUseTimestampsDao.getByProductId('p2');
      expect(p2, isNotNull);
      expect(
        DateTime.fromMillisecondsSinceEpoch(p2!.firstUsedAtMs),
        DateTime.parse('2026-03-05'),
      );
    });

    test('import with no recorded products leaves no timestamp rows',
        () async {
      final export = UserDataExport(
        schemaVersion: '1',
        exportDate: '',
        appVersion: 'x',
        masterContentVersion: 'y',
        selections: const [],
        schedules: const [],
        overrides: const [],
        dayRecords: [
          DayRecord(
            id: 'r1',
            date: '2026-03-01',
            slot: Slot.morning,
            resolvedProductIds: const ['p1'],
            recordedProductIds: const [],
            resolvedAtMasterVersion: '1.0.0',
            lastModified: DateTime(2026),
          ),
        ],
        skinLogs: const [],
        mutedConflicts: const [],
      );

      await repo.replaceAllData(export);

      expect(await db.productUseTimestampsDao.getByProductId('p1'), isNull);
    });
  });
}
