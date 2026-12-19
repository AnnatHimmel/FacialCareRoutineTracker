import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skincare_tracker/core/l10n/generated/app_localizations.dart';
import 'package:skincare_tracker/core/theme/radiant_dew_theme.dart';
import 'package:skincare_tracker/data/local/database/app_database.dart';
import 'package:skincare_tracker/data/repositories_impl/user_data_repository_impl.dart';
import 'package:skincare_tracker/domain/entities/category.dart';
import 'package:skincare_tracker/domain/entities/master_list_manifest.dart';
import 'package:skincare_tracker/domain/entities/master_product.dart';
import 'package:skincare_tracker/domain/entities/product_merge.dart';
import 'package:skincare_tracker/domain/entities/user_custom_product.dart';
import 'package:skincare_tracker/domain/enums/slot.dart';
import 'package:skincare_tracker/domain/repositories/master_content_repository.dart';
import 'package:skincare_tracker/features/collection/collection_screen.dart';
import 'package:skincare_tracker/features/collection/product_merge_sheet.dart';
import 'package:skincare_tracker/shared/providers/root_providers.dart';

import '../../master_photo_harness.dart';
import 'product_match_transition_test.dart' show mountCard, CardHarness;

Finder _button(CardHarness h, String text) => find.ancestor(
  of: find.descendant(of: h.card, matching: find.text(text)),
  matching: find.byWidgetPredicate((widget) => widget is ButtonStyleButton),
);

Future<void> _flush(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 20));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
  }
}

void main() {
  registerMasterPhotoFixtures(fonts: true);

  for (final locale in ['en', 'he', 'he_MA']) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        '$locale ${scale}x direct card has two accessible 48px answers and comparison details',
        (tester) async {
          final h = await mountCard(tester, locale: locale, scale: scale);
          expect(h.same, findsOneWidget);
          expect(h.review, findsOneWidget);
          expect(
            find.descendant(
              of: h.card,
              matching: find.text(h.l.uc24CardDisclosure),
            ),
            findsOneWidget,
          );
          final same = _button(h, h.l.uc24SameProduct);
          final different = _button(h, h.l.uc24DifferentProduct);
          expect(tester.getSize(same).height, greaterThanOrEqualTo(48));
          expect(tester.getSize(different).height, greaterThanOrEqualTo(48));
          final sameRect = tester.getRect(same);
          final differentRect = tester.getRect(different);
          expect(sameRect.overlaps(differentRect), isFalse);
          final sameLine = (sameRect.top - differentRect.top).abs() < 1;
          double labelWidth(Finder button) => tester
              .renderObject<RenderParagraph>(
                find
                    .descendant(of: button, matching: find.byType(RichText))
                    .first,
              )
              .getMaxIntrinsicWidth(double.infinity);
          final widestLabel = labelWidth(same) > labelWidth(different)
              ? labelWidth(same)
              : labelWidth(different);
          if (!sameLine) {
            // Equal columns need readable labels plus the normal horizontal
            // button padding; Hebrew may need stacking even at normal text.
            final availableWidth = sameRect.width > differentRect.width
                ? sameRect.width
                : differentRect.width;
            expect(
              2 * (widestLabel + 32) + 8,
              greaterThan(availableWidth),
              reason: 'Stack only when two padded labels do not fit',
            );
          }
          expect(tester.takeException(), isNull);
          await h.open(tester);
          expect(find.byType(ProductMergeSheet), findsOneWidget);
          expect(h.service.answers, isEmpty);
          expect(h.service.merged, isEmpty);
        },
      );
    }
  }

  for (final locale in ['en', 'he', 'he_MA']) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('$locale $scale card names align and show both brands', (
        tester,
      ) async {
        final h = await mountCard(tester, locale: locale, scale: scale);
        final own = h.name(1);
        final app = find.descendant(
          of: h.card,
          matching: find.text('App vitamin serum'),
        );
        expect(
          tester.getTopLeft(own).dy,
          closeTo(tester.getTopLeft(app).dy, 0.5),
        );
        expect(
          find.descendant(of: h.card, matching: find.text('Own brand')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: h.card, matching: find.text('App brand')),
          findsOneWidget,
        );
      });
    }
  }

  testWidgets('safe Same merges without sheet and Undo returns only its item', (
    tester,
  ) async {
    final h = await mountCard(tester);
    await tester.tap(h.same);
    await tester.pump();
    await tester.pump();
    expect(h.service.merged, ['custom-0']);
    expect(find.byType(BottomSheet), findsNothing);
    await h.emit(tester);
    await tester.pumpAndSettle();
    expect(h.name(2), findsOneWidget);
    await tester.tap(find.byType(SnackBarAction));
    await tester.pump();
    await tester.pump();
    await h.emit(tester);
    await tester.pumpAndSettle();
    expect(h.service.merged, isEmpty);
    expect(h.name(1), findsOneWidget);
    expect(find.text(h.l.uc24MatchCount(3)), findsOneWidget);
  });

  for (final locale in ['en', 'he', 'he_MA']) {
    testWidgets(
      '$locale one tap on Same merges even with losses, which the card names first',
      (tester) async {
        final h = await mountCard(
          tester,
          locale: locale,
          losses: const ProductMergeLosses(
            canMerge: true,
            removedSlots: {Slot.evening},
            notes: true,
            ownPhoto: true,
            categoryCorrection: true,
          ),
        );
        final onCard = find.descendant(
          of: h.card,
          matching: find.textContaining(
            h.l.uc24CardRemovedSlot(h.l.slotEvening),
          ),
        );
        expect(onCard, findsOneWidget);
        final warning = tester.widget<Text>(onCard).data!;
        for (final item in [
          h.l.uc24LossNotes,
          h.l.uc24LossPhoto,
          h.l.uc24LossCategory,
          h.l.uc24UndoWindow,
        ]) {
          expect(warning, contains(item));
        }
        expect(find.text(h.l.uc24CardDisclosure), findsNothing);

        await tester.tap(h.same);
        await tester.pump();
        await tester.pump();
        expect(h.service.merged, ['custom-0']);
        expect(h.service.confirmedSlots, [true]);
        expect(find.byType(BottomSheet), findsNothing);
        await h.emit(tester);
        await tester.pumpAndSettle();
        expect(h.name(2), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(SnackBar),
            matching: find.textContaining(
              h.l.uc24MergedRemovedSlot(h.l.slotEvening),
            ),
          ),
          findsOneWidget,
        );
        await tester.tap(find.byType(SnackBarAction));
        await tester.pump();
        await tester.pump();
        await h.emit(tester);
        await tester.pumpAndSettle();
        expect(h.service.merged, isEmpty);
        expect(h.name(1), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('the closing card never counts zero duplicates', (tester) async {
    final h = await mountCard(tester);
    h.service.merged.addAll(['custom-1', 'custom-2']);
    await h.emit(tester);
    await tester.pumpAndSettle();
    expect(find.text(h.l.uc24MatchCount(1)), findsOneWidget);
    await tester.tap(h.same);
    await tester.pump();
    await tester.pump();
    await h.emit(tester);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(h.l.uc24MatchCount(0)), findsNothing);
    expect(find.text(h.l.uc24MatchCount(1)), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text(h.l.uc24MatchCount(1)), findsNothing);
  });

  testWidgets('a loss that is only notes does not mention the routine', (
    tester,
  ) async {
    final h = await mountCard(
      tester,
      losses: const ProductMergeLosses(canMerge: true, notes: true),
    );
    expect(
      find.text(
        '${h.l.uc24NotCarriedOver(h.l.uc24LossNotes)} ${h.l.uc24UndoWindow}',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a pair that can no longer merge opens the explanation', (
    tester,
  ) async {
    final h = await mountCard(
      tester,
      losses: const ProductMergeLosses(canMerge: false),
    );
    await tester.tap(h.same);
    await tester.pumpAndSettle();
    expect(find.byType(ProductMergeSheet), findsOneWidget);
    expect(h.service.merged, isEmpty);
    await tester.tap(find.byTooltip(h.l.uc24Close));
    await tester.pumpAndSettle();
    expect(h.service.saveCalls, 0);
  });

  testWidgets(
    'slow save and slow refresh lock both answers against repeated taps',
    (tester) async {
      final h = await mountCard(tester);
      h.service.saveGate = Completer<void>();
      await tester.tap(h.review);
      await tester.pump();
      await tester.tap(h.same, warnIfMissed: false);
      await tester.tap(h.review, warnIfMissed: false);
      await tester.pump(const Duration(seconds: 2));
      expect(h.service.saveCalls, 1);
      expect(h.service.answers, isEmpty);
      h.service.saveGate!.complete();
      await tester.pump();
      await tester.pump();
      await tester.tap(h.same, warnIfMissed: false);
      await tester.tap(h.review, warnIfMissed: false);
      await tester.pump(const Duration(seconds: 2));
      expect(h.service.saveCalls, 1);
      expect(h.service.merged, isEmpty);
      await h.emit(tester);
      await tester.pumpAndSettle();
      await tester.tap(h.review);
      await tester.pump();
      await tester.pump();
      expect(h.service.answers, ['custom-0', 'custom-1']);
    },
  );

  testWidgets('failed save reports on card and unlocks for retry', (
    tester,
  ) async {
    final h = await mountCard(tester);
    h.service.failSave = true;
    await tester.tap(h.review);
    await tester.pumpAndSettle();
    expect(h.service.answers, isEmpty);
    expect(h.name(1), findsOneWidget);
    expect(
      find.descendant(of: h.card, matching: find.text(h.l.uc24OperationFailed)),
      findsOneWidget,
    );
    h.service.failSave = false;
    await tester.tap(h.review);
    await tester.pump();
    await tester.pump();
    expect(h.service.answers, ['custom-0']);
    expect(h.service.saveCalls, 2);
  });

  testWidgets(
    'successive Different answers replace message; Undo affects latest receipt only',
    (tester) async {
      final h = await mountCard(tester);
      for (var i = 0; i < 2; i++) {
        await tester.tap(h.review);
        await tester.pump();
        await tester.pump();
        await h.emit(tester);
        await tester.pumpAndSettle();
      }
      expect(h.service.answers, ['custom-0', 'custom-1']);
      expect(find.byType(SnackBar), findsOneWidget);
      await tester.tap(find.byType(SnackBarAction));
      await tester.pump();
      await tester.pump();
      await h.emit(tester);
      await tester.pumpAndSettle();
      expect(h.service.answers, ['custom-0']);
      expect(h.name(2), findsOneWidget);
      expect(find.text(h.l.uc24MatchCount(2)), findsOneWidget);
    },
  );

  testWidgets(
    'finishing an earlier Undo cannot strand a later saved answer awaiting refresh',
    (tester) async {
      final h = await mountCard(tester);
      await tester.tap(h.review);
      await tester.pump();
      await tester.pump();
      await h.emit(tester);
      await tester.pumpAndSettle();
      expect(h.service.answers, ['custom-0']);
      expect(h.name(2), findsOneWidget);

      final undoGate = Completer<void>();
      h.service.undoGate = undoGate;
      addTearDown(() {
        if (!undoGate.isCompleted) undoGate.complete();
      });
      await tester.tap(find.byType(SnackBarAction));
      await tester.pump();
      await tester.pump();
      expect(h.service.answers, ['custom-0']);

      // The user answers the next item while the earlier Undo is still saving.
      await tester.tap(h.review);
      await tester.pump();
      await tester.pump();
      expect(h.service.answers, ['custom-0', 'custom-1']);
      expect(h.service.saveCalls, 2);
      expect(h.name(2), findsOneWidget);

      // Undo finishes before the deliberately delayed suggestions refresh.
      undoGate.complete();
      await tester.pump();
      await tester.pump();
      expect(h.service.answers, ['custom-1']);
      await h.emit(tester);
      await tester.pumpAndSettle();
      expect(h.name(2), findsNothing);
      expect(h.name(1), findsOneWidget);
      expect(find.text(h.l.uc24MatchCount(2)), findsOneWidget);

      // The restored item is usable, not stranded behind the other answer lock.
      await tester.tap(h.review);
      await tester.pump();
      await tester.pump();
      expect(h.service.answers, ['custom-1', 'custom-0']);
      expect(h.service.saveCalls, 3);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'multiple candidates have Choose and None; None Undo restores group',
    (tester) async {
      final h = await mountCard(tester, candidates: 2);
      expect(h.same, findsNothing);
      expect(h.review, findsNothing);
      expect(
        find.descendant(
          of: h.card,
          matching: find.text(h.l.uc24ChooseMatchingProduct),
        ),
        findsOneWidget,
      );
      final none = find.descendant(
        of: h.card,
        matching: find.text(h.l.uc24NoneMatch),
      );
      await tester.tap(none);
      await tester.pump();
      await tester.pump();
      expect(h.service.answers, ['custom-0']);
      await h.emit(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(SnackBarAction));
      await tester.pump();
      await tester.pump();
      await h.emit(tester);
      await tester.pumpAndSettle();
      expect(h.service.answers, isEmpty);
      expect(h.name(1), findsOneWidget);
      expect(find.text(h.l.uc24MatchCount(3)), findsOneWidget);
    },
  );

  for (final lossy in [false, true]) {
    testWidgets('choosing a candidate merges at once, losses=$lossy', (
      tester,
    ) async {
      final h = await mountCard(
        tester,
        candidates: 2,
        losses: ProductMergeLosses(
          canMerge: true,
          removedSlots: {if (lossy) Slot.evening},
        ),
      );
      await tester.tap(find.text(h.l.uc24ChooseMatchingProduct));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('App vitamin serum'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ProductMergeSheet), findsNothing);
      expect(h.service.merged, ['custom-0']);
      expect(
        find.text(
          lossy
              ? h.l.uc24MergedRemovedSlot(h.l.slotEvening)
              : h.l.uc24MergeSuccess,
        ),
        findsOneWidget,
      );
    });
  }

  testWidgets(
    'closing during slow sheet save keeps card locked until completion and preserves Undo',
    (tester) async {
      final h = await mountCard(tester);
      h.service.saveGate = Completer<void>();
      await h.open(tester, exitMs: 50);
      final different = find.descendant(
        of: find.byType(ProductMergeSheet),
        matching: find.text(h.l.uc24DifferentProduct),
      );
      await tester.ensureVisible(different);
      await tester.tap(different);
      await tester.pump();
      await tester.tap(find.byTooltip(h.l.uc24Close));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.byType(BottomSheet), findsNothing);
      await tester.tap(h.same, warnIfMissed: false);
      await tester.tap(h.review, warnIfMissed: false);
      await tester.pump();
      expect(h.service.saveCalls, 1);
      h.service.saveGate!.complete();
      await tester.pump();
      await tester.pump();
      await h.emit(tester);
      await tester.pumpAndSettle();
      expect(h.service.answers, ['custom-0']);
      expect(h.name(2), findsOneWidget);
      expect(find.byType(SnackBarAction), findsOneWidget);
      await tester.tap(find.byType(SnackBarAction));
      await tester.pump();
      await tester.pump();
      await h.emit(tester);
      await tester.pumpAndSettle();
      expect(h.name(1), findsOneWidget);
    },
  );

  testWidgets(
    'Undo latest answer after refresh errors never resurrects an older answer',
    (tester) async {
      final h = await mountCard(tester);
      for (var i = 0; i < 2; i++) {
        await tester.tap(h.review);
        await tester.pump();
        await tester.pump();
        h.service.suggestions.addError(StateError('refresh failed'));
        await tester.pumpAndSettle();
      }
      expect(h.service.answers, ['custom-0', 'custom-1']);
      expect(h.name(3), findsOneWidget);
      await tester.tap(find.byType(SnackBarAction));
      await tester.pump();
      await tester.pump();
      h.service.suggestions.addError(StateError('refresh still failed'));
      await tester.pumpAndSettle();
      expect(h.service.answers, ['custom-0']);
      expect(h.name(1), findsNothing);
      expect(h.name(2), findsOneWidget);
      expect(find.text(h.l.uc24MatchCount(2)), findsOneWidget);
    },
  );

  for (final locale in ['en', 'he', 'he_MA']) {
    testWidgets(
      '$locale actual 360x800 Shelf keeps its first product row visible',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final db = AppDatabase(NativeDatabase.memory());
        final repo = UserDataRepositoryImpl(db);
        addTearDown(() => tester.runAsync(db.close));
        await tester.runAsync(
          () => repo.upsertCustomProduct(
            UserCustomProduct(
              id: 'custom',
              name: 'Vitamin C Serum',
              brand: 'Example brand',
              categoryId: 'serum',
              inMorning: true,
              inEvening: false,
              isDaily: true,
              lastModified: DateTime(2026, 12, 19),
            ),
          ),
        );
        const content = MasterContent(
          products: [
            MasterProduct(
              id: 'master',
              name: 'Vitamin C Serum',
              brand: 'Example brand',
              categoryId: 'serum',
              isDeprecated: false,
              morningConfig: SlotConfig(order: 1, frequencyRule: DailyRule()),
            ),
          ],
          categories: [Category(id: 'serum', name: 'Serum', order: 1)],
          rules: [],
          manifest: MasterListManifest(
            contentVersion: '1',
            appVersion: '1',
            changelog: [],
          ),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              userDataRepositoryProvider.overrideWithValue(repo),
              masterContentProvider.overrideWith((ref) async => content),
              masterContentRefreshProvider.overrideWithValue(() async {}),
            ],
            child: MaterialApp(
              locale: locale == 'he_MA'
                  ? const Locale('he', 'MA')
                  : Locale(locale),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              theme: RadiantDewTheme.light(),
              home: const Scaffold(
                body: CollectionScreen(),
                bottomNavigationBar: SizedBox(height: 80),
              ),
            ),
          ),
        );
        await _flush(tester);
        final allNames = find.text('Vitamin C Serum');
        final shelfName = allNames
            .evaluate()
            .where(
              (element) =>
                  element.findAncestorWidgetOfExactType<ProductMatchCards>() ==
                  null,
            )
            .toList();
        expect(shelfName, isNotEmpty);
        final row = find.byElementPredicate(
          (e) => identical(e, shelfName.last),
        );
        expect(tester.getRect(row).bottom, lessThan(720));
        final rowGesture = find
            .ancestor(of: row, matching: find.byType(GestureDetector))
            .first;
        final fab = find.byType(FloatingActionButton);
        expect(
          row.hitTestable(),
          findsOneWidget,
          reason:
              'name=${tester.getRect(row)} row=${tester.getRect(rowGesture)} fab=${tester.getRect(fab)} card=${tester.getRect(find.byType(ProductMatchCards))}',
        );
        expect(
          tester.getRect(row).overlaps(tester.getRect(fab)),
          isFalse,
          reason:
              'Name ${tester.getRect(row)} must not overlap FAB ${tester.getRect(fab)}; card=${tester.getRect(find.byType(ProductMatchCards))}',
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await _flush(tester);
      },
    );
  }
}
