// REQ (audit 1.10): exportAllData must stamp the REAL app version and master
// content version into the archive — not the hard-coded '1.0.0' / '' stubs.
// UC-17 (import merge) and UC-18 (post-update reconciliation) rely on these
// fields to detect version mismatches between archives and the running app.

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skincare_tracker/data/local/database/app_database.dart';
import 'package:skincare_tracker/data/repositories_impl/user_data_repository_impl.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  group('exportAllData version stamps', () {
    test('uses the injected app version and master content version', () async {
      final repo = UserDataRepositoryImpl(
        db,
        appVersion: () async => '9.3.1',
        masterContentVersion: () async => '2.7.0',
      );

      final export = await repo.exportAllData();

      expect(export.appVersion, '9.3.1');
      expect(export.masterContentVersion, '2.7.0');
    });

    test('falls back to safe defaults when no version sources are injected',
        () async {
      final repo = UserDataRepositoryImpl(db);

      final export = await repo.exportAllData();

      // Unknown is honest; a fake '1.0.0' is not.
      expect(export.appVersion, isNot('1.0.0'));
    });

    test('a failing version source does not break export', () async {
      final repo = UserDataRepositoryImpl(
        db,
        appVersion: () async => throw StateError('no platform'),
        masterContentVersion: () async => throw StateError('offline'),
      );

      final export = await repo.exportAllData();

      expect(export.selections, isEmpty); // export itself succeeded
    });
  });
}
