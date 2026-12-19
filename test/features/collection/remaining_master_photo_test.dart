import 'package:cached_network_image/cached_network_image.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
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
import 'package:skincare_tracker/features/home/daily_home_screen.dart';
import 'package:skincare_tracker/features/setup/add_custom_product_sheet.dart';
import 'package:skincare_tracker/shared/providers/root_providers.dart';

import '../../master_photo_harness.dart';

const _content = MasterContent(
  products: [
    MasterProduct(
      id: 'master',
      name: 'Master serum',
      imageAsset: masterPhotoUrl,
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

Future<void> _flush(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 20));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
}

Future<void> _mount(
  WidgetTester tester, {
  required String locale,
  required bool shelf,
}) async {
  tester.view.physicalSize = const Size(1000, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final database = AppDatabase(NativeDatabase.memory());
  addTearDown(() => tester.runAsync(database.close));
  final repository = UserDataRepositoryImpl(database);
  await tester.runAsync(() async {
    await repository.upsertCustomProduct(
      UserCustomProduct(
        id: 'custom',
        name: 'My serum',
        categoryId: 'serum',
        inMorning: true,
        inEvening: false,
        isDaily: true,
        lastModified: DateTime(2026, 12, 19),
      ),
    );
    await repository.upsertSelection(
      ProductSelection(
        id: 'selection',
        productId: 'custom',
        slot: Slot.morning,
        isSelected: true,
        lastModified: DateTime(2026, 12, 19),
      ),
    );
    await RoutineService(repository).mergeCustomProduct(
      master: _content,
      customProductId: 'custom',
      masterProductId: 'master',
    );
  });
  final router = GoRouter(
    initialLocation: shelf ? '/collection' : '/today',
    routes: [
      GoRoute(path: '/collection', builder: (_, _) => const CollectionScreen()),
      GoRoute(path: '/today', builder: (_, _) => const DailyHomeScreen()),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        userDataRepositoryProvider.overrideWithValue(repository),
        masterContentProvider.overrideWith((ref) async => _content),
        masterContentRefreshProvider.overrideWithValue(() async {}),
        productMatchSuggestionsProvider.overrideWith((ref) => Stream.value([])),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        locale: Locale(locale),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    ),
  );
  await _flush(tester);
  if (shelf) {
    await tester.tap(find.text('Master serum'));
    await _flush(tester);
    expect(find.byType(AddCustomProductSheet), findsOneWidget);
    expect(
      find
          .text(lookupAppLocalizations(Locale(locale)).uc24UndoMerge)
          .hitTestable(),
      findsOneWidget,
      reason: 'The tested master hero belongs to the Shelf details with Undo.',
    );
  } else {
    await tester.tap(
      find.text(lookupAppLocalizations(Locale(locale)).homeViewImages),
    );
    await _flush(tester);
    expect(find.byKey(const ValueKey('tile_master')), findsOneWidget);
  }
}

void main() {
  registerMasterPhotoFixtures(fonts: true);
  setUp(() => SharedPreferences.setMockInitialValues({}));
  for (final locale in ['en', 'he']) {
    for (final shelf in [true, false]) {
      for (final failed in [false, true]) {
        for (final hasPhoto in [true, false]) {
          testWidgets(
            '$locale ${shelf ? "Shelf master hero" : "Daily Home master photo"} '
            '${failed ? "failed network" : "loading network"} '
            'with ${hasPhoto ? "bundled photo" : "no bundled photo"}',
            (tester) async {
              await _mount(tester, locale: locale, shelf: shelf);
              final network = tester.widget<CachedNetworkImage>(
                find
                    .descendant(
                      of: shelf
                          ? find.byType(AddCustomProductSheet)
                          : find.byKey(const ValueKey('tile_master')),
                      matching: find.byType(CachedNetworkImage),
                    )
                    .first,
              );
              expect(network.imageUrl, masterPhotoUrl);
              // Dispose the real route/provider tree and finish asynchronous
              // stream cancellation before exercising its image presentation.
              await tester.pumpWidget(const SizedBox.shrink());
              await _flush(tester);
              if (!failed) {
                expect(
                  network.placeholder,
                  isNotNull,
                  reason: 'The master photo has an offline loading fallback.',
                );
              }
              await expectMasterPhotoState(
                tester,
                network,
                failed: failed,
                hasPhoto: hasPhoto,
                fallbackIcon: shelf ? Icons.spa_rounded : Icons.spa_outlined,
              );
            },
          );
        }
      }
    }
  }
}
