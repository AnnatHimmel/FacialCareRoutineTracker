import 'package:flutter/material.dart';
import 'package:skincare_tracker/domain/entities/category.dart';
import 'package:skincare_tracker/domain/services/routine_service.dart';
import 'package:skincare_tracker/features/setup/product_selection_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skincare_tracker/core/l10n/generated/app_localizations.dart';
import 'package:skincare_tracker/domain/entities/collection_item.dart';
import 'package:skincare_tracker/domain/entities/master_product.dart';
import 'package:skincare_tracker/domain/entities/master_list_manifest.dart';
import 'package:skincare_tracker/domain/enums/collection_status.dart';
import 'package:skincare_tracker/domain/enums/slot.dart';
import 'package:skincare_tracker/domain/repositories/master_content_repository.dart';
import 'package:skincare_tracker/features/collection/collection_screen.dart';
import 'package:skincare_tracker/shared/providers/root_providers.dart';

class _RemovalService implements RoutineService {
  final removed = <Slot>[];
  @override
  Future<void> removeProduct({
    required String productId,
    required Slot slot,
  }) async {
    removed.add(slot);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'normal product toggle removes an unselected merge-owned shelf product',
    (tester) async {
      const product = MasterProduct(
        id: 'master',
        name: 'Shelf serum',
        categoryId: 'serum',
        isDeprecated: false,
        morningConfig: SlotConfig(order: 1, frequencyRule: DailyRule()),
      );
      const master = MasterContent(
        products: [product],
        categories: [Category(id: 'serum', name: 'Serums', order: 1)],
        rules: [],
        manifest: MasterListManifest(
          contentVersion: '1',
          appVersion: '1',
          changelog: [],
        ),
      );
      final service = _RemovalService();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            routineServiceProvider.overrideWithValue(service),
            masterContentRefreshProvider.overrideWithValue(() async {}),
            masterContentProvider.overrideWith((ref) async => master),
            allProductsProvider.overrideWith((ref) => Stream.value([product])),
            selectionsProvider(
              Slot.morning,
            ).overrideWith((ref) => Stream.value([])),
            selectionsProvider(
              Slot.evening,
            ).overrideWith((ref) => Stream.value([])),
            allSchedulesProvider.overrideWith((ref) => Stream.value([])),
            collectionItemsProvider.overrideWith(
              (ref) => Stream.value([
                CollectionItem(
                  id: 'merge-shelf-custom',
                  productId: 'master',
                  status: CollectionStatus.sealed,
                  paoMonths: 12,
                  lastModified: DateTime(2026),
                ),
              ]),
            ),
          ],
          child: const MaterialApp(
            locale: Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: ProductSelectionScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find
            .descendant(
              of: find.byKey(const Key('v3_row_master')),
              matching: find.byType(GestureDetector),
            )
            .last,
      );
      await tester.pumpAndSettle();
      expect(service.removed, Slot.values);
    },
  );
  for (final ownership in ['legacy-bottle', 'merge-shelf-custom']) {
    testWidgets('shelf ownership $ownership', (tester) async {
      const product = MasterProduct(
        id: 'master',
        name: 'Shelf serum',
        categoryId: 'serum',
        isDeprecated: false,
      );
      const master = MasterContent(
        products: [product],
        categories: [],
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
            masterContentProvider.overrideWith((ref) async => master),
            allProductsProvider.overrideWith((ref) => Stream.value([product])),
            selectionsProvider(
              Slot.morning,
            ).overrideWith((ref) => Stream.value([])),
            selectionsProvider(
              Slot.evening,
            ).overrideWith((ref) => Stream.value([])),
            productMatchSuggestionsProvider.overrideWith(
              (ref) => Stream.value([]),
            ),
            collectionItemsProvider.overrideWith(
              (ref) => Stream.value([
                CollectionItem(
                  id: ownership,
                  productId: 'master',
                  status: CollectionStatus.sealed,
                  paoMonths: 12,
                  lastModified: DateTime(2026),
                ),
              ]),
            ),
          ],
          child: const MaterialApp(
            locale: Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: CollectionScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Shelf serum'),
        ownership.startsWith('merge-shelf-') ? findsOneWidget : findsNothing,
      );
    });
  }
}
