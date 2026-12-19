import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skincare_tracker/data/local/database/app_database.dart';
import 'package:skincare_tracker/data/repositories_impl/user_data_repository_impl.dart';
import 'package:skincare_tracker/domain/entities/category_override.dart';
import 'package:skincare_tracker/domain/entities/product_merge.dart';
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

  Future<ProductMergeLosses> losses() => service.productMergeLosses(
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

  group('what one tap on Same would lose', () {
    test('a clean product in a supported slot loses nothing', () async {
      await select(Slot.morning);
      final before = await snapshot();
      final result = await losses();
      expect(result.canMerge, isTrue);
      expect(result.isEmpty, isTrue);
      expect(await snapshot(), before, reason: 'Checking must save nothing.');
    });

    for (final locale in ['en', 'he', 'he_MA']) {
      test('notes in $locale are reported', () async {
        await repository.upsertCustomProduct(
          matchCustom('custom').copyWith(comment: {locale: 'Keep these notes'}),
        );
        final result = await losses();
        expect(result.notes, isTrue);
        expect(result.ownPhoto, isFalse);
        expect(result.categoryCorrection, isFalse);
        expect(result.removedSlots, isEmpty);
        expect(result.isEmpty, isFalse);
      });
    }

    test('blank notes are not a loss', () async {
      await repository.upsertCustomProduct(
        matchCustom('custom').copyWith(comment: {'en': '  '}),
      );
      expect((await losses()).isEmpty, isTrue);
    });

    test('own photo is reported even if its file is unavailable', () async {
      await repository.upsertCustomProduct(
        matchCustom('custom').copyWith(photoKey: 'not-downloaded-photo'),
      );
      final result = await losses();
      expect(result.ownPhoto, isTrue);
      expect(result.notes, isFalse);
    });

    test('only this product\'s category correction is reported', () async {
      await repository.upsertCategoryOverride(
        CategoryOverride(
          id: 'other-correction',
          productId: 'other',
          categoryId: 'corrected',
          lastModified: now,
        ),
      );
      expect((await losses()).isEmpty, isTrue);
      await repository.upsertCategoryOverride(
        CategoryOverride(
          id: 'correction',
          productId: 'custom',
          categoryId: 'corrected',
          lastModified: now,
        ),
      );
      expect((await losses()).categoryCorrection, isTrue);
    });

    test(
      'a lost slot is named, merges in one call and Undo restores all',
      () async {
        await repository.upsertCustomProduct(
          matchCustom(
            'custom',
          ).copyWith(inEvening: true, comment: {'en': 'Keep these notes'}),
        );
        await select(Slot.morning);
        await select(Slot.evening);
        final before = await snapshot();
        final result = await losses();
        expect(result.canMerge, isTrue);
        expect(result.removedSlots, {Slot.evening});
        await service.mergeCustomProduct(
          master: matchContent(count: 3),
          customProductId: 'custom',
          masterProductId: 'master-0',
          confirmRemovedSlots: true,
        );
        await service.undoProductMerge(customProductId: 'custom');
        expect(await snapshot(), before);
      },
    );

    test('a pair with no supported active slot cannot merge', () async {
      await repository.upsertCustomProduct(
        matchCustom('custom').copyWith(inMorning: false, inEvening: true),
      );
      await select(Slot.evening);
      expect((await losses()).canMerge, isFalse);
    });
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
