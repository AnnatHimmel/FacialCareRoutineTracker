import 'dart:typed_data';

/// Thrown by [PhotoRepository.savePhoto] when the underlying storage refuses
/// the write for lack of space (e.g. browser localStorage quota on Web —
/// iOS Safari allows only a few MB). Callers must surface this to the user
/// instead of silently keeping a DB record that points at a missing photo.
class PhotoStorageQuotaException implements Exception {
  final Object? cause;
  const PhotoStorageQuotaException([this.cause]);

  @override
  String toString() => 'PhotoStorageQuotaException(cause: $cause)';
}

abstract class PhotoRepository {
  /// Persists [bytes] under [key]. Throws [PhotoStorageQuotaException] when
  /// storage is full; the write is guaranteed not to be partially indexed.
  Future<void> savePhoto(String key, Uint8List bytes);
  Future<Uint8List?> readPhoto(String key);
  Future<void> deletePhoto(String key);
  Future<List<String>> listAllKeys();
}
