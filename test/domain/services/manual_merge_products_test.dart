import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skincare_tracker/data/local/database/app_database.dart';
import 'package:skincare_tracker/data/repositories_impl/user_data_repository_impl.dart';
import 'package:skincare_tracker/domain/entities/master_product.dart';
import 'package:skincare_tracker/domain/entities/product_selection.dart';
import 'package:skincare_tracker/domain/enums/slot.dart';
import 'package:skincare_tracker/domain/repositories/master_content_repository.dart';
import 'package:skincare_tracker/domain/services/routine_service.dart';

import 'product_match_fixture.dart';

MasterProduct _product(String id, String name, {bool eveningOnly = false}) =>
    MasterProduct(
      id: id,
      name: name,
      categoryId: 'cat',
      isDeprecated: false,
      morningConfig: eveningOnly
          ? null
          : const SlotConfig(order: 1, frequencyRule: DailyRule()),
      eveningConfig: eveningOnly
          ? const SlotConfig(order: 1, frequencyRule: DailyRule())
          : null,
    );

void main() {
  late AppDatabase database;
  late UserDataRepositoryImpl repository;
  late RoutineService service;
  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    repository = UserDataRepositoryImpl(database);
    service = RoutineService(repository);
  });
  tearDown(() => database.close());

  test(
    'manual list ranks best first then remaining by name and id without duplicates',
    () async {
      await repository.upsertCustomProduct(matchCustom('custom'));
      final base = matchContent();
      final content = MasterContent(
        products: [
          _product('z', 'Zinc Cream'),
          _product('b', 'Aloe Gel'),
          _product('match', 'Vitamin C Serum'),
          _product('a', 'Aloe Gel'),
        ],
        categories: base.categories,
        subcategories: base.subcategories,
        rules: base.rules,
        manifest: base.manifest,
      );
      await service.answerProductMatch(
        customProductId: 'custom',
        masterProductId: 'match',
      );
      final before = (await repository.exportAllData()).toJson()
        ..remove('exportDate');
      final options = await service.manualMergeProducts(
        master: content,
        customProductId: 'custom',
      );
      expect(options.map((option) => option.product.id), [
        'match',
        'a',
        'b',
        'z',
      ]);
      expect(options.first.isBestMatch, isTrue);
      expect(options.skip(1).every((option) => !option.isBestMatch), isTrue);
      expect(options.every((option) => option.canMerge), isTrue);
      expect(
        (await repository.exportAllData()).toJson()..remove('exportDate'),
        before,
      );
    },
  );

  test(
    'no common active routine slot keeps a visible disabled manual option',
    () async {
      await repository.upsertCustomProduct(matchCustom('custom'));
      await repository.upsertSelection(
        ProductSelection(
          id: 'custom-morning',
          productId: 'custom',
          slot: Slot.morning,
          isSelected: true,
          lastModified: DateTime(2026, 12, 19, 12),
        ),
      );
      final base = matchContent();
      final content = MasterContent(
        products: [
          _product('morning', 'Vitamin C Serum'),
          _product('evening', 'Vitamin C Serum', eveningOnly: true),
        ],
        categories: base.categories,
        subcategories: base.subcategories,
        rules: base.rules,
        manifest: base.manifest,
      );
      final options = await service.manualMergeProducts(
        master: content,
        customProductId: 'custom',
      );
      expect(options, hasLength(2));
      expect(
        options
            .singleWhere((option) => option.product.id == 'morning')
            .canMerge,
        isTrue,
      );
      expect(
        options
            .singleWhere((option) => option.product.id == 'evening')
            .canMerge,
        isFalse,
      );
    },
  );
}
