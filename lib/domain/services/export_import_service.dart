import 'dart:convert';
import 'product_merge_engine.dart';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:collection/collection.dart';
import '../entities/category_override.dart';
import '../entities/collection_item.dart';
import '../entities/day_record.dart';
import '../entities/muted_conflict.dart';
import '../entities/order_override.dart';
import '../entities/product_selection.dart';
import '../entities/skin_log_entry.dart';
import '../entities/user_data_export.dart';
import '../entities/weekday_schedule.dart';
import '../repositories/photo_repository.dart';
import '../repositories/settings_repository.dart';
import '../repositories/user_data_repository.dart';

class ArchiveValidationResult {
  final bool isValid;
  final String? errorMessage;
  final UserDataExport? data;
  final Map<String, Uint8List> photos;

  const ArchiveValidationResult({
    required this.isValid,
    this.errorMessage,
    this.data,
    this.photos = const {},
  });
}

class MergeConflict {
  final String recordId;
  final String recordType;
  final dynamic archiveRecord;
  final dynamic localRecord;

  const MergeConflict({
    required this.recordId,
    required this.recordType,
    required this.archiveRecord,
    required this.localRecord,
  });
}

class MergeSession {
  final List<MergeConflict> conflicts;
  final UserDataExport archiveData;
  final Map<String, Uint8List> photos;
  final UserDataRepository _userRepo;
  final PhotoRepository _photoRepo;

  final Map<String, bool> _resolutions = {};

  MergeSession({
    required this.conflicts,
    required this.archiveData,
    required this.photos,
    required UserDataRepository userRepo,
    required PhotoRepository photoRepo,
  }) : _userRepo = userRepo, // ignore: prefer_initializing_formals
       _photoRepo = photoRepo; // ignore: prefer_initializing_formals

  void resolveConflict({required int index, required bool useArchive}) {
    final conflict = conflicts[index];
    final key = _portableProductTypes.contains(conflict.recordType)
        ? '${conflict.recordType}/${conflict.recordId}'
        : conflict.recordId;
    _resolutions[key] = useArchive;
  }

  Future<void> complete() async {
    final currentData = await _userRepo.exportAllData();

    // Merge selections: prefer archive for conflicts where useArchive=true
    final Map<String, ProductSelection> mergedSelections = {
      for (final s in currentData.selections) s.id: s,
    };
    for (final s in archiveData.selections) {
      if (_resolutions[s.id] == true || !mergedSelections.containsKey(s.id)) {
        mergedSelections[s.id] = s;
      }
    }

    final Map<String, WeekdaySchedule> mergedSchedules = {
      for (final s in currentData.schedules) s.id: s,
    };
    for (final s in archiveData.schedules) {
      if (_resolutions[s.id] == true || !mergedSchedules.containsKey(s.id)) {
        mergedSchedules[s.id] = s;
      }
    }

    final Map<String, OrderOverride> mergedOverrides = {
      for (final o in currentData.overrides) o.id: o,
    };
    for (final o in archiveData.overrides) {
      if (_resolutions[o.id] == true || !mergedOverrides.containsKey(o.id)) {
        mergedOverrides[o.id] = o;
      }
    }

    final Map<String, DayRecord> mergedDayRecords = {
      for (final r in currentData.dayRecords) r.id: r,
    };
    for (final r in archiveData.dayRecords) {
      if (_resolutions[r.id] == true || !mergedDayRecords.containsKey(r.id)) {
        mergedDayRecords[r.id] = r;
      }
    }

    final Map<String, SkinLogEntry> mergedSkinLogs = {
      for (final e in currentData.skinLogs) e.id: e,
    };
    for (final e in archiveData.skinLogs) {
      if (_resolutions[e.id] == true || !mergedSkinLogs.containsKey(e.id)) {
        mergedSkinLogs[e.id] = e;
      }
    }

    // Muted conflicts use the same guarded pattern as every other entity:
    // archive adds mutes the device doesn't have, but never overwrites (and in
    // particular never un-mutes) a local record. UC-17.
    final Map<String, MutedConflict> mergedMuted = {
      for (final m in currentData.mutedConflicts) m.id: m,
    };
    for (final m in archiveData.mutedConflicts) {
      if (_resolutions[m.id] == true || !mergedMuted.containsKey(m.id)) {
        mergedMuted[m.id] = m;
      }
    }

    final Map<String, CollectionItem> mergedCollectionItems = {
      for (final c in currentData.collectionItems) c.id: c,
    };
    for (final c in archiveData.collectionItems) {
      if (_resolutions[c.id] == true ||
          !mergedCollectionItems.containsKey(c.id)) {
        mergedCollectionItems[c.id] = c;
      }
    }

    final Map<String, CategoryOverride> mergedCategoryOverrides = {
      for (final o in currentData.categoryOverrides) o.id: o,
    };
    for (final o in archiveData.categoryOverrides) {
      if (_resolutions[o.id] == true ||
          !mergedCategoryOverrides.containsKey(o.id)) {
        mergedCategoryOverrides[o.id] = o;
      }
    }

    final merged = UserDataExport(
      schemaVersion: archiveData.schemaVersion,
      exportDate: archiveData.exportDate,
      appVersion: archiveData.appVersion,
      masterContentVersion: archiveData.masterContentVersion,
      selections: mergedSelections.values.toList(),
      schedules: mergedSchedules.values.toList(),
      overrides: mergedOverrides.values.toList(),
      dayRecords: mergedDayRecords.values.toList(),
      skinLogs: mergedSkinLogs.values.toList(),
      mutedConflicts: mergedMuted.values.toList(),
      collectionItems: mergedCollectionItems.values.toList(),
      categoryOverrides: mergedCategoryOverrides.values.toList(),
    );

    final localJson = currentData.toJson();
    final archiveJson = archiveData.toJson();
    final mergedExtra = <String, dynamic>{};
    for (final type in _portableProductTypes) {
      final records = {
        for (final record in _records(localJson, type))
          _portableRecordId(type, record): record,
      };
      for (final record in _records(archiveJson, type)) {
        final id = _portableRecordId(type, record);
        if (_resolutions['$type/$id'] == true || !records.containsKey(id)) {
          records[id] = record;
        }
      }
      mergedExtra[type] = records.values.toList();
    }
    // The custom product and its undo marker are one conflict decision.
    // Never import the marker from the side whose product was rejected.
    final localProductsById = {
      for (final p in currentData.customProducts) p.id: p,
    };
    final archiveProductsById = {
      for (final p in archiveData.customProducts) p.id: p,
    };
    final localMergesById = {
      for (final m in currentData.productMerges) m.customProductId: m,
    };
    final archiveMergesById = {
      for (final m in archiveData.productMerges) m.customProductId: m,
    };
    final selectedMarkers = <Map<String, dynamic>>[];
    for (final id in {...localProductsById.keys, ...archiveProductsById.keys}) {
      final archiveSelected =
          !localProductsById.containsKey(id) ||
          _resolutions['customProducts/$id'] == true;
      final product = archiveSelected
          ? archiveProductsById[id]
          : localProductsById[id];
      final marker = archiveSelected
          ? archiveMergesById[id]
          : localMergesById[id];
      if (product?.isDeprecated == true && marker != null) {
        selectedMarkers.add(marker.toJson());
      }
    }
    mergedExtra['productMerges'] = selectedMarkers;
    await _userRepo.replaceAllData(
      ProductMergeEngine.normalizeMergedReferences(
        UserDataExport.fromJson({...merged.toJson(), ...mergedExtra}),
      ),
    );
    // Keep local photo bytes when the user kept the local record.
    final acceptedPhotoKeys = <String>{};
    final protectedPhotoKeys = <String>{};
    final localProducts = {
      for (final r in _records(localJson, 'customProducts')) r['id']: r,
    };
    for (final r in _records(archiveJson, 'customProducts')) {
      final key = r['photoKey'] as String?;
      if (key == null) continue;
      final local = localProducts[r['id']];
      if (local == null || _resolutions['customProducts/${r['id']}'] == true) {
        acceptedPhotoKeys.add(key);
      } else if (const DeepCollectionEquality().equals(r, local) &&
          await _photoRepo.readPhoto(key) == null) {
        acceptedPhotoKeys.add(key);
      } else {
        final localKey = local['photoKey'] as String?;
        if (localKey != null) protectedPhotoKeys.add(localKey);
      }
    }
    final localLogs = {for (final e in currentData.skinLogs) e.id: e};
    for (final log in archiveData.skinLogs) {
      final local = localLogs[log.id];
      if (local == null || _resolutions[log.id] == true) {
        acceptedPhotoKeys.addAll(log.photoPaths);
      } else {
        protectedPhotoKeys.addAll(local.photoPaths);
      }
    }
    for (final key in acceptedPhotoKeys.difference(protectedPhotoKeys)) {
      final bytes = photos[key];
      if (bytes != null) await _photoRepo.savePhoto(key, bytes);
    }
  }

  void cancel() {}
}

class ExportImportService {
  final UserDataRepository _userRepo;
  final PhotoRepository _photoRepo;
  final SettingsRepository _settings;

  ExportImportService(this._userRepo, this._photoRepo, this._settings);

  Future<Uint8List> exportToArchive() async {
    final export = await _userRepo.exportAllData();
    final archive = Archive();

    final manifest = jsonEncode({
      'exportVersion': '1',
      'exportDate': DateTime.now().toIso8601String(),
      'appVersion': export.appVersion,
      'contentVersion': export.masterContentVersion,
    });
    final manifestBytes = utf8.encode(manifest);
    archive.addFile(
      ArchiveFile('manifest.json', manifestBytes.length, manifestBytes),
    );

    final userData = jsonEncode(export.toJson());
    final userDataBytes = utf8.encode(userData);
    archive.addFile(
      ArchiveFile('user_data.json', userDataBytes.length, userDataBytes),
    );

    // Collect all unique photo keys
    final photoKeys = <String>{};
    for (final log in export.skinLogs) {
      photoKeys.addAll(log.photoPaths);
    }
    for (final product in _records(export.toJson(), 'customProducts')) {
      final key = product['photoKey'] as String?;
      if (key != null) photoKeys.add(key);
    }

    for (final key in photoKeys) {
      final bytes = await _photoRepo.readPhoto(key);
      if (bytes != null) {
        archive.addFile(ArchiveFile('photos/$key.jpg', bytes.length, bytes));
      }
    }

    final zipBytes = ZipEncoder().encode(archive)!;
    await _settings.setLastExportDate(DateTime.now().toIso8601String());
    return Uint8List.fromList(zipBytes);
  }

  ArchiveValidationResult validateArchive(Uint8List bytes) {
    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      final manifestFile = archive.findFile('manifest.json');
      final dataFile = archive.findFile('user_data.json');

      if (manifestFile == null || dataFile == null) {
        return const ArchiveValidationResult(
          isValid: false,
          errorMessage: 'קובץ הגיבוי אינו תקין: חסרים קבצים',
        );
      }

      final export = UserDataExport.fromJson(
        jsonDecode(utf8.decode(dataFile.content as List<int>))
            as Map<String, dynamic>,
      );

      final photos = <String, Uint8List>{};
      for (final f in archive.files) {
        if (f.name.startsWith('photos/') && f.name.endsWith('.jpg')) {
          final key = f.name.replaceFirst('photos/', '').replaceAll('.jpg', '');
          photos[key] = Uint8List.fromList(f.content as List<int>);
        }
      }

      return ArchiveValidationResult(
        isValid: true,
        data: export,
        photos: photos,
      );
    } catch (e) {
      return ArchiveValidationResult(
        isValid: false,
        errorMessage: 'שגיאה בקריאת הגיבוי: $e',
      );
    }
  }

  Future<void> replaceAll(ArchiveValidationResult validated) async {
    assert(validated.isValid && validated.data != null);
    await _userRepo.replaceAllData(validated.data!);
    for (final e in validated.photos.entries) {
      await _photoRepo.savePhoto(e.key, e.value);
    }
  }

  Future<MergeSession> startMerge(ArchiveValidationResult validated) async {
    assert(validated.isValid && validated.data != null);
    final currentData = await _userRepo.exportAllData();
    final archiveData = validated.data!;

    final conflicts = <MergeConflict>[];

    // Find conflicting day records (same id, different lastModified)
    final currentDayMap = {for (final r in currentData.dayRecords) r.id: r};
    for (final r in archiveData.dayRecords) {
      final local = currentDayMap[r.id];
      if (local != null && local.lastModified != r.lastModified) {
        conflicts.add(
          MergeConflict(
            recordId: r.id,
            recordType: 'dayRecord',
            archiveRecord: r,
            localRecord: local,
          ),
        );
      }
    }

    // Find conflicting skin logs
    final currentLogMap = {for (final e in currentData.skinLogs) e.id: e};
    for (final e in archiveData.skinLogs) {
      final local = currentLogMap[e.id];
      if (local != null && local.lastModified != e.lastModified) {
        conflicts.add(
          MergeConflict(
            recordId: e.id,
            recordType: 'skinLog',
            archiveRecord: e,
            localRecord: local,
          ),
        );
      }
    }

    // Find conflicting collection (lifecycle) items
    final currentCiMap = {for (final c in currentData.collectionItems) c.id: c};
    for (final c in archiveData.collectionItems) {
      final local = currentCiMap[c.id];
      if (local != null && local.lastModified != c.lastModified) {
        conflicts.add(
          MergeConflict(
            recordId: c.id,
            recordType: 'collectionItem',
            archiveRecord: c,
            localRecord: local,
          ),
        );
      }
    }

    final localJson = currentData.toJson();
    final archiveJson = archiveData.toJson();
    for (final type in _portableProductTypes.where(
      (t) => t != 'productMerges',
    )) {
      final localRecords = {
        for (final record in _records(localJson, type))
          _portableRecordId(type, record): record,
      };
      for (final record in _records(archiveJson, type)) {
        final id = _portableRecordId(type, record);
        final local = localRecords[id];
        final markerDiffers =
            type == 'customProducts' &&
            !const DeepCollectionEquality().equals(
              currentData.productMerges
                  .where((m) => m.customProductId == id)
                  .map((m) => m.toJson())
                  .toList(),
              archiveData.productMerges
                  .where((m) => m.customProductId == id)
                  .map((m) => m.toJson())
                  .toList(),
            );
        if (local != null &&
            (!const DeepCollectionEquality().equals(local, record) ||
                markerDiffers)) {
          conflicts.add(
            MergeConflict(
              recordId: id,
              recordType: type,
              archiveRecord: record,
              localRecord: local,
            ),
          );
        }
      }
    }

    return MergeSession(
      conflicts: conflicts,
      archiveData: archiveData,
      photos: validated.photos,
      userRepo: _userRepo,
      photoRepo: _photoRepo,
    );
  }
}

const _portableProductTypes = [
  'customProducts',
  'productMerges',
  'productMatchDecisions',
];

List<Map<String, dynamic>> _records(Map<String, dynamic> data, String type) =>
    (data[type] as List? ?? const []).cast<Map<String, dynamic>>();

String _portableRecordId(String type, Map<String, dynamic> record) =>
    switch (type) {
      'productMerges' => record['customProductId'] as String,
      'productMatchDecisions' =>
        '${record['customProductId']}/${record['masterProductId']}',
      _ => record['id'] as String,
    };
