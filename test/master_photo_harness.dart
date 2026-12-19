import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:google_fonts/google_fonts.dart';
// ignore: implementation_imports
import 'package:google_fonts/src/google_fonts_base.dart' as font_test;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const masterPhotoUrl =
    'https://example.supabase.co/storage/v1/object/public/products/master-photo.jpg';
const masterPhotoAsset = 'assets/images/products/master-photo.jpg';

/// Supplies one decodable photo, or deliberately omits it. No network is used:
/// tests invoke the network widget's documented loading/error presentation.
class MasterPhotoBundle extends CachingAssetBundle {
  MasterPhotoBundle({required this.hasPhoto});
  final bool hasPhoto;
  final requested = <String>[];

  @override
  Future<ByteData> load(String key) async {
    requested.add(key);
    if (key == 'AssetManifest.bin') {
      return const StandardMessageCodec().encodeMessage(<String, Object>{})!;
    }
    if (key == masterPhotoAsset && hasPhoto) {
      final bytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC',
      );
      return ByteData.sublistView(bytes);
    }
    throw FlutterError('Missing test asset: $key');
  }
}

Future<void> expectMasterPhotoState(
  WidgetTester tester,
  CachedNetworkImage networkImage, {
  required bool failed,
  required bool hasPhoto,
  IconData fallbackIcon = Icons.spa_outlined,
}) async {
  expect(networkImage.imageUrl, masterPhotoUrl);
  final bundle = MasterPhotoBundle(hasPhoto: hasPhoto);
  PaintingBinding.instance.imageCache.clear();
  PaintingBinding.instance.imageCache.clearLiveImages();
  await tester.pumpWidget(
    MaterialApp(
      home: DefaultAssetBundle(
        bundle: bundle,
        child: Scaffold(
          body: Center(
            child: Builder(
              builder: (context) => failed
                  ? networkImage.errorWidget!(
                      context,
                      masterPhotoUrl,
                      StateError('Offline'),
                    )
                  : networkImage.placeholder!(context, masterPhotoUrl),
            ),
          ),
        ),
      ),
    ),
  );
  // Real image decoding completes outside the fake widget-test clock.
  for (var attempt = 0; attempt < 30; attempt++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump();
    final decoded = tester
        .widgetList<RawImage>(find.byType(RawImage))
        .where((image) => image.image != null);
    if ((hasPhoto && decoded.isNotEmpty) ||
        (!hasPhoto && find.byIcon(fallbackIcon).evaluate().isNotEmpty)) {
      break;
    }
  }
  final decoded = tester
      .widgetList<RawImage>(find.byType(RawImage))
      .where((image) => image.image != null)
      .toList();
  if (hasPhoto) {
    expect(bundle.requested, contains(masterPhotoAsset));
    expect(
      decoded,
      hasLength(1),
      reason: 'The bundled master photo must actually decode and display.',
    );
    expect(decoded.single.image!.width, 1);
    expect(find.byIcon(fallbackIcon), findsNothing);
  } else {
    expect(decoded, isEmpty);
    expect(find.byIcon(fallbackIcon), findsOneWidget);
  }
  expect(tester.takeException(), isNull);
  await tester.pumpWidget(const SizedBox.shrink());
}

class _NoNetworkCache extends Fake implements BaseCacheManager {
  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) => const Stream<FileResponse>.empty();
}

class _PhotoTestFontManifest implements AssetManifest {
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

/// Registers isolated cache (and optionally font) fixtures for a test file.
void registerMasterPhotoFixtures({bool fonts = false}) {
  TestWidgetsFlutterBinding.ensureInitialized();
  final previousManifest = font_test.assetManifest;
  final previousFetching = GoogleFonts.config.allowRuntimeFetching;
  late ByteData fontFixture;
  final appAssets = <String, ByteData>{};
  setUpAll(() async {
    if (fonts) {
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
      font_test.assetManifest = _PhotoTestFontManifest();
    }
  });
  setUp(() {
    CachedNetworkImageProvider.defaultCacheManager = _NoNetworkCache();
    if (fonts) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMessageHandler('flutter/assets', (message) async {
            final key = const StringCodec().decodeMessage(message);
            if (_PhotoTestFontManifest.assets.contains(key)) return fontFixture;
            return appAssets[key];
          });
    }
  });
  tearDownAll(() {
    CachedNetworkImageProvider.defaultCacheManager = _NoNetworkCache();
    if (fonts) {
      GoogleFonts.config.allowRuntimeFetching = previousFetching;
      font_test.assetManifest = previousManifest;
      font_test.clearCache();
    }
  });
}
