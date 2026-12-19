import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skincare_tracker/core/l10n/generated/app_localizations.dart';
import 'package:skincare_tracker/core/theme/radiant_dew_theme.dart';
import 'package:skincare_tracker/domain/entities/category.dart';
import 'package:skincare_tracker/domain/entities/master_list_manifest.dart';
import 'package:skincare_tracker/domain/entities/master_product.dart';
import 'package:skincare_tracker/domain/entities/product_merge.dart';
import 'package:skincare_tracker/domain/entities/user_custom_product.dart';
import 'package:skincare_tracker/domain/repositories/master_content_repository.dart';
import 'package:skincare_tracker/domain/services/routine_service.dart';
import 'package:skincare_tracker/features/collection/product_merge_sheet.dart';
import 'package:skincare_tracker/shared/providers/root_providers.dart';
import 'package:skincare_tracker/shared/widgets/glow_card.dart';

import '../../master_photo_harness.dart';

// Controlled dependencies: answering is independent of suggestions delivery.
// The real card and real modal sheet are always used.
class ControlledCardRoutine implements RoutineService {
  final answers = <String>[];
  final merged = <String>[];
  Completer<void>? saveGate;
  Completer<void>? undoGate;
  bool failSave = false;
  ProductMergeLosses losses = const ProductMergeLosses(canMerge: true);
  final confirmedSlots = <bool>[];
  int saveCalls = 0;
  int candidateCount = 1;
  final suggestions =
      StreamController<List<ProductMatchSuggestion>>.broadcast();
  final products = List.generate(
    3,
    (i) => UserCustomProduct(
      id: 'custom-$i',
      name: 'Custom vitamin ${i + 1}',
      brand: 'Own brand',
      categoryId: 'serum',
      inMorning: true,
      inEvening: false,
      isDaily: true,
      lastModified: DateTime(2026, 12, 19),
    ),
  );
  final master = const MasterProduct(
    id: 'master',
    name: 'App vitamin serum',
    brand: 'App brand',
    categoryId: 'serum',
    isDeprecated: false,
    morningConfig: SlotConfig(order: 1, frequencyRule: DailyRule()),
  );

  List<ProductMatchSuggestion> get waiting => products
      .where((p) => !answers.contains(p.id) && !merged.contains(p.id))
      .expand(
        (p) => List.generate(
          candidateCount,
          (i) => ProductMatchSuggestion(
            p,
            i == 0
                ? master
                : MasterProduct(
                    id: 'master-$i',
                    name: 'App vitamin alternative $i',
                    brand: 'App brand',
                    categoryId: 'serum',
                    isDeprecated: false,
                    morningConfig: const SlotConfig(
                      order: 1,
                      frequencyRule: DailyRule(),
                    ),
                  ),
          ),
        ),
      )
      .toList();

  @override
  Stream<List<ProductMatchSuggestion>> watchMatchSuggestions({
    required MasterContent master,
  }) => suggestions.stream;

  @override
  Future<UserCustomProduct?> getCustomProduct(String id) async =>
      products.singleWhere((p) => p.id == id);

  @override
  Future<ProductMergePreview> previewProductMerge({
    required MasterContent master,
    required String customProductId,
    required String masterProductId,
  }) async => const ProductMergePreview(canMerge: true, removedSlots: {});

  @override
  Future<ProductMergeLosses> productMergeLosses({
    required MasterContent master,
    required String customProductId,
    required String masterProductId,
  }) async => losses;

  @override
  Future<void> mergeCustomProduct({
    required MasterContent master,
    required String customProductId,
    required String masterProductId,
    bool confirmRemovedSlots = false,
    DateTime? now,
  }) async {
    saveCalls++;
    if (saveGate != null) await saveGate!.future;
    if (failSave) throw StateError('Controlled save failure');
    merged.add(customProductId);
    confirmedSlots.add(confirmRemovedSlots);
  }

  @override
  Future<void> undoProductMerge({
    required String customProductId,
    DateTime? now,
  }) async {
    merged.remove(customProductId);
  }

  @override
  Future<ProductMatchAnswerUndo> answerProductMatches({
    required String customProductId,
    required Iterable<String> masterProductIds,
  }) async {
    saveCalls++;
    if (saveGate != null) await saveGate!.future;
    if (failSave) throw StateError('Controlled save failure');
    answers.add(customProductId);
    return ProductMatchAnswerUndo(
      customProductId: customProductId,
      masterProductIds: masterProductIds,
    );
  }

  @override
  Future<void> undoProductMatchAnswer(ProductMatchAnswerUndo receipt) async {
    if (undoGate != null) await undoGate!.future;
    answers.remove(receipt.customProductId);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class CardHarness {
  CardHarness(this.service, this.l);
  final ControlledCardRoutine service;
  final AppLocalizations l;
  Finder get card => find.byType(ProductMatchCards);
  Finder get review =>
      find.descendant(of: card, matching: find.text(l.uc24DifferentProduct));
  Finder get same =>
      find.descendant(of: card, matching: find.text(l.uc24SameProduct));
  Finder get compare => find.descendant(
    of: card,
    matching: find.bySemanticsLabel(l.uc24CompareDetails),
  );
  Finder name(int index) => find.descendant(
    of: card,
    matching: find.textContaining('Custom vitamin $index'),
  );
  Future<void> emit(WidgetTester tester) async {
    service.suggestions.add(service.waiting);
    await tester.pump();
    await tester.pump();
  }

  Future<void> open(WidgetTester tester, {int exitMs = 1000}) async {
    await tester.tap(compare);
    await tester.pumpAndSettle();
    final sheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
    sheet.animationController!.reverseDuration = Duration(milliseconds: exitMs);
  }

  Future<void> answer(WidgetTester tester) async {
    final button = find.descendant(
      of: find.byType(ProductMergeSheet),
      matching: find.text(l.uc24DifferentProduct),
    );
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pump();
    await tester.pump();
    expect(service.answers, ['custom-0']);
  }
}

Future<CardHarness> mountCard(
  WidgetTester tester, {
  String locale = 'en',
  bool reduced = false,
  double scale = 1,
  int candidates = 1,
  bool warmCache = false,
  ProductMergeLosses losses = const ProductMergeLosses(canMerge: true),
}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final service = ControlledCardRoutine()
    ..candidateCount = candidates
    ..losses = losses;
  final cardVisible = ValueNotifier(!warmCache);
  addTearDown(cardVisible.dispose);
  addTearDown(service.suggestions.close);
  final content = MasterContent(
    products: [service.master],
    categories: const [Category(id: 'serum', name: 'Serum', order: 1)],
    rules: const [],
    manifest: const MasterListManifest(
      contentVersion: '1',
      appVersion: '1',
      changelog: [],
    ),
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        routineServiceProvider.overrideWithValue(service),
        masterContentProvider.overrideWith((ref) async => content),
        allProductsProvider.overrideWith(
          (ref) => Stream.value([service.master]),
        ),
      ],
      child: MaterialApp(
        locale: locale == 'he_MA' ? const Locale('he', 'MA') : Locale(locale),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: RadiantDewTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: reduced,
            textScaler: TextScaler.linear(scale),
          ),
          child: child!,
        ),
        home: Consumer(
          builder: (context, ref, _) {
            if (warmCache) ref.watch(productMatchSuggestionsProvider);
            return Scaffold(
              body: SingleChildScrollView(
                child: ValueListenableBuilder<bool>(
                  valueListenable: cardVisible,
                  builder: (_, visible, _) => Column(
                    children: [
                      if (visible) const ProductMatchCards(),
                      const Text('Shelf products below'),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  if (warmCache) {
    service.suggestions.add(service.waiting);
    await tester.pump();
    await tester.pump();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold)),
    );
    expect(container.read(productMatchSuggestionsProvider).hasValue, isTrue);
    cardVisible.value = true;
    await tester.pumpAndSettle();
  }
  final harness = CardHarness(
    service,
    AppLocalizations.of(tester.element(find.byType(ProductMatchCards)))!,
  );
  if (!warmCache) await harness.emit(tester);
  await tester.pumpAndSettle();
  return harness;
}

List<SemanticsNode> cardSemanticsNodes(WidgetTester tester) {
  final result = <SemanticsNode>[];
  void walk(SemanticsNode node) {
    result.add(node);
    node.visitChildren((child) {
      walk(child);
      return true;
    });
  }

  walk(
    tester.binding.renderViews.single.owner!.semanticsOwner!.rootSemanticsNode!,
  );
  return result;
}

void main() {
  registerMasterPhotoFixtures(fonts: true);

  for (final locale in ['en', 'he', 'he_MA']) {
    testWidgets(
      '$locale count is a separate live heading, details remain readable',
      (tester) async {
        final h = await mountCard(tester, locale: locale);
        final title = tester.getSemantics(find.text(h.l.uc24MatchCount(3)));
        expect(title.label, h.l.uc24MatchCount(3));
        expect(title.flagsCollection.isHeader, isTrue);
        expect(title.flagsCollection.isLiveRegion, isTrue);
        expect(title.flagsCollection.isImage, isFalse);
        final live = cardSemanticsNodes(
          tester,
        ).where((n) => n.flagsCollection.isLiveRegion);
        expect(live, hasLength(1));
        expect(
          cardSemanticsNodes(tester).any(
            (n) =>
                n.label.contains('Custom vitamin 1') &&
                !n.flagsCollection.isLiveRegion,
          ),
          isTrue,
        );
      },
    );
  }

  testWidgets('fresh suggestions wait until slow sheet has completely left', (
    tester,
  ) async {
    final h = await mountCard(tester);
    await h.open(tester);
    await h.answer(tester);
    await h.emit(tester);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(
      h.name(1),
      findsOneWidget,
      reason: 'The outgoing item remains until the route exit is complete',
    );
    expect(h.name(2), findsNothing);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(h.name(2), findsOneWidget);
  });

  testWidgets(
    'slow refresh cannot reopen answered item after fast sheet exit',
    (tester) async {
      final h = await mountCard(tester);
      await h.open(tester, exitMs: 50);
      await h.answer(tester);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.byType(BottomSheet), findsNothing);
      await tester.tap(h.review, warnIfMissed: false);
      await tester.tap(h.same, warnIfMissed: false);
      await tester.tap(h.compare, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        find.byType(BottomSheet),
        findsNothing,
        reason: 'A stale suggestion cannot be reviewed or merged again',
      );
      expect(h.service.answers, ['custom-0']);
      await h.emit(tester);
      await tester.pumpAndSettle();
      await h.open(tester);
      expect(
        tester
            .widget<ProductMergeSheet>(find.byType(ProductMergeSheet))
            .customProductId,
        'custom-1',
      );
    },
  );

  testWidgets('closing without answer is immediately reusable after exit', (
    tester,
  ) async {
    final h = await mountCard(tester);
    await h.open(tester, exitMs: 50);
    await tester.tap(find.byTooltip(h.l.uc24Close));
    await tester.pumpAndSettle();
    expect(h.service.answers, isEmpty);
    await h.open(tester);
    expect(
      tester
          .widget<ProductMergeSheet>(find.byType(ProductMergeSheet))
          .customProductId,
      'custom-0',
    );
  });

  testWidgets('refresh failure cannot trap the card on an answered item', (
    tester,
  ) async {
    final h = await mountCard(tester);
    await h.open(tester, exitMs: 50);
    await h.answer(tester);
    h.service.suggestions.addError(StateError('controlled refresh failure'));
    await tester.pumpAndSettle();
    expect(h.name(1), findsNothing);
    expect(
      h.name(2),
      findsOneWidget,
      reason: 'Known unanswered items remain usable when refresh fails',
    );
    await h.open(tester);
    expect(
      tester
          .widget<ProductMergeSheet>(find.byType(ProductMergeSheet))
          .customProductId,
      'custom-1',
    );
  });

  for (final locale in ['en', 'he']) {
    testWidgets(
      '$locale only details move; frame, heading, action persist and outgoing semantics disappear',
      (tester) async {
        final h = await mountCard(tester, locale: locale);
        final frame = tester.element(
          find.descendant(of: h.card, matching: find.byType(GlowCard)).first,
        );
        final title = tester.element(find.text(h.l.uc24MatchCount(3)));
        final action = tester.element(h.review);
        final anchor = tester.getTopLeft(find.text('Shelf products below'));
        final oldX = tester.getTopLeft(h.name(1)).dx;
        await h.open(tester, exitMs: 50);
        await h.answer(tester);
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump();
        await h.emit(tester);
        await tester.pump(const Duration(milliseconds: 60));
        expect(
          h.name(1),
          findsOneWidget,
          reason:
              'Old details visibly leave instead of disappearing in one frame',
        );
        expect(h.name(2), findsOneWidget);
        expect(
          identical(
            frame,
            tester.element(
              find
                  .descendant(of: h.card, matching: find.byType(GlowCard))
                  .first,
            ),
          ),
          isTrue,
        );
        expect(
          identical(title, tester.element(find.text(h.l.uc24MatchCount(2)))),
          isTrue,
        );
        expect(identical(action, tester.element(h.review)), isTrue);
        expect(tester.getTopLeft(find.text('Shelf products below')), anchor);
        final outgoingX = tester.getTopLeft(h.name(1)).dx;
        expect(outgoingX, locale == 'en' ? lessThan(oldX) : greaterThan(oldX));
        expect(
          cardSemanticsNodes(
            tester,
          ).any((n) => n.label.contains('Custom vitamin 1')),
          isFalse,
        );
        await tester.pumpAndSettle();
        expect(h.name(1), findsNothing);
        expect(h.name(2), findsOneWidget);
      },
    );
  }

  testWidgets(
    'reduced motion changes details directly without outgoing content',
    (tester) async {
      final h = await mountCard(tester, reduced: true);
      await h.open(tester, exitMs: 50);
      await h.answer(tester);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      await h.emit(tester);
      expect(h.name(1), findsNothing);
      expect(h.name(2), findsOneWidget);
      final position = tester.getTopLeft(h.name(2));
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.getTopLeft(h.name(2)), position);
      expect(h.name(1), findsNothing);
      await tester.pump(const Duration(milliseconds: 150));
      expect(tester.getTopLeft(h.name(2)), position);
    },
  );
  testWidgets('already cached suggestions populate a newly mounted card', (
    tester,
  ) async {
    final h = await mountCard(tester, warmCache: true);
    expect(h.name(1), findsOneWidget);
    expect(find.text(h.l.uc24MatchCount(3)), findsOneWidget);
    expect(h.same, findsOneWidget);
  });

  testWidgets(
    'removal arriving during details motion reconciles after it finishes',
    (tester) async {
      final h = await mountCard(tester);
      await tester.tap(h.review);
      await tester.pump();
      await tester.pump();
      await h.emit(tester);
      await tester.pump(const Duration(milliseconds: 60));
      h.service.products.removeWhere((p) => p.id == 'custom-1');
      await h.emit(tester);
      await tester.pumpAndSettle();
      expect(h.name(2), findsNothing);
      expect(h.name(3), findsOneWidget);
      expect(find.text(h.l.uc24MatchCount(1)), findsOneWidget);
    },
  );

  testWidgets('Undo arriving during details motion is not dropped', (
    tester,
  ) async {
    final h = await mountCard(tester);
    await tester.tap(h.review);
    await tester.pump();
    await tester.pump();
    // The slow refresh holds the card while the message enters.
    await tester.pump(const Duration(milliseconds: 300));
    await h.emit(tester);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(find.byType(SnackBarAction));
    await tester.pump();
    await tester.pump();
    await h.emit(tester);
    await tester.pumpAndSettle();
    expect(h.name(1), findsOneWidget);
    expect(find.text(h.l.uc24MatchCount(3)), findsOneWidget);
  });

  testWidgets(
    'different detail heights preserve the action and frame during motion',
    (tester) async {
      final h = await mountCard(tester);
      h.service.products[1] = UserCustomProduct(
        id: 'custom-1',
        name:
            'Custom vitamin 2 with a significantly longer multi-line product name',
        brand: 'Own brand',
        categoryId: 'serum',
        inMorning: true,
        inEvening: false,
        isDaily: true,
        lastModified: DateTime(2026, 12, 19),
      );
      await h.emit(tester);
      await tester.pumpAndSettle();
      final actionY = tester.getTopLeft(h.same).dy;
      final anchorY = tester.getTopLeft(find.text('Shelf products below')).dy;
      final frame = find
          .descendant(of: h.card, matching: find.byType(GlowCard))
          .first;
      final frameRect = tester.getRect(frame);
      await tester.tap(h.review);
      await tester.pump();
      await tester.pump();
      await h.emit(tester);
      for (final delta in [0, 60, 80, 60]) {
        await tester.pump(Duration(milliseconds: delta));
        expect(tester.getTopLeft(h.same).dy, closeTo(actionY, 0.5));
        expect(
          tester.getTopLeft(find.text('Shelf products below')).dy,
          closeTo(anchorY, 0.5),
        );
        expect(tester.getRect(frame), frameRect);
      }
      await tester.pumpAndSettle();
    },
  );
}
