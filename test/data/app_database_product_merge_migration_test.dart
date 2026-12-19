import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:sqlite3/sqlite3.dart' as raw;
import 'package:skincare_tracker/data/local/database/app_database.dart';
import 'package:skincare_tracker/data/repositories_impl/user_data_repository_impl.dart';

// Frozen schema 17 fixture: do not derive this schema from the new implementation.
const _schema17 = <String, String>{
  'product_selections':
      'id TEXT PRIMARY KEY, product_id TEXT NOT NULL, slot TEXT NOT NULL, is_selected INTEGER NOT NULL, last_modified_ms INTEGER NOT NULL',
  'weekday_schedules':
      'id TEXT PRIMARY KEY, product_id TEXT NOT NULL, slot TEXT NOT NULL, weekdays_json TEXT NOT NULL, last_modified_ms INTEGER NOT NULL',
  'order_overrides':
      'id TEXT PRIMARY KEY, slot TEXT NOT NULL, weekday INTEGER, ordered_product_ids_json TEXT NOT NULL, last_modified_ms INTEGER NOT NULL',
  'day_records':
      'id TEXT PRIMARY KEY, date TEXT NOT NULL, slot TEXT NOT NULL, resolved_product_ids_json TEXT NOT NULL, recorded_product_ids_json TEXT NOT NULL, resolved_at_master_version TEXT NOT NULL, last_modified_ms INTEGER NOT NULL',
  'skin_log_entries':
      'id TEXT PRIMARY KEY, date TEXT NOT NULL, notes TEXT, skin_state TEXT, photo_paths_json TEXT NOT NULL, last_modified_ms INTEGER NOT NULL',
  'muted_conflicts':
      'id TEXT PRIMARY KEY, rule_id TEXT NOT NULL, muted_at_ms INTEGER NOT NULL',
  'user_custom_products':
      'id TEXT PRIMARY KEY, name TEXT NOT NULL, photo_key TEXT, category_id TEXT NOT NULL, sub_category_id TEXT, in_morning INTEGER NOT NULL, in_evening INTEGER NOT NULL, is_daily INTEGER NOT NULL, times_per_week INTEGER, last_modified_ms INTEGER NOT NULL, comment_json TEXT, brand TEXT, ingredients TEXT, is_deprecated INTEGER NOT NULL DEFAULT 0',
  'collection_items':
      'id TEXT PRIMARY KEY, product_id TEXT NOT NULL, status TEXT NOT NULL, opened_date_ms INTEGER, pao_months INTEGER NOT NULL, notifications_enabled INTEGER NOT NULL DEFAULT 1, last_modified_ms INTEGER NOT NULL',
  'category_overrides':
      'id TEXT PRIMARY KEY, product_id TEXT NOT NULL, category_id TEXT NOT NULL, sub_category_id TEXT, last_modified_ms INTEGER NOT NULL',
  'product_use_timestamps':
      'product_id TEXT PRIMARY KEY, first_used_at_ms INTEGER NOT NULL, last_used_at_ms INTEGER NOT NULL',
};

void main() {
  test(
    'real schema 17 upgrade preserves every stored user row and adds merge persistence',
    () async {
      final directory = await Directory.systemTemp.createTemp('uc24_schema17_');
      final file = File('${directory.path}/legacy.sqlite');
      final old = raw.sqlite3.open(file.path);
      for (final entry in _schema17.entries) {
        old.execute('CREATE TABLE ${entry.key} (${entry.value})');
      }
      old.execute(
        "INSERT INTO user_custom_products VALUES ('custom-old','Old serum','photo','cat','sub',1,1,1,NULL,123,'{\"en\":\"my notes\"}','Brand','Water',0)",
      );
      old.execute(
        "INSERT INTO user_custom_products VALUES ('custom-removed','Removed serum','old-photo','cat',NULL,0,0,1,NULL,124,NULL,NULL,NULL,1)",
      );
      old.execute(
        "INSERT INTO product_selections VALUES ('selection','custom-old','morning',1,123)",
      );
      old.execute(
        "INSERT INTO weekday_schedules VALUES ('schedule','custom-old','morning','[0,3]',123)",
      );
      old.execute(
        "INSERT INTO order_overrides VALUES ('general','morning',NULL,'[\"other\",\"custom-old\"]',123)",
      );
      old.execute(
        "INSERT INTO order_overrides VALUES ('sunday','morning',0,'[\"custom-old\",\"other\"]',123)",
      );
      old.execute(
        "INSERT INTO day_records VALUES ('record','2026-10-01','morning','[\"custom-old\"]','[\"custom-old\"]','1',123)",
      );
      old.execute(
        "INSERT INTO skin_log_entries VALUES ('log','2026-10-01','preserve','calm','[\"skin-photo\"]',123)",
      );
      old.execute("INSERT INTO muted_conflicts VALUES ('mute','rule',123)");
      old.execute(
        "INSERT INTO collection_items VALUES ('bottle','custom-old','inUse',123,6,0,123)",
      );
      old.execute(
        "INSERT INTO category_overrides VALUES ('override','custom-old','corrected','corrected-sub',123)",
      );
      old.execute(
        "INSERT INTO product_use_timestamps VALUES ('custom-old',123,456)",
      );
      final original = <String, List<Map<String, Object?>>>{
        for (final table in _schema17.keys)
          table: old
              .select('SELECT * FROM $table')
              .map((r) => Map<String, Object?>.from(r))
              .toList(),
      };
      old.execute('PRAGMA user_version = 17');
      old.dispose();
      final upgraded = AppDatabase(NativeDatabase(file));
      try {
        expect(upgraded.schemaVersion, greaterThan(17));
        for (final table in _schema17.keys) {
          final rows = await upgraded
              .customSelect('SELECT * FROM $table')
              .get();
          expect(rows, hasLength(original[table]!.length), reason: table);
          for (var index = 0; index < rows.length; index++) {
            for (final entry in original[table]![index].entries) {
              expect(
                rows[index].data[entry.key],
                entry.value,
                reason: '$table row $index field ${entry.key}',
              );
            }
          }
        }
        final backup = (await UserDataRepositoryImpl(
          upgraded,
        ).exportAllData()).toJson();
        expect(backup['customProducts'], hasLength(2));
        expect(backup['productMerges'], isEmpty);
        expect(backup['productMatchDecisions'], isEmpty);
      } finally {
        await upgraded.close();
        try {
          await directory.delete(recursive: true);
        } on FileSystemException {
          /* Windows lock */
        }
      }
    },
  );
}
