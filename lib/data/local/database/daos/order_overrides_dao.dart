import 'package:drift/drift.dart';
import '../app_database.dart';
import '../tables/order_overrides.dart';

part 'order_overrides_dao.g.dart';

@DriftAccessor(tables: [OrderOverrides])
class OrderOverridesDao extends DatabaseAccessor<AppDatabase>
    with _$OrderOverridesDaoMixin {
  OrderOverridesDao(super.db);

  // Returns ALL rows for a slot (both global and per-day) — used for export.
  Stream<List<OrderOverrideRow>> watchBySlot(String slot) =>
      (select(orderOverrides)..where((t) => t.slot.equals(slot))).watch();

  // Global override (weekday IS NULL) for a slot.
  // Ordered by lastModifiedMs DESC so rows.first is always the newest —
  // self-heals any duplicate rows that exist on the device from prior versions.
  Stream<List<OrderOverrideRow>> watchGlobalBySlot(String slot) =>
      (select(orderOverrides)
            ..where((t) => t.slot.equals(slot) & t.weekday.isNull())
            ..orderBy([(t) => OrderingTerm.desc(t.lastModifiedMs)]))
          .watch();

  // All per-day overrides (weekday IS NOT NULL) for a slot.
  // Ordered by lastModifiedMs DESC so duplicates resolve to the latest write.
  Stream<List<OrderOverrideRow>> watchPerDayBySlot(String slot) =>
      (select(orderOverrides)
            ..where((t) => t.slot.equals(slot) & t.weekday.isNotNull())
            ..orderBy([(t) => OrderingTerm.desc(t.lastModifiedMs)]))
          .watch();

  // Override for a specific slot + weekday.
  // Ordered by lastModifiedMs DESC so rows.first is always the newest.
  Stream<List<OrderOverrideRow>> watchBySlotAndWeekday(
      String slot, int weekday) =>
      (select(orderOverrides)
            ..where(
                (t) => t.slot.equals(slot) & t.weekday.equals(weekday))
            ..orderBy([(t) => OrderingTerm.desc(t.lastModifiedMs)]))
          .watch();

  Stream<List<OrderOverrideRow>> watchAll() => select(orderOverrides).watch();

  Future<void> upsert(OrderOverridesCompanion entry) =>
      into(orderOverrides).insertOnConflictUpdate(entry);

  Future<void> deleteById(String id) =>
      (delete(orderOverrides)..where((t) => t.id.equals(id))).go();

  // Single-statement deletes — no read-then-delete window where a concurrent
  // upsert could slip a row past the deletion.
  Future<void> deleteGlobalBySlot(String slot) =>
      (delete(orderOverrides)
            ..where((t) => t.slot.equals(slot) & t.weekday.isNull()))
          .go();

  Future<void> deleteBySlotAndWeekday(String slot, int weekday) =>
      (delete(orderOverrides)
            ..where((t) => t.slot.equals(slot) & t.weekday.equals(weekday)))
          .go();

  Future<void> deleteAll() => delete(orderOverrides).go();
}
