import '../entities/skin_log_entry.dart';
import '../repositories/photo_repository.dart';

/// Deletes stored skin-log photos (`skin_` key prefix) that no [SkinLogEntry]
/// references, and returns how many were removed.
///
/// Exists because the v17 DB migration deleted corrupt skin-log rows
/// (date = 'new') without deleting their photo files. Scoped strictly to the
/// `skin_` namespace — custom-product photos (`custom_product_*`) and any
/// other keys are never touched. Safe to re-run (idempotent).
Future<int> sweepOrphanSkinPhotos({
  required PhotoRepository photoRepo,
  required List<SkinLogEntry> skinLogs,
}) async {
  final referenced = <String>{
    for (final log in skinLogs) ...log.photoPaths,
  };
  final allKeys = await photoRepo.listAllKeys();
  var removed = 0;
  for (final key in allKeys) {
    if (!key.startsWith('skin_')) continue;
    if (referenced.contains(key)) continue;
    await photoRepo.deletePhoto(key);
    removed++;
  }
  return removed;
}
