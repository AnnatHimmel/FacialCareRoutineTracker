import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skincare_tracker/domain/entities/user_custom_product.dart';
import 'package:skincare_tracker/domain/repositories/photo_repository.dart';
import 'package:skincare_tracker/shared/providers/root_providers.dart';
import 'package:skincare_tracker/shared/widgets/product_thumb.dart';

class _PhotoRepository extends Fake implements PhotoRepository {
  final result = Completer<Uint8List?>();
  final requestedKeys = <String>[];

  @override
  Future<Uint8List?> readPhoto(String key) {
    requestedKeys.add(key);
    return result.future;
  }
}

UserCustomProduct _custom(String? photoKey) => UserCustomProduct(
  id: 'custom',
  name: 'My serum',
  photoKey: photoKey,
  categoryId: 'serum',
  inMorning: true,
  inEvening: true,
  isDaily: true,
  lastModified: DateTime(2026),
);

Future<void> _mount(
  WidgetTester tester,
  _PhotoRepository repository,
  String? photoKey,
) async {
  final product = _custom(photoKey).toMasterProduct();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [photoRepositoryProvider.overrideWithValue(repository)],
      child: MaterialApp(
        home: Scaffold(
          body: Center(
            child: ProductThumb(imageAsset: product.imageAsset, size: 64),
          ),
        ),
      ),
    ),
  );
}

void _expectFallback(WidgetTester tester) {
  expect(find.byIcon(Icons.spa_outlined), findsOneWidget);
  expect(find.byType(Image), findsNothing);
  expect(tester.getSize(find.byType(ProductThumb)), const Size(64, 64));
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('custom without a photo uses the same 64px placeholder', (
    tester,
  ) async {
    final repository = _PhotoRepository();
    await _mount(tester, repository, null);
    _expectFallback(tester);
    expect(repository.requestedKeys, isEmpty);
  });

  testWidgets(
    'custom photo key reaches storage; loading becomes its own image without resizing',
    (tester) async {
      final repository = _PhotoRepository();
      await _mount(tester, repository, 'my-photo');
      expect(repository.requestedKeys, ['my-photo']);
      _expectFallback(tester);
      final bytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC',
      );
      repository.result.complete(bytes);
      await tester.pump();
      await tester.pump();
      final image = tester.widget<Image>(find.byType(Image));
      expect(image.image, isA<MemoryImage>());
      expect((image.image as MemoryImage).bytes, orderedEquals(bytes));
      expect(find.byIcon(Icons.spa_outlined), findsNothing);
      expect(tester.getSize(find.byType(ProductThumb)), const Size(64, 64));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final storageError in [false, true]) {
    testWidgets(
      'custom photo fallback stays 64px after ${storageError ? 'storage error' : 'missing file'}',
      (tester) async {
        final repository = _PhotoRepository();
        await _mount(tester, repository, 'my-photo');
        _expectFallback(tester);
        if (storageError) {
          repository.result.completeError(
            StateError('Photo storage unavailable'),
          );
        } else {
          repository.result.complete(null);
        }
        await tester.pump();
        await tester.pump();
        _expectFallback(tester);
      },
    );
  }
}
