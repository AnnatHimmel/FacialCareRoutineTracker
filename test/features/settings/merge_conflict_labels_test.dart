import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
// ignore: implementation_imports
import 'package:google_fonts/src/google_fonts_base.dart' as font_test;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skincare_tracker/core/l10n/generated/app_localizations.dart';
import 'package:skincare_tracker/domain/entities/user_custom_product.dart';
import 'package:skincare_tracker/domain/entities/user_data_export.dart';
import 'package:skincare_tracker/domain/repositories/user_data_repository.dart';
import 'package:skincare_tracker/domain/repositories/photo_repository.dart';
import 'package:skincare_tracker/domain/services/export_import_service.dart';
import 'package:skincare_tracker/features/settings/merge_conflict_screen.dart';
import 'package:skincare_tracker/shared/widgets/glow_card.dart';

class _UnusedUserRepo implements UserDataRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UnusedPhotoRepo implements PhotoRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ByteData fontFixture;
  final appAssets = <String, ByteData>{};
  late bool previousRuntimeFetching;
  final previousManifest = font_test.assetManifest;
  setUpAll(() async {
    previousRuntimeFetching = GoogleFonts.config.allowRuntimeFetching;
    GoogleFonts.config.allowRuntimeFetching = false;
    fontFixture = await rootBundle.load(
      'packages/cupertino_icons/assets/CupertinoIcons.ttf',
    );
    for (final key in [
      'AssetManifest.bin',
      'assets/images/app_icon_line_art.png',
    ]) {
      appAssets[key] = await rootBundle.load(key);
    }
    font_test.assetManifest = _TestFontManifest();
  });
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler('flutter/assets', (message) async {
          final key = const StringCodec().decodeMessage(message);
          if (_TestFontManifest.assets.contains(key)) return fontFixture;
          return appAssets[key];
        });
  });
  tearDownAll(() {
    GoogleFonts.config.allowRuntimeFetching = previousRuntimeFetching;
    font_test.assetManifest = previousManifest;
    font_test.clearCache();
  });
  for (final locale in ['en', 'he']) {
    for (final useArchive in [false, true]) {
      testWidgets(
        '$locale 360px 2x conflict body choice wraps, is accessible, and paints press feedback: $useArchive',
        (tester) async {
          tester.view.physicalSize = const Size(1600, 1200);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final product = UserCustomProduct(
            id: 'custom-id',
            name: 'My named serum',
            categoryId: 'serum',
            inMorning: true,
            inEvening: true,
            isDaily: true,
            lastModified: DateTime(2026),
          );
          final session = MergeSession(
            conflicts: [
              MergeConflict(
                recordId: product.id,
                recordType: 'customProducts',
                archiveRecord: product.toJson(),
                localRecord: product.toJson(),
              ),
            ],
            archiveData: UserDataExport(
              customProducts: [product],
              schemaVersion: '18',
              exportDate: '',
              appVersion: '',
              masterContentVersion: '',
              selections: [],
              schedules: [],
              overrides: [],
              dayRecords: [],
              skinLogs: [],
              mutedConflicts: [],
            ),
            photos: {},
            userRepo: _UnusedUserRepo(),
            photoRepo: _UnusedPhotoRepo(),
          );
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                pendingMergeSessionProvider.overrideWith((ref) => session),
              ],
              child: MaterialApp(
                locale: Locale(locale),
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: const MergeConflictScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final l = AppLocalizations.of(
            tester.element(find.byType(MergeConflictScreen)),
          )!;
          // Scope this test to the conflict content. The existing shared brand
          // app bar has independent narrow-screen/large-text constraints.
          final body = tester.widget<Scaffold>(find.byType(Scaffold)).body!;
          tester.view.physicalSize = const Size(360, 800);
          await tester.pumpWidget(
            MaterialApp(
              locale: Locale(locale),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(2)),
                child: child!,
              ),
              home: Scaffold(
                body: RepaintBoundary(
                  key: const ValueKey('conflict-body-paint'),
                  child: body,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final label = useArchive ? l.mergeUseArchive : l.mergeKeepLocal;
          final choice = find.text(label);
          await tester.ensureVisible(choice);
          await tester.pumpAndSettle();
          final text = tester.widget<Text>(choice);
          expect(
            text.maxLines,
            isNull,
            reason: 'Backup decisions must remain fully readable at 2x text',
          );
          expect(text.overflow, isNot(TextOverflow.ellipsis));
          final semantics = tester.ensureSemantics();
          try {
            final node = tester.getSemantics(choice);
            expect(node.flagsCollection.isButton, isTrue);
            expect(node.label, contains(label));
            expect(
              node.getSemanticsData().hasAction(SemanticsAction.tap),
              isTrue,
            );
            expect(node.rect.height, greaterThanOrEqualTo(48));
            expect(node.rect.width, greaterThanOrEqualTo(48));
            // This is the actual rendered decision body; callbacks belong to
            // the original screen state, so only their exposed action is tested.
            expect(tester.takeException(), isNull);
          } finally {
            semantics.dispose();
          }
          final boundary = find.byKey(const ValueKey('conflict-body-paint'));
          final card = find
              .ancestor(of: choice, matching: find.byType(GlowCard))
              .first;
          final interior = tester.getRect(card).deflate(16);
          final beforePress = await _paintedPixels(tester, boundary, interior);
          final press = await tester.startGesture(tester.getCenter(choice));
          try {
            // Establish the animation's first frame before advancing time.
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 120));
            // Scrollable tap recognition may defer onTapDown until 100ms;
            // advance one more frame to make the resulting ink visible.
            await tester.pump(const Duration(milliseconds: 120));
            final duringPress = await _paintedPixels(
              tester,
              boundary,
              interior,
            );
            expect(
              listEquals(beforePress, duringPress),
              isFalse,
              reason:
                  'Holding a decision card must visibly acknowledge the touch; '
                  'an ink effect hidden beneath an opaque card does not count',
            );
          } finally {
            // Cancel so this presentation fixture never invokes the callback
            // belonging to the original (now disposed) screen.
            await press.cancel();
            await tester.pumpAndSettle();
          }
        },
      );
    }
    for (final type in [
      'customProducts',
      'productMerges',
      'productMatchDecisions',
    ]) {
      testWidgets('$locale $type conflict uses name and translated label', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(1600, 1200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final product = UserCustomProduct(
          id: 'custom-secret-id',
          name: 'My named serum',
          categoryId: 'serum',
          inMorning: true,
          inEvening: true,
          isDaily: true,
          lastModified: DateTime(2026),
        );
        final record = type == 'customProducts'
            ? product.toJson()
            : <String, dynamic>{
                'customProductId': product.id,
                'masterProductId': 'master',
              };
        final session = MergeSession(
          conflicts: [
            MergeConflict(
              recordId: product.id,
              recordType: type,
              archiveRecord: record,
              localRecord: record,
            ),
          ],
          archiveData: UserDataExport(
            customProducts: [product],
            schemaVersion: '18',
            exportDate: '',
            appVersion: '',
            masterContentVersion: '',
            selections: [],
            schedules: [],
            overrides: [],
            dayRecords: [],
            skinLogs: [],
            mutedConflicts: [],
          ),
          photos: {},
          userRepo: _UnusedUserRepo(),
          photoRepo: _UnusedPhotoRepo(),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              pendingMergeSessionProvider.overrideWith((ref) => session),
            ],
            child: MaterialApp(
              locale: Locale(locale),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const MergeConflictScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('My named serum'), findsOneWidget);
        expect(
          find.textContaining('\u2068My named serum\u2069'),
          findsOneWidget,
          reason: 'The name must not reorder the sentence around it',
        );
        expect(find.textContaining(type), findsNothing);
        expect(find.textContaining('custom-secret-id'), findsNothing);
        expect(
          find.textContaining(
            locale == 'en' ? 'ID:' : '\u05de\u05d6\u05d4\u05d4:',
          ),
          findsNothing,
          reason: 'A product name must never be labelled as a record ID',
        );
        expect(
          find.textContaining(locale == 'en' ? 'Name:' : '\u05e9\u05dd:'),
          findsOneWidget,
        );
        final label = locale == 'en'
            ? {
                'customProducts': 'Custom product',
                'productMerges': 'Product merge and Undo',
                'productMatchDecisions': 'Product match answer',
              }[type]!
            : {
                'customProducts': 'מוצר אישי',
                'productMerges': 'מיזוג מוצר וביטולו',
                'productMatchDecisions': 'תשובה להתאמת מוצר',
              }[type]!;
        expect(find.textContaining(label), findsOneWidget);
      });
    }
  }
}
