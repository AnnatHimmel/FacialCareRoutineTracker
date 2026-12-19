import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
// ignore: implementation_imports
import 'package:google_fonts/src/google_fonts_base.dart' as font_test;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skincare_tracker/core/l10n/generated/app_localizations.dart';
import 'package:skincare_tracker/data/local/database/app_database.dart';
import 'package:skincare_tracker/data/repositories_impl/user_data_repository_impl.dart';
import 'package:skincare_tracker/domain/entities/category.dart';
import 'package:skincare_tracker/domain/entities/master_list_manifest.dart';
import 'package:skincare_tracker/domain/entities/master_product.dart';
import 'package:skincare_tracker/domain/entities/product_selection.dart';
import 'package:skincare_tracker/domain/entities/user_custom_product.dart';
import 'package:skincare_tracker/domain/enums/slot.dart';
import 'package:skincare_tracker/domain/repositories/master_content_repository.dart';
import 'package:skincare_tracker/domain/services/routine_service.dart';
import 'package:skincare_tracker/features/collection/collection_screen.dart';
import 'package:skincare_tracker/features/collection/product_detail_screen.dart';
import 'package:skincare_tracker/features/collection/product_merge_sheet.dart';
import 'package:skincare_tracker/features/setup/add_custom_product_sheet.dart';
import 'package:skincare_tracker/shared/providers/root_providers.dart';

const _content = MasterContent(
  products: [
    MasterProduct(
      id: 'master',
      name: 'Master serum',
      categoryId: 'serum',
      isDeprecated: false,
      morningConfig: SlotConfig(order: 1, frequencyRule: DailyRule()),
    ),
  ],
  categories: [Category(id: 'serum', name: 'Serum', order: 1)],
  rules: [],
  manifest: MasterListManifest(
    contentVersion: 'test',
    appVersion: 'test',
    changelog: [],
  ),
);

class _FontManifest implements AssetManifest {
  static final assets = [
    for (final family in ['Quicksand', 'PlusJakartaSans'])
      for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold'])
        'test-fonts/$family-$weight.ttf',
  ];
  @override
  List<String> listAssets() => assets;
  @override
  List<AssetMetadata>? getAssetVariants(String key) => null;
}

Future<void> _flush(WidgetTester tester, [int count = 20]) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 20));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ByteData font;
  late bool fetching;
  final appAssets = <String, ByteData>{};
  final manifest = font_test.assetManifest;
  setUpAll(() async {
    fetching = GoogleFonts.config.allowRuntimeFetching;
    GoogleFonts.config.allowRuntimeFetching = false;
    font = await rootBundle.load(
      'packages/cupertino_icons/assets/CupertinoIcons.ttf',
    );
    for (final key in [
      'AssetManifest.bin',
      'assets/images/app_icon_line_art.png',
    ]) {
      appAssets[key] = await rootBundle.load(key);
    }
    font_test.assetManifest = _FontManifest();
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(
          'flutter/assets',
          (message) async =>
              _FontManifest.assets.contains(
                const StringCodec().decodeMessage(message),
              )
              ? font
              : appAssets[const StringCodec().decodeMessage(message)],
        );
  });
  tearDownAll(() {
    GoogleFonts.config.allowRuntimeFetching = fetching;
    font_test.assetManifest = manifest;
    font_test.clearCache();
  });

  Future<(UserDataRepositoryImpl, GoRouter)> mount(
    WidgetTester tester, {
    bool merged = false,
    String initialLocation = '/collection',
  }) async {
    // Wide fixture avoids Ahem fallback metrics overflowing the branded app bar.
    tester.view.physicalSize = const Size(1600, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = AppDatabase(NativeDatabase.memory());
    final repo = UserDataRepositoryImpl(db);
    addTearDown(() => tester.runAsync(db.close));
    await tester.runAsync(() async {
      await repo.upsertCustomProduct(
        UserCustomProduct(
          id: 'custom',
          name: 'My serum',
          categoryId: 'serum',
          inMorning: true,
          inEvening: false,
          isDaily: true,
          lastModified: DateTime.now(),
        ),
      );
      await repo.upsertSelection(
        ProductSelection(
          id: 'selection',
          productId: 'custom',
          slot: Slot.morning,
          isSelected: true,
          lastModified: DateTime.now(),
        ),
      );
      if (merged) {
        await RoutineService(repo).mergeCustomProduct(
          master: _content,
          customProductId: 'custom',
          masterProductId: 'master',
        );
      }
    });
    final router = GoRouter(
      initialLocation: initialLocation,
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
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          userDataRepositoryProvider.overrideWithValue(repo),
          masterContentProvider.overrideWith((ref) async => _content),
          masterContentRefreshProvider.overrideWithValue(() async {}),
          productMatchSuggestionsProvider.overrideWith(
            (ref) => Stream.value([]),
          ),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await _flush(tester);
    return (repo, router);
  }

  Future<void> replace(WidgetTester tester) async {
    final action = find.text('Replace with master-list product');
    expect(action, findsOneWidget);
    await tester.ensureVisible(action);
    await tester.tap(action);
    await _flush(tester);
    await tester.tap(find.text('Master serum').last);
    await _flush(tester);
    expect(find.byType(ProductMergeSheet), findsOneWidget);
    final same = find.widgetWithText(FilledButton, 'Same product');
    await tester.ensureVisible(same);
    await tester.tap(same);
    await _flush(tester, 35);
  }

  Future<void> assertBackToShelf(WidgetTester tester, GoRouter router) async {
    expect(
      router.canPop(),
      isTrue,
      reason: 'Android Back must retain the Shelf below product details',
    );
    await tester.binding.handlePopRoute();
    for (
      var i = 0;
      i < 50 && find.byType(ProductDetailScreen).evaluate().isNotEmpty;
      i++
    ) {
      await _flush(tester, 1);
    }
    expect(router.routerDelegate.currentConfiguration.uri.path, '/collection');
    expect(find.byType(CollectionScreen), findsOneWidget);
    expect(find.byType(ProductDetailScreen), findsNothing);
    expect(find.byType(AddCustomProductSheet), findsNothing);
    expect(tester.takeException(), isNull);
  }

  testWidgets(
    'Shelf custom details offers replacement and closes after merge; Back returns to Shelf',
    (tester) async {
      final (repo, router) = await mount(tester);
      final semantics = tester.ensureSemantics();
      try {
        await tester.pump();
        final shelfRow = find.bySemanticsLabel(RegExp('My serum'));
        expect(shelfRow, findsOneWidget);
        expect(
          tester.getSemantics(shelfRow).flagsCollection.isButton,
          isTrue,
          reason:
              'Shelf product rows expose a named button to assistive technology',
        );
      } finally {
        semantics.dispose();
      }
      await tester.tap(find.text('My serum'));
      await _flush(tester);
      expect(find.byType(AddCustomProductSheet), findsOneWidget);
      await replace(tester);
      expect(find.byType(AddCustomProductSheet), findsNothing);
      expect(find.byType(ProductMergeSheet), findsNothing);
      final products = await tester.runAsync(
        () => repo.watchCustomProducts().first,
      );
      expect(products!.single.isDeprecated, isTrue);
      expect(tester.takeException(), isNull);
      await assertBackToShelf(tester, router);
      await tester.pumpWidget(const SizedBox.shrink());
      await _flush(tester, 2);
    },
  );

  testWidgets(
    'Shelf master details shows immediately reachable Undo and closes after restore',
    (tester) async {
      final (repo, router) = await mount(tester, merged: true);
      await tester.tap(find.text('Master serum'));
      await _flush(tester);
      expect(find.byType(AddCustomProductSheet), findsOneWidget);
      final undo = find.text('Undo merge');
      expect(
        undo.hitTestable(),
        findsOneWidget,
        reason: 'Undo is visible without scrolling through details',
      );
      await tester.tap(undo);
      await _flush(tester, 35);
      expect(find.byType(AddCustomProductSheet), findsNothing);
      final products = await tester.runAsync(
        () => repo.watchCustomProducts().first,
      );
      expect(products!.single.isDeprecated, isFalse);
      expect(tester.takeException(), isNull);
      await assertBackToShelf(tester, router);
      await tester.pumpWidget(const SizedBox.shrink());
      await _flush(tester, 2);
    },
  );

  testWidgets(
    'ProductDetail replacement and merge message Undo preserve Back to Shelf',
    (tester) async {
      final (repo, router) = await mount(tester);
      router.push('/collection/custom');
      await _flush(tester);
      await replace(tester);
      final undo = find.descendant(
        of: find.byType(SnackBar),
        matching: find.text('Undo merge'),
      );
      expect(undo, findsOneWidget);
      await tester.tap(undo);
      await _flush(tester, 35);
      final products = await tester.runAsync(
        () => repo.watchCustomProducts().first,
      );
      expect(products!.single.isDeprecated, isFalse);
      await assertBackToShelf(tester, router);
      await tester.pumpWidget(const SizedBox.shrink());
      await _flush(tester, 2);
    },
  );

  testWidgets('ProductDetail Undo card preserves Back to Shelf', (
    tester,
  ) async {
    final (repo, router) = await mount(tester, merged: true);
    router.push('/collection/master');
    await _flush(tester);
    final undo = find.text('Undo merge');
    expect(undo, findsOneWidget);
    await tester.ensureVisible(undo);
    await tester.tap(undo);
    await _flush(tester, 35);
    final products = await tester.runAsync(
      () => repo.watchCustomProducts().first,
    );
    expect(products!.single.isDeprecated, isFalse);
    await assertBackToShelf(tester, router);
    await tester.pumpWidget(const SizedBox.shrink());
    await _flush(tester, 2);
  });
  testWidgets(
    'Direct-address master details Undo creates a Shelf Back destination',
    (tester) async {
      final (repo, router) = await mount(
        tester,
        merged: true,
        initialLocation: '/collection/master',
      );
      expect(
        router.canPop(),
        isFalse,
        reason: 'This fixture starts with no navigation history',
      );
      final undo = find.text('Undo merge');
      expect(undo, findsOneWidget);
      await tester.ensureVisible(undo);
      await tester.tap(undo);
      await _flush(tester, 35);
      final products = await tester.runAsync(
        () => repo.watchCustomProducts().first,
      );
      expect(products!.single.isDeprecated, isFalse);
      await assertBackToShelf(tester, router);
      await tester.pumpWidget(const SizedBox.shrink());
      await _flush(tester, 2);
    },
  );

  testWidgets('merge message disappears on its own', (tester) async {
    final (_, router) = await mount(tester);
    router.push('/collection/custom');
    await _flush(tester);
    await replace(tester);
    expect(find.byType(SnackBar), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    await _flush(tester);
    expect(
      find.byType(SnackBar),
      findsNothing,
      reason: 'A message with an action stays until dismissed by default',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await _flush(tester, 2);
  });

  testWidgets('Undo card replaces the merge message', (tester) async {
    final (_, router) = await mount(tester);
    router.push('/collection/custom');
    await _flush(tester);
    await replace(tester);
    final undo = find.descendant(
      of: find.byType(ProductMergeUndoCards),
      matching: find.text('Undo merge'),
    );
    await tester.ensureVisible(undo);
    await tester.tap(undo);
    await _flush(tester, 45);
    expect(
      find.text('Merge undone. Your custom product is restored.'),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.text('Undo merge'),
      ),
      findsNothing,
      reason: 'The merge is already undone',
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await _flush(tester, 2);
  });
}
