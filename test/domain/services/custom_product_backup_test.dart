import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skincare_tracker/data/local/database/app_database.dart';
import 'package:skincare_tracker/data/local/preferences/settings_repository_impl.dart';
import 'package:skincare_tracker/data/repositories_impl/user_data_repository_impl.dart';
import 'package:skincare_tracker/domain/entities/user_custom_product.dart';
import 'package:skincare_tracker/domain/entities/user_data_export.dart';
import 'package:skincare_tracker/domain/repositories/photo_repository.dart';
import 'package:skincare_tracker/domain/services/export_import_service.dart';

class _Photos implements PhotoRepository {
  final values = <String, Uint8List>{};
  @override
  Future<void> savePhoto(String key, Uint8List bytes) async =>
      values[key] = bytes;
  @override
  Future<Uint8List?> readPhoto(String key) async => values[key];
  @override
  Future<void> deletePhoto(String key) async => values.remove(key);
  @override
  Future<List<String>> listAllKeys() async => values.keys.toList();
}

UserCustomProduct _product(String id, {bool deprecated = false}) =>
    UserCustomProduct(
      id: id,
      brand: 'DERMA E',
      name: 'Personal serum',
      photoKey: 'photo-$id',
      categoryId: 'serums',
      subCategoryId: 'peptides',
      inMorning: true,
      inEvening: false,
      isDaily: false,
      maxTimesPerWeek: 3,
      comment: const {'he': 'הערה אישית', 'en': 'My personal note'},
      ingredients: 'Aqua, Peptides',
      isDeprecated: deprecated,
      lastModified: DateTime.utc(2026, 12, 18, 12, 3, 4, 567),
    );

UserDataExport _backup(List<UserCustomProduct> products) => UserDataExport(
  schemaVersion: '2',
  exportDate: '2026-12-19',
  appVersion: 'test',
  masterContentVersion: 'test',
  selections: const [],
  schedules: const [],
  overrides: const [],
  dayRecords: const [],
  skinLogs: const [],
  mutedConflicts: const [],
  customProducts: products,
);

void _expectProduct(UserCustomProduct actual, UserCustomProduct expected) {
  expect(actual.id, expected.id);
  expect(actual.brand, expected.brand);
  expect(actual.name, expected.name);
  expect(actual.photoKey, expected.photoKey);
  expect(actual.categoryId, expected.categoryId);
  expect(actual.subCategoryId, expected.subCategoryId);
  expect(actual.inMorning, expected.inMorning);
  expect(actual.inEvening, expected.inEvening);
  expect(actual.isDaily, expected.isDaily);
  expect(actual.maxTimesPerWeek, expected.maxTimesPerWeek);
  expect(actual.comment, expected.comment);
  expect(actual.ingredients, expected.ingredients);
  expect(actual.isDeprecated, expected.isDeprecated);
  expect(actual.lastModified.isAtSameMomentAs(expected.lastModified), isTrue);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late UserDataRepositoryImpl repo;
  late _Photos photos;
  late ExportImportService service;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = AppDatabase(NativeDatabase.memory());
    repo = UserDataRepositoryImpl(db);
    photos = _Photos();
    service = ExportImportService(repo, photos, SettingsRepositoryImpl());
  });
  tearDown(() => db.close());

  test('UC-16 custom products retain all fields through portable JSON', () {
    for (final removed in [false, true]) {
      final product = _product('custom', deprecated: removed);
      final json =
          jsonDecode(jsonEncode(_backup([product]).toJson()))
              as Map<String, dynamic>;
      _expectProduct(
        UserDataExport.fromJson(json).customProducts.single,
        product,
      );
    }
  });

  test('UC-17 old backups without custom products remain importable', () async {
    final json = _backup([]).toJson()..remove('customProducts');
    final old = UserDataExport.fromJson(json);
    expect(old.customProducts, isEmpty);
    await repo.replaceAllData(old);
    expect(await repo.watchCustomProducts().first, isEmpty);
  });

  test(
    'UC-16 repository exports active and normally removed custom products',
    () async {
      final active = _product('active');
      final removed = _product('removed', deprecated: true);
      await repo.upsertCustomProduct(active);
      await repo.upsertCustomProduct(removed);
      final exported = await repo.exportAllData();
      expect(exported.customProducts, hasLength(2));
      _expectProduct(
        exported.customProducts.singleWhere((p) => p.id == 'active'),
        active,
      );
      _expectProduct(
        exported.customProducts.singleWhere((p) => p.id == 'removed'),
        removed,
      );
    },
  );

  test(
    'UC-17 replace restores custom products and removes local-only products',
    () async {
      await repo.upsertCustomProduct(_product('local-only'));
      final archived = _product('archived', deprecated: true);
      await repo.replaceAllData(_backup([archived]));
      _expectProduct((await repo.watchCustomProducts().first).single, archived);
    },
  );

  test(
    'UC-16 archive contains custom photos including normally removed products',
    () async {
      for (final id in ['active', 'removed']) {
        await repo.upsertCustomProduct(
          _product(id, deprecated: id == 'removed'),
        );
        await photos.savePhoto('photo-$id', Uint8List.fromList([1, 2, 3]));
      }
      final validated = service.validateArchive(
        await service.exportToArchive(),
      );
      expect(validated.isValid, isTrue);
      expect(validated.data!.customProducts, hasLength(2));
      expect(validated.photos['photo-active'], [1, 2, 3]);
      expect(validated.photos['photo-removed'], [1, 2, 3]);
      photos.values.clear();
      await service.replaceAll(validated);
      expect(await photos.readPhoto('photo-active'), [1, 2, 3]);
      expect(await photos.readPhoto('photo-removed'), [1, 2, 3]);
    },
  );

  test(
    'UC-17 merge retains local custom products and adds archive custom products',
    () async {
      final local = _product('local');
      final archived = _product('archived');
      await repo.upsertCustomProduct(local);
      final session = await service.startMerge(
        ArchiveValidationResult(
          isValid: true,
          data: _backup([archived]),
          photos: {
            'photo-archived': Uint8List.fromList([4, 5, 6]),
          },
        ),
      );
      expect(session.conflicts, isEmpty);
      await session.complete();
      final result = await repo.watchCustomProducts().first;
      expect(result, hasLength(2));
      _expectProduct(result.singleWhere((p) => p.id == 'local'), local);
      _expectProduct(result.singleWhere((p) => p.id == 'archived'), archived);
      expect(await photos.readPhoto('photo-archived'), [4, 5, 6]);
    },
  );

  for (final useArchive in [false, true]) {
    test(
      'UC-17 differing custom product content asks and honors archive=$useArchive',
      () async {
        final local = _product('shared');
        // Equal timestamps do not make differing content identical.
        final archived = local.copyWith(name: 'Edited archive name');
        await repo.upsertCustomProduct(local);
        final session = await service.startMerge(
          ArchiveValidationResult(isValid: true, data: _backup([archived])),
        );
        expect(session.conflicts, hasLength(1));
        expect(session.conflicts.single.recordId, 'shared');
        session.resolveConflict(index: 0, useArchive: useArchive);
        await session.complete();
        _expectProduct(
          (await repo.watchCustomProducts().first).single,
          useArchive ? archived : local,
        );
      },
    );
  }
}
