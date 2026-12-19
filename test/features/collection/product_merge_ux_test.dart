import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:cached_network_image/cached_network_image.dart';
import '../../master_photo_harness.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart';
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
import 'package:skincare_tracker/core/theme/radiant_dew_theme.dart';
import 'package:skincare_tracker/core/theme/app_colors.dart';
import 'package:skincare_tracker/core/theme/app_typography.dart';
import 'package:skincare_tracker/core/utils/name_direction.dart';
import 'package:skincare_tracker/data/local/database/app_database.dart';
import 'package:skincare_tracker/data/repositories_impl/user_data_repository_impl.dart';
import 'package:skincare_tracker/domain/entities/category.dart';
import 'package:skincare_tracker/domain/entities/master_list_manifest.dart';
import 'package:skincare_tracker/domain/entities/master_product.dart';
import 'package:skincare_tracker/domain/entities/product_selection.dart';
import 'package:skincare_tracker/domain/entities/product_merge.dart';
import 'package:skincare_tracker/domain/services/routine_service.dart';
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

String _arb(String locale, String key) =>
    (jsonDecode(File('lib/core/l10n/app_$locale.arb').readAsStringSync())
            as Map<String, dynamic>)[key]
        as String? ??
    'MISSING LOCALIZED STRING: $key';

Future<void> _flush(WidgetTester tester, [int count = 12]) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 30));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
}

Future<void> _mount(
  WidgetTester tester,
  String locale,
  double scale, {
  bool chooser = false,
  String? cardKind,
  bool candidates = false,
  bool reducedMotion = false,
  bool removedSlot = true,
  String? masterImage,
  String customName = 'My serum',
  String masterName = 'Master serum',
  String? customBrand,
  String? masterBrand = 'Brand',
  List<MasterProduct>? manualProducts,
  Size viewport = const Size(360, 800),
}) async {
  tester.view.physicalSize = viewport;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final db = AppDatabase(NativeDatabase.memory());
  final repo = UserDataRepositoryImpl(db);
  addTearDown(() => tester.runAsync(db.close));
  await tester.runAsync(() async {
    await repo.upsertCustomProduct(
      UserCustomProduct(
        id: 'custom',
        name: customName,
        brand: customBrand,
        categoryId: 'serum',
        inMorning: true,
        inEvening: removedSlot,
        isDaily: true,
        comment: const {'en': 'Keep my private note. Full untruncated ending.'},
        lastModified: DateTime(2026),
      ),
    );
    for (final slot in Slot.values) {
      if (slot == Slot.evening && !removedSlot) continue;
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
  if (cardKind == 'undo') {
    await tester.runAsync(
      () => RoutineService(repo).mergeCustomProduct(
        master: _content,
        customProductId: 'custom',
        masterProductId: 'master',
        confirmRemovedSlots: true,
      ),
    );
  }
  final imageContent = MasterContent(
    products:
        manualProducts ??
        [
          _content.products.single.copyWith(
            name: masterName,
            brand: masterBrand,
            imageAsset: masterImage,
          ),
        ],
    categories: _content.categories,
    rules: _content.rules,
    manifest: _content.manifest,
  );
  final chooserContent = candidates
      ? MasterContent(
          products: [
            ...imageContent.products,
            const MasterProduct(
              id: 'master-two',
              name: 'Second matching serum',
              brand: 'Brand',
              categoryId: 'serum',
              isDeprecated: false,
              morningConfig: SlotConfig(order: 2, frequencyRule: DailyRule()),
            ),
          ],
          categories: _content.categories,
          rules: _content.rules,
          manifest: _content.manifest,
        )
      : imageContent;
  final custom = (await tester.runAsync(
    () => repo.watchCustomProducts().first,
  ))!.single;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        userDataRepositoryProvider.overrideWithValue(repo),
        if (cardKind == 'suggestion')
          productMatchSuggestionsProvider.overrideWith(
            (ref) => Stream.value([
              for (final product in chooserContent.products)
                ProductMatchSuggestion(custom, product),
            ]),
          ),
        masterContentProvider.overrideWith((ref) async => chooserContent),
      ],
      child: MaterialApp(
        theme: RadiantDewTheme.light(),
        locale: locale == 'he_MA' ? const Locale('he', 'MA') : Locale(locale),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: reducedMotion,
          ),
          child: RepaintBoundary(
            key: const ValueKey('merge-ux-paint'),
            child: child!,
          ),
        ),
        home: Scaffold(
          body: cardKind != null
              ? SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: cardKind == 'undo'
                        ? const ProductMergeUndoCards(masterProductId: 'master')
                        : const ProductMatchCards(),
                  ),
                )
              : chooser
              ? Builder(
                  builder: (context) => TextButton(
                    onPressed: () => showMasterProductChooser(
                      context,
                      customProductId: 'custom',
                      candidates: candidates ? chooserContent.products : null,
                    ),
                    child: const Text('Open chooser'),
                  ),
                )
              : const ProductMergeSheet(
                  customProductId: 'custom',
                  masterProductId: 'master',
                ),
        ),
      ),
    ),
  );
  await _flush(tester, 30);
  if (chooser) {
    await tester.tap(find.text('Open chooser'));
    await _flush(tester, 20);
  }
}

Future<void> _finish(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await _flush(tester, 5);
}

Finder _button(String text) => find
    .ancestor(
      of: find.text(text),
      matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
    )
    .first;

Future<Uint8List> _paintedPixels(
  WidgetTester tester,
  Finder boundaryFinder,
  Rect visibleRegion,
) async {
  final localRegion = visibleRegion.shift(-tester.getTopLeft(boundaryFinder));
  final boundary = tester.renderObject<RenderRepaintBoundary>(boundaryFinder);
  final pixels = await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      final rgba = bytes!.buffer.asUint8List();
      final left = localRegion.left.ceil().clamp(0, image.width);
      final right = localRegion.right.floor().clamp(0, image.width);
      final top = localRegion.top.ceil().clamp(0, image.height);
      final bottom = localRegion.bottom.floor().clamp(0, image.height);
      final rowBytes = (right - left) * 4;
      final cropped = Uint8List(rowBytes * (bottom - top));
      for (var y = top; y < bottom; y++) {
        cropped.setRange(
          (y - top) * rowBytes,
          (y - top + 1) * rowBytes,
          rgba,
          (y * image.width + left) * 4,
        );
      }
      return cropped;
    } finally {
      image.dispose();
    }
  });
  return pixels!;
}

/// Whether the first character of the text containing [name] is drawn left of
/// its last one, i.e. "10% Serum" is not reordered to "Serum 10%".
bool _readsLeftToRight(WidgetTester tester, String name) {
  final paragraph = tester.renderObject<RenderParagraph>(
    find
        .descendant(
          of: find.textContaining(name).first,
          matching: find.byType(RichText),
        )
        .first,
  );
  final text = paragraph.text.toPlainText();
  final start = text.indexOf(name);
  double x(int i) => paragraph
      .getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + 1))
      .first
      .left;
  return x(start) < x(start + name.length - 1);
}

double _firstLineTop(WidgetTester tester, String name) {
  final paragraph = tester.renderObject<RenderParagraph>(
    find.descendant(of: find.text(name), matching: find.byType(RichText)).first,
  );
  final start = paragraph.text.toPlainText().indexOf(name);
  final firstCharacter = paragraph
      .getBoxesForSelection(
        TextSelection(baseOffset: start, extentOffset: start + 1),
      )
      .first;
  return paragraph.localToGlobal(Offset(0, firstCharacter.top)).dy;
}

void main() {
  for (final locale in ['en', 'he', 'he_MA']) {
    testWidgets(
      '$locale manual picker ranks matches and keeps unavailable products visible',
      (tester) async {
        final products = [
          _content.products.single.copyWith(
            id: 'match',
            name: 'Vitamin C Serum',
          ),
          _content.products.single.copyWith(id: 'other', name: 'Aloe Gel'),
          const MasterProduct(
            id: 'evening',
            name: 'Evening Oil',
            categoryId: 'serum',
            isDeprecated: false,
            eveningConfig: SlotConfig(order: 1, frequencyRule: DailyRule()),
          ),
        ];
        await _mount(
          tester,
          locale,
          1,
          chooser: true,
          removedSlot: false,
          customName: 'Vitamin C Serum',
          manualProducts: products,
        );
        final l = AppLocalizations.of(tester.element(find.byType(TextField)))!;
        expect(find.text(l.uc24BestMatches), findsOneWidget);
        expect(find.text(l.uc24AllAppProducts), findsOneWidget);
        expect(find.text('Vitamin C Serum'), findsOneWidget);
        expect(
          tester.getTopLeft(find.text('Vitamin C Serum')).dy,
          lessThan(tester.getTopLeft(find.text('Aloe Gel')).dy),
        );
        await tester.enterText(find.byType(TextField), 'Evening');
        await _flush(tester);
        expect(find.text('Evening Oil'), findsOneWidget);
        expect(find.text(l.uc24UnavailableSlots), findsOneWidget);
        await tester.ensureVisible(find.text('Evening Oil'));
        await tester.tap(find.text('Evening Oil'));
        await _flush(tester);
        expect(find.byType(ProductMergeSheet), findsNothing);
        expect(tester.takeException(), isNull);
        await _finish(tester);
      },
    );
    testWidgets('$locale manual picker omits poor best guesses', (
      tester,
    ) async {
      await _mount(
        tester,
        locale,
        2,
        chooser: true,
        customName: 'My unrelated nickname',
      );
      final l = AppLocalizations.of(tester.element(find.byType(TextField)))!;
      expect(find.text(l.uc24BestMatches), findsNothing);
      expect(find.text(l.uc24AllAppProducts), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Master serum'),
        100,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .last,
      );
      expect(find.text('Master serum'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _finish(tester);
    });
  }
  for (final locale in ['en', 'he', 'he_MA']) {
    for (final screen in ['comparison', 'candidates', 'manual']) {
      for (final scale in [1.0, 2.0]) {
        testWidgets(
          '$locale $screen ${scale}x closes from header without Not now',
          (tester) async {
            await _mount(
              tester,
              locale,
              scale,
              chooser: screen != 'comparison',
              candidates: screen == 'candidates',
            );
            final l = AppLocalizations.of(
              tester.element(
                screen == 'comparison'
                    ? find.byType(ProductMergeSheet)
                    : find.byType(TextField),
              ),
            )!;
            expect(
              find.text(
                locale == 'en'
                    ? 'Not now'
                    : '\u05dc\u05d0 \u05e2\u05db\u05e9\u05d9\u05d5',
              ),
              findsNothing,
            );
            final close = find.byTooltip(l.uc24Close);
            expect(close.hitTestable(), findsOneWidget);
            final size = tester.getSize(close);
            expect(size.width, greaterThanOrEqualTo(48));
            expect(size.height, greaterThanOrEqualTo(48));
            final firstContent = screen == 'comparison'
                ? find.text('My serum')
                : find.byType(TextField);
            expect(
              tester.getBottomLeft(close).dy,
              lessThanOrEqualTo(tester.getTopLeft(firstContent).dy),
            );
            expect(
              find.text(l.uc24Close),
              findsNothing,
              reason: 'Close belongs to the header, not an answer footer',
            );
            expect(tester.takeException(), isNull);
            await _finish(tester);
          },
        );
      }
    }
    for (final scale in [1.0, 1.3]) {
      for (final customHasBrand in [false, true]) {
        for (final masterHasBrand in [false, true]) {
          testWidgets('$locale comparison name first lines align at ${scale}x '
              'customBrand=$customHasBrand masterBrand=$masterHasBrand', (
            tester,
          ) async {
            const customName = '10% Vitamin C Mine';
            const masterName = '20% Vitamin C Main';
            await _mount(
              tester,
              locale,
              scale,
              customName: customName,
              masterName: masterName,
              customBrand: customHasBrand ? 'Own Brand' : null,
              masterBrand: masterHasBrand ? 'App Brand' : null,
            );
            final own = find.text(customName);
            final master = find.text(masterName);
            final ownRect = tester.getRect(own);
            final masterRect = tester.getRect(master);
            expect(
              ownRect.right <= masterRect.left ||
                  masterRect.right <= ownRect.left,
              isTrue,
              reason: 'Comparison remains side by side at 360px and $scale',
            );
            expect(
              _firstLineTop(tester, customName),
              closeTo(_firstLineTop(tester, masterName), 0.5),
              reason:
                  'Names must share a reading line regardless of label '
                  'wrapping and whether either product has a brand',
            );
            for (final name in [customName, masterName]) {
              expect(_readsLeftToRight(tester, name), isTrue);
            }
            expect(tester.takeException(), isNull);
            await _finish(tester);
          });
        }
      }
    }
    testWidgets('$locale comparison remains readable stacked at 360px 2x', (
      tester,
    ) async {
      await _mount(
        tester,
        locale,
        2,
        customName: '10% Mine',
        masterName: '20% Main',
        customBrand: 'Own Brand',
        masterBrand: 'App Brand',
      );
      final own = tester.getRect(find.text('10% Mine'));
      final master = tester.getRect(find.text('20% Main'));
      expect(master.top, greaterThan(own.bottom));
      expect(own.center.dx, closeTo(master.center.dx, 0.5));
      for (final name in ['10% Mine', '20% Main']) {
        await tester.ensureVisible(find.text(name));
        await tester.pump();
        expect(find.text(name).hitTestable(), findsOneWidget);
        expect(_readsLeftToRight(tester, name), isTrue);
      }
      expect(tester.takeException(), isNull);
      await _finish(tester);
    });
  }

  test('a name follows its own script, not the app language', () {
    expect(nameDirection('10% Vitamin C Serum'), TextDirection.ltr);
    expect(nameDirection('סרום ויטמין C 10%'), TextDirection.rtl);
  });

  for (final screen in ['sheet', 'chooser', 'suggestion', 'undo']) {
    testWidgets('Hebrew $screen keeps "10%" at the start of an English name', (
      tester,
    ) async {
      const custom = '10% Mine';
      const master = '20% Main';
      await _mount(
        tester,
        'he',
        1,
        chooser: screen == 'chooser',
        cardKind: screen == 'suggestion' || screen == 'undo' ? screen : null,
        customName: custom,
        masterName: master,
      );
      for (final name in [
        if (screen != 'chooser') custom,
        if (screen != 'undo') master,
      ]) {
        expect(_readsLeftToRight(tester, name), isTrue, reason: name);
      }
      await _finish(tester);
    });
  }

  registerMasterPhotoFixtures();
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final locale in ['en', 'he', 'he_MA']) {
    for (final removedSlot in [false, true]) {
      testWidgets('$locale truthful disclosure with removed slot=$removedSlot', (
        tester,
      ) async {
        await _mount(tester, locale, 1, removedSlot: removedSlot);
        final expected = locale == 'en'
            ? 'Your history and this product’s order in the remaining routine are preserved. You can undo the merge for 30 days.'
            : 'ההיסטוריה ומיקום המוצר בשגרה שנותרה נשמרים. אפשר לבטל את המיזוג במשך 30 יום.';
        expect(find.text(expected), findsOneWidget);
        expect(
          find.byType(CheckboxListTile),
          removedSlot ? findsOneWidget : findsNothing,
        );
        expect(tester.takeException(), isNull);
        await _finish(tester);
      });
    }
  }
  for (final locale in ['en', 'he']) {
    testWidgets(
      '$locale slot loss has a single accessible warning treatment at 360px 2x',
      (tester) async {
        await _mount(tester, locale, 2);
        final acknowledgment = find.byType(CheckboxListTile);
        await tester.ensureVisible(acknowledgment);
        await tester.pump();
        final warning = find
            .ancestor(of: acknowledgment, matching: find.byType(GlowCard))
            .first;
        expect(tester.widget<GlowCard>(warning).color, AppColors.tertiaryFixed);
        final icon = find.descendant(
          of: warning,
          matching: find.byIcon(Icons.warning_amber_rounded),
        );
        expect(
          icon,
          findsOneWidget,
          reason:
              'Loss of a routine slot must not be communicated by colour alone',
        );
        expect(tester.widget<Icon>(icon).color, AppColors.tertiary);
        final message = find.descendant(
          of: acknowledgment,
          matching: find.byType(Text),
        );
        expect(
          message,
          findsOneWidget,
          reason:
              'Keep one explicit acknowledgement, not a repeated warning sentence',
        );
        expect(
          tester.widget<Text>(message).style?.color,
          AppColors.onTertiaryContainer,
        );
        final labelX = tester.getCenter(message).dx;
        final checkboxX = tester.getCenter(find.byType(Checkbox)).dx;
        expect(
          locale == 'he' ? checkboxX > labelX : checkboxX < labelX,
          isTrue,
        );
        expect(tester.takeException(), isNull);
        await _finish(tester);
      },
    );
    for (final scale in [1.0, 2.0]) {
      for (final candidates in [false, true]) {
        testWidgets(
          '$locale ${scale}x answer hints belong to their buttons candidates=$candidates',
          (tester) async {
            await _mount(
              tester,
              locale,
              scale,
              chooser: candidates,
              candidates: candidates,
            );
            final l = AppLocalizations.of(
              tester.element(
                candidates
                    ? find.byType(TextField)
                    : find.byType(ProductMergeSheet),
              ),
            )!;
            final pairs = [
              (
                candidates ? l.uc24NoneMatch : l.uc24DifferentProduct,
                _arb(
                  locale,
                  candidates ? 'uc24NoneMatchHint' : 'uc24DifferentProductHint',
                ),
              ),
            ];
            for (var i = 0; i < pairs.length; i++) {
              final (label, hintText) = pairs[i];
              final hint = find.text(hintText);
              if (candidates) {
                await tester.scrollUntilVisible(
                  hint,
                  100,
                  scrollable: find
                      .byWidgetPredicate(
                        (w) =>
                            w is Scrollable &&
                            w.axisDirection == AxisDirection.down,
                      )
                      .last,
                  maxScrolls: 25,
                );
              } else {
                await tester.ensureVisible(hint);
              }
              await tester.pump();
              final text = tester.widget<Text>(hint);
              expect(text.textAlign, TextAlign.center);
              expect(text.style?.fontSize, AppTypography.labelMd.fontSize);
              expect(text.style?.color, AppColors.onSurfaceVariant);
              final action = _button(label);
              final ownGap =
                  tester.getTopLeft(hint).dy - tester.getBottomLeft(action).dy;
              expect(ownGap, inInclusiveRange(0, 4));
              expect(
                tester.getCenter(hint).dx,
                closeTo(tester.getCenter(action).dx, 1),
              );
            }
            expect(tester.takeException(), isNull);
            await _finish(tester);
          },
        );
      }
    }
  }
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

  // Flutter's test HTTP client rejects requests locally. State checks use
  // deterministic callbacks and a fake bundle; they never contact Supabase.
  for (final locale in ['en', 'he']) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        '$locale $scale single match identifies both products and the master photo at 360px',
        (tester) async {
          await _mount(
            tester,
            locale,
            scale,
            cardKind: 'suggestion',
            masterImage: masterPhotoUrl,
          );
          final l = AppLocalizations.of(
            tester.element(find.byType(ProductMatchCards)),
          )!;
          expect(find.text('My serum'), findsOneWidget);
          expect(find.text('Master serum'), findsOneWidget);
          expect(find.text(l.uc24YourProduct), findsOneWidget);
          expect(find.text(l.uc24MasterProduct), findsOneWidget);
          final photos = find.byType(ProductThumb);
          expect(photos, findsNWidgets(2));
          final master = find.byWidgetPredicate(
            (w) => w is ProductThumb && w.imageAsset == masterPhotoUrl,
          );
          expect(master, findsOneWidget);
          expect(tester.getSize(master), const Size(48, 48));
          expect(tester.getSize(photos.first), const Size(48, 48));
          if (scale == 1) {
            expect(
              tester.getTopLeft(master).dy,
              closeTo(tester.getTopLeft(photos.first).dy, 1),
            );
          }
          for (final label in [l.uc24SameProduct, l.uc24DifferentProduct]) {
            final answer = _button(label);
            await tester.ensureVisible(answer);
            await tester.pump();
            expect(answer.hitTestable(), findsOneWidget);
            expect(tester.getSize(answer).height, greaterThanOrEqualTo(48));
          }
          expect(find.bySemanticsLabel(l.uc24CompareDetails), findsOneWidget);
          expect(tester.takeException(), isNull);
          await _finish(tester);
        },
      );
    }
    testWidgets(
      '$locale multiple matches do not favor one master on the Shelf card',
      (tester) async {
        await _mount(
          tester,
          locale,
          2,
          cardKind: 'suggestion',
          candidates: true,
        );
        final l = AppLocalizations.of(
          tester.element(find.byType(ProductMatchCards)),
        )!;
        expect(find.text('My serum'), findsOneWidget);
        expect(find.text('Master serum'), findsNothing);
        expect(find.text('Second matching serum'), findsNothing);
        expect(find.byType(ProductThumb), findsOneWidget);
        expect(find.text(l.uc24ChooseMatch(2)), findsOneWidget);
        expect(tester.takeException(), isNull);
        await _finish(tester);
      },
    );
  }

  for (final surface in ['comparison', 'candidates', 'manual', 'suggestion']) {
    for (final failed in [false, true]) {
      for (final hasPhoto in [true, false]) {
        testWidgets('master photo on $surface failed=$failed bundled=$hasPhoto', (
          tester,
        ) async {
          await _mount(
            tester,
            'en',
            1,
            chooser: surface == 'candidates' || surface == 'manual',
            cardKind: surface == 'suggestion' ? 'suggestion' : null,
            candidates: surface == 'candidates',
            masterImage: masterPhotoUrl,
          );
          final master = find.byWidgetPredicate(
            (w) => w is ProductThumb && w.imageAsset == masterPhotoUrl,
          );
          expect(
            master,
            findsOneWidget,
            reason:
                'The merge surface passes its chosen master imageAsset unchanged',
          );
          final networkFinder = find.descendant(
            of: master,
            matching: find.byType(CachedNetworkImage),
          );
          final network = tester.widget<CachedNetworkImage>(networkFinder);
          expect(network.imageUrl, masterPhotoUrl);
          await _finish(tester);
          await expectMasterPhotoState(
            tester,
            network,
            failed: failed,
            hasPhoto: hasPhoto,
          );
        });
      }
    }
  }

  for (final locale in ['en', 'he']) {
    testWidgets('$locale chooser row press feedback is visible', (
      tester,
    ) async {
      await _mount(tester, locale, 1, chooser: true);
      final row = find.text('Master serum');
      await tester.ensureVisible(row);
      await tester.pump();
      final boundary = find.byKey(const ValueKey('merge-ux-paint'));
      final card = find
          .ancestor(of: row, matching: find.byType(GlowCard))
          .first;
      // Stay inside rounded corners, excluding any ink leaking outside the card.
      final interior = tester.getRect(card).deflate(16);
      final beforePress = await _paintedPixels(tester, boundary, interior);
      expect(beforePress, isNotEmpty);
      final press = await tester.startGesture(tester.getCenter(row));
      try {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));
        // Scrollable rows defer tap-down recognition; advance the ink ticker too.
        await tester.pump(const Duration(milliseconds: 120));
        final duringPress = await _paintedPixels(tester, boundary, interior);
        expect(
          listEquals(beforePress, duringPress),
          isFalse,
          reason:
              'Holding a chooser row must visibly acknowledge the touch; hidden ink does not count',
        );
      } finally {
        await press.cancel();
        await _flush(tester);
      }
      await _finish(tester);
    });
    for (final candidateViewport in [
      const Size(360, 800),
      const Size(800, 360),
    ]) {
      testWidgets(
        '$locale multiple candidates remain reachable at $candidateViewport 2x with reduced motion',
        (tester) async {
          await _mount(
            tester,
            locale,
            2,
            chooser: true,
            candidates: true,
            viewport: candidateViewport,
            reducedMotion: true,
          );
          final l = AppLocalizations.of(
            tester.element(find.byType(TextField)),
          )!;
          expect(
            find.text(_arb(locale, 'uc24ChooseCandidateTitle')),
            findsOneWidget,
          );
          for (final name in ['Master serum', 'Second matching serum']) {
            final row = find.text(name);
            await tester.scrollUntilVisible(
              row,
              100,
              scrollable: find
                  .byWidgetPredicate(
                    (w) =>
                        w is Scrollable &&
                        w.axisDirection == AxisDirection.down,
                  )
                  .last,
              maxScrolls: 15,
            );
            await tester.pump();
            expect(row.hitTestable(), findsOneWidget);
          }
          for (final label in [l.uc24NoneMatch]) {
            await tester.scrollUntilVisible(
              find.text(label),
              100,
              scrollable: find
                  .byWidgetPredicate(
                    (w) =>
                        w is Scrollable &&
                        w.axisDirection == AxisDirection.down,
                  )
                  .last,
              maxScrolls: 20,
            );
            final action = _button(label);
            await tester.ensureVisible(action);
            await tester.pump();
            expect(action.hitTestable(), findsOneWidget);
            expect(tester.getSize(action).height, greaterThanOrEqualTo(48));
          }
          expect(find.text(_arb(locale, 'uc24NoneMatchHint')), findsOneWidget);
          expect(find.byTooltip(l.uc24Close).hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
          await _finish(tester);
        },
      );
    }
    for (final viewport in [const Size(800, 360), const Size(375, 800)]) {
      for (final chooser in [false, true]) {
        final scale = viewport.width > viewport.height ? 2.0 : 1.0;
        testWidgets(
          '$locale pre-delivery $viewport scale=$scale chooser=$chooser reduced motion',
          (tester) async {
            await _mount(
              tester,
              locale,
              scale,
              chooser: chooser,
              viewport: viewport,
              reducedMotion: true,
            );
            final context = tester.element(
              chooser
                  ? find.byType(BottomSheet)
                  : find.byType(ProductMergeSheet),
            );
            final l = AppLocalizations.of(context)!;
            expect(MediaQuery.disableAnimationsOf(context), isTrue);
            final actions = chooser
                ? <String>[]
                : [l.uc24CopyNotes, l.uc24SameProduct, l.uc24DifferentProduct];
            for (final label in actions) {
              final action = _button(label);
              await tester.ensureVisible(action);
              await tester.pump();
              expect(action.hitTestable(), findsOneWidget);
              expect(tester.getSize(action).height, greaterThanOrEqualTo(48));
            }
            if (chooser) {
              await tester.scrollUntilVisible(
                find.text('Master serum'),
                100,
                scrollable: find
                    .byWidgetPredicate(
                      (w) =>
                          w is Scrollable &&
                          w.axisDirection == AxisDirection.down,
                    )
                    .last,
                maxScrolls: 15,
              );
              await tester.pump();
              expect(find.text('Master serum').hitTestable(), findsOneWidget);
            }
            expect(tester.takeException(), isNull);
            await _finish(tester);
          },
        );
      }
    }

    testWidgets(
      '$locale comparison answer touch targets and permanent-dismiss distinction',
      (tester) async {
        await _mount(tester, locale, 1);
        final l = AppLocalizations.of(
          tester.element(find.byType(ProductMergeSheet)),
        )!;
        final answers = [
          _button(l.uc24SameProduct),
          _button(l.uc24DifferentProduct),
        ];
        for (final answer in answers) {
          await tester.ensureVisible(answer);
          await tester.pump();
          expect(tester.getSize(answer).height, greaterThanOrEqualTo(48));
        }
        for (var i = 1; i < answers.length; i++) {
          expect(
            tester.getTopLeft(answers[i]).dy -
                tester.getBottomLeft(answers[i - 1]).dy,
            greaterThanOrEqualTo(8),
          );
        }
        expect(
          find.widgetWithText(OutlinedButton, l.uc24DifferentProduct),
          findsOneWidget,
        );
        expect(
          find.text(_arb(locale, 'uc24DifferentProductHint')),
          findsOneWidget,
        );
        await _finish(tester);
      },
    );
    testWidgets('$locale notes action follows the directional content start', (
      tester,
    ) async {
      await _mount(tester, locale, 1);
      final l = AppLocalizations.of(
        tester.element(find.byType(ProductMergeSheet)),
      )!;
      final copy = _button(l.uc24CopyNotes);
      await tester.ensureVisible(copy);
      await tester.pump();
      final note = tester.getRect(
        find.text('Keep my private note. Full untruncated ending.'),
      );
      final button = tester.getRect(copy);
      final content = tester
          .getRect(find.text(l.uc24CopyNotes))
          .expandToInclude(
            tester.getRect(
              find.descendant(of: copy, matching: find.byType(Icon)).first,
            ),
          );
      expect(
        locale == 'he' ? note.right - content.right : content.left - note.left,
        inInclusiveRange(0, 16),
        reason:
            'The icon and label start within normal button padding of the notes',
      );
      expect(button.height, greaterThanOrEqualTo(48));
      await _finish(tester);
    });
    testWidgets(
      '$locale search empty state offers explicit recovery rather than claiming no eligible products',
      (tester) async {
        await _mount(tester, locale, 2, chooser: true);
        final l = AppLocalizations.of(tester.element(find.byType(TextField)))!;
        await tester.enterText(find.byType(TextField), 'zzzz-no-product');
        tester.view.viewInsets = const FakeViewPadding(bottom: 240);
        await _flush(tester);
        await tester.scrollUntilVisible(
          find.text(_arb(locale, 'uc24NoSearchResults')),
          100,
          scrollable: find
              .byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
              )
              .last,
          maxScrolls: 15,
        );
        expect(find.text(_arb(locale, 'uc24NoSearchResults')), findsOneWidget);
        expect(find.text(l.uc24NoEligibleProducts), findsNothing);
        final clear = _button(_arb(locale, 'uc24ClearSearch'));
        await tester.ensureVisible(clear);
        await tester.pump();
        expect(clear.hitTestable(), findsOneWidget);
        await tester.tap(clear);
        await _flush(tester);
        expect(find.text('Master serum'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await _finish(tester);
      },
    );
    testWidgets('$locale chooser rows announce a named button', (tester) async {
      await _mount(tester, locale, 1, chooser: true);
      final semantics = tester.ensureSemantics();
      try {
        final row = find.text('Master serum');
        expect(
          tester.getSemantics(row).getSemanticsData().flagsCollection.isButton,
          isTrue,
        );
      } finally {
        semantics.dispose();
      }
      await _finish(tester);
    });
    for (final scale in [1.0, 2.0]) {
      testWidgets(
        '$locale ${scale}x comparison separates disclosures and keeps all answers reachable at 360px',
        (tester) async {
          await _mount(tester, locale, scale);
          final l = AppLocalizations.of(
            tester.element(find.byType(ProductMergeSheet)),
          )!;
          for (final key in [
            'uc24MasterDetailsTitle',
            'uc24MasterDetailsBody',
            'uc24PersonalDetailsTitle',
            'uc24PersonalDetailsBody',
            'uc24HistoryTitle',
            'uc24HistoryBody',
          ]) {
            expect(find.text(_arb(locale, key)), findsOneWidget);
          }
          final note = find.text(
            'Keep my private note. Full untruncated ending.',
          );
          expect(note, findsOneWidget);
          expect(
            tester
                .widget<SelectableText>(
                  find.byWidgetPredicate(
                    (w) =>
                        w is SelectableText &&
                        w.data ==
                            'Keep my private note. Full untruncated ending.',
                  ),
                )
                .maxLines,
            isNull,
          );
          final copy = _button(l.uc24CopyNotes);
          await tester.ensureVisible(copy);
          await tester.pump();
          expect(tester.getSize(copy).height, greaterThanOrEqualTo(48));
          final noteRect = tester.getRect(note);
          final copyRect = tester
              .getRect(find.text(l.uc24CopyNotes))
              .expandToInclude(
                tester.getRect(
                  find.descendant(of: copy, matching: find.byType(Icon)).first,
                ),
              );
          expect(
            locale == 'he'
                ? noteRect.right - copyRect.right
                : copyRect.left - noteRect.left,
            inInclusiveRange(0, 16),
            reason: 'Copy aligns to the directional start of its notes',
          );
          final ack = find.byType(CheckboxListTile);
          expect(ack, findsOneWidget);
          final same = find.widgetWithText(FilledButton, l.uc24SameProduct);
          expect(tester.widget<FilledButton>(same).onPressed, isNull);
          await tester.ensureVisible(ack);
          await tester.pump();
          final checkX = tester.getCenter(find.byType(Checkbox)).dx;
          final labelX = tester
              .getCenter(find.descendant(of: ack, matching: find.byType(Text)))
              .dx;
          expect(locale == 'he' ? checkX > labelX : checkX < labelX, isTrue);
          await tester.tap(ack);
          await tester.pump();
          expect(tester.widget<FilledButton>(same).onPressed, isNotNull);
          expect(
            find.widgetWithText(OutlinedButton, l.uc24DifferentProduct),
            findsOneWidget,
          );
          for (final key in ['uc24DifferentProductHint']) {
            expect(find.text(_arb(locale, key)), findsOneWidget);
          }
          final answers = [same, _button(l.uc24DifferentProduct)];
          for (final answer in answers) {
            await tester.ensureVisible(answer);
            await tester.pump();
            expect(answer.hitTestable(), findsOneWidget);
            expect(tester.getSize(answer).height, greaterThanOrEqualTo(48));
          }
          for (var i = 1; i < answers.length; i++) {
            expect(
              tester.getTopLeft(answers[i]).dy -
                  tester.getBottomLeft(answers[i - 1]).dy,
              greaterThanOrEqualTo(8),
            );
          }
          expect(tester.takeException(), isNull);
          await _finish(tester);
        },
      );

      testWidgets(
        '$locale ${scale}x chooser search recovers from no results with accessible rows at 360px',
        (tester) async {
          await _mount(tester, locale, scale, chooser: true);
          final l = AppLocalizations.of(
            tester.element(find.byType(TextField)),
          )!;
          final title = find.text(l.uc24ReplaceProduct);
          expect(tester.widget<Text>(title).style?.color, AppColors.primary);
          final semantics = tester.ensureSemantics();
          try {
            final row = find.text('Master serum');
            await tester.scrollUntilVisible(
              row,
              100,
              scrollable: find
                  .byWidgetPredicate(
                    (w) =>
                        w is Scrollable &&
                        w.axisDirection == AxisDirection.down,
                  )
                  .last,
            );
            await tester.pump();
            expect(
              tester
                  .getSemantics(row)
                  .getSemanticsData()
                  .flagsCollection
                  .isButton,
              isTrue,
              reason: 'A chooser row announces that it can be activated',
            );
          } finally {
            semantics.dispose();
          }
          await tester.scrollUntilVisible(
            find.byType(TextField),
            -100,
            scrollable: find
                .byWidgetPredicate(
                  (w) =>
                      w is Scrollable && w.axisDirection == AxisDirection.down,
                )
                .last,
          );
          await tester.enterText(find.byType(TextField), 'zzzz-no-product');
          tester.view.viewInsets = const FakeViewPadding(bottom: 240);
          await _flush(tester);
          await tester.scrollUntilVisible(
            find.text(_arb(locale, 'uc24NoSearchResults')),
            100,
            scrollable: find
                .byWidgetPredicate(
                  (w) =>
                      w is Scrollable && w.axisDirection == AxisDirection.down,
                )
                .last,
            maxScrolls: 15,
          );
          expect(
            find.text(_arb(locale, 'uc24NoSearchResults')),
            findsOneWidget,
          );
          expect(find.text(l.uc24NoEligibleProducts), findsNothing);
          final clear = _button(_arb(locale, 'uc24ClearSearch'));
          await tester.ensureVisible(clear);
          await tester.pump();
          expect(clear.hitTestable(), findsOneWidget);
          expect(tester.getSize(clear).height, greaterThanOrEqualTo(48));
          await tester.tap(clear);
          await _flush(tester);
          expect(
            tester.widget<TextField>(find.byType(TextField)).controller!.text,
            isEmpty,
          );
          expect(find.text('Master serum'), findsOneWidget);
          final close = find.byTooltip(l.uc24Close);
          expect(close.hitTestable(), findsOneWidget);
          expect(tester.getSize(close).height, greaterThanOrEqualTo(48));
          expect(tester.takeException(), isNull);
          await tester.tap(close);
          await _flush(tester);
          expect(find.byType(TextField), findsNothing);
          await _finish(tester);
        },
      );
    }
    for (final kind in ['suggestion', 'undo']) {
      testWidgets(
        '$locale 2x $kind card has an outlined surface and accessible 48px action',
        (tester) async {
          await _mount(tester, locale, 2, cardKind: kind);
          final l = AppLocalizations.of(
            tester.element(find.byType(GlowCard).first),
          )!;
          final label = kind == 'undo' ? l.uc24UndoMerge : l.uc24SameProduct;
          final heading = find.text(
            kind == 'undo'
                ? l.uc24MergedFrom(isolateName('My serum'))
                : l.uc24MatchCount(1),
          );
          final action = _button(label);
          await tester.ensureVisible(action);
          await tester.pump();
          expect(action.hitTestable(), findsOneWidget);
          expect(tester.getSize(action).height, greaterThanOrEqualTo(48));
          final headingRect = tester.getRect(heading);
          final actionRect = tester.getRect(find.text(label));
          if (kind == 'undo') {
            expect(
              locale == 'he'
                  ? headingRect.right - actionRect.right
                  : actionRect.left - headingRect.left,
              inInclusiveRange(0, 16),
            );
          }
          final card = tester.widget<GlowCard>(
            find.ancestor(of: action, matching: find.byType(GlowCard)).first,
          );
          expect(card.border, isNotNull);
          expect(card.border!.top.width, greaterThan(0));
          expect(
            card.border!.top.color,
            isIn([AppColors.outline, AppColors.outlineVariant]),
          );
          expect(tester.takeException(), isNull);
          await _finish(tester);
        },
      );
    }
    testWidgets(
      '$locale comparison cards retain equal centered imagery and a visible outline',
      (tester) async {
        await _mount(tester, locale, 1);
        final thumbs = find.byType(ProductThumb);
        expect(thumbs, findsNWidgets(2));
        final cards = [
          find.byKey(const Key('comparison-card-custom')),
          find.byKey(const Key('comparison-card-master')),
        ];
        expect(
          tester.getSize(cards[0]).height,
          tester.getSize(cards[1]).height,
        );
        expect(tester.getSize(thumbs.at(0)), const Size(64, 64));
        expect(tester.getSize(thumbs.at(1)), const Size(64, 64));
        expect(
          tester.getTopLeft(thumbs.at(0)).dy,
          tester.getTopLeft(thumbs.at(1)).dy,
        );
        for (var i = 0; i < 2; i++) {
          expect(
            tester.getCenter(thumbs.at(i)).dx,
            tester.getCenter(cards[i]).dx,
          );
          final card = tester.widget<GlowCard>(cards[i]);
          expect(
            card.border,
            isNotNull,
            reason: 'Adjacent cards need a visible edge on the sheet surface',
          );
          expect(card.border!.top.width, greaterThan(0));
          expect(
            card.border!.top.color,
            isIn([AppColors.outline, AppColors.outlineVariant]),
          );
        }
        expect(tester.takeException(), isNull);
        await _finish(tester);
      },
    );
  }
}
