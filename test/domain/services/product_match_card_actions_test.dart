import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skincare_tracker/data/local/database/app_database.dart';
import 'package:skincare_tracker/data/repositories_impl/user_data_repository_impl.dart';
import 'package:skincare_tracker/domain/entities/category_override.dart';
import 'package:skincare_tracker/domain/entities/product_selection.dart';
import 'package:skincare_tracker/domain/enums/slot.dart';
import 'package:skincare_tracker/domain/services/routine_service.dart';

import 'product_match_fixture.dart';

void main() {
  late AppDatabase database;
  late UserDataRepositoryImpl repository;
  late RoutineService service;
  final now = DateTime(2026, 12, 19, 12);

  setUp(() async {
    database = AppDatabase(NativeDatabase.memory());
    repository = UserDataRepositoryImpl(database);
    service = RoutineService(repository);
    await repository.upsertCustomProduct(matchCustom('custom'));
  });
  tearDown(() => database.close());

  Future<bool> needsConfirmation() => service.productMergeNeedsConfirmation(
    master: matchContent(count: 3),
    customProductId: 'custom',
    masterProductId: 'master-0',
  );

  Future<Map<String, dynamic>> snapshot() async =>
      (await repository.exportAllData()).toJson()..remove('exportDate');

  Future<Set<String>> answers() async => {
    for (final answer
        in (await repository.exportAllData()).productMatchDecisions)
      if (answer.differentProduct)
        '${answer.customProductId}/${answer.masterProductId}',
  };

  Future<void> select(Slot slot) => repository.upsertSelection(
    ProductSelection(
      id: 'custom-${slot.name}',
      productId: 'custom',
      slot: slot,
      isSelected: true,
      lastModified: now,
    ),
  );

  group('card direct merge confirmation rule', () {
    test(
      'clean custom product with a supported active slot needs no sheet',
      () async {
        await select(Slot.morning);
        final before = await snapshot();
        expect(await needsConfirmation(), isFalse);
        expect(await snapshot(), before, reason: 'Checking must save nothing.');
      },
    );

    for (final locale in ['en', 'he', 'he_MA']) {
      test(
        'notes in $locale alone require comparison and are not changed',
        () async {
          await repository.upsertCustomProduct(
            matchCustom(
              'custom',
            ).copyWith(comment: {locale: 'Keep these notes'}),
          );
          final before = await snapshot();
          expect(await needsConfirmation(), isTrue);
          expect(await snapshot(), before);
        },
      );
    }

    test(
      'own photo requires comparison even if its file is unavailable',
      () async {
        await repository.upsertCustomProduct(
          matchCustom('custom').copyWith(photoKey: 'not-downloaded-photo'),
        );
        final before = await snapshot();
        expect(await needsConfirmation(), isTrue);
        expect(await snapshot(), before);
      },
    );

    test('category correction alone requires comparison', () async {
      await repository.upsertCategoryOverride(
        CategoryOverride(
          id: 'correction',
          productId: 'custom',
          categoryId: 'corrected',
          lastModified: now,
        ),
      );
      final before = await snapshot();
      expect(await needsConfirmation(), isTrue);
      expect(await snapshot(), before);
    });

    test(
      'another product correction does not block a clean direct merge',
      () async {
        await repository.upsertCategoryOverride(
          CategoryOverride(
            id: 'other-correction',
            productId: 'other',
            categoryId: 'corrected',
            lastModified: now,
          ),
        );
        expect(await needsConfirmation(), isFalse);
      },
    );

    test('loss of one active slot requires comparison', () async {
      await repository.upsertCustomProduct(
        matchCustom('custom').copyWith(inEvening: true),
      );
      await select(Slot.morning);
      await select(Slot.evening);
      final before = await snapshot();
      expect(await needsConfirmation(), isTrue);
      expect(await snapshot(), before);
    });

    test(
      'a pair with no supported active slot is never direct-merge safe',
      () async {
        await repository.upsertCustomProduct(
          matchCustom('custom').copyWith(inMorning: false, inEvening: true),
        );
        await select(Slot.evening);
        expect(await needsConfirmation(), isTrue);
      },
    );
  });

  group('Different and None-of-these answer Undo', () {
    test(
      'single answer Undo restores the waiting suggestion without changing other data',
      () async {
        final before = await snapshot();
        final receipt = await service.answerProductMatches(
          customProductId: 'custom',
          masterProductIds: ['master-0'],
        );
        expect(await answers(), {'custom/master-0'});
        expect(await service.matchSuggestions(master: matchContent()), isEmpty);
        await service.undoProductMatchAnswer(receipt);
        expect(await snapshot(), before);
        expect(
          await service.matchSuggestions(master: matchContent()),
          hasLength(1),
        );
      },
    );

    test(
      'None Undo removes exactly new answers and preserves prior and unrelated ones',
      () async {
        await repository.upsertCustomProduct(matchCustom('other'));
        await service.answerProductMatch(
          customProductId: 'custom',
          masterProductId: 'master-0',
        );
        await service.answerProductMatch(
          customProductId: 'other',
          masterProductId: 'master-1',
        );
        final before = await snapshot();
        final receipt = await service.answerProductMatches(
          customProductId: 'custom',
          masterProductIds: ['master-0', 'master-1', 'master-2'],
        );
        expect(await answers(), {
          'custom/master-0',
          'custom/master-1',
          'custom/master-2',
          'other/master-1',
        });
        await service.undoProductMatchAnswer(receipt);
        expect(await snapshot(), before);
      },
    );

    test('successive answer receipts Undo only their own action', () async {
      final first = await service.answerProductMatches(
        customProductId: 'custom',
        masterProductIds: ['master-0'],
      );
      final second = await service.answerProductMatches(
        customProductId: 'custom',
        masterProductIds: ['master-1', 'master-2'],
      );
      await service.undoProductMatchAnswer(first);
      expect(await answers(), {'custom/master-1', 'custom/master-2'});
      await service.undoProductMatchAnswer(second);
      expect(await answers(), isEmpty);
    });

    test(
      'duplicate taps cannot make a later receipt own an earlier answer',
      () async {
        final first = await service.answerProductMatches(
          customProductId: 'custom',
          masterProductIds: ['master-0'],
        );
        final duplicate = await service.answerProductMatches(
          customProductId: 'custom',
          masterProductIds: ['master-0', 'master-0'],
        );
        await service.undoProductMatchAnswer(duplicate);
        expect(await answers(), {'custom/master-0'});
        await service.undoProductMatchAnswer(first);
        expect(await answers(), isEmpty);
      },
    );

    test('None-of-these is atomic when saving one candidate fails', () async {
      final before = await snapshot();
      await database.customStatement('''
CREATE TRIGGER fail_second_answer BEFORE INSERT ON product_match_decisions
WHEN NEW.master_product_id = 'master-1'
BEGIN SELECT RAISE(ABORT, 'injected answer failure'); END
''');
      await expectLater(
        service.answerProductMatches(
          customProductId: 'custom',
          masterProductIds: ['master-0', 'master-1', 'master-2'],
        ),
        throwsA(anything),
      );
      expect(await snapshot(), before);
    });
  });
}
