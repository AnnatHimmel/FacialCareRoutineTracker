// REQ (audit 3.5): the v17 DB migration deleted corrupt skin-log rows (date
// 'new') without deleting their photo files, leaving orphans in photo
// storage. A one-time startup sweep must delete stored photos with the
// `skin_` prefix that no skin-log entry references — and must NEVER touch
// referenced skin photos or the `custom_product_*` namespace.

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:skincare_tracker/domain/entities/skin_log_entry.dart';
import 'package:skincare_tracker/domain/repositories/photo_repository.dart';
import 'package:skincare_tracker/domain/services/photo_orphan_sweeper.dart';

class _FakePhotoRepo implements PhotoRepository {
  final Map<String, Uint8List> store = {};

  @override
  Future<void> savePhoto(String key, Uint8List bytes) async =>
      store[key] = bytes;
  @override
  Future<Uint8List?> readPhoto(String key) async => store[key];
  @override
  Future<void> deletePhoto(String key) async => store.remove(key);
  @override
  Future<List<String>> listAllKeys() async => store.keys.toList();
}

void main() {
  final bytes = Uint8List.fromList([1, 2, 3]);

  SkinLogEntry log(String date, List<String> photos) => SkinLogEntry(
        id: 'sl-$date',
        date: date,
        photoPaths: photos,
        lastModified: DateTime(2026),
      );

  test('deletes skin_ photos that no skin log references', () async {
    final repo = _FakePhotoRepo();
    await repo.savePhoto('skin_2026-01-01_111', bytes); // referenced
    await repo.savePhoto('skin_new_222', bytes); // orphan (v17 casualty)
    await repo.savePhoto('skin_2025-12-31_333', bytes); // orphan

    final removed = await sweepOrphanSkinPhotos(
      photoRepo: repo,
      skinLogs: [
        log('2026-01-01', ['skin_2026-01-01_111']),
      ],
    );

    expect(removed, 2);
    expect(repo.store.keys, ['skin_2026-01-01_111']);
  });

  test('never touches custom_product_* keys, even unreferenced', () async {
    final repo = _FakePhotoRepo();
    await repo.savePhoto('custom_product_abc', bytes);
    await repo.savePhoto('skin_orphan_1', bytes);

    final removed =
        await sweepOrphanSkinPhotos(photoRepo: repo, skinLogs: const []);

    expect(removed, 1);
    expect(repo.store.keys, ['custom_product_abc']);
  });

  test('no-op when everything is referenced', () async {
    final repo = _FakePhotoRepo();
    await repo.savePhoto('skin_a', bytes);
    await repo.savePhoto('skin_b', bytes);

    final removed = await sweepOrphanSkinPhotos(
      photoRepo: repo,
      skinLogs: [
        log('2026-01-01', ['skin_a', 'skin_b']),
      ],
    );

    expect(removed, 0);
    expect(repo.store.length, 2);
  });
}
