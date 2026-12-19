import 'dart:io';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skincare_tracker/data/local/database/app_database.dart';
import 'package:skincare_tracker/data/repositories_impl/user_data_repository_impl.dart';
import 'package:skincare_tracker/domain/entities/user_data_export.dart';
import 'package:skincare_tracker/domain/services/routine_service.dart';

import 'product_match_fixture.dart';

void main() {
  for (final source in ['schema18 row', 'old backup']) {
    test(
      'legacy false answer from $source is unanswered and reading is read-only',
      () async {
        final database = AppDatabase(NativeDatabase.memory());
        try {
          final repository = UserDataRepositoryImpl(database);
          final service = RoutineService(repository);
          await repository.upsertCustomProduct(matchCustom('custom'));
          final oldAnswer = {
            'customProductId': 'custom',
            'masterProductId': 'master-0',
            'differentProduct': false,
            'contentFingerprint': legacyMatchFingerprint(matchContent()),
          };
          if (source == 'schema18 row') {
            await database.customStatement(
              'INSERT INTO product_match_decisions '
              '(custom_product_id, master_product_id, data_json) VALUES (?, ?, ?)',
              ['custom', 'master-0', jsonEncode(oldAnswer)],
            );
          } else {
            final backup = (await repository.exportAllData()).toJson();
            backup['productMatchDecisions'] = [oldAnswer];
            await repository.replaceAllData(UserDataExport.fromJson(backup));
          }
          final before = (await repository.exportAllData()).toJson()
            ..remove('exportDate');
          expect(
            await service.matchSuggestions(master: matchContent()),
            hasLength(1),
          );
          expect(
            (await repository.exportAllData()).toJson()..remove('exportDate'),
            before,
          );
        } finally {
          await database.close();
        }
      },
    );
  }

  test(
    'new saved answer is permanent without fingerprint; manual merge Undo restores it',
    () async {
      final database = AppDatabase(NativeDatabase.memory());
      try {
        final repository = UserDataRepositoryImpl(database);
        final service = RoutineService(repository);
        await repository.upsertCustomProduct(matchCustom('custom'));
        await service.answerProductMatch(
          customProductId: 'custom',
          masterProductId: 'master-0',
        );
        expect(
          (await repository.exportAllData()).productMatchDecisions.single
              .toJson(),
          {
            'customProductId': 'custom',
            'masterProductId': 'master-0',
            'differentProduct': true,
          },
        );
        final before = (await repository.exportAllData()).toJson()
          ..remove('exportDate');
        final now = DateTime(2026, 12, 19, 12);
        await service.mergeCustomProduct(
          master: matchContent(),
          customProductId: 'custom',
          masterProductId: 'master-0',
          now: now,
        );
        await service.undoProductMerge(customProductId: 'custom', now: now);
        expect(
          (await repository.exportAllData()).toJson()..remove('exportDate'),
          before,
        );
        expect(await service.matchSuggestions(master: matchContent()), isEmpty);
      } finally {
        await database.close();
      }
    },
  );
  for (final count in [1, 3]) {
    test('${count == 1 ? 'Different product' : 'None of these'} survives '
        'changed master product, file reopen and backup import', () async {
      final directory = await Directory.systemTemp.createTemp('uc24_answers_');
      final file = File('${directory.path}/answers.sqlite');
      var database = AppDatabase(NativeDatabase(file));
      try {
        var repository = UserDataRepositoryImpl(database);
        var service = RoutineService(repository);
        final content = matchContent(count: count);
        await repository.upsertCustomProduct(matchCustom('custom'));
        final candidates = await service.matchSuggestions(master: content);
        expect(candidates, hasLength(count));
        for (final candidate in candidates) {
          await service.answerProductMatch(
            customProductId: candidate.customProduct.id,
            masterProductId: candidate.masterProduct.id,
          );
        }
        final updated = matchContent(count: count, updated: true);
        expect(await service.matchSuggestions(master: updated), isEmpty);
        await database.close();
        database = AppDatabase(NativeDatabase(file));
        repository = UserDataRepositoryImpl(database);
        service = RoutineService(repository);
        expect(await service.matchSuggestions(master: updated), isEmpty);
        final backup = UserDataExport.fromJson(
          (await repository.exportAllData()).toJson(),
        );
        final restored = AppDatabase(NativeDatabase.memory());
        try {
          final restoredRepository = UserDataRepositoryImpl(restored);
          await restoredRepository.replaceAllData(backup);
          expect(
            (await restoredRepository.exportAllData()).productMatchDecisions,
            hasLength(count),
          );
          expect(
            await RoutineService(
              restoredRepository,
            ).matchSuggestions(master: updated),
            isEmpty,
          );
        } finally {
          await restored.close();
        }
      } finally {
        await database.close();
        await directory.delete(recursive: true);
      }
    });
  }

  test(
    'unanswered pair survives file relaunch and master content update',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'uc24_unanswered_',
      );
      final file = File('${directory.path}/answers.sqlite');
      var database = AppDatabase(NativeDatabase(file));
      try {
        final repository = UserDataRepositoryImpl(database);
        await repository.upsertCustomProduct(matchCustom('custom'));
        expect(
          await RoutineService(
            repository,
          ).matchSuggestions(master: matchContent()),
          hasLength(1),
        );
        await database.close();
        database = AppDatabase(NativeDatabase(file));
        final reopened = RoutineService(UserDataRepositoryImpl(database));
        expect(
          await reopened.matchSuggestions(master: matchContent()),
          hasLength(1),
        );
        expect(
          await reopened.matchSuggestions(master: matchContent(updated: true)),
          hasLength(1),
        );
      } finally {
        await database.close();
        await directory.delete(recursive: true);
      }
    },
  );
}
