// REQ: onUpgrade must replay cleanly from old schema versions.
//
// Bug 1 (audit 1.1): skin_state was added in schema v2, but the addColumn call
// sits inside `if (from < 3)`. A real v2 database (which already has the
// column) upgrading to the current version crashes with
// "duplicate column name: skin_state" and the DB becomes permanently unusable.
//
// Bug 2 (audit 2.5, aggravated): for `from <= 3`, `m.createTable(
// userCustomProducts)` creates the table with the CURRENT schema (including
// comment_json, brand, ingredients, ...). The later `from < 5` raw
// `ALTER TABLE ... ADD COLUMN comment_json` (and the v9/v10/v13/v15
// addColumns) then hit "duplicate column name" as well. Same pattern for
// category_overrides (created v8 with sub_category_id, re-added at v16).
//
// Test form: full-schema DB file is created by AppDatabase, then downgraded
// in-place with raw sqlite3 to the target historical shape (drop post-vN
// tables/columns, set PRAGMA user_version), then reopened through AppDatabase
// so the real onUpgrade path replays. There is no drift_schemas/ harness in
// this project; this is the closest faithful replay available.

import 'dart:io';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:sqlite3/sqlite3.dart' as raw;
import 'package:skincare_tracker/data/local/database/app_database.dart';

void main() {
  late Directory tmpDir;
  late File dbFile;

  setUp(() async {
    tmpDir = await Directory.systemTemp.createTemp('mig_replay_');
    dbFile = File('${tmpDir.path}/app.db');
  });

  tearDown(() async {
    // Windows may briefly hold the file lock after close; best-effort cleanup.
    try {
      if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
    } on FileSystemException {
      // leave the temp dir behind rather than failing the test
    }
  });

  /// Creates the current-version schema at [dbFile], then downgrades it
  /// in-place to schema [targetVersion]'s historical shape.
  Future<void> createHistoricalDb(int targetVersion) async {
    // 1. Let AppDatabase create the full current schema.
    final db = AppDatabase(NativeDatabase(dbFile));
    await db.customSelect('SELECT 1').get(); // force open
    await db.close();

    // 2. Downgrade in-place with raw sqlite3.
    final s = raw.sqlite3.open(dbFile.path);
    // Tables created after the target version.
    if (targetVersion < 18) {
      s.execute('DROP TABLE IF EXISTS product_merges');
      s.execute('DROP TABLE IF EXISTS product_match_decisions');
      s.execute('DROP TABLE IF EXISTS pending_photo_deletions');
      final dayColumns = s
          .select('PRAGMA table_info(day_records)')
          .map((row) => row['name'])
          .toSet();
      for (final column in [
        'completion_planned_count',
        'completion_recorded_count',
      ]) {
        if (dayColumns.contains(column)) {
          s.execute('ALTER TABLE day_records DROP COLUMN $column');
        }
      }
    }
    if (targetVersion < 14) s.execute('DROP TABLE product_use_timestamps');
    if (targetVersion < 8) s.execute('DROP TABLE category_overrides');
    if (targetVersion < 6) s.execute('DROP TABLE collection_items');
    if (targetVersion < 4) s.execute('DROP TABLE user_custom_products');
    // Columns added after the target version.
    if (targetVersion < 16 && targetVersion >= 8) {
      s.execute('ALTER TABLE category_overrides DROP COLUMN sub_category_id');
    }
    if (targetVersion < 15 && targetVersion >= 4) {
      s.execute('ALTER TABLE user_custom_products DROP COLUMN is_deprecated');
    }
    if (targetVersion < 13 && targetVersion >= 4) {
      s.execute('ALTER TABLE user_custom_products DROP COLUMN ingredients');
    }
    if (targetVersion < 10 && targetVersion >= 4) {
      s.execute('ALTER TABLE user_custom_products DROP COLUMN brand');
    }
    if (targetVersion < 9 && targetVersion >= 4) {
      s.execute('ALTER TABLE user_custom_products DROP COLUMN sub_category_id');
    }
    if (targetVersion < 5 && targetVersion >= 4) {
      s.execute('ALTER TABLE user_custom_products DROP COLUMN comment_json');
    }
    if (targetVersion < 7) {
      s.execute('ALTER TABLE order_overrides DROP COLUMN weekday');
    }
    if (targetVersion < 3) {
      // v3's TableMigration backfills this column.
      s.execute(
        'ALTER TABLE day_records DROP COLUMN resolved_at_master_version',
      );
    }
    // skin_state exists from v2 onward — kept for targetVersion >= 2.
    if (targetVersion < 2) {
      s.execute('ALTER TABLE skin_log_entries DROP COLUMN skin_state');
    }

    // 3. Seed representative user data that must survive the upgrade.
    if (targetVersion < 2) {
      s.execute(
        "INSERT INTO skin_log_entries (id, date, notes, photo_paths_json, last_modified_ms) "
        "VALUES ('sl-1', '2025-01-05', 'old note', '[]', 1736000000000)",
      );
    } else {
      s.execute(
        "INSERT INTO skin_log_entries (id, date, notes, skin_state, "
        "photo_paths_json, last_modified_ms) "
        "VALUES ('sl-1', '2025-01-05', 'old note', 'calm', '[]', 1736000000000)",
      );
    }
    if (targetVersion < 3) {
      s.execute(
        "INSERT INTO day_records (id, date, slot, resolved_product_ids_json, "
        "recorded_product_ids_json, last_modified_ms) "
        "VALUES ('dr-1', '2025-01-05', 'morning', '[]', '[]', 1736000000000)",
      );
    } else {
      s.execute(
        "INSERT INTO day_records (id, date, slot, resolved_product_ids_json, "
        "recorded_product_ids_json, resolved_at_master_version, "
        "last_modified_ms) "
        "VALUES ('dr-1', '2025-01-05', 'morning', '[]', '[]', '1.0.0', "
        "1736000000000)",
      );
    }

    s.execute('PRAGMA user_version = $targetVersion');
    s.dispose();
  }

  Future<void> assertUpgradeSucceeds({int from = 2}) async {
    final upgraded = AppDatabase(NativeDatabase(dbFile));
    addTearDown(upgraded.close);

    // Any query forces open + onUpgrade. Must not throw.
    final logs = await upgraded.skinLogDao.watchAll().first;
    expect(
      logs,
      hasLength(1),
      reason: 'seeded skin log must survive the upgrade',
    );
    expect(
      logs.single.skinState,
      from < 2 ? null : 'calm',
      reason: 'pre-existing skin_state value must be preserved',
    );

    final records = await upgraded.dayRecordsDao.getAll();
    expect(
      records,
      hasLength(1),
      reason: 'seeded day record must survive the upgrade',
    );
    expect(records.single.completionPlannedCount, isNull);
    expect(records.single.completionRecordedCount, isNull);

    // The custom-products table must be usable at the current shape.
    await upgraded.userCustomProductsDao.upsert(
      UserCustomProductsCompanion(
        id: const Value('cp-1'),
        name: const Value('Test Serum'),
        categoryId: const Value('cat-serums'),
        inMorning: const Value(true),
        inEvening: const Value(false),
        isDaily: const Value(true),
        commentJson: const Value('{"he":"x"}'),
        lastModifiedMs: Value(DateTime(2026).millisecondsSinceEpoch),
      ),
    );
    final custom = await upgraded.userCustomProductsDao.watchAll().first;
    expect(custom.single.commentJson, '{"he":"x"}');
  }

  group('onUpgrade replay from historical schema versions', () {
    for (var version = 1; version <= 17; version++) {
      test('v$version completion counters start null after upgrade', () async {
        await createHistoricalDb(version);
        await assertUpgradeSucceeds(from: version);
      });
    }

    const v18Steps = [
      'CREATE TABLE product_merges (custom_product_id TEXT PRIMARY KEY, data_json TEXT NOT NULL)',
      'CREATE TABLE product_match_decisions (custom_product_id TEXT NOT NULL, master_product_id TEXT NOT NULL, data_json TEXT NOT NULL, PRIMARY KEY (custom_product_id, master_product_id))',
      'CREATE TABLE pending_photo_deletions (photo_key TEXT PRIMARY KEY)',
      'ALTER TABLE day_records ADD COLUMN completion_planned_count INTEGER NULL',
      'ALTER TABLE day_records ADD COLUMN completion_recorded_count INTEGER NULL',
    ];
    for (var completed = 1; completed <= v18Steps.length; completed++) {
      test('v18 resumes after $completed completed schema operations', () async {
        await createHistoricalDb(17);
        final partial = raw.sqlite3.open(dbFile.path);
        for (final statement in v18Steps.take(completed)) {
          partial.execute(statement);
        }
        partial.execute(
          "INSERT INTO product_merges VALUES ('retained-marker', 'retained-data')",
        );
        partial.dispose();
        await assertUpgradeSucceeds(from: 17);
        final inspection = raw.sqlite3.open(dbFile.path);
        expect(
          inspection
              .select('SELECT data_json FROM product_merges')
              .single['data_json'],
          'retained-data',
        );
        inspection.dispose();
      });
    }
    test('v2 → current: must not re-add skin_state (added in v2)', () async {
      await createHistoricalDb(2);
      await assertUpgradeSucceeds();
    });

    test('v3 → current: createTable(userCustomProducts) must not clash with '
        'later comment_json/sub_category_id/brand addColumns', () async {
      await createHistoricalDb(3);
      await assertUpgradeSucceeds();
    });

    test('v8 → current: category_overrides created at v8 must not clash with '
        'v16 sub_category_id addColumn', () async {
      await createHistoricalDb(8);
      await assertUpgradeSucceeds();
    });

    test(
      'v4 → current: comment_json added exactly once on a genuine v4 table',
      () async {
        await createHistoricalDb(4);
        await assertUpgradeSucceeds();
      },
    );

    test('v16 → current: data-only cleanup migration still runs', () async {
      await createHistoricalDb(16);
      // Seed a corrupt "new" row that v17 must delete.
      final s = raw.sqlite3.open(dbFile.path);
      s.execute(
        "INSERT INTO skin_log_entries (id, date, notes, skin_state, "
        "photo_paths_json, last_modified_ms) "
        "VALUES ('sl-bad', 'new', NULL, NULL, '[]', 1736000000000)",
      );
      s.dispose();

      final upgraded = AppDatabase(NativeDatabase(dbFile));
      addTearDown(upgraded.close);
      final logs = await upgraded.skinLogDao.watchAll().first;
      expect(
        logs.map((r) => r.id),
        ['sl-1'],
        reason: "v17 must delete rows whose date is not YYYY-MM-DD",
      );
    });
  });
}
