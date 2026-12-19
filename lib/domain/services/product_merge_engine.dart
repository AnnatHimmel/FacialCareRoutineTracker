import '../entities/category.dart';
import '../entities/sub_category.dart';
import '../entities/master_list_manifest.dart';
import '../entities/master_product.dart';
import '../entities/collection_item.dart';
import '../enums/collection_status.dart';
import 'package:collection/collection.dart';
import '../entities/product_merge.dart';
import '../entities/user_data_export.dart';
import '../entities/product_selection.dart';
import '../entities/weekday_schedule.dart';
import '../entities/order_override.dart';
import '../enums/slot.dart';
import '../repositories/master_content_repository.dart';
import 'day_boundary_service.dart';
import 'product_sorter.dart';
import 'schedule_days.dart' as sd;

/// State transformations run only inside the repository's transaction.
class ProductMergeEngine {
  static ProductMergePreview preview(
    UserDataExport data,
    MasterContent master,
    String source,
    String target,
  ) {
    final custom = data.customProducts
        .where((p) => p.id == source && !p.isDeprecated)
        .firstOrNull;
    final product = master.products
        .where((p) => p.id == target && !p.isDeprecated)
        .firstOrNull;
    final slots = data.selections
        .where((s) => s.productId == source && s.isSelected)
        .map((s) => s.slot)
        .toSet();
    final removed = slots
        .where((s) => product?.configForSlot(s) == null)
        .toSet();
    return ProductMergePreview(
      canMerge:
          custom != null &&
          product != null &&
          !data.productMerges.any((m) => m.customProductId == source) &&
          (slots.isEmpty || removed.length < slots.length),
      removedSlots: removed,
    );
  }

  static UserDataExport merge(
    UserDataExport data,
    MasterContent master,
    String source,
    String target,
    bool confirmed,
    DateTime now,
  ) {
    final check = preview(data, master, source, target);
    if (!check.canMerge || (check.removedSlots.isNotEmpty && !confirmed)) {
      throw StateError(
        'Product merge requires compatible slots and confirmation',
      );
    }
    final custom = data.customProducts.firstWhere((p) => p.id == source);
    final product = master.products.firstWhere((p) => p.id == target);

    final hadMaster =
        data.selections.any((s) => s.productId == target && s.isSelected) ||
        data.collectionItems.any(
          (s) => s.productId == target && s.id.startsWith('merge-shelf-'),
        );
    List<String> move(List<String> ids) =>
        ids.map((id) => id == source ? target : id).toSet().toList();
    final selections = data.selections
        .where((s) => s.productId != source && s.productId != target)
        .toList();
    final schedules = data.schedules
        .where((s) => s.productId != source && s.productId != target)
        .toList();
    final orders = List<OrderOverride>.from(data.overrides);
    for (final slot in Slot.values) {
      final sourceSelections = data.selections
          .where((s) => s.productId == source && s.slot == slot)
          .toList();
      final targetSelections = data.selections
          .where((s) => s.productId == target && s.slot == slot)
          .toList();
      final sourceUsed = sourceSelections.any((s) => s.isSelected);
      final targetUsed = targetSelections.any((s) => s.isSelected);
      final supported = product.configForSlot(slot) != null;
      if (supported &&
          (sourceSelections.isNotEmpty || targetSelections.isNotEmpty)) {
        final original = targetSelections.firstOrNull ?? sourceSelections.first;
        selections.add(
          ProductSelection(
            id: original.id,
            productId: target,
            slot: slot,
            isSelected: sourceUsed || targetUsed,
            lastModified: original.lastModified,
          ),
        );
      }
      final sourceSchedule = data.schedules
          .where((s) => s.productId == source && s.slot == slot)
          .firstOrNull;
      final targetSchedule = data.schedules
          .where((s) => s.productId == target && s.slot == slot)
          .firstOrNull;
      if (supported &&
          (sourceUsed ||
              targetUsed ||
              sourceSchedule != null ||
              targetSchedule != null)) {
        final days = <int>{
          if (sourceUsed)
            ...sd.effectiveDays(custom.toMasterProduct(), slot, data.schedules)
          else if (sourceSchedule != null)
            ...sourceSchedule.weekdays,
          if (targetUsed)
            ...sd.effectiveDays(product, slot, data.schedules)
          else if (targetSchedule != null)
            ...targetSchedule.weekdays,
        };
        schedules.add(
          WeekdaySchedule(
            id:
                targetSchedule?.id ??
                sourceSchedule?.id ??
                'merge-$target-${slot.name}',
            productId: target,
            slot: slot,
            weekdays: days,
            lastModified:
                targetSchedule?.lastModified ??
                sourceSchedule?.lastModified ??
                now,
          ),
        );
      }
      if (sourceUsed &&
          supported &&
          !orders.any((o) => o.slot == slot && o.weekday == null)) {
        final selected = data.selections
            .where((s) => s.slot == slot && s.isSelected)
            .map((s) => s.productId)
            .toSet();
        final products =
            [
                  ...master.products,
                  ...data.customProducts.map((p) => p.toMasterProduct()),
                ]
                .where(
                  (p) =>
                      selected.contains(p.id) &&
                      !p.isDeprecated &&
                      p.configForSlot(slot) != null,
                )
                .toList()
              ..sort(
                ProductSorter.adminComparator(
                  categories: master.categories,
                  subcategories: master.subcategories,
                  slot: slot,
                  categoryOverrides: {
                    for (final o in data.categoryOverrides)
                      o.productId: o.categoryId,
                  },
                  subCategoryOverrides: {
                    for (final o in data.categoryOverrides)
                      if (o.subCategoryId != null)
                        o.productId: o.subCategoryId!,
                  },
                ),
              );
        orders.add(
          OrderOverride(
            id: 'merge-order-${slot.name}-$source',
            slot: slot,
            orderedProductIds: products.map((p) => p.id).toList(),
            lastModified: now,
          ),
        );
      }
    }
    final movedOrders = orders
        .map(
          (o) => o.copyWith(
            orderedProductIds: check.removedSlots.contains(o.slot)
                ? o.orderedProductIds.where((id) => id != source).toList()
                : move(o.orderedProductIds),
          ),
        )
        .toList();
    final records = data.dayRecords.map((r) {
      if (!r.resolvedProductIds.contains(source) &&
          !r.recordedProductIds.contains(source)) {
        return r;
      }
      return r.copyWith(
        resolvedProductIds: move(r.resolvedProductIds),
        recordedProductIds: move(r.recordedProductIds),
        completionPlannedCount: r.plannedCount,
        completionRecordedCount: r.recordedCount,
      );
    }).toList();
    final lifecycle = data.collectionItems
        .map((c) => c.productId == source ? c.copyWith(productId: target) : c)
        .toList();
    if (!selections.any((s) => s.productId == target && s.isSelected) &&
        !lifecycle.any(
          (c) => c.productId == target && c.id.startsWith('merge-shelf-'),
        )) {
      lifecycle.add(
        CollectionItem(
          id: 'merge-shelf-$source',
          productId: target,
          status: CollectionStatus.sealed,
          paoMonths: 12,
          notificationsEnabled: false,
          lastModified: now,
        ),
      );
    }
    final updated = data.copyWith(
      selections: selections,
      schedules: schedules,
      overrides: movedOrders,
      dayRecords: records,
      collectionItems: lifecycle,
      categoryOverrides: data.categoryOverrides
          .where((o) => o.productId != source)
          .toList(),
      customProducts: data.customProducts
          .map((p) => p.id == source ? p.copyWith(isDeprecated: true) : p)
          .toList(),
    );
    final snapshots = _compactSnapshots(data, updated, source, target);
    final before = snapshots.$1..['_mergeContext'] = _context(master);
    final boundary = DayBoundaryService();
    return updated.copyWith(
      productMerges: [
        ...data.productMerges,
        ProductMerge(
          customProductId: source,
          masterProductId: target,
          mergedAt: now,
          mergeEffectiveDate: boundary.formatDate(boundary.effectiveDate(now)),
          masterWasPresent: hadMaster,
          before: before,
          after: snapshots.$2,
        ),
      ],
    );
  }

  static bool expired(ProductMerge merge, DateTime now) {
    final boundary = DayBoundaryService();
    final date = boundary.parseDate(merge.mergeEffectiveDate);
    final expires = DateTime(date.year, date.month, date.day + 30);
    return !boundary.effectiveDate(now).isBefore(expires);
  }

  static const _sections = [
    'customProducts',
    'selections',
    'schedules',
    'overrides',
    'dayRecords',
    'collectionItems',
    'categoryOverrides',
  ];
  static const _listFields = [
    'resolvedProductIds',
    'recordedProductIds',
    'orderedProductIds',
  ];

  /// Store only changed row images. Sparse field provenance protects any old
  /// master references when the master was not selected at merge time.
  static (Map<String, dynamic>, Map<String, dynamic>) _compactSnapshots(
    UserDataExport original,
    UserDataExport updated,
    String source,
    String target,
  ) {
    final oldJson = original.toJson();
    final newJson = updated.toJson();
    const equal = DeepCollectionEquality();
    final before = <String, dynamic>{};
    final after = <String, dynamic>{};
    final positions = <String, dynamic>{};
    final existingTargets = <String, dynamic>{};
    for (final key in _sections) {
      final oldRows = (oldJson[key] as List).cast<Map<String, dynamic>>();
      final newRows = (newJson[key] as List).cast<Map<String, dynamic>>();
      final oldMap = {for (final r in oldRows) r['id']: r};
      final newMap = {for (final r in newRows) r['id']: r};
      final changed = {
        ...oldMap.keys,
        ...newMap.keys,
      }.where((id) => !equal.equals(oldMap[id], newMap[id])).toSet();
      before[key] = oldRows.where((r) => changed.contains(r['id'])).toList();
      after[key] = newRows.where((r) => changed.contains(r['id'])).toList();
      positions[key] = {
        for (var i = 0; i < oldRows.length; i++)
          if (changed.contains(oldRows[i]['id'])) oldRows[i]['id'] as String: i,
      };
      existingTargets[key] = {
        for (final row in oldRows)
          if (!changed.contains(row['id']) &&
              _targetFields(row, target).isNotEmpty)
            row['id'] as String: _targetFields(row, target),
      };
    }
    before['_positions'] = positions;
    before['_existingTargets'] = existingTargets;
    return (before, after);
  }

  static List<String> _targetFields(
    Map<String, dynamic> row,
    String target,
  ) => [
    if (row['productId'] == target) 'productId',
    for (final field in _listFields)
      if (row[field] is List && (row[field] as List).contains(target)) field,
  ];

  /// Normalize older imported references to a retained merged copy, extending
  /// its inverse so that imported history also participates in exact Undo.
  static UserDataExport normalizeMergedReferences(UserDataExport data) {
    var working = data;
    for (final marker in data.productMerges) {
      final source = marker.customProductId;
      final target = marker.masterProductId;
      final custom = working.customProducts
          .where((p) => p.id == source && p.isDeprecated)
          .firstOrNull;
      if (custom == null) continue;
      final original = working.toJson();
      final json = working.toJson();
      final context = marker.before['_mergeContext'];
      final master = context is Map<String, dynamic>
          ? _readContext(context)
          : null;
      final targetProduct = master?.products
          .where((p) => p.id == target)
          .firstOrNull;
      bool supported(Slot slot) =>
          targetProduct == null || targetProduct.configForSlot(slot) != null;
      var hasSource = false;
      for (final key in _sections.where((k) => k != 'customProducts')) {
        final rows = (json[key] as List).cast<Map<String, dynamic>>();
        for (final row in rows) {
          if (row['productId'] != source &&
              !_listFields.any(
                (field) =>
                    row[field] is List && (row[field] as List).contains(source),
              )) {
            continue;
          }
          hasSource = true;
          if (key == 'dayRecords') {
            row['completionPlannedCount'] ??=
                (row['resolvedProductIds'] as List).length;
            row['completionRecordedCount'] ??=
                (row['recordedProductIds'] as List).length;
          }
          if (row['productId'] == source) row['productId'] = target;
          for (final field in _listFields) {
            if (row[field] is! List) continue;
            final remove =
                key == 'overrides' &&
                !supported(Slot.values.byName(row['slot'] as String));
            row[field] = (row[field] as List)
                .where((id) => !remove || id != source)
                .map((id) => id == source ? target : id)
                .toSet()
                .toList();
          }
        }
        if (key == 'categoryOverrides') {
          final sourceIds = (original[key] as List)
              .cast<Map<String, dynamic>>()
              .where((r) => r['productId'] == source)
              .map((r) => r['id'])
              .toSet();
          rows.removeWhere((r) => sourceIds.contains(r['id']));
        }
        json[key] = rows;
      }
      if (!hasSource) continue;
      for (final slot in Slot.values) {
        final oldSelections = working.selections
            .where((r) => r.slot == slot && r.productId == source)
            .toList();
        final oldSchedules = working.schedules
            .where((r) => r.slot == slot && r.productId == source)
            .toList();
        if (oldSelections.isEmpty && oldSchedules.isEmpty) continue;
        final selected = (json['selections'] as List)
            .cast<Map<String, dynamic>>();
        final combined = selected
            .where((r) => r['productId'] == target && r['slot'] == slot.name)
            .toList();
        selected.removeWhere(
          (r) => r['productId'] == target && r['slot'] == slot.name,
        );
        if (supported(slot) && combined.isNotEmpty) {
          final keep = Map<String, dynamic>.from(combined.first);
          keep['isSelected'] = combined.any((r) => r['isSelected'] == true);
          selected.add(keep);
        }
        json['selections'] = selected;
        final schedules = (json['schedules'] as List)
            .cast<Map<String, dynamic>>();
        final combinedSchedules = schedules
            .where((r) => r['productId'] == target && r['slot'] == slot.name)
            .toList();
        schedules.removeWhere(
          (r) => r['productId'] == target && r['slot'] == slot.name,
        );
        final days = <int>{
          for (final r in combinedSchedules)
            ...(r['weekdays'] as List).cast<int>(),
          if (oldSelections.any((r) => r.isSelected))
            ...sd.effectiveDays(
              custom.toMasterProduct(),
              slot,
              working.schedules,
            ),
        };
        if (supported(slot) &&
            (combinedSchedules.isNotEmpty ||
                oldSelections.any((r) => r.isSelected))) {
          final keep = combinedSchedules.isNotEmpty
              ? Map<String, dynamic>.from(combinedSchedules.first)
              : <String, dynamic>{
                  'id': 'merge-$target-${slot.name}',
                  'productId': target,
                  'slot': slot.name,
                  'lastModified': marker.mergedAt.toIso8601String(),
                };
          keep['weekdays'] = days.toList()..sort();
          schedules.add(keep);
        }
        json['schedules'] = schedules;
      }
      final updated = UserDataExport.fromJson(json);
      final delta = _compactSnapshots(working, updated, source, target);
      final before = Map<String, dynamic>.from(marker.before);
      final after = Map<String, dynamic>.from(marker.after);
      for (final key in _sections) {
        final prior = {
          for (final r in (before[key] as List).cast<Map<String, dynamic>>())
            r['id']: r,
        };
        final post = {
          for (final r in (after[key] as List).cast<Map<String, dynamic>>())
            r['id']: r,
        };
        for (final r in (delta.$1[key] as List).cast<Map<String, dynamic>>()) {
          final saved = prior[r['id']];
          if (saved == null) {
            prior[r['id']] = r;
          } else {
            // The imported row may add usage in a field that was empty when
            // merged. That source occurrence belongs in the inverse too.
            final combined = Map<String, dynamic>.from(saved);
            final previousPost = post[r['id']];
            const equal = DeepCollectionEquality();
            for (final field in r.keys) {
              if (equal.equals(r[field], previousPost?[field])) continue;
              if (_listFields.contains(field)) {
                final values = (r[field] as List).cast<String>();
                if (values.contains(source)) combined[field] = values;
              } else if (field != 'productId') {
                combined[field] = r[field];
              }
            }
            prior[r['id']] = combined;
          }
        }
        final changed = {
          ...(delta.$1[key] as List).map((r) => (r as Map)['id']),
          ...(delta.$2[key] as List).map((r) => (r as Map)['id']),
        };
        for (final id in changed) {
          post.remove(id);
        }
        for (final r in (delta.$2[key] as List).cast<Map<String, dynamic>>()) {
          post[r['id']] = r;
        }
        before[key] = prior.values.toList();
        after[key] = post.values.toList();
      }
      final positions = Map<String, dynamic>.from(
        before['_positions'] as Map? ?? {},
      );
      for (final key in _sections) {
        final oldRows = (marker.before[key] as List)
            .cast<Map<String, dynamic>>();
        final oldPositions = Map<String, dynamic>.from(
          positions[key] as Map? ??
              {for (var i = 0; i < oldRows.length; i++) oldRows[i]['id']: i},
        );
        final additions = (delta.$1['_positions'] as Map)[key] as Map;
        for (final entry in additions.entries) {
          oldPositions.putIfAbsent(entry.key as String, () => entry.value);
        }
        positions[key] = oldPositions;
      }
      before['_positions'] = positions;
      working = updated.copyWith(
        productMerges: [
          for (final m in working.productMerges)
            if (m.customProductId == source)
              ProductMerge(
                customProductId: source,
                masterProductId: target,
                mergedAt: marker.mergedAt,
                mergeEffectiveDate: marker.mergeEffectiveDate,
                masterWasPresent: marker.masterWasPresent,
                before: before,
                after: after,
              )
            else
              m,
        ],
      );
    }
    return working;
  }

  /// The database keeps milliseconds while a merge image may hold microseconds.
  /// Without this, rows created by a merge look edited and survive its Undo.
  static Map<String, dynamic>? _storedPrecision(Map<String, dynamic>? row) {
    final modified = DateTime.tryParse('${row?['lastModified']}');
    if (row == null || modified == null) return row;
    return {...row, 'lastModified': modified.millisecondsSinceEpoch};
  }

  /// Three-way restoration: only merge-owned changes are reversed. New records
  /// follow the original ownership; unrelated fields and records survive.
  static UserDataExport undo(UserDataExport data, String source, DateTime now) {
    final merge = data.productMerges
        .where((m) => m.customProductId == source)
        .firstOrNull;
    if (merge == null || expired(merge, now)) {
      throw StateError('Merge Undo expired or missing');
    }
    final later = data.productMerges
        .skip(data.productMerges.indexOf(merge) + 1)
        .where((m) => m.masterProductId == merge.masterProductId)
        .toList();
    if (later.isNotEmpty) {
      // Unwind dependent merges, undo this one, then replay dependants against
      // their saved master definitions. Rebased snapshots preserve independent
      // Undo, including when several custom products share one master.
      var working = data;
      for (final other in later.reversed) {
        working = undo(working, other.customProductId, now);
      }
      working = undo(working, source, now);
      if (!merge.masterWasPresent) {
        final originalIds = (merge.before['dayRecords'] as List)
            .map((r) => (r as Map)['id'])
            .toSet();
        final currentById = {for (final r in data.dayRecords) r.id: r};
        final owner = later.first.customProductId;
        working = working.copyWith(
          dayRecords: working.dayRecords.map((r) {
            final current = currentById[r.id];
            if (originalIds.contains(r.id) || current == null) return r;
            List<String> reassign(List<String> ids, List<String> original) =>
                original.contains(merge.masterProductId)
                ? ids.map((id) => id == source ? owner : id).toSet().toList()
                : ids;
            return r.copyWith(
              resolvedProductIds: reassign(
                r.resolvedProductIds,
                current.resolvedProductIds,
              ),
              recordedProductIds: reassign(
                r.recordedProductIds,
                current.recordedProductIds,
              ),
            );
          }).toList(),
        );
      }
      for (final other in later) {
        final context = other.before['_mergeContext'];
        if (context is! Map<String, dynamic>) {
          throw StateError('Missing merge replay context');
        }
        working = ProductMergeEngine.merge(
          working,
          _readContext(context),
          other.customProductId,
          other.masterProductId,
          true,
          other.mergedAt,
        );
      }
      return working;
    }
    final json = data.toJson();
    const equal = DeepCollectionEquality();
    for (final key in _sections) {
      final before = (merge.before[key] as List).cast<Map<String, dynamic>>();
      final after = (merge.after[key] as List).cast<Map<String, dynamic>>();
      final current = (json[key] as List)
          .cast<Map<String, dynamic>>()
          .map((r) => Map<String, dynamic>.from(r))
          .toList();
      final beforeMap = {for (final r in before) r['id']: r};
      final afterMap = {for (final r in after) r['id']: r};
      final changedIds = {
        ...beforeMap.keys,
        ...afterMap.keys,
      }.where((id) => !equal.equals(beforeMap[id], afterMap[id])).toSet();
      final currentMap = {for (final row in current) row['id']: row};
      for (final id in changedIds) {
        final prior = beforeMap[id];
        final post = afterMap[id];
        final row = currentMap[id];
        if (row == null) {
          if (prior != null && post == null) {
            currentMap[id] = Map<String, dynamic>.from(prior);
          }
          continue;
        }
        if (equal.equals(_storedPrecision(row), _storedPrecision(post))) {
          if (prior == null) {
            currentMap.remove(id);
          } else {
            currentMap[id] = Map<String, dynamic>.from(prior);
          }
          continue;
        }
        if (prior != null) {
          for (final field in prior.keys) {
            if (equal.equals(prior[field], post?[field])) continue;
            if (equal.equals(row[field], post?[field])) {
              row[field] = prior[field];
            } else if (_listFields.contains(field)) {
              final list = (row[field] as List).cast<String>().toList();
              final old = (prior[field] as List).cast<String>();
              if (old.contains(source) &&
                  list.contains(merge.masterProductId)) {
                if (!old.contains(merge.masterProductId)) {
                  row[field] = list
                      .map((id) => id == merge.masterProductId ? source : id)
                      .toSet()
                      .toList();
                } else if (!list.contains(source)) {
                  list.insert(
                    old.indexOf(source).clamp(0, list.length),
                    source,
                  );
                  row[field] = list;
                }
              }
            }
          }
        }
        // Also map additions to fields unchanged by the merge (for example an
        // originally empty recorded list on today's already existing row).
        if (!merge.masterWasPresent) {
          _returnReferences(
            row,
            merge.masterProductId,
            source,
            preserveFields: prior == null
                ? const []
                : _targetFields(prior, merge.masterProductId),
          );
        }
      }
      if (!merge.masterWasPresent) {
        final existing =
            (merge.before['_existingTargets'] as Map?)?[key] as Map?;
        for (final row in currentMap.values) {
          if (changedIds.contains(row['id'])) continue;
          final prior =
              beforeMap[row['id']]; // Compatibility with v1 snapshots.
          final preserve = prior != null
              ? _targetFields(prior, merge.masterProductId)
              : ((existing?[row['id']] as List?)?.cast<String>() ??
                    const <String>[]);
          _returnReferences(
            row,
            merge.masterProductId,
            source,
            preserveFields: preserve,
          );
        }
      }
      // Reinsert affected rows at saved positions in a single linear pass;
      // unchanged rows retain their current order. No database-sized sort.
      final savedPositions = (merge.before['_positions'] as Map?)?[key] as Map?;
      final positions =
          savedPositions ??
          {for (var i = 0; i < before.length; i++) before[i]['id']: i};
      final fixed = <int, List<Map<String, dynamic>>>{};
      final placed = <dynamic>{};
      for (final entry in positions.entries) {
        final row = currentMap[entry.key];
        if (row != null) {
          fixed.putIfAbsent(entry.value as int, () => []).add(row);
          placed.add(entry.key);
        }
      }
      final remaining = currentMap.values
          .where((r) => !placed.contains(r['id']))
          .iterator;
      current.clear();
      for (var i = 0; i < currentMap.length; i++) {
        if (fixed.containsKey(i)) {
          current.addAll(fixed.remove(i)!);
        } else if (remaining.moveNext()) {
          current.add(remaining.current);
        }
      }
      current.addAll(fixed.values.expand((rows) => rows));
      json[key] = current;
    }
    json['productMerges'] = data.productMerges
        .where((m) => m.customProductId != source)
        .map((m) => m.toJson())
        .toList();
    return UserDataExport.fromJson(json);
  }

  /// Only immutable sorting/configuration inputs are needed for dependent replay.
  static Map<String, dynamic> _context(MasterContent master) {
    Map<String, dynamic>? slot(SlotConfig? c) => c == null
        ? null
        : {
            'order': c.order,
            'cap': switch (c.frequencyRule) {
              WeeklyMaxRule(:final maxPerWeek) => maxPerWeek,
              DailyRule() => null,
            },
          };
    return {
      'products': [
        for (final p in master.products)
          {
            'id': p.id,
            'name': p.name,
            'categoryId': p.categoryId,
            'subCategoryId': p.subCategoryId,
            'deprecated': p.isDeprecated,
            'morning': slot(p.morningConfig),
            'evening': slot(p.eveningConfig),
          },
      ],
      'categories': [
        for (final c in master.categories)
          {'id': c.id, 'name': c.name, 'order': c.order},
      ],
      'subcategories': [
        for (final c in master.subcategories)
          {
            'id': c.id,
            'name': c.name,
            'categoryId': c.categoryId,
            'order': c.order,
          },
      ],
      'version': master.manifest.contentVersion,
    };
  }

  static MasterContent _readContext(Map<String, dynamic> j) {
    SlotConfig? slot(dynamic value) {
      if (value == null) return null;
      final c = value as Map<String, dynamic>;
      return SlotConfig(
        order: c['order'] as int,
        frequencyRule: c['cap'] == null
            ? const DailyRule()
            : WeeklyMaxRule(c['cap'] as int),
      );
    }

    return MasterContent(
      products: [
        for (final p in (j['products'] as List).cast<Map<String, dynamic>>())
          MasterProduct(
            id: p['id'] as String,
            name: p['name'] as String,
            categoryId: p['categoryId'] as String,
            subCategoryId: p['subCategoryId'] as String?,
            isDeprecated: p['deprecated'] as bool,
            morningConfig: slot(p['morning']),
            eveningConfig: slot(p['evening']),
          ),
      ],
      categories: [
        for (final c in (j['categories'] as List).cast<Map<String, dynamic>>())
          Category(
            id: c['id'] as String,
            name: c['name'] as String,
            order: c['order'] as int,
          ),
      ],
      subcategories: [
        for (final c
            in (j['subcategories'] as List).cast<Map<String, dynamic>>())
          SubCategory(
            id: c['id'] as String,
            name: c['name'] as String,
            categoryId: c['categoryId'] as String,
            order: c['order'] as int,
          ),
      ],
      rules: const [],
      manifest: MasterListManifest(
        contentVersion: j['version'] as String,
        appVersion: '',
        changelog: const [],
      ),
    );
  }

  static void _returnReferences(
    Map<String, dynamic> row,
    String target,
    String source, {
    List<String> preserveFields = const [],
  }) {
    if (!preserveFields.contains('productId') && row['productId'] == target) {
      row['productId'] = source;
    }
    for (final field in [
      'resolvedProductIds',
      'recordedProductIds',
      'orderedProductIds',
    ]) {
      if (!preserveFields.contains(field) && row[field] is List) {
        row[field] = (row[field] as List)
            .map((id) => id == target ? source : id)
            .toSet()
            .toList();
      }
    }
  }
}
