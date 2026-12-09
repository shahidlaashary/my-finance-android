import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/storage/storage_manager.dart';

void main() {
  late Directory temporaryRoot;
  late StorageManager storage;

  setUp(() async {
    temporaryRoot = await Directory.systemTemp.createTemp('content-id-storage-');
    storage = StorageManager(rootDirectory: temporaryRoot);
  });

  tearDown(() async {
    if (await temporaryRoot.exists()) {
      await temporaryRoot.delete(recursive: true);
    }
  });

  test('allocates valid media, fingerprint and evidence paths', () async {
    final media = await storage.allocateMediaFile(
      id: 'media_123-abc',
      extension: '.MP3',
      isVideo: false,
    );
    final fingerprint = await storage.allocateFingerprintFile(
      fingerprintId: 'fp_123-abc',
      extension: 'bin',
    );
    final evidence = await storage.allocateEvidenceFile(
      evidenceId: 'evidence_123',
      extension: '.PDF',
    );

    expect(media.path, endsWith('/content_id/audio/media_123-abc.mp3'));
    expect(fingerprint.path, endsWith('/content_id/fingerprints/fp_123-abc.bin'));
    expect(evidence.path, endsWith('/content_id/evidence/evidence_123.pdf'));
  });

  test('rejects path traversal and separator characters in IDs', () async {
    await expectLater(
      storage.allocateMediaFile(
        id: '../outside',
        extension: '.mp3',
        isVideo: false,
      ),
      throwsArgumentError,
    );
    await expectLater(
      storage.allocateFingerprintFile(
        fingerprintId: r'fp\outside',
        extension: '.bin',
      ),
      throwsArgumentError,
    );
    await expectLater(
      storage.allocateEvidenceFile(
        evidenceId: 'evidence/../../outside',
        extension: '.pdf',
      ),
      throwsArgumentError,
    );
  });

  test('rejects path separators and traversal in extensions', () async {
    for (final extension in ['../mp3', r'\..\mp3', '.mp3/../../outside', '.']) {
      await expectLater(
        storage.allocateMediaFile(
          id: 'safe-id',
          extension: extension,
          isVideo: false,
        ),
        throwsArgumentError,
      );
    }
  });
}
