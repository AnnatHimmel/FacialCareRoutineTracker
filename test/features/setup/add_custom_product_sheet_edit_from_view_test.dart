import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skincare_tracker/core/l10n/generated/app_localizations.dart';
import 'package:skincare_tracker/domain/entities/category.dart';
import 'package:skincare_tracker/domain/entities/category_override.dart';
import 'package:skincare_tracker/domain/entities/master_list_manifest.dart';
import 'package:skincare_tracker/domain/entities/master_product.dart';
import 'package:skincare_tracker/domain/entities/muted_conflict.dart';
import 'package:skincare_tracker/domain/entities/order_override.dart';
import 'package:skincare_tracker/domain/entities/product_selection.dart';
import 'package:skincare_tracker/domain/entities/user_custom_product.dart';
import 'package:skincare_tracker/domain/entities/weekday_schedule.dart';
import 'package:skincare_tracker/domain/enums/slot.dart';
import 'package:skincare_tracker/domain/repositories/master_content_repository.dart';
import 'package:skincare_tracker/domain/repositories/photo_repository.dart';
import 'package:skincare_tracker/domain/repositories/user_data_repository.dart';
import 'package:skincare_tracker/domain/services/product_classifier.dart';
import 'package:skincare_tracker/features/setup/add_custom_product_sheet.dart';
import 'package:skincare_tracker/shared/providers/root_providers.dart';
import 'package:skincare_tracker/shared/widgets/product_thumb.dart';

// ── Fakes ─────────────────────────────────────────────────────────────────────

class _FakeMCR implements MasterContentRepository {
  final MasterContent content;
  _FakeMCR(this.content);
  @override
  Future<MasterContent> load() async => content;
}

/// Stateful in-memory repository. Rows are keyed by their `id` (the DB primary
/// key), so upserting a row with a different id adds a new row.
class _MemoryUDR extends Fake implements UserDataRepository {
  final Map<String, UserCustomProduct> customs = {};
  final Map<String, ProductSelection> selections = {};
  final Map<String, WeekdaySchedule> schedules = {};
  final Map<String, OrderOverride> orderOverrides = {};

  final List<UserCustomProduct> upserted = [];
  final List<String> deletedIds = [];

  /// When set, every watchCustomProducts() stream waits for it before emitting.
  Completer<void>? customsGate;

  @override
  Stream<List<UserCustomProduct>> watchCustomProducts() async* {
    final gate = customsGate;
    if (gate != null) await gate.future;
    yield customs.values.toList();
  }

  @override
  Future<void> upsertCustomProduct(UserCustomProduct p) async {
    upserted.add(p);
    customs[p.id] = p;
  }

  @override
  Future<void> deleteCustomProduct(String id) async {
    deletedIds.add(id);
    customs.remove(id);
  }

  @override
  Stream<List<ProductSelection>> watchSelections(Slot slot) => Stream.value(
      selections.values.where((s) => s.slot == slot).toList());

  @override
  Future<void> upsertSelection(ProductSelection s) async =>
      selections[s.id] = s;

  @override
  Stream<List<WeekdaySchedule>> watchAllSchedules() =>
      Stream.value(schedules.values.toList());

  @override
  Future<void> upsertSchedule(WeekdaySchedule s) async => schedules[s.id] = s;

  @override
  Stream<OrderOverride?> watchOrderOverride(Slot slot) => Stream.value(
      orderOverrides.values
          .where((o) => o.slot == slot && o.weekday == null)
          .firstOrNull);

  @override
  Stream<List<OrderOverride>> watchPerDayOrderOverrides(Slot slot) =>
      Stream.value(orderOverrides.values
          .where((o) => o.slot == slot && o.weekday != null)
          .toList());

  @override
  Future<void> upsertOrderOverride(OrderOverride o) async =>
      orderOverrides[o.id] = o;

  @override
  Future<void> deleteOrderOverride(Slot slot) async =>
      orderOverrides.removeWhere((_, o) => o.slot == slot && o.weekday == null);

  @override
  Future<void> deletePerDayOrderOverride(Slot slot, int weekday) async =>
      orderOverrides
          .removeWhere((_, o) => o.slot == slot && o.weekday == weekday);

  @override
  Future<OrderOverride?> getEffectiveOrderOverride(
          Slot slot, int weekday) async =>
      null;

  @override
  Stream<List<MutedConflict>> watchMutedConflicts() => Stream.value([]);

  @override
  Stream<List<CategoryOverride>> watchCategoryOverrides() => Stream.value([]);
}

class _MemoryPhotos implements PhotoRepository {
  final Map<String, Uint8List> store = {};
  final List<(String, Uint8List)> saved = [];

  @override
  Future<void> savePhoto(String key, Uint8List bytes) async {
    saved.add((key, bytes));
    store[key] = bytes;
  }

  @override
  Future<Uint8List?> readPhoto(String key) async => store[key];

  @override
  Future<void> deletePhoto(String key) async => store.remove(key);

  @override
  Future<List<String>> listAllKeys() async => store.keys.toList();
}

// ── Helpers ───────────────────────────────────────────────────────────────────

final Uint8List _pngRed = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC');
final Uint8List _pngBlue = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGNgYPgPAAEDAQAIicLsAAAAAElFTkSuQmCC');

const _catA = 'cat-a';
const _catB = 'cat-b';
const _nameCatB = 'קטגוריה ב';

final _l = lookupAppLocalizations(const Locale('he'));

MasterContent _master() => const MasterContent(
      products: [],
      categories: [
        Category(id: _catA, name: 'קטגוריה א', order: 1),
        Category(id: _catB, name: _nameCatB, order: 2),
      ],
      subcategories: [],
      rules: [],
      manifest: MasterListManifest(
        contentVersion: '1.0.0',
        appVersion: '1.0.0',
        changelog: [],
      ),
    );

UserCustomProduct _custom({
  String id = 'cp-1',
  String? photoKey,
  bool inMorning = true,
  bool inEvening = true,
  bool isDaily = true,
  int? maxTimesPerWeek,
  Map<String, String>? comment = const {'he': 'הערה', 'en': 'note'},
}) =>
    UserCustomProduct(
      id: id,
      brand: 'BrandX',
      name: 'My Serum',
      photoKey: photoKey,
      categoryId: _catA,
      inMorning: inMorning,
      inEvening: inEvening,
      isDaily: isDaily,
      maxTimesPerWeek: maxTimesPerWeek,
      lastModified: DateTime(2026, 1, 1),
      comment: comment,
      ingredients: 'Aqua, Glycerin',
    );

ProductSelection _sel(String id, String productId, Slot slot, bool on) =>
    ProductSelection(
      id: id,
      productId: productId,
      slot: slot,
      isSelected: on,
      lastModified: DateTime(2026, 1, 1),
    );

class _Harness {
  final _MemoryUDR udr = _MemoryUDR();
  final _MemoryPhotos photos = _MemoryPhotos();
}

/// Pumps a page with a button that opens the sheet via showModalBottomSheet
/// (so closing is observable) plus an optional ProductThumb behind it.
Future<void> _pumpPage(
  WidgetTester tester,
  _Harness h, {
  required UserCustomProduct product,
  MasterProduct? viewProduct,
  String? thumbAsset,
}) async {
  tester.view.physicalSize = const Size(1000, 4000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final vp = viewProduct ?? product.toMasterProduct();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      masterContentRepositoryProvider
          .overrideWithValue(_FakeMCR(_master())),
      userDataRepositoryProvider.overrideWithValue(h.udr),
      photoRepositoryProvider.overrideWithValue(h.photos),
      productClassifierProvider.overrideWith(
          (ref) async => ProductClassifier.fromSubcategories([])),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('he'),
      home: Scaffold(
        body: Builder(
          builder: (ctx) => Column(
            children: [
              if (thumbAsset != null) ProductThumb(imageAsset: thumbAsset),
              ElevatedButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: ctx,
                  isScrollControlled: true,
                  builder: (_) => AddCustomProductSheet(
                    viewProduct: vp,
                    isUserProduct: true,
                  ),
                ),
                child: const Text('open-sheet'),
              ),
            ],
          ),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.text('open-sheet'));
  await tester.pumpAndSettle();
  // Harness sanity: the sheet is open and read-only (pencil visible).
  expect(find.byType(AddCustomProductSheet), findsOneWidget);
  expect(find.byIcon(Icons.edit_rounded), findsOneWidget);
}

Future<void> _tapEdit(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.edit_rounded));
  await tester.pumpAndSettle();
  // Harness sanity: edit mode shows the save button.
  expect(find.text(_l.customProductEditSave), findsOneWidget);
}

Future<void> _tapVisible(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> _changeCategoryToB(WidgetTester tester) async {
  final dd = find.byType(DropdownButton<String>).first;
  await _tapVisible(tester, dd);
  await tester.tap(find.text(_nameCatB).last);
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester) =>
    _tapVisible(tester, find.text(_l.customProductEditSave));

void _expectClosedCleanly(WidgetTester tester) {
  expect(find.byType(AddCustomProductSheet), findsNothing,
      reason: 'sheet should close after the action');
  expect(tester.takeException(), isNull);
}

void main() {
  group('AddCustomProductSheet — edit from view mode', () {
    testWidgets('1. category change saves and keeps all other fields',
        (tester) async {
      final h = _Harness();
      final p = _custom(photoKey: 'custom_product_cp-1');
      h.udr.customs[p.id] = p;
      h.photos.store['custom_product_cp-1'] = _pngRed;
      await _pumpPage(tester, h, product: p);
      await _tapEdit(tester);
      await _changeCategoryToB(tester);
      await _save(tester);

      expect(h.udr.upserted, hasLength(1));
      final s = h.udr.upserted.single;
      expect(s.id, 'cp-1');
      expect(s.categoryId, _catB);
      expect(s.photoKey, 'custom_product_cp-1');
      expect(s.comment, {'he': 'הערה', 'en': 'note'});
      expect(s.brand, 'BrandX');
      expect(s.name, 'My Serum');
      expect(s.ingredients, 'Aqua, Glycerin');
      expect(s.inMorning, isTrue);
      expect(s.inEvening, isTrue);
      expect(s.isDaily, isTrue);
      expect(s.maxTimesPerWeek, isNull);
      _expectClosedCleanly(tester);
    });

    testWidgets('2. stored product arriving late is still honoured on save',
        (tester) async {
      final h = _Harness();
      final p = _custom(photoKey: 'custom_product_cp-1');
      h.udr.customs[p.id] = p;
      h.photos.store['custom_product_cp-1'] = _pngRed;
      h.udr.customsGate = Completer<void>();
      await _pumpPage(tester, h, product: p);
      await tester.tap(find.byIcon(Icons.edit_rounded));
      await tester.pumpAndSettle();
      // Still pending: stay read-only rather than edit from partial data.
      expect(find.text(_l.customProductEditSave), findsNothing);
      h.udr.customsGate!.complete();
      await tester.pumpAndSettle();
      expect(find.text(_l.customProductEditSave), findsOneWidget);
      await _changeCategoryToB(tester);
      await _save(tester);

      expect(h.udr.upserted, hasLength(1));
      final s = h.udr.upserted.single;
      expect(s.categoryId, _catB);
      expect(s.photoKey, 'custom_product_cp-1');
      expect(s.comment, {'he': 'הערה', 'en': 'note'});
      _expectClosedCleanly(tester);
    });

    testWidgets('3. stored product not found: photo key from viewProduct kept',
        (tester) async {
      final h = _Harness(); // repo holds no customs → watch emits []
      final p = _custom(photoKey: 'some-key');
      await _pumpPage(tester, h, product: p);
      await _tapEdit(tester);
      await _changeCategoryToB(tester);
      await _save(tester);

      expect(h.udr.upserted, hasLength(1));
      expect(h.udr.upserted.single.categoryId, _catB);
      expect(h.udr.upserted.single.photoKey, 'some-key');
      _expectClosedCleanly(tester);
    });

    testWidgets('4. weekly-max product in no slot keeps its frequency',
        (tester) async {
      final h = _Harness();
      final p = _custom(
          inMorning: false,
          inEvening: false,
          isDaily: false,
          maxTimesPerWeek: 2);
      h.udr.customs[p.id] = p;
      await _pumpPage(tester, h, product: p);
      await _tapEdit(tester);
      await _changeCategoryToB(tester);
      await _save(tester);

      expect(h.udr.upserted, hasLength(1));
      final s = h.udr.upserted.single;
      expect(s.inMorning, isFalse);
      expect(s.inEvening, isFalse);
      expect(s.isDaily, isFalse);
      expect(s.maxTimesPerWeek, 2);
      _expectClosedCleanly(tester);
    });

    testWidgets('5. existing weekday schedule is not replaced or duplicated',
        (tester) async {
      final h = _Harness();
      final p = _custom(
          inMorning: true,
          inEvening: false,
          isDaily: false,
          maxTimesPerWeek: 2);
      h.udr.customs[p.id] = p;
      h.udr.schedules['sched-1'] = WeekdaySchedule(
        id: 'sched-1',
        productId: p.id,
        slot: Slot.morning,
        weekdays: const {1, 4},
        lastModified: DateTime(2026, 1, 1),
      );
      await _pumpPage(tester, h, product: p);
      await _tapEdit(tester);
      await _changeCategoryToB(tester);
      await _save(tester);

      expect(h.udr.upserted, hasLength(1));
      expect(h.udr.schedules.keys.toList(), ['sched-1']);
      expect(h.udr.schedules['sched-1']!.weekdays, {1, 4});
      _expectClosedCleanly(tester);
    });

    testWidgets('6. existing selection rows keep their isSelected value',
        (tester) async {
      final h = _Harness();
      final p = _custom(inMorning: true, inEvening: true);
      h.udr.customs[p.id] = p;
      h.udr.selections['sel-am'] = _sel('sel-am', p.id, Slot.morning, true);
      h.udr.selections['sel-pm'] = _sel('sel-pm', p.id, Slot.evening, false);
      await _pumpPage(tester, h, product: p);
      await _tapEdit(tester);
      await _changeCategoryToB(tester);
      await _save(tester);

      expect(h.udr.upserted, hasLength(1));
      expect(h.udr.selections.keys.toSet(), {'sel-am', 'sel-pm'});
      expect(h.udr.selections['sel-am']!.isSelected, isTrue);
      expect(h.udr.selections['sel-pm']!.isSelected, isFalse);
      _expectClosedCleanly(tester);
    });

    testWidgets('7. turning the morning pill off deselects morning',
        (tester) async {
      final h = _Harness();
      final p = _custom(inMorning: true, inEvening: true);
      h.udr.customs[p.id] = p;
      h.udr.selections['sel-am'] = _sel('sel-am', p.id, Slot.morning, true);
      h.udr.selections['sel-pm'] = _sel('sel-pm', p.id, Slot.evening, true);
      await _pumpPage(tester, h, product: p);
      await _tapEdit(tester);
      await _tapVisible(tester, find.text('שגרת בוקר').first);
      await _save(tester);

      expect(h.udr.upserted, hasLength(1));
      expect(h.udr.upserted.single.inMorning, isFalse);
      expect(h.udr.upserted.single.inEvening, isTrue);
      expect(h.udr.selections['sel-am']!.isSelected, isFalse);
      expect(h.udr.selections['sel-pm']!.isSelected, isTrue);
      _expectClosedCleanly(tester);
    });

    testWidgets('8. a manual order override keeps the product position',
        (tester) async {
      final h = _Harness();
      final p = _custom(inMorning: true, inEvening: false);
      h.udr.customs[p.id] = p;
      h.udr.selections['sel-am'] = _sel('sel-am', p.id, Slot.morning, true);
      h.udr.orderOverrides['order-global-morning'] = OrderOverride(
        id: 'order-global-morning',
        slot: Slot.morning,
        orderedProductIds: ['x', p.id, 'y'],
        lastModified: DateTime(2026, 1, 1),
      );
      await _pumpPage(tester, h, product: p);
      await _tapEdit(tester);
      await _changeCategoryToB(tester);
      await _save(tester);

      expect(h.udr.upserted, hasLength(1));
      expect(h.udr.orderOverrides['order-global-morning']!.orderedProductIds,
          ['x', p.id, 'y']);
      _expectClosedCleanly(tester);
    });

    testWidgets('9. stored photo shown in edit form; removing it clears key',
        (tester) async {
      final h = _Harness();
      final p = _custom(photoKey: 'custom_product_cp-1');
      h.udr.customs[p.id] = p;
      h.photos.store['custom_product_cp-1'] = _pngRed;
      await _pumpPage(tester, h, product: p);
      await _tapEdit(tester);

      expect(find.text(_l.customProductRemovePhoto), findsOneWidget,
          reason: 'stored photo should be loaded into the edit form');

      await _tapVisible(tester, find.text(_l.customProductRemovePhoto));
      await _save(tester);

      expect(h.udr.upserted, hasLength(1));
      expect(h.udr.upserted.single.photoKey, isNull);
      _expectClosedCleanly(tester);
    });

    testWidgets('10. replacing the photo saves it and refreshes thumbnails',
        (tester) async {
      final h = _Harness();
      final p = _custom(photoKey: 'custom_product_cp-1');
      h.udr.customs[p.id] = p;
      h.photos.store['custom_product_cp-1'] = _pngRed;

      final dir = Directory.systemTemp.createTempSync('pick_test');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/new.png')..writeAsBytesSync(_pngBlue);

      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/image_picker'),
        (call) async => call.method == 'pickImage' ? file.path : null,
      );
      addTearDown(() => messenger.setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/image_picker'), null));

      await _pumpPage(tester, h,
          product: p, thumbAsset: 'user_photo:custom_product_cp-1');

      Uint8List thumbBytes() {
        final img = tester.widget<Image>(find.descendant(
            of: find.byType(ProductThumb), matching: find.byType(Image)));
        return (img.image as MemoryImage).bytes;
      }

      expect(thumbBytes(), _pngRed, reason: 'harness: thumb shows old photo');

      await _tapEdit(tester);
      expect(find.text(_l.customProductReplacePhoto), findsOneWidget,
          reason: 'stored photo should be loaded into the edit form');
      await tester.ensureVisible(find.text(_l.customProductReplacePhoto));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_l.customProductReplacePhoto));
      // The pick alternates between the (fake-async) channel and real file IO,
      // so step both clocks until the form shows the new photo.
      bool showsNewPhoto() => tester
          .widgetList<Image>(find.descendant(
              of: find.byType(AddCustomProductSheet),
              matching: find.byType(Image)))
          .any((i) =>
              i.image is MemoryImage &&
              listEquals((i.image as MemoryImage).bytes, _pngBlue));
      for (var i = 0; i < 100 && !showsNewPhoto(); i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
      }
      expect(showsNewPhoto(), isTrue, reason: 'picked photo is previewed');
      await tester.pumpAndSettle();

      await _save(tester);

      expect(h.photos.saved, hasLength(1));
      expect(h.photos.saved.single.$1, 'custom_product_cp-1');
      expect(h.photos.saved.single.$2, _pngBlue);
      expect(h.udr.upserted, hasLength(1));
      expect(h.udr.upserted.single.photoKey, 'custom_product_cp-1');
      expect(thumbBytes(), _pngBlue,
          reason: 'userPhotoProvider must not keep serving stale bytes');
      _expectClosedCleanly(tester);
    });

    testWidgets('11. delete deselects both slots and removes the product',
        (tester) async {
      final h = _Harness();
      final p = _custom(inMorning: true, inEvening: true);
      h.udr.customs[p.id] = p;
      h.udr.selections['sel-am'] = _sel('sel-am', p.id, Slot.morning, true);
      h.udr.selections['sel-pm'] = _sel('sel-pm', p.id, Slot.evening, true);
      await _pumpPage(tester, h, product: p);
      await _tapEdit(tester);

      final deleteBtn = find.byWidgetPredicate((w) =>
          w is Icon && w.icon == Icons.delete_outline_rounded && w.size == 22);
      await _tapVisible(tester, deleteBtn);
      await tester.tap(find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(_l.customProductDeleteConfirmAction)));
      await tester.pumpAndSettle();

      expect(h.udr.deletedIds, [p.id]);
      expect(h.udr.selections['sel-am']!.isSelected, isFalse);
      expect(h.udr.selections['sel-pm']!.isSelected, isFalse);
      _expectClosedCleanly(tester);
    });
  });
}
