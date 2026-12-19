import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skincare_tracker/core/l10n/generated/app_localizations.dart';
import 'package:skincare_tracker/core/theme/radiant_dew_theme.dart';
import 'package:skincare_tracker/data/local/database/app_database.dart';
import 'package:skincare_tracker/data/repositories_impl/user_data_repository_impl.dart';
import 'package:skincare_tracker/domain/entities/category.dart';
import 'package:skincare_tracker/domain/entities/product_merge.dart';
import 'package:skincare_tracker/domain/entities/master_list_manifest.dart';
import 'package:skincare_tracker/domain/entities/master_product.dart';
import 'package:skincare_tracker/domain/entities/user_custom_product.dart';
import 'package:skincare_tracker/domain/repositories/master_content_repository.dart';
import 'package:skincare_tracker/domain/services/routine_service.dart';
import 'package:skincare_tracker/features/collection/collection_screen.dart';
import 'package:skincare_tracker/features/collection/product_merge_sheet.dart';
import 'package:skincare_tracker/features/collection/product_detail_screen.dart';
import 'package:skincare_tracker/shared/providers/root_providers.dart';

import '../../master_photo_harness.dart';

final _fixtureCleanup = Expando<Future<void> Function()>();

class _AnswerGate {
  final started = Completer<void>();
  final release = Completer<void>();
}

// Delays only the first real write, so dismissal happens deterministically
// during an in-flight operation rather than depending on database timing.
class _DelayedAnswerService extends RoutineService {
  _DelayedAnswerService(super.repository, this.gate);
  final _AnswerGate gate;
  var _first = true;

  @override
  Future<ProductMatchAnswerUndo> answerProductMatches({
    required String customProductId,
    required Iterable<String> masterProductIds,
  }) async {
    if (_first) {
      _first = false;
      gate.started.complete();
      await gate.release.future;
    }
    return super.answerProductMatches(
      customProductId: customProductId,
      masterProductIds: masterProductIds,
    );
  }
}

MasterContent _content(int count) => MasterContent(
  products: List.generate(
    count,
    (index) => MasterProduct(
      id: 'master-$index',
      name: 'Vitamin C Serum',
      brand: 'App brand $index',
      categoryId: 'serum',
      isDeprecated: false,
      morningConfig: const SlotConfig(order: 1, frequencyRule: DailyRule()),
    ),
  ),
  categories: const [Category(id: 'serum', name: 'Serum', order: 1)],
  rules: const [],
  manifest: const MasterListManifest(
    contentVersion: 'test',
    appVersion: 'test',
    changelog: [],
  ),
);

Future<void> _flush(WidgetTester tester, [int count = 20]) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 20));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
}

Future<void> _until(WidgetTester tester, bool Function() ready) async {
  for (var attempt = 0; attempt < 150 && !ready(); attempt++) {
    await _flush(tester, 1);
  }
  expect(
    ready(),
    isTrue,
    reason: 'Visible answer result completes within bounded pumps',
  );
}

Future<UserDataRepositoryImpl> _mount(
  WidgetTester tester, {
  String locale = 'en',
  double scale = 1,
  int customCount = 1,
  int masterCount = 1,
  bool deprecated = false,
  bool different = false,
  bool routed = false,
  bool reducedMotion = false,
  _AnswerGate? answerGate,
}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final db = AppDatabase(NativeDatabase.memory());
  final repo = UserDataRepositoryImpl(db);
  Future<void>? closing;
  Future<void> closeDatabase() => closing ??= db.close();
  _fixtureCleanup[tester] = closeDatabase;
  addTearDown(() => tester.runAsync(closeDatabase));
  final content = _content(masterCount);
  await tester.runAsync(() async {
    for (var index = 0; index < customCount; index++) {
      await repo.upsertCustomProduct(
        UserCustomProduct(
          id: 'custom-$index',
          name: 'Vitamin C Serum ${index + 1} ml',
          categoryId: 'serum',
          inMorning: true,
          inEvening: false,
          isDaily: true,
          isDeprecated: deprecated,
          lastModified: DateTime(2026, 12, 19),
        ),
      );
      if (different) {
        for (final master in content.products) {
          await RoutineService(repo).answerProductMatch(
            customProductId: 'custom-$index',
            masterProductId: master.id,
          );
        }
      }
    }
  });
  Widget builder(BuildContext context, Widget? child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(scale),
      disableAnimations: reducedMotion,
    ),
    child: child!,
  );
  final router = routed
      ? GoRouter(
          initialLocation: '/collection',
          routes: [
            ShellRoute(
              builder: (context, state, child) => Scaffold(
                body: child,
                bottomNavigationBar: NavigationBar(
                  selectedIndex: state.uri.path == '/other' ? 1 : 0,
                  onDestinationSelected: (index) =>
                      context.go(index == 0 ? '/collection' : '/other'),
                  destinations: const [
                    NavigationDestination(
                      icon: Icon(Icons.inventory_2),
                      label: 'Shelf',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.settings),
                      label: 'Other tab',
                    ),
                  ],
                ),
              ),
              routes: [
                GoRoute(
                  path: '/collection',
                  builder: (_, _) => const CollectionScreen(),
                ),
                GoRoute(
                  path: '/collection/:productId',
                  builder: (_, state) => ProductDetailScreen(
                    productId: state.pathParameters['productId']!,
                  ),
                ),
                GoRoute(
                  path: '/other',
                  builder: (_, _) => const Center(child: Text('Other screen')),
                ),
              ],
            ),
          ],
        )
      : null;
  if (router != null) addTearDown(router.dispose);
  final localeValue = locale == 'he_MA'
      ? const Locale('he', 'MA')
      : Locale(locale);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        userDataRepositoryProvider.overrideWithValue(repo),
        if (answerGate != null)
          routineServiceProvider.overrideWithValue(
            _DelayedAnswerService(repo, answerGate),
          ),
        masterContentProvider.overrideWith((ref) async => content),
        masterContentRefreshProvider.overrideWithValue(() async {}),
      ],
      child: router != null
          ? MaterialApp.router(
              routerConfig: router,
              locale: localeValue,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              theme: RadiantDewTheme.light(),
              builder: builder,
            )
          : MaterialApp(
              locale: localeValue,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              theme: RadiantDewTheme.light(),
              builder: builder,
              home: const CollectionScreen(),
            ),
    ),
  );
  await _flush(tester);
  return repo;
}

AppLocalizations _l(WidgetTester tester) =>
    AppLocalizations.of(tester.element(find.byType(CollectionScreen)))!;

Future<void> _openReview(WidgetTester tester) async {
  final details = find.bySemanticsLabel(_l(tester).uc24CompareDetails);
  final review = details.evaluate().isNotEmpty
      ? details
      : find.descendant(
          of: find.byType(ProductMatchCards),
          matching: find.text(_l(tester).uc24ChooseMatchingProduct),
        );
  expect(
    review,
    findsOneWidget,
    reason: 'Only the current item has a review action',
  );
  if (review.hitTestable().evaluate().isEmpty) {
    await tester.ensureVisible(review);
  }
  await tester.tap(review);
  await _flush(tester);
}

String _visibleCustom(WidgetTester tester) => tester
    .widgetList<Text>(
      find.descendant(
        of: find.byType(ProductMatchCards),
        matching: find.byType(Text),
      ),
    )
    .map((text) => text.data ?? '')
    .firstWhere((text) => text.contains(' ml'));

Future<List<dynamic>> _answers(
  WidgetTester tester,
  UserDataRepositoryImpl repo,
) async {
  List<dynamic>? answers;
  Object? failure;
  Future<void> capture() async {
    try {
      answers =
          (await repo.exportAllData()).toJson()['productMatchDecisions']
              as List<dynamic>;
    } catch (error) {
      failure = error;
    }
  }

  // Keep pumping the widget clock while an export waits behind a UI-originated
  // write. Blocking inside runAsync would starve that write's fake-clock work.
  await tester.runAsync(() async {
    unawaited(capture());
  });
  for (
    var attempt = 0;
    attempt < 100 && answers == null && failure == null;
    attempt++
  ) {
    await _flush(tester, 1);
  }
  expect(failure, isNull);
  expect(
    answers,
    isNotNull,
    reason: 'The database snapshot completes within bounded pumps',
  );
  return answers!;
}

Future<void> _dispose(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await _flush(tester, 2);
  final cleanup = _fixtureCleanup[tester];
  if (cleanup != null) {
    var closed = false;
    Object? failure;
    Future<void> close() async {
      try {
        await cleanup();
        closed = true;
      } catch (error) {
        failure = error;
      }
    }

    await tester.runAsync(() async {
      unawaited(close());
    });
    for (
      var attempt = 0;
      attempt < 100 && !closed && failure == null;
      attempt++
    ) {
      await _flush(tester, 1);
    }
    expect(failure, isNull);
    expect(
      closed,
      isTrue,
      reason: 'Fixture database closes before widget-test timer invariants',
    );
    _fixtureCleanup[tester] = null;
  }
  // The final real-zone turn can enqueue Drift's zero-delay stream cleanup.
  // Drain that fake-clock timer before test invariants inspect pending timers.
  await tester.pump();
}

void main() {
  registerMasterPhotoFixtures(fonts: true);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final locale in ['en', 'he', 'he_MA']) {
    for (final candidates in [1, 2]) {
      for (final exit in ['close', 'barrier', 'back', 'swipe']) {
        testWidgets(
          '$locale $candidates candidate review dismisses by $exit without an answer or reordering',
          (tester) async {
            final repo = await _mount(
              tester,
              locale: locale,
              masterCount: candidates,
              customCount: 3,
            );
            final before = await _answers(tester, repo);
            final current = _visibleCustom(tester);
            await _openReview(tester);
            expect(find.text('Not now'), findsNothing);
            if (exit == 'close') {
              final close = find.byTooltip(_l(tester).uc24Close).last;
              expect(close.hitTestable(), findsOneWidget);
              expect(tester.getSize(close).width, greaterThanOrEqualTo(48));
              expect(tester.getSize(close).height, greaterThanOrEqualTo(48));
              await tester.tap(close);
            } else if (exit == 'barrier') {
              await tester.tapAt(const Offset(4, 4));
            } else if (exit == 'back') {
              await tester.binding.handlePopRoute();
            } else {
              final top = tester.getTopLeft(find.byType(BottomSheet).last);
              await tester.dragFrom(
                top + const Offset(180, 15),
                const Offset(0, 650),
              );
            }
            await _flush(tester);
            expect(find.byType(BottomSheet), findsNothing);
            expect(await _answers(tester, repo), before);
            expect(_visibleCustom(tester), current);
            expect(tester.takeException(), isNull);
            await _dispose(tester);
          },
        );
      }
    }
  }

  testWidgets(
    'pause and resume leave comparison usable with the same pending item',
    (tester) async {
      final repo = await _mount(tester, customCount: 3);
      final current = _visibleCustom(tester);
      final before = await _answers(tester, repo);
      await _openReview(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await _flush(tester);
      expect(find.byType(ProductMergeSheet), findsOneWidget);
      expect(await _answers(tester, repo), before);
      await tester.tap(find.byTooltip(_l(tester).uc24Close).last);
      await _flush(tester);
      expect(_visibleCustom(tester), current);
      expect(await _answers(tester, repo), before);
      expect(tester.takeException(), isNull);
      await _dispose(tester);
    },
  );

  for (final candidates in [1, 2]) {
    testWidgets(
      'tab navigation dismisses $candidates candidate review without an answer',
      (tester) async {
        final repo = await _mount(
          tester,
          masterCount: candidates,
          routed: true,
        );
        final before = await _answers(tester, repo);
        await _openReview(tester);
        final tab = find.text('Other tab');
        expect(tab.hitTestable(), findsOneWidget);
        await tester.tap(tab);
        await _flush(tester);
        expect(find.text('Other screen'), findsOneWidget);
        expect(find.byType(BottomSheet), findsNothing);
        expect(await _answers(tester, repo), before);
        expect(tester.takeException(), isNull);
        await _dispose(tester);
      },
    );
  }

  for (final locale in ['en', 'he']) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        '$locale queue at 360px ${scale}x shows one detailed item and counts custom products',
        (tester) async {
          await _mount(
            tester,
            locale: locale,
            scale: scale,
            customCount: 3,
            masterCount: 2,
          );
          final card = find.byType(ProductMatchCards);
          expect(card, findsOneWidget);
          expect(
            find.descendant(
              of: card,
              matching: find.text(_l(tester).uc24ChooseMatchingProduct),
            ),
            findsOneWidget,
          );
          expect(find.text(_l(tester).uc24MatchCount(3)), findsOneWidget);
          final names = tester
              .widgetList<Text>(
                find.descendant(of: card, matching: find.byType(Text)),
              )
              .where((text) => (text.data ?? '').contains(' ml'));
          expect(names, hasLength(1));
          expect(tester.takeException(), isNull);
          await _dispose(tester);
        },
      );
    }
  }

  for (final reducedMotion in [false, true]) {
    testWidgets(
      'three queued products resolve sequentially; Same and Undo stay on Shelf; reduced motion=$reducedMotion',
      (tester) async {
        final repo = await _mount(
          tester,
          customCount: 3,
          routed: true,
          reducedMotion: reducedMotion,
        );
        // Motion geometry and reduced-motion behavior are exercised by the
        // direct-card transition tests; this sequence checks visible outcomes
        // and stable Shelf position without requiring an AnimatedSwitcher.
        final answeredNames = <String>[];
        for (var remaining = 3; remaining > 1; remaining--) {
          expect(
            find.text(_l(tester).uc24MatchCount(remaining)),
            findsOneWidget,
          );
          answeredNames.add(_visibleCustom(tester));
          final belowCard = find.text(_l(tester).weekGlanceTitle);
          final belowBefore = tester.getTopLeft(belowCard).dy;
          await _openReview(tester);
          final different = find.descendant(
            of: find.byType(BottomSheet).last,
            matching: find.text(_l(tester).uc24DifferentProduct),
          );
          await tester.ensureVisible(different);
          await tester.tap(different);
          await _until(
            tester,
            () =>
                find.byType(BottomSheet).evaluate().isEmpty &&
                !answeredNames.contains(_visibleCustom(tester)),
          );
          expect(answeredNames, isNot(contains(_visibleCustom(tester))));
          expect(
            tester.getTopLeft(belowCard).dy,
            closeTo(belowBefore, 1),
            reason:
                'Equal-height queued cards must not jump the Shelf content below them',
          );
          expect(find.byType(ProductDetailScreen), findsNothing);
        }
        expect(await _answers(tester, repo), hasLength(2));
        await _openReview(tester);
        final same = find.descendant(
          of: find.byType(BottomSheet).last,
          matching: find.widgetWithText(
            FilledButton,
            _l(tester).uc24SameProduct,
          ),
        );
        await tester.ensureVisible(same);
        await tester.tap(same);
        await _flush(tester, 35);
        expect(find.byType(CollectionScreen), findsOneWidget);
        expect(find.byType(ProductDetailScreen), findsNothing);
        expect(find.byType(BottomSheet), findsNothing);
        expect(find.text(_l(tester).uc24MatchCount(1)), findsNothing);
        final undo = find.descendant(
          of: find.byType(SnackBar),
          matching: find.text(_l(tester).uc24UndoMerge),
        );
        await tester.tap(undo);
        await _flush(tester, 35);
        expect(find.byType(ProductDetailScreen), findsNothing);
        expect(find.text(_l(tester).uc24MatchCount(1)), findsOneWidget);
        expect(await _answers(tester, repo), hasLength(2));
        expect(tester.takeException(), isNull);
        await _dispose(tester);
      },
    );
  }

  testWidgets(
    'rapid repeated Different tap answers only the captured current product',
    (tester) async {
      final repo = await _mount(tester, customCount: 3);
      await _openReview(tester);
      final different = find.descendant(
        of: find.byType(BottomSheet).last,
        matching: find.text(_l(tester).uc24DifferentProduct),
      );
      await tester.ensureVisible(different);
      await tester.tap(different);
      await tester.tap(different, warnIfMissed: false);
      await _flush(tester);
      expect(await _answers(tester, repo), hasLength(1));
      await _until(
        tester,
        () => find.text(_l(tester).uc24MatchCount(2)).evaluate().isNotEmpty,
      );
      expect(find.text(_l(tester).uc24MatchCount(2)), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _dispose(tester);
    },
  );

  testWidgets(
    'None of these resolves one queued product with all its candidates',
    (tester) async {
      final repo = await _mount(tester, customCount: 3, masterCount: 2);
      await _openReview(tester);
      final none = find.descendant(
        of: find.byType(BottomSheet).last,
        matching: find.text(_l(tester).uc24NoneMatch),
      );
      await tester.ensureVisible(none);
      await tester.tap(none);
      await _flush(tester);
      expect(await _answers(tester, repo), hasLength(2));
      await _flush(tester);
      expect(find.text(_l(tester).uc24MatchCount(2)), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _dispose(tester);
    },
  );

  testWidgets(
    'None of these finishes every captured answer after closing during the first write',
    (tester) async {
      final gate = _AnswerGate();
      addTearDown(() {
        if (!gate.release.isCompleted) gate.release.complete();
      });
      final repo = await _mount(
        tester,
        customCount: 2,
        masterCount: 3,
        answerGate: gate,
      );
      await _openReview(tester);
      final none = find.descendant(
        of: find.byType(BottomSheet).last,
        matching: find.text(_l(tester).uc24NoneMatch),
      );
      await tester.ensureVisible(none);
      await tester.tap(none);
      await tester.pump();
      expect(gate.started.isCompleted, isTrue);
      final close = find.byTooltip(_l(tester).uc24Close).last;
      expect(close.hitTestable(), findsOneWidget);
      await tester.tap(close);
      await _flush(tester);
      expect(find.byType(BottomSheet), findsNothing);
      gate.release.complete();
      await _flush(tester, 35);
      expect(await _answers(tester, repo), hasLength(3));
      expect(find.text(_l(tester).uc24MatchCount(1)), findsOneWidget);
      expect(
        tester.takeException(),
        isNull,
        reason:
            'An accepted answer finishes without accessing a disposed widget ref',
      );
      await _dispose(tester);
    },
  );

  testWidgets(
    'Same reached through the candidate chooser keeps Shelf and supports Undo',
    (tester) async {
      final repo = await _mount(tester, masterCount: 2, routed: true);
      final l = _l(tester);
      await _openReview(tester);
      await tester.tap(find.text('App brand 0'));
      // This fixture has no personal data or lost slots: choosing the
      // candidate answers Same directly, without an unnecessary comparison.
      await _flush(tester, 35);
      expect(find.byType(ProductMergeSheet), findsNothing);
      expect(find.byType(CollectionScreen), findsOneWidget);
      expect(find.byType(ProductDetailScreen), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
      final undo = find.descendant(
        of: find.byType(SnackBar),
        matching: find.text(_l(tester).uc24UndoMerge),
      );
      await _until(tester, () => undo.hitTestable().evaluate().isNotEmpty);
      await tester.tap(undo);
      await _flush(tester, 35);
      expect(find.byType(CollectionScreen), findsOneWidget);
      expect(find.byType(ProductDetailScreen), findsNothing);
      expect(find.text(l.uc24MatchCount(1)), findsOneWidget);
      expect(await _answers(tester, repo), isEmpty);
      expect(tester.takeException(), isNull);
      await _dispose(tester);
    },
  );

  testWidgets(
    'removing the visible custom product advances the queue without an answer',
    (tester) async {
      final repo = await _mount(tester, customCount: 3);
      final current = _visibleCustom(tester);
      final products = (await tester.runAsync(
        () => repo.watchCustomProducts().first,
      ))!;
      final product = products.singleWhere(
        (product) => current.contains(product.name),
      );
      await tester.runAsync(
        () => RoutineService(repo).deleteCustomProduct(product.id),
      );
      await _until(tester, () => _visibleCustom(tester) != current);
      expect(_visibleCustom(tester), isNot(current));
      expect(find.text(_l(tester).uc24MatchCount(2)), findsOneWidget);
      expect(await _answers(tester, repo), isEmpty);
      expect(tester.takeException(), isNull);
      await _dispose(tester);
    },
  );
}
