import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'tables/product_selections.dart';
import 'tables/weekday_schedules.dart';
import 'tables/order_overrides.dart';
import 'tables/day_records.dart';
import 'tables/skin_log_entries.dart';
import 'tables/muted_conflicts.dart';
import 'tables/user_custom_products.dart';
import 'tables/collection_items.dart';
import 'tables/category_overrides.dart';
import 'tables/product_use_timestamps.dart';
import 'daos/selections_dao.dart';
import 'daos/schedules_dao.dart';
import 'daos/order_overrides_dao.dart';
import 'daos/day_records_dao.dart';
import 'daos/skin_log_dao.dart';
import 'daos/muted_conflicts_dao.dart';
import 'daos/user_custom_products_dao.dart';
import 'daos/collection_items_dao.dart';
import 'daos/category_overrides_dao.dart';
import 'daos/product_use_timestamps_dao.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    ProductSelections,
    WeekdaySchedules,
    OrderOverrides,
    DayRecords,
    SkinLogEntries,
    MutedConflicts,
    UserCustomProducts,
    CollectionItems,
    CategoryOverrides,
    ProductUseTimestamps,
  ],
  daos: [
    SelectionsDao,
    SchedulesDao,
    OrderOverridesDao,
    DayRecordsDao,
    SkinLogDao,
    MutedConflictsDao,
    UserCustomProductsDao,
    CollectionItemsDao,
    CategoryOverridesDao,
    ProductUseTimestampsDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  @override
  int get schemaVersion => 18;

  Future<void> _createMergeTables() async {
    await customStatement(
      'CREATE TABLE IF NOT EXISTS product_merges (custom_product_id TEXT PRIMARY KEY, data_json TEXT NOT NULL)',
    );
    await customStatement(
      'CREATE TABLE IF NOT EXISTS product_match_decisions (custom_product_id TEXT NOT NULL, master_product_id TEXT NOT NULL, data_json TEXT NOT NULL, PRIMARY KEY (custom_product_id, master_product_id))',
    );
    await customStatement(
      'CREATE TABLE IF NOT EXISTS pending_photo_deletions (photo_key TEXT PRIMARY KEY)',
    );
  }

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await _createMergeTables();
    },
    onUpgrade: (m, from, to) async {
      // skin_state was added in schema v2 — only a v1 database lacks it.
      // (Guarding with `from < 3` bricked v2 upgraders: duplicate column.)
      if (from < 2) {
        await m.addColumn(skinLogEntries, skinLogEntries.skinState);
      }
      if (from < 3) {
        // Recreate day_records in case an early dev database was missing
        // resolved_at_master_version (added before the first formal version).
        await m.alterTable(
          // ignore: experimental_member_use
          TableMigration(
            dayRecords,
            newColumns: [
              dayRecords.completionPlannedCount,
              dayRecords.completionRecordedCount,
            ],
            columnTransformer: {
              dayRecords.resolvedAtMasterVersion: const CustomExpression(
                "'1.0.0'",
              ),
            },
          ),
        );
      }
      // user_custom_products: m.createTable creates the table with the
      // CURRENT schema (all columns), so the later per-version addColumn
      // steps must only run when the table pre-existed (from >= 4).
      if (from < 4) {
        await m.createTable(userCustomProducts);
      } else {
        if (from < 5) {
          await m.addColumn(userCustomProducts, userCustomProducts.commentJson);
        }
        if (from < 9) {
          await m.addColumn(
            userCustomProducts,
            userCustomProducts.subCategoryId,
          );
        }
        if (from < 10) {
          await m.addColumn(userCustomProducts, userCustomProducts.brand);
        }
      }
      if (from < 6) {
        await m.createTable(collectionItems);
      }
      if (from < 7) {
        // Add per-day weekday column to order_overrides.
        // Existing rows get NULL = global override (existing behavior preserved).
        await m.addColumn(orderOverrides, orderOverrides.weekday);
      }
      // category_overrides: same create-vs-alter split as above — a table
      // created at v8-or-later upgrade time already has sub_category_id.
      if (from < 8) {
        await m.createTable(categoryOverrides);
      }
      if (from < 11) {
        // Merge cat-cleanser-step1 and cat-cleanser-step2 into cat-cleanser.
        await customStatement(
          "UPDATE user_custom_products SET category_id = 'cat-cleanser' "
          "WHERE category_id IN ('cat-cleanser-step1', 'cat-cleanser-step2')",
        );
        // Rename sub-oil-cleanser → sub-first-cleanser.
        await customStatement(
          "UPDATE user_custom_products SET sub_category_id = 'sub-first-cleanser' "
          "WHERE sub_category_id = 'sub-oil-cleanser'",
        );
      }
      if (from < 12) {
        // Rename sub-water-cleanser → sub-second-cleanser.
        await customStatement(
          "UPDATE user_custom_products SET sub_category_id = 'sub-second-cleanser' "
          "WHERE sub_category_id = 'sub-water-cleanser'",
        );
      }
      if (from >= 4 && from < 13) {
        await m.addColumn(userCustomProducts, userCustomProducts.ingredients);
      }
      if (from < 14) {
        await m.createTable(productUseTimestamps);
      }
      if (from >= 4 && from < 15) {
        await m.addColumn(userCustomProducts, userCustomProducts.isDeprecated);
      }
      if (from >= 8 && from < 16) {
        await m.addColumn(categoryOverrides, categoryOverrides.subCategoryId);
      }
      if (from < 18) {
        await _createMergeTables();
        // onUpgrade can resume after only part of v18 reached disk.
        final columns = (await customSelect(
          'PRAGMA table_info(day_records)',
        ).get()).map((row) => row.read<String>('name')).toSet();
        for (final column in [
          dayRecords.completionPlannedCount,
          dayRecords.completionRecordedCount,
        ]) {
          if (!columns.contains(column.$name)) {
            await m.addColumn(dayRecords, column);
          }
        }
      }
      if (from < 17) {
        // Remove skin_log_entries written with date = "new" — a bug where
        // the literal route segment was stored instead of a YYYY-MM-DD string.
        await customStatement(
          "DELETE FROM skin_log_entries WHERE date NOT LIKE '____-__-__'",
        );
      }
    },
  );
}

AppDatabase openDatabase() {
  return AppDatabase(
    driftDatabase(
      name: 'skincare_tracker',
      web: DriftWebOptions(
        sqlite3Wasm: Uri.parse('sqlite3.wasm'),
        driftWorker: Uri.parse('drift_worker.js'),
      ),
    ),
  );
}
