import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skincare_tracker/data/local/database/app_database.dart';
import 'package:skincare_tracker/data/repositories_impl/user_data_repository_impl.dart';
import 'package:skincare_tracker/domain/entities/incompatibility_rule.dart';
import 'package:skincare_tracker/domain/entities/master_list_manifest.dart';
import 'package:skincare_tracker/domain/entities/master_product.dart';
import 'package:skincare_tracker/domain/entities/muted_conflict.dart';
import 'package:skincare_tracker/domain/entities/product_selection.dart';
import 'package:skincare_tracker/domain/entities/user_custom_product.dart';
import 'package:skincare_tracker/domain/enums/rule_scope.dart';
import 'package:skincare_tracker/domain/enums/slot.dart';
import 'package:skincare_tracker/domain/repositories/master_content_repository.dart';
import 'package:skincare_tracker/domain/repositories/photo_repository.dart';
import 'package:skincare_tracker/domain/services/routine_service.dart';

final _time = DateTime(2026, 11, 1, 12);
final _expired = DateTime(2026, 12, 1, 6);
const _masterProduct = MasterProduct(
  id: 'master',
  name: 'Serum',
  categoryId: 'active-category',
  isDeprecated: false,
  morningConfig: SlotConfig(order: 1, frequencyRule: WeeklyMaxRule(2)),
);
const _other = MasterProduct(
  id: 'other',
  name: 'Other serum',
  categoryId: 'other-category',
  isDeprecated: false,
  morningConfig: SlotConfig(order: 2, frequencyRule: DailyRule()),
);
const _rule = IncompatibilityRule(
  id: 'category-conflict',
  entityA: RuleTarget(type: RuleTargetType.category, id: 'active-category'),
  entityB: RuleTarget(type: RuleTargetType.category, id: 'other-category'),
  scope: RuleScope.withinSlot,
);
const _master = MasterContent(
  products: [_masterProduct, _other],
  categories: [],
  subcategories: [],
  rules: [_rule],
  manifest: MasterListManifest(
    contentVersion: '2',
    appVersion: '1',
    changelog: [],
  ),
);

UserCustomProduct _custom(String id) => UserCustomProduct(
  id: id,
  name: 'Serum',
  categoryId: 'original-category',
  inMorning: true,
  inEvening: false,
  isDaily: true,
  photoKey: 'shared-photo',
  lastModified: _time,
);

class _Photos implements PhotoRepository {
  final values = <String, Uint8List>{};
  bool failNextDeletion = false;
  int attempts = 0;
  @override
  Future<void> savePhoto(String key, Uint8List bytes) async {
    values[key] = bytes;
  }

  @override
  Future<Uint8List?> readPhoto(String key) async => values[key];
  @override
  Future<List<String>> listAllKeys() async => values.keys.toList();
  @override
  Future<void> deletePhoto(String key) async {
    attempts++;
    if (failNextDeletion) {
      failNextDeletion = false;
      throw StateError('injected temporary photo storage failure');
    }
    values.remove(key);
  }
}

void main() {
  late AppDatabase db;
  late UserDataRepositoryImpl repo;
  late RoutineService service;
  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = UserDataRepositoryImpl(db);
    service = RoutineService(repo);
  });
  tearDown(() => db.close());

  Future<void> seed() async {
    await repo.upsertCustomProduct(_custom('custom'));
    for (final id in ['custom', 'other']) {
      await repo.upsertSelection(
        ProductSelection(
          id: 'selection-$id',
          productId: id,
          slot: Slot.morning,
          isSelected: true,
          lastModified: _time,
        ),
      );
    }
  }

  Future<void> merge() async {
    await service.mergeCustomProduct(
      master: _master,
      customProductId: 'custom',
      masterProductId: 'master',
      now: _time,
    );
  }

  test(
    'merge preserves seven implicit days and surfaces the master two-day advisory cap',
    () async {
      await seed();
      await merge();
      final warnings = await service.warningsForDay(
        master: _master,
        slot: Slot.morning,
        weekday: 0,
      );
      final overuse = warnings.overused.singleWhere(
        (entry) => entry.product.id == 'master',
      );
      expect(overuse.cap, 2);
      expect(overuse.count, 7);
      final schedule = (await repo.watchAllSchedules().first).singleWhere(
        (s) => s.productId == 'master',
      );
      expect(schedule.weekdays, {0, 1, 2, 3, 4, 5, 6});
    },
  );

  for (final muted in [false, true]) {
    test(
      'master category re-evaluates incompatibility while retaining mute=$muted',
      () async {
        await seed();
        if (muted) {
          await repo.muteConflict(
            MutedConflict(id: 'mute', ruleId: _rule.id, mutedAt: _time),
          );
        }
        final before = await service.warningsForDay(
          master: _master,
          slot: Slot.morning,
          weekday: 0,
        );
        expect(before.conflicts, isEmpty);
        await merge();
        final after = await service.warningsForDay(
          master: _master,
          slot: Slot.morning,
          weekday: 0,
        );
        expect(after.conflicts, muted ? isEmpty : isNotEmpty);
        expect(
          (await repo.watchMutedConflicts().first).map((m) => m.ruleId),
          muted ? [_rule.id] : isEmpty,
        );
        expect(
          (await repo.watchAllSchedules().first)
              .singleWhere((s) => s.productId == 'master')
              .weekdays,
          {0, 1, 2, 3, 4, 5, 6},
          reason: 'Advisory conflict must not silently change days',
        );
      },
    );
  }

  test(
    'expired merged copy cleanup retains photo referenced by another custom product',
    () async {
      await seed();
      await repo.upsertCustomProduct(_custom('retained'));
      final photos = _Photos();
      await photos.savePhoto('shared-photo', Uint8List.fromList([1, 2, 3]));
      await merge();
      await service.cleanupMergedProducts(photos: photos, now: _expired);
      expect(await photos.readPhoto('shared-photo'), [1, 2, 3]);
      final remaining = (await repo.exportAllData()).customProducts;
      expect(remaining.map((p) => p.id), ['retained']);
      expect(remaining.single.photoKey, 'shared-photo');
    },
  );

  test(
    'photo deletion failure remains retryable across service recreation',
    () async {
      await seed();
      final photos = _Photos();
      await photos.savePhoto('shared-photo', Uint8List.fromList([1, 2, 3]));
      await merge();
      photos.failNextDeletion = true;
      try {
        await service.cleanupMergedProducts(photos: photos, now: _expired);
      } on StateError {
        // Both surfacing and deferring the storage failure are valid; data must
        // retain the deletion intent so the next launch can finish cleanup.
      }
      expect(photos.attempts, 1);
      expect(await photos.readPhoto('shared-photo'), isNotNull);
      await RoutineService(
        repo,
      ).cleanupMergedProducts(photos: photos, now: _expired);
      expect(photos.attempts, 2);
      expect(await photos.readPhoto('shared-photo'), isNull);
      expect((await repo.exportAllData()).customProducts, isEmpty);
      expect((await repo.exportAllData()).productMerges, isEmpty);
    },
  );
}
