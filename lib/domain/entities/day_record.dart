import 'package:meta/meta.dart';
import '../enums/slot.dart';

@immutable
class DayRecord {
  final int? completionPlannedCount;
  final int? completionRecordedCount;
  int get plannedCount => completionPlannedCount ?? resolvedProductIds.length;
  int get recordedCount => completionRecordedCount ?? recordedProductIds.length;
  final String id;
  final String date;
  final Slot slot;
  final List<String> resolvedProductIds;
  final List<String> recordedProductIds;
  final String resolvedAtMasterVersion;
  final DateTime lastModified;

  const DayRecord({
    this.completionPlannedCount,
    this.completionRecordedCount,
    required this.id,
    required this.date,
    required this.slot,
    required this.resolvedProductIds,
    required this.recordedProductIds,
    required this.resolvedAtMasterVersion,
    required this.lastModified,
  });

  @override
  bool operator ==(Object other) =>
      other is DayRecord &&
      other.completionPlannedCount == completionPlannedCount &&
      other.completionRecordedCount == completionRecordedCount &&
      other.id == id &&
      other.date == date &&
      other.slot == slot &&
      _listEqual(other.resolvedProductIds, resolvedProductIds) &&
      _listEqual(other.recordedProductIds, recordedProductIds) &&
      other.resolvedAtMasterVersion == resolvedAtMasterVersion &&
      other.lastModified == lastModified;

  @override
  int get hashCode => Object.hash(
    id,
    date,
    slot,
    completionPlannedCount,
    completionRecordedCount,
    Object.hashAll(resolvedProductIds),
    Object.hashAll(recordedProductIds),
    resolvedAtMasterVersion,
    lastModified,
  );

  DayRecord copyWith({
    Object? completionPlannedCount = _unchanged,
    Object? completionRecordedCount = _unchanged,
    String? id,
    String? date,
    Slot? slot,
    List<String>? resolvedProductIds,
    List<String>? recordedProductIds,
    String? resolvedAtMasterVersion,
    DateTime? lastModified,
  }) => DayRecord(
    completionPlannedCount: identical(completionPlannedCount, _unchanged)
        ? this.completionPlannedCount
        : completionPlannedCount as int?,
    completionRecordedCount: identical(completionRecordedCount, _unchanged)
        ? this.completionRecordedCount
        : completionRecordedCount as int?,
    id: id ?? this.id,
    date: date ?? this.date,
    slot: slot ?? this.slot,
    resolvedProductIds: resolvedProductIds ?? this.resolvedProductIds,
    recordedProductIds: recordedProductIds ?? this.recordedProductIds,
    resolvedAtMasterVersion:
        resolvedAtMasterVersion ?? this.resolvedAtMasterVersion,
    lastModified: lastModified ?? this.lastModified,
  );

  static bool _listEqual(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

const _unchanged = Object();
