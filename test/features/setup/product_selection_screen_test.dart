import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:skincare_tracker/core/l10n/generated/app_localizations.dart';
import 'package:skincare_tracker/shared/widgets/glass_bottom_nav.dart';
import 'package:skincare_tracker/domain/entities/category.dart';
import 'package:skincare_tracker/domain/entities/day_record.dart';
import 'package:skincare_tracker/domain/entities/incompatibility_rule.dart';
import 'package:skincare_tracker/domain/entities/master_list_manifest.dart';
import 'package:skincare_tracker/domain/entities/master_product.dart';
import 'package:skincare_tracker/domain/entities/muted_conflict.dart';
import 'package:skincare_tracker/domain/entities/order_override.dart';
import 'package:skincare_tracker/domain/entities/product_selection.dart';
import 'package:skincare_tracker/domain/entities/skin_log_entry.dart';
import 'package:skincare_tracker/domain/entities/collection_item.dart';
import 'package:skincare_tracker/domain/entities/user_custom_product.dart';
import 'package:skincare_tracker/domain/entities/user_data_export.dart';
import 'package:skincare_tracker/domain/entities/weekday_schedule.dart';
import 'package:skincare_tracker/domain/enums/rule_scope.dart';
import 'package:skincare_tracker/domain/enums/slot.dart';
import 'package:skincare_tracker/domain/repositories/master_content_repository.dart';
import 'package:skincare_tracker/domain/entities/category_override.dart';
import 'package:skincare_tracker/domain/repositories/user_data_repository.dart';
import 'package:skincare_tracker/features/setup/add_custom_product_sheet.dart';
import 'package:skincare_tracker/features/setup/product_selection_screen.dart';
import 'package:skincare_tracker/shared/providers/root_providers.dart';

// ── Fakes ─────────────────────────────────────────────────────────────────────

class _FakeMCR implements MasterContentRepository {
  final MasterContent content;
  _FakeMCR(this.content);
  @override
  Future<MasterContent> load() async => content;
}

class _FakeUDR implements UserDataRepository {
  bool upsertCalled = false;
  ProductSelection? lastUpserted;

  @override
  Stream<List<ProductSelection>> watchSelections(Slot slot) =>
      Stream.value([]);

  @override
  Stream<List<MutedConflict>> watchMutedConflicts() => Stream.value([]);

  @override
  Future<void> upsertSelection(ProductSelection s) async {
    upsertCalled = true;
    lastUpserted = s;
  }

  @override Future<void> muteConflict(MutedConflict m) async {}
  @override Future<void> unmuteConflict(String ruleId) async {}

  @override Stream<List<UserCustomProduct>> watchCustomProducts() =>
      Stream.value([]);
  @override Future<void> upsertCustomProduct(UserCustomProduct p) async {}
  @override Future<void> deleteCustomProduct(String id) async {}
  @override Stream<List<CollectionItem>> watchCollectionItems() => throw UnimplementedError();
  @override Future<void> upsertCollectionItem(CollectionItem item) => throw UnimplementedError();
  @override Future<void> deleteCollectionItem(String id) => throw UnimplementedError();

  @override Stream<WeekdaySchedule?> watchSchedule(String p, Slot s) =>
      throw UnimplementedError();
  @override Stream<List<WeekdaySchedule>> watchAllSchedules() =>
      throw UnimplementedError();
  @override Future<void> upsertSchedule(WeekdaySchedule s) =>
      throw UnimplementedError();
  @override Stream<OrderOverride?> watchOrderOverride(Slot s) =>
      Stream.value(null);
  @override Future<void> upsertOrderOverride(OrderOverride o) async {}
  @override Future<void> deleteOrderOverride(Slot s) async {}

  @override
  Stream<List<OrderOverride>> watchPerDayOrderOverrides(Slot slot) => Stream.value([]);
  @override
  Future<OrderOverride?> getEffectiveOrderOverride(Slot slot, int weekday) async => null;
  @override
  Future<void> deletePerDayOrderOverride(Slot slot, int weekday) async {}
  @override Stream<DayRecord?> watchDayRecord(String d, Slot s) =>
      throw UnimplementedError();
  @override Future<DayRecord> snapshotAndGetDayRecord(
          String d, Slot s, List<String> ids, String v) =>
      throw UnimplementedError();
  @override Future<void> updateDayRecord(DayRecord r) =>
      throw UnimplementedError();
  @override Stream<List<DayRecord>> watchDayRecordsForMonth(String ym) =>
      throw UnimplementedError();
  @override Stream<List<DayRecord>> watchAllDayRecords() =>
      throw UnimplementedError();
  @override Stream<SkinLogEntry?> watchSkinLog(String d) =>
      throw UnimplementedError();
  @override Future<void> upsertSkinLog(SkinLogEntry e) =>
      throw UnimplementedError();
  @override Stream<List<SkinLogEntry>> watchAllSkinLogs() =>
      throw UnimplementedError();
  @override Future<UserDataExport> exportAllData() =>
      throw UnimplementedError();
  @override Future<void> replaceAllData(UserDataExport e) =>
      throw UnimplementedError();
  @override Future<void> clearRoutineData() async {}
  @override Stream<List<CategoryOverride>> watchCategoryOverrides() => Stream.value([]);
  @override Future<void> upsertCategoryOverride(CategoryOverride o) async {}
  @override Future<void> deleteCategoryOverride(String productId) async {}
}

// Fake that pre-loads specific selections and captures all upsert calls.
class _CapturingUDR implements UserDataRepository {
  final Map<Slot, List<ProductSelection>> _initial;
  final List<ProductSelection> captured = [];

  _CapturingUDR(this._initial);

  @override
  Stream<List<ProductSelection>> watchSelections(Slot slot) =>
      Stream.value(_initial[slot] ?? []);

  @override
  Stream<List<MutedConflict>> watchMutedConflicts() => Stream.value([]);

  @override
  Future<void> upsertSelection(ProductSelection s) async => captured.add(s);

  @override Future<void> muteConflict(MutedConflict m) async {}
  @override Future<void> unmuteConflict(String ruleId) async {}

  @override Stream<List<UserCustomProduct>> watchCustomProducts() =>
      Stream.value([]);
  @override Future<void> upsertCustomProduct(UserCustomProduct p) async {}
  @override Future<void> deleteCustomProduct(String id) async {}
  @override Stream<List<CollectionItem>> watchCollectionItems() => throw UnimplementedError();
  @override Future<void> upsertCollectionItem(CollectionItem item) => throw UnimplementedError();
  @override Future<void> deleteCollectionItem(String id) => throw UnimplementedError();

  @override Stream<WeekdaySchedule?> watchSchedule(String p, Slot s) =>
      throw UnimplementedError();
  @override Stream<List<WeekdaySchedule>> watchAllSchedules() =>
      Stream.value([]);
  @override Future<void> upsertSchedule(WeekdaySchedule s) async {}
  @override Stream<OrderOverride?> watchOrderOverride(Slot s) =>
      Stream.value(null);
  @override Future<void> upsertOrderOverride(OrderOverride o) async {}
  @override Future<void> deleteOrderOverride(Slot s) async {}

  @override
  Stream<List<OrderOverride>> watchPerDayOrderOverrides(Slot slot) => Stream.value([]);
  @override
  Future<OrderOverride?> getEffectiveOrderOverride(Slot slot, int weekday) async => null;
  @override
  Future<void> deletePerDayOrderOverride(Slot slot, int weekday) async {}
  @override Stream<DayRecord?> watchDayRecord(String d, Slot s) =>
      throw UnimplementedError();
  @override Future<DayRecord> snapshotAndGetDayRecord(
          String d, Slot s, List<String> ids, String v) =>
      throw UnimplementedError();
  @override Future<void> updateDayRecord(DayRecord r) =>
      throw UnimplementedError();
  @override Stream<List<DayRecord>> watchDayRecordsForMonth(String ym) =>
      throw UnimplementedError();
  @override Stream<List<DayRecord>> watchAllDayRecords() =>
      throw UnimplementedError();
  @override Stream<SkinLogEntry?> watchSkinLog(String d) =>
      throw UnimplementedError();
  @override Future<void> upsertSkinLog(SkinLogEntry e) =>
      throw UnimplementedError();
  @override Stream<List<SkinLogEntry>> watchAllSkinLogs() =>
      throw UnimplementedError();
  @override Future<UserDataExport> exportAllData() =>
      throw UnimplementedError();
  @override Future<void> replaceAllData(UserDataExport e) =>
      throw UnimplementedError();
  @override Future<void> clearRoutineData() async {}
  @override Stream<List<CategoryOverride>> watchCategoryOverrides() => Stream.value([]);
  @override Future<void> upsertCategoryOverride(CategoryOverride o) async {}
  @override Future<void> deleteCategoryOverride(String productId) async {}
}

// ── Test data helpers ─────────────────────────────────────────────────────────

// Morning-only product (fixed to AM)
MasterProduct _amProduct(String id, String name, String catId) =>
    MasterProduct(
      id: id,
      name: name,
      categoryId: catId,
      isDeprecated: false,
      morningConfig: const SlotConfig(order: 1, frequencyRule: DailyRule()),
    );

// Evening-only product (fixed to PM)
MasterProduct _pmProduct(String id, String name, String catId) =>
    MasterProduct(
      id: id,
      name: name,
      categoryId: catId,
      isDeprecated: false,
      eveningConfig: const SlotConfig(order: 1, frequencyRule: DailyRule()),
    );

// Flexible product (usable AM and PM)
MasterProduct _flexProduct(String id, String name, String catId) =>
    MasterProduct(
      id: id,
      name: name,
      categoryId: catId,
      isDeprecated: false,
      morningConfig: const SlotConfig(order: 1, frequencyRule: DailyRule()),
      eveningConfig: const SlotConfig(order: 1, frequencyRule: DailyRule()),
    );

MasterContent _masterWith(
        List<MasterProduct> products, List<Category> cats) =>
    MasterContent(
      products: products,
      categories: cats,
      rules: [],
      manifest: const MasterListManifest(
        contentVersion: '1.0.0',
        appVersion: '1.0.0',
        changelog: [],
      ),
    );

Widget _wrap({
  required MasterContent master,
  UserDataRepository? udr,
  bool fromSetup = false,
  bool isTabDestination = false,
}) {
  final router = GoRouter(
    initialLocation: '/setup/selection',
    routes: [
      GoRoute(
        path: '/setup/selection',
        builder: (_, _) => ProductSelectionScreen(
          fromSetup: fromSetup,
          isTabDestination: isTabDestination,
        ),
      ),
      GoRoute(
        path: '/setup/schedule',
        builder: (_, state) => Scaffold(
          body: Text(
            'schedule-from=${state.uri.queryParameters['from'] ?? 'none'}',
          ),
        ),
      ),
      GoRoute(
        path: '/products/schedule',
        builder: (_, _) => const Scaffold(body: Text('products-schedule')),
      ),
    ],
  );
  return ProviderScope(
    overrides: [
      masterContentRepositoryProvider.overrideWithValue(_FakeMCR(master)),
      userDataRepositoryProvider.overrideWithValue(udr ?? _FakeUDR()),
    ],
    child: MaterialApp.router(
      routerConfig: router,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('he'),
    ),
  );
}

void main() {
  // Categories for tests
  const cat1 = Category(id: 'cat-serum', name: 'סרום', order: 5);
  const cat2 = Category(id: 'cat-spf', name: 'הגנה', order: 8);

  group('ProductSelectionScreen — guided step', () {
    testWidgets('shows all products in guided step (V3 unified view)',
        (tester) async {
      final master = _masterWith([
        _amProduct('p1', 'קרם לחות', 'cat-serum'),
        _amProduct('p2', 'ג׳ל ניקוי', 'cat-spf'),
      ], [cat1, cat2]);

      await tester.pumpWidget(_wrap(master: master));
      await tester.pumpAndSettle();

      // V3 shows all products in the unified popular list (not per-category)
      expect(find.text('קרם לחות'), findsOneWidget);
      expect(find.text('ג׳ל ניקוי'), findsOneWidget);
    });

    testWidgets('search tab is active by default with tab toggle visible',
        (tester) async {
      final master = _masterWith([
        _amProduct('p1', 'קרם', 'cat-serum'),
        _amProduct('p2', 'קרם הגנה', 'cat-spf'),
      ], [cat1, cat2]);

      await tester.pumpWidget(_wrap(master: master));
      await tester.pumpAndSettle();

      // Both products visible in default popular list
      expect(find.text('קרם'), findsOneWidget);
      expect(find.text('קרם הגנה'), findsOneWidget);
      // Tab toggle is present
      expect(find.text('חיפוש'), findsOneWidget);
      expect(find.text('סריקה'), findsOneWidget);
    });

    testWidgets('tapping product row calls upsertSelection', (tester) async {
      final udr = _FakeUDR();
      final master =
          _masterWith([_amProduct('p1', 'קרם לחות', 'cat-serum')], [cat1]);

      await tester.pumpWidget(_wrap(master: master, udr: udr));
      await tester.pumpAndSettle();

      // Tap the selection checkbox (right side of the V3FinderRow).
      // The product name area triggers detail navigation, not selection.
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('v3_row_p1')),
          matching: find.byType(GestureDetector),
        ).last,
      );
      await tester.pumpAndSettle();

      expect(udr.upsertCalled, isTrue);
    });

    testWidgets('fixed AM product shows "בוקר בלבד" chip in browse mode',
        (tester) async {
      final master =
          _masterWith([_amProduct('p1', 'VC סרום', 'cat-serum')], [cat1]);

      await tester.pumpWidget(_wrap(master: master, isTabDestination: true));
      await tester.pumpAndSettle();

      expect(find.text('בוקר בלבד'), findsOneWidget);
    });

    testWidgets('fixed PM product shows "ערב בלבד" chip in browse mode',
        (tester) async {
      final master =
          _masterWith([_pmProduct('p1', 'שמן לילה', 'cat-serum')], [cat1]);

      await tester.pumpWidget(_wrap(master: master, isTabDestination: true));
      await tester.pumpAndSettle();

      expect(find.text('ערב בלבד'), findsOneWidget);
    });

    testWidgets('flexible product shows no fixed-slot chip', (tester) async {
      final master =
          _masterWith([_flexProduct('p1', 'קרם לחות', 'cat-serum')], [cat1]);

      // V3 guided mode: no slot chips at all (simplified finder row)
      await tester.pumpWidget(_wrap(master: master));
      await tester.pumpAndSettle();

      expect(find.text('בוקר בלבד'), findsNothing);
      expect(find.text('ערב בלבד'), findsNothing);
    });
  });

  group('ProductSelectionScreen — last step navigation', () {
    testWidgets('"סידור המדף שלי" is the CTA in guided step view',
        (tester) async {
      final master =
          _masterWith([_amProduct('p1', 'קרם', 'cat-serum')], [cat1]);

      await tester.pumpWidget(_wrap(master: master, fromSetup: true));
      await tester.pumpAndSettle();

      expect(find.text('סידור המדף שלי'), findsOneWidget);
    });

    testWidgets(
        'tapping "סידור המדף שלי" with fromSetup navigates to /setup/schedule?from=setup',
        (tester) async {
      final t = DateTime(2025);
      final preSel = ProductSelection(
        id: 's1',
        productId: 'p1',
        slot: Slot.morning,
        isSelected: true,
        lastModified: t,
      );
      final udr = _CapturingUDR({Slot.morning: [preSel], Slot.evening: []});
      final master =
          _masterWith([_amProduct('p1', 'קרם', 'cat-serum')], [cat1]);

      await tester.pumpWidget(_wrap(master: master, udr: udr, fromSetup: true));
      await tester.pumpAndSettle();

      await tester.tap(find.text('סידור המדף שלי'));
      await tester.pumpAndSettle();

      expect(find.text('schedule-from=setup'), findsOneWidget);
    });

    testWidgets('first step of multi-category flow does NOT show "המשיכי לתזמון"',
        (tester) async {
      final master = _masterWith([
        _amProduct('p1', 'קרם', 'cat-serum'),
        _amProduct('p2', 'קרם הגנה', 'cat-spf'),
      ], [cat1, cat2]);

      await tester.pumpWidget(_wrap(master: master, fromSetup: false));
      await tester.pumpAndSettle();

      expect(find.text('המשיכי לתזמון'), findsNothing);
    });
  });

  group('ProductSelectionScreen — duplicate-record deselection', () {
    // Regression: if the DB somehow holds two isSelected:true rows for the
    // same product+slot, tapping to deselect must update BOTH rows, not just
    // the first one (which would leave the product appearing selected).
    testWidgets('deselecting updates every duplicate record', (tester) async {
      final t = DateTime(2025);
      final dup1 = ProductSelection(
          id: 'uuid-1', productId: 'p1', slot: Slot.evening,
          isSelected: true, lastModified: t);
      final dup2 = ProductSelection(
          id: 'uuid-2', productId: 'p1', slot: Slot.evening,
          isSelected: true, lastModified: t);

      final udr = _CapturingUDR({Slot.evening: [dup1, dup2], Slot.morning: []});
      final product = _pmProduct('p1', 'שמן לילה', 'cat-serum');
      final master = _masterWith([product], [cat1]);

      await tester.pumpWidget(_wrap(master: master, udr: udr));
      await tester.pumpAndSettle();

      // Tap the selection checkbox (right side of the V3FinderRow).
      // The product name area triggers detail navigation, not selection.
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('v3_row_p1')),
          matching: find.byType(GestureDetector),
        ).last,
      );
      await tester.pumpAndSettle();

      // Both duplicate records must have been deselected
      final deselected = udr.captured.where((s) => !s.isSelected).toList();
      expect(deselected.length, 2,
          reason: 'both duplicate rows must be set to isSelected:false');
      expect(deselected.map((s) => s.id).toSet(), {'uuid-1', 'uuid-2'});
    });
  });

  group('ProductSelectionScreen — add custom product CTA', () {
    /// REQ-B: The manual-add card must show title "הוספה ידנית" and subtitle
    /// "הזינו מוצר שלא נמצא בחיפוש" directly under the search field in the
    /// guided flow's search pane. The old footer link label is gone.
    testWidgets(
        'manual-add card with title "הוספה ידנית" is visible in guided search pane',
        (tester) async {
      final master = _masterWith([
        _amProduct('p1', 'קרם לחות', 'cat-serum'),
        _amProduct('p2', 'סרום ויטמין C', 'cat-serum'),
      ], [cat1]);

      // Guided flow: isTabDestination defaults to false
      await tester.pumpWidget(_wrap(master: master));
      await tester.pumpAndSettle();

      // Card title must be present
      expect(find.text('הוספה ידנית'), findsOneWidget);
      // Card subtitle must be present
      expect(
          find.text('הזינו מוצר שלא נמצא בחיפוש'), findsOneWidget);
    });

    testWidgets(
        'manual-add card appears near top — visible without scrolling; old footer label absent',
        (tester) async {
      final master = _masterWith([
        _amProduct('p1', 'קרם לחות', 'cat-serum'),
        _amProduct('p2', 'סרום ויטמין C', 'cat-serum'),
      ], [cat1]);

      await tester.pumpWidget(_wrap(master: master));
      await tester.pumpAndSettle();

      // Card is immediately visible (no scrolling required)
      expect(find.text('הוספה ידנית'), findsOneWidget);

      // Old buried footer link must be gone
      expect(find.text('לא מצאתם? הוסיפו ידנית'), findsNothing);
    });

    testWidgets(
        'tapping manual-add card opens AddCustomProductSheet',
        (tester) async {
      final master = _masterWith([
        _amProduct('p1', 'קרם לחות', 'cat-serum'),
        _amProduct('p2', 'סרום ויטמין C', 'cat-serum'),
      ], [cat1]);

      await tester.pumpWidget(_wrap(master: master));
      await tester.pumpAndSettle();

      // Tap the card title to trigger onAddCustom
      await tester.tap(find.text('הוספה ידנית'));
      await tester.pumpAndSettle();

      // AddCustomProductSheet must have been pushed as a modal bottom sheet
      expect(find.byType(AddCustomProductSheet), findsOneWidget);
    });

    testWidgets('old small icon-only add button is NOT in guided bottom bar',
        (tester) async {
      final master =
          _masterWith([_amProduct('p1', 'קרם לחות', 'cat-serum')], [cat1]);

      await tester.pumpWidget(_wrap(master: master));
      await tester.pumpAndSettle();

      // The old button was a 52×52 circle with Icons.add_rounded
      // After the change there should only be ONE add_rounded icon
      // (inside the CTA card itself), not two
      final addIcons = find.byIcon(Icons.add_rounded);
      expect(addIcons, findsOneWidget,
          reason: 'Only the CTA card icon should remain; old bottom-bar button removed');
    });
  });

  group('ProductSelectionScreen — shell integration', () {
    testWidgets('isTabDestination: true → no standalone GlassBottomNav',
        (tester) async {
      final master =
          _masterWith([_amProduct('p1', 'קרם', 'cat-serum')], [cat1]);

      await tester.pumpWidget(
          _wrap(master: master, isTabDestination: true));
      await tester.pumpAndSettle();

      expect(find.byType(GlassBottomNav), findsNothing);
    });

    testWidgets('isTabDestination: false → no standalone GlassBottomNav',
        (tester) async {
      // The screen itself no longer owns a bottom nav —
      // that is provided by the shell. Either way, no GlassBottomNav here.
      final master =
          _masterWith([_amProduct('p1', 'קרם', 'cat-serum')], [cat1]);

      await tester.pumpWidget(
          _wrap(master: master, isTabDestination: false));
      await tester.pumpAndSettle();

      expect(find.byType(GlassBottomNav), findsNothing);
    });
  });

  // ── Browse mode (isTabDestination: true) ─────────────────────────────────────

  group('ProductSelectionScreen — browse mode renders', () {
    testWidgets('shows search field when isTabDestination', (tester) async {
      final master =
          _masterWith([_amProduct('p1', 'קרם', 'cat-serum')], [cat1]);

      await tester.pumpWidget(
          _wrap(master: master, isTabDestination: true));
      await tester.pumpAndSettle();

      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('shows slot filter chips in browse mode', (tester) async {
      final master =
          _masterWith([_amProduct('p1', 'קרם', 'cat-serum')], [cat1]);

      await tester.pumpWidget(
          _wrap(master: master, isTabDestination: true));
      await tester.pumpAndSettle();

      // All three chips should be present
      expect(find.text('הכל'), findsOneWidget);
      expect(find.text('בוקר'), findsOneWidget);
      expect(find.text('ערב'), findsOneWidget);
    });

    testWidgets('all products across multiple categories visible at once',
        (tester) async {
      final master = _masterWith([
        _amProduct('p1', 'קרם לחות', 'cat-serum'),
        _amProduct('p2', 'קרם הגנה', 'cat-spf'),
      ], [cat1, cat2]);

      await tester.pumpWidget(
          _wrap(master: master, isTabDestination: true));
      await tester.pumpAndSettle();

      // Both products visible at once (no step-by-step)
      expect(find.text('קרם לחות'), findsOneWidget);
      expect(find.text('קרם הגנה'), findsOneWidget);
    });

    testWidgets('guided step-by-step view is NOT shown when isTabDestination',
        (tester) async {
      final master = _masterWith([
        _amProduct('p1', 'קרם', 'cat-serum'),
        _amProduct('p2', 'הגנה', 'cat-spf'),
      ], [cat1, cat2]);

      await tester.pumpWidget(
          _wrap(master: master, isTabDestination: true));
      await tester.pumpAndSettle();

      // Progress bar is only rendered in guided mode — should be absent
      expect(find.text('המשיכי לתזמון'), findsNothing);
      expect(find.text('דלגי על השלב'), findsNothing);
    });

    testWidgets('add custom product CTA is visible in browse mode',
        (tester) async {
      final master =
          _masterWith([_amProduct('p1', 'קרם', 'cat-serum')], [cat1]);

      await tester.pumpWidget(
          _wrap(master: master, isTabDestination: true));
      await tester.pumpAndSettle();

      expect(find.text('הוסיפי מוצר חדש'), findsOneWidget);
    });
  });

  group('ProductSelectionScreen — browse mode search', () {
    testWidgets('search query filters products by name', (tester) async {
      final master = _masterWith([
        _amProduct('p1', 'קרם לחות', 'cat-serum'),
        _amProduct('p2', 'קרם הגנה', 'cat-spf'),
        _amProduct('p3', 'שמן ורדים', 'cat-serum'),
      ], [cat1, cat2]);

      await tester.pumpWidget(
          _wrap(master: master, isTabDestination: true));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'קרם');
      await tester.pumpAndSettle();

      expect(find.text('קרם לחות'), findsOneWidget);
      expect(find.text('קרם הגנה'), findsOneWidget);
      expect(find.text('שמן ורדים'), findsNothing);
    });

    testWidgets('search is case-insensitive for Latin brand names',
        (tester) async {
      final master = _masterWith([
        _amProduct('p1', 'CeraVe Cleanser', 'cat-serum'),
        _amProduct('p2', 'קרם לחות', 'cat-serum'),
      ], [cat1]);

      await tester.pumpWidget(
          _wrap(master: master, isTabDestination: true));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'cerave');
      await tester.pumpAndSettle();

      expect(find.text('CeraVe Cleanser'), findsOneWidget);
      expect(find.text('קרם לחות'), findsNothing);
    });

    testWidgets('empty search shows all products', (tester) async {
      final master = _masterWith([
        _amProduct('p1', 'קרם לחות', 'cat-serum'),
        _amProduct('p2', 'קרם הגנה', 'cat-spf'),
      ], [cat1, cat2]);

      await tester.pumpWidget(
          _wrap(master: master, isTabDestination: true));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'קרם');
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();

      expect(find.text('קרם לחות'), findsOneWidget);
      expect(find.text('קרם הגנה'), findsOneWidget);
    });

    testWidgets('no-match search shows empty state', (tester) async {
      final master =
          _masterWith([_amProduct('p1', 'קרם', 'cat-serum')], [cat1]);

      await tester.pumpWidget(
          _wrap(master: master, isTabDestination: true));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'xxxxxx');
      await tester.pumpAndSettle();

      expect(find.text('קרם'), findsNothing);
    });
  });

  group('ProductSelectionScreen — browse mode slot filter', () {
    testWidgets('morning filter hides evening-only products', (tester) async {
      final master = _masterWith([
        _amProduct('p1', 'קרם בוקר', 'cat-serum'),   // morning only
        _pmProduct('p2', 'קרם לילה', 'cat-serum'),   // evening only
        _flexProduct('p3', 'קרם גמיש', 'cat-serum'), // both slots
      ], [cat1]);

      await tester.pumpWidget(
          _wrap(master: master, isTabDestination: true));
      await tester.pumpAndSettle();

      // Tap the "בוקר" chip
      await tester.tap(find.text('בוקר'));
      await tester.pumpAndSettle();

      expect(find.text('קרם בוקר'), findsOneWidget);
      expect(find.text('קרם גמיש'), findsOneWidget);
      expect(find.text('קרם לילה'), findsNothing);
    });

    testWidgets('evening filter hides morning-only products', (tester) async {
      final master = _masterWith([
        _amProduct('p1', 'קרם בוקר', 'cat-serum'),
        _pmProduct('p2', 'קרם לילה', 'cat-serum'),
        _flexProduct('p3', 'קרם גמיש', 'cat-serum'),
      ], [cat1]);

      await tester.pumpWidget(
          _wrap(master: master, isTabDestination: true));
      await tester.pumpAndSettle();

      await tester.tap(find.text('ערב'));
      await tester.pumpAndSettle();

      expect(find.text('קרם לילה'), findsOneWidget);
      expect(find.text('קרם גמיש'), findsOneWidget);
      expect(find.text('קרם בוקר'), findsNothing);
    });

    testWidgets('tapping active morning chip again returns to "all"',
        (tester) async {
      final master = _masterWith([
        _amProduct('p1', 'קרם בוקר', 'cat-serum'),
        _pmProduct('p2', 'קרם לילה', 'cat-serum'),
      ], [cat1]);

      await tester.pumpWidget(
          _wrap(master: master, isTabDestination: true));
      await tester.pumpAndSettle();

      await tester.tap(find.text('בוקר'));
      await tester.pumpAndSettle();
      expect(find.text('קרם לילה'), findsNothing);

      // Tap "בוקר" again → toggle off → back to all
      await tester.tap(find.text('בוקר'));
      await tester.pumpAndSettle();
      expect(find.text('קרם לילה'), findsOneWidget);
    });

    testWidgets('deprecated products are hidden in browse mode', (tester) async {
      const deprecated = MasterProduct(
        id: 'p_old',
        name: 'מוצר ישן',
        categoryId: 'cat-serum',
        isDeprecated: true,
        morningConfig: SlotConfig(order: 1, frequencyRule: DailyRule()),
      );
      final master = _masterWith([
        _amProduct('p1', 'קרם טוב', 'cat-serum'),
        deprecated,
      ], [cat1]);

      await tester.pumpWidget(
          _wrap(master: master, isTabDestination: true));
      await tester.pumpAndSettle();

      expect(find.text('קרם טוב'), findsOneWidget);
      expect(find.text('מוצר ישן'), findsNothing);
    });
  });

  _bug1Tests();
  _orderSyncTests();
}

// ── Bug 1 — _resolveSlotConflicts must not write rows for other products ──

// A UDR that pre-seeds selections + schedules and captures all upsertSchedule
// calls so the test can assert which product IDs had schedule rows written.
class _ConflictResolvingUDR implements UserDataRepository {
  final Map<Slot, List<ProductSelection>> selections;
  final List<WeekdaySchedule> schedules;
  final List<WeekdaySchedule> schedulesWritten = [];
  final List<ProductSelection> selectionsWritten = [];

  _ConflictResolvingUDR({
    required this.selections,
    required this.schedules,
  });

  @override
  Stream<List<ProductSelection>> watchSelections(Slot slot) =>
      Stream.value(selections[slot] ?? []);

  @override
  Stream<List<MutedConflict>> watchMutedConflicts() => Stream.value([]);

  @override
  Future<void> upsertSelection(ProductSelection s) async =>
      selectionsWritten.add(s);

  @override
  Stream<List<WeekdaySchedule>> watchAllSchedules() =>
      Stream.value(schedules);

  @override
  Future<void> upsertSchedule(WeekdaySchedule s) async =>
      schedulesWritten.add(s);

  @override Future<void> muteConflict(MutedConflict m) async {}
  @override Future<void> unmuteConflict(String ruleId) async {}
  @override Stream<List<UserCustomProduct>> watchCustomProducts() =>
      Stream.value([]);
  @override Future<void> upsertCustomProduct(UserCustomProduct p) async {}
  @override Future<void> deleteCustomProduct(String id) async {}
  @override Stream<List<CollectionItem>> watchCollectionItems() =>
      throw UnimplementedError();
  @override Future<void> upsertCollectionItem(CollectionItem item) =>
      throw UnimplementedError();
  @override Future<void> deleteCollectionItem(String id) =>
      throw UnimplementedError();
  @override Stream<WeekdaySchedule?> watchSchedule(String p, Slot s) =>
      throw UnimplementedError();
  @override Stream<OrderOverride?> watchOrderOverride(Slot s) =>
      Stream.value(null);
  @override Future<void> upsertOrderOverride(OrderOverride o) =>
      throw UnimplementedError();
  @override Future<void> deleteOrderOverride(Slot s) =>
      throw UnimplementedError();
  @override Stream<List<OrderOverride>> watchPerDayOrderOverrides(Slot slot) =>
      Stream.value([]);
  @override Future<OrderOverride?> getEffectiveOrderOverride(
          Slot slot, int weekday) async =>
      null;
  @override Future<void> deletePerDayOrderOverride(
          Slot slot, int weekday) async {}
  @override Stream<DayRecord?> watchDayRecord(String d, Slot s) =>
      throw UnimplementedError();
  @override Future<DayRecord> snapshotAndGetDayRecord(
          String d, Slot s, List<String> ids, String v) =>
      throw UnimplementedError();
  @override Future<void> updateDayRecord(DayRecord r) =>
      throw UnimplementedError();
  @override Stream<List<DayRecord>> watchDayRecordsForMonth(String ym) =>
      throw UnimplementedError();
  @override Stream<List<DayRecord>> watchAllDayRecords() =>
      throw UnimplementedError();
  @override Stream<SkinLogEntry?> watchSkinLog(String d) =>
      throw UnimplementedError();
  @override Future<void> upsertSkinLog(SkinLogEntry e) =>
      throw UnimplementedError();
  @override Stream<List<SkinLogEntry>> watchAllSkinLogs() =>
      throw UnimplementedError();
  @override Future<UserDataExport> exportAllData() =>
      throw UnimplementedError();
  @override Future<void> replaceAllData(UserDataExport e) =>
      throw UnimplementedError();
  @override Future<void> clearRoutineData() async {}
  @override Stream<List<CategoryOverride>> watchCategoryOverrides() =>
      Stream.value([]);
  @override Future<void> upsertCategoryOverride(CategoryOverride o) async {}
  @override Future<void> deleteCategoryOverride(String productId) async {}
}

// ── Order-override sync — Bug: shelf additions land at the end of the routine ──

// A UDR that pre-seeds selections + an existing global order override and
// captures every upsertOrderOverride call, so the test can assert whether (and
// where) a newly-selected product gets synced into the override.
class _OrderSyncUDR implements UserDataRepository {
  final Map<Slot, List<ProductSelection>> selections;
  final OrderOverride? globalOverride;
  final List<OrderOverride> orderOverridesWritten = [];

  _OrderSyncUDR({required this.selections, this.globalOverride});

  @override
  Stream<List<ProductSelection>> watchSelections(Slot slot) =>
      Stream.value(selections[slot] ?? []);

  @override
  Stream<List<MutedConflict>> watchMutedConflicts() => Stream.value([]);

  @override
  Future<void> upsertSelection(ProductSelection s) async {}

  @override Future<void> muteConflict(MutedConflict m) async {}
  @override Future<void> unmuteConflict(String ruleId) async {}
  @override Stream<List<UserCustomProduct>> watchCustomProducts() =>
      Stream.value([]);
  @override Future<void> upsertCustomProduct(UserCustomProduct p) async {}
  @override Future<void> deleteCustomProduct(String id) async {}
  @override Stream<List<CollectionItem>> watchCollectionItems() =>
      throw UnimplementedError();
  @override Future<void> upsertCollectionItem(CollectionItem item) =>
      throw UnimplementedError();
  @override Future<void> deleteCollectionItem(String id) =>
      throw UnimplementedError();
  @override Stream<WeekdaySchedule?> watchSchedule(String p, Slot s) =>
      throw UnimplementedError();
  @override Stream<List<WeekdaySchedule>> watchAllSchedules() =>
      Stream.value([]);
  @override Future<void> upsertSchedule(WeekdaySchedule s) async {}
  @override Stream<OrderOverride?> watchOrderOverride(Slot s) =>
      Stream.value(s == Slot.morning ? globalOverride : null);
  @override
  Future<void> upsertOrderOverride(OrderOverride o) async =>
      orderOverridesWritten.add(o);
  @override Future<void> deleteOrderOverride(Slot s) async {}
  @override Stream<List<OrderOverride>> watchPerDayOrderOverrides(Slot slot) =>
      Stream.value([]);
  @override Future<OrderOverride?> getEffectiveOrderOverride(
          Slot slot, int weekday) async =>
      null;
  @override Future<void> deletePerDayOrderOverride(
          Slot slot, int weekday) async {}
  @override Stream<DayRecord?> watchDayRecord(String d, Slot s) =>
      throw UnimplementedError();
  @override Future<DayRecord> snapshotAndGetDayRecord(
          String d, Slot s, List<String> ids, String v) =>
      throw UnimplementedError();
  @override Future<void> updateDayRecord(DayRecord r) =>
      throw UnimplementedError();
  @override Stream<List<DayRecord>> watchDayRecordsForMonth(String ym) =>
      throw UnimplementedError();
  @override Stream<List<DayRecord>> watchAllDayRecords() =>
      throw UnimplementedError();
  @override Stream<SkinLogEntry?> watchSkinLog(String d) =>
      throw UnimplementedError();
  @override Future<void> upsertSkinLog(SkinLogEntry e) =>
      throw UnimplementedError();
  @override Stream<List<SkinLogEntry>> watchAllSkinLogs() =>
      throw UnimplementedError();
  @override Future<UserDataExport> exportAllData() =>
      throw UnimplementedError();
  @override Future<void> replaceAllData(UserDataExport e) =>
      throw UnimplementedError();
  @override Future<void> clearRoutineData() async {}
  @override Stream<List<CategoryOverride>> watchCategoryOverrides() =>
      Stream.value([]);
  @override Future<void> upsertCategoryOverride(CategoryOverride o) async {}
  @override Future<void> deleteCategoryOverride(String productId) async {}
}

void _orderSyncTests() {
  group('ProductSelectionScreen — new product synced into existing order override', () {
    testWidgets(
        'selecting a new product inserts it into the existing global order '
        'override at its admin-sorted position instead of leaving it to '
        'fall to the end', (tester) async {
      const catId = 'cat-serum';
      const cat = Category(id: catId, name: 'סרום', order: 5);

      // p1 (slot order 1) and p2 (slot order 3) are already selected and
      // are the entire existing manual order override. p3 (slot order 2) is
      // the new product being added from the shelf — it must land BETWEEN
      // p1 and p2, not be appended after p2.
      const p1 = MasterProduct(
        id: 'p1',
        name: 'Product One',
        categoryId: catId,
        isDeprecated: false,
        morningConfig: SlotConfig(order: 1, frequencyRule: DailyRule()),
      );
      const p2 = MasterProduct(
        id: 'p2',
        name: 'Product Two',
        categoryId: catId,
        isDeprecated: false,
        morningConfig: SlotConfig(order: 3, frequencyRule: DailyRule()),
      );
      const p3 = MasterProduct(
        id: 'p3',
        name: 'Product Three',
        categoryId: catId,
        isDeprecated: false,
        morningConfig: SlotConfig(order: 2, frequencyRule: DailyRule()),
      );

      final t = DateTime(2025);
      final sel1 = ProductSelection(
          id: 's1', productId: 'p1', slot: Slot.morning,
          isSelected: true, lastModified: t);
      final sel2 = ProductSelection(
          id: 's2', productId: 'p2', slot: Slot.morning,
          isSelected: true, lastModified: t);

      final udr = _OrderSyncUDR(
        selections: {
          Slot.morning: [sel1, sel2],
          Slot.evening: [],
        },
        globalOverride: OrderOverride(
          id: 'order-global-morning',
          slot: Slot.morning,
          weekday: null,
          orderedProductIds: const ['p1', 'p2'],
          lastModified: t,
        ),
      );

      const master = MasterContent(
        products: [p1, p2, p3],
        categories: [cat],
        subcategories: [],
        rules: [],
        manifest: MasterListManifest(
          contentVersion: '1.0.0',
          appVersion: '1.0.0',
          changelog: [],
        ),
      );

      await tester.pumpWidget(
          _wrap(master: master, udr: udr, isTabDestination: true));
      await tester.pumpAndSettle();

      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('browse_row_p3')),
          matching: find.byType(GestureDetector),
        ).first,
      );
      await tester.pumpAndSettle();

      expect(
        udr.orderOverridesWritten,
        isNotEmpty,
        reason: 'a newly-selected product must be synced into the existing '
            'order override, not silently left to fall to the end at '
            'read time',
      );
      final latest = udr.orderOverridesWritten.last;
      expect(
        latest.orderedProductIds,
        ['p1', 'p3', 'p2'],
        reason: 'p3 (admin slot order 2) must be inserted between p1 (order '
            '1) and p2 (order 3)',
      );
    });
  });
}

void _bug1Tests() {
  group('ProductSelectionScreen — Bug 1 non-destructive conflict resolution',
      () {
    // Two products in the same category with a within-slot incompatibility rule.
    // productA is already selected. productB is the newly-added one.
    // After selecting productB, the resolver runs — but ONLY productB may have
    // a schedule row written. productA's schedule must never be touched.

    testWidgets(
        'selecting a new conflicting product does not write a schedule row '
        'for the already-existing product', (tester) async {
      const catId = 'cat-serum';
      const cat = Category(id: catId, name: 'סרום', order: 5);

      // productA is already selected in morning with a user-set schedule.
      const productA = MasterProduct(
        id: 'prod-a',
        name: 'Product A',
        categoryId: catId,
        isDeprecated: false,
        morningConfig: SlotConfig(order: 1, frequencyRule: DailyRule()),
      );
      // productB is the new product being added; it conflicts with productA.
      const productB = MasterProduct(
        id: 'prod-b',
        name: 'Product B',
        categoryId: catId,
        isDeprecated: false,
        morningConfig: SlotConfig(order: 2, frequencyRule: DailyRule()),
      );

      // Incompatibility rule: productA and productB cannot be in the same slot.
      const rule = IncompatibilityRule(
        id: 'rule-ab',
        entityA: RuleTarget(type: RuleTargetType.product, id: 'prod-a'),
        entityB: RuleTarget(type: RuleTargetType.product, id: 'prod-b'),
        scope: RuleScope.withinSlot,
      );

      // productA is already selected; productB is not yet.
      final t = DateTime(2025);
      final selA = ProductSelection(
        id: 'sel-a',
        productId: 'prod-a',
        slot: Slot.morning,
        isSelected: true,
        lastModified: t,
      );
      // productA has an explicit user-set schedule (non-empty, 5 days/week).
      final schedA = WeekdaySchedule(
        id: 'sched-a',
        productId: 'prod-a',
        slot: Slot.morning,
        weekdays: {1, 2, 3, 4, 5},
        lastModified: t,
      );

      final udr = _ConflictResolvingUDR(
        selections: {
          Slot.morning: [selA],
          Slot.evening: [],
        },
        schedules: [schedA],
      );

      const master = MasterContent(
        products: [productA, productB],
        categories: [cat],
        subcategories: [],
        rules: [rule],
        manifest: MasterListManifest(
          contentVersion: '1.0.0',
          appVersion: '1.0.0',
          changelog: [],
        ),
      );

      await tester.pumpWidget(_wrap(master: master, udr: udr));
      await tester.pumpAndSettle();

      // Select productB via the V3FinderRow checkbox.
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('v3_row_prod-b')),
          matching: find.byType(GestureDetector),
        ).last,
      );
      await tester.pumpAndSettle();

      // productA must NEVER appear in the schedule writes.
      final writtenForA =
          udr.schedulesWritten.where((s) => s.productId == 'prod-a').toList();
      expect(
        writtenForA,
        isEmpty,
        reason: 'selecting a new product must never write a schedule row for '
            'an already-existing product (Bug 1 non-destructive guard)',
      );
    });
  });
}
