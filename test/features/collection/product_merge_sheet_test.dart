import 'dart:convert';
import 'dart:io';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
// google_fonts exposes this manifest override specifically for offline tests.
// ignore: implementation_imports
import 'package:google_fonts/src/google_fonts_base.dart' as font_test;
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
import 'package:skincare_tracker/features/collection/product_merge_sheet.dart';
import 'package:skincare_tracker/shared/providers/root_providers.dart';
import 'package:skincare_tracker/shared/widgets/glow_card.dart';
import 'package:skincare_tracker/shared/widgets/product_thumb.dart';

const _content = MasterContent(
  products: [
    MasterProduct(
      id: 'master',
      name: 'Master serum',
      brand: 'Brand',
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

// Behavior tests use a bundled font fixture; no network font fetch is needed.
class _TestFontManifest implements AssetManifest {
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ByteData fontFixture;
  late bool previousRuntimeFetching;
  final previousManifest = font_test.assetManifest;
  setUpAll(() async {
    previousRuntimeFetching = GoogleFonts.config.allowRuntimeFetching;
    GoogleFonts.config.allowRuntimeFetching = false;
    fontFixture = await rootBundle.load(
      'packages/cupertino_icons/assets/CupertinoIcons.ttf',
    );
    font_test.assetManifest = _TestFontManifest();
  });
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler('flutter/assets', (message) async {
          final key = const StringCodec().decodeMessage(message);
          if (_TestFontManifest.assets.contains(key)) return fontFixture;
          return null;
        });
  });
  tearDownAll(() {
    GoogleFonts.config.allowRuntimeFetching = previousRuntimeFetching;
    font_test.assetManifest = previousManifest;
    font_test.clearCache();
  });
  for (final locale in ['en', 'he']) {
    testWidgets(
      'UC24 $locale discloses replacement and copies personal notes before confirmation',
      (tester) async {
        // Phone width: the Hebrew master-list label wraps to two lines.
        tester.view.physicalSize = const Size(400, 1600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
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
              inEvening: true,
              isDaily: true,
              comment: const {'en': 'Keep my private note'},
              lastModified: DateTime(2026),
            ),
          );
          for (final slot in Slot.values) {
            await repo.upsertSelection(
              ProductSelection(
                id: 'custom-${slot.name}',
                productId: 'custom',
                slot: slot,
                isSelected: true,
                lastModified: DateTime(2026),
              ),
            );
          }
        });
        String? copied;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copied = (call.arguments as Map)['text'] as String;
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              userDataRepositoryProvider.overrideWithValue(repo),
              masterContentProvider.overrideWith((ref) async => _content),
            ],
            child: MaterialApp(
              locale: Locale(locale),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const Scaffold(
                body: ProductMergeSheet(
                  customProductId: 'custom',
                  masterProductId: 'master',
                ),
              ),
            ),
          ),
        );
        // Start providers in fake time, then let SQLite futures finish in real time.
        for (
          var i = 0;
          i < 30 && find.text('My serum').evaluate().isEmpty;
          i++
        ) {
          await tester.pump(const Duration(milliseconds: 20));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
        }
        await tester.pump();
        final context = tester.element(find.byType(ProductMergeSheet));
        final l10n = AppLocalizations.of(context)!;
        expect(
          Directionality.of(context),
          locale == 'he' ? TextDirection.rtl : TextDirection.ltr,
        );
        expect(find.text('My serum'), findsOneWidget);
        expect(find.text('Master serum'), findsOneWidget);
        final thumbs = find.byType(ProductThumb);
        expect(thumbs, findsNWidgets(2));
        final cards = [
          for (var i = 0; i < 2; i++)
            find.ancestor(of: thumbs.at(i), matching: find.byType(GlowCard)),
        ];
        expect(
          tester.getTopLeft(thumbs.at(0)).dy,
          tester.getTopLeft(thumbs.at(1)).dy,
          reason: 'Both images line up even when one label wraps',
        );
        expect(tester.getSize(thumbs.at(0)), tester.getSize(thumbs.at(1)));
        expect(
          tester.getSize(cards[0]).height,
          tester.getSize(cards[1]).height,
        );
        for (var i = 0; i < 2; i++) {
          expect(
            tester.getCenter(thumbs.at(i)).dx,
            moreOrLessEquals(tester.getCenter(cards[i]).dx, epsilon: 0.5),
          );
          expect(
            find.ancestor(
              of: thumbs.at(i),
              matching: find.byKey(const Key('comparison-image-ring')),
            ),
            findsOneWidget,
            reason: 'The placeholder blends into the card without an outline',
          );
        }
        for (final label in [l10n.uc24YourProduct, l10n.uc24MasterProduct]) {
          expect(
            tester.widget<Text>(find.text(label)).textAlign,
            TextAlign.center,
          );
        }
        final translated =
            jsonDecode(File('lib/core/l10n/app_$locale.arb').readAsStringSync())
                as Map<String, dynamic>;
        for (final key in [
          'uc24MasterDetailsTitle',
          'uc24MasterDetailsBody',
          'uc24PersonalDetailsTitle',
          'uc24PersonalDetailsBody',
          'uc24HistoryTitle',
          'uc24HistoryBody',
        ]) {
          expect(
            find.text(translated[key] as String? ?? 'MISSING: $key'),
            findsOneWidget,
          );
        }
        expect(find.text('Keep my private note'), findsOneWidget);
        final copy = find.text(l10n.uc24CopyNotes);
        await tester.ensureVisible(copy);
        await tester.tap(copy);
        await tester.pump();
        expect(copied, 'Keep my private note');
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text(l10n.uc24NotesCopied), findsOneWidget);
        expect(
          find.byType(SnackBar),
          findsNothing,
          reason:
              'Copy feedback must not cover the merge choices or queue Undo',
        );
        expect(
          find.descendant(
            of: find.byType(ProductMergeSheet),
            matching: find.text(l10n.uc24NotesCopied),
          ),
          findsOneWidget,
          reason: 'The confirmation belongs inside the comparison sheet',
        );
        expect(
          find.ancestor(
            of: find.text(l10n.uc24NotesCopied),
            matching: find.byWidgetPredicate(
              (w) => w is Semantics && w.properties.liveRegion == true,
            ),
          ),
          findsWidgets,
        );
        final same = find.widgetWithText(FilledButton, l10n.uc24SameProduct);
        expect(
          tester.widget<FilledButton>(same).onPressed,
          isNull,
          reason:
              'Leaving the occupied evening slot requires explicit acknowledgement',
        );
        final acknowledgment = find.byType(CheckboxListTile);
        expect(acknowledgment, findsOneWidget);
        expect(tester.widget<CheckboxListTile>(acknowledgment).value, isFalse);
        final boxX = tester.getCenter(find.byType(Checkbox)).dx;
        final textX = tester
            .getCenter(
              find.descendant(of: acknowledgment, matching: find.byType(Text)),
            )
            .dx;
        expect(
          locale == 'he' ? boxX > textX : boxX < textX,
          isTrue,
          reason:
              'The checkbox leads the text: right in Hebrew, left in English',
        );
        await tester.ensureVisible(acknowledgment);
        await tester.tap(acknowledgment);
        await tester.pump();
        expect(tester.widget<FilledButton>(same).onPressed, isNotNull);
        expect(find.text(l10n.uc24DifferentProduct), findsOneWidget);
        expect(find.text(l10n.uc24NotNow), findsOneWidget);
        final products = await tester.runAsync(
          () => repo.watchCustomProducts().first,
        );
        expect(
          products!.single.isDeprecated,
          isFalse,
          reason: 'Preview and copying never merge',
        );
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
