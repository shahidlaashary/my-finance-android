import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_finance/modules/space/content_id/application/services/fingerprint_catalogue_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';
import 'package:my_finance/modules/space/content_id/domain/entities/fingerprint.dart';
import 'package:my_finance/modules/space/content_id/domain/entities/media_file.dart';
import 'package:my_finance/modules/space/content_id/engines/video_fingerprint/video_fingerprint_engine.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/storage/storage_manager.dart';

void main() {
  test('generate reuses a verified cached artifact on subsequent scans', () async {
    final root = await Directory.systemTemp.createTemp('studio-video-cache-');
    try {
      final sourceFile = File('${root.path}/source.mp4');
      await sourceFile.writeAsBytes([1, 2, 3]);
      final now = DateTime.utc(2026, 12, 1);
      final media = MediaFile(
        id: 'video-cache-source',
        mediaType: MediaType.video,
        originalName: 'source.mp4',
        storagePath: sourceFile.path,
        mimeType: 'video/mp4',
        fileExtension: 'mp4',
        fileSizeBytes: 3,
        durationMs: 12000,
        checksumSha256: 'source-checksum',
        importStatus: MediaImportStatus.imported,
        createdAt: now,
        updatedAt: now,
      );
      final artifact = _videoArtifact([
        for (var i = 0; i < 12; i++)
          (i * 2000, 0x123456789abcdef0 ^ (i * 0x101010101010101)),
      ]);
      final fingerprint = Fingerprint(
        id: 'video-cache-fingerprint',
        mediaFileId: media.id,
        mediaType: MediaType.video,
        algorithmKey: VideoFingerprintEngine.key,
        algorithmVersion: VideoFingerprintEngine.version,
        fingerprintFormat: 'studio-video-frame-dhash-v1',
        dataFilePath: '${root.path}/fingerprint.bin',
        checksumSha256: 'artifact-checksum',
        sourceChecksumSha256: media.checksumSha256,
        durationMs: 12000,
        frameCount: 12,
        status: FingerprintStatus.generated,
        createdAt: now,
        updatedAt: now,
      );
      final catalogue = _ExistingVideoFingerprintCatalogue(
        fingerprint,
        artifact,
      );
      final engine = VideoFingerprintEngine(
        storage: StorageManager(rootDirectory: root),
        media: _MemoryVideoMediaLibrary(media),
        catalogue: catalogue,
      );

      expect(await engine.generate(media.id), fingerprint);
      expect(await engine.generate(media.id), fingerprint);
      expect(catalogue.readCount, 1);
    } finally {
      await root.delete(recursive: true);
    }
  });

  test('marks a missing managed video unavailable in the media catalogue', () async {
    final root = await Directory.systemTemp.createTemp('studio-video-missing-');
    try {
      final now = DateTime.utc(2026, 12, 1);
      final media = MediaFile(
        id: 'video-missing-source',
        mediaType: MediaType.video,
        originalName: 'missing.mp4',
        storagePath: '${root.path}/missing.mp4',
        mimeType: 'video/mp4',
        fileExtension: 'mp4',
        fileSizeBytes: 3,
        importStatus: MediaImportStatus.imported,
        createdAt: now,
        updatedAt: now,
      );
      final library = _MemoryVideoMediaLibrary(media);
      final engine = VideoFingerprintEngine(
        storage: StorageManager(rootDirectory: root),
        media: library,
        catalogue: FingerprintCatalogueService(),
      );

      await expectLater(
        engine.generate(media.id),
        throwsA(isA<FileSystemException>()),
      );
      expect(library.markedMissing, isTrue);
    } finally {
      await root.delete(recursive: true);
    }
  });
  test('comparePrepared reuses a supplied query artifact', () async {
    final queryBytes = _videoArtifact([
      for (var i = 0; i < 12; i++)
        (i * 2000, 0x123456789abcdef0 ^ (i * 0x101010101010101)),
    ]);
    final referenceBytes = _videoArtifact([
      for (var i = 0; i < 12; i++)
        (3000 + i * 2000, 0x123456789abcdef0 ^ (i * 0x101010101010101)),
    ]);
    final catalogue = _MemoryFingerprintCatalogue({
      'query-fingerprint': queryBytes,
      'reference-fingerprint': referenceBytes,
    });
    final engine = VideoFingerprintEngine(
      storage: StorageManager(),
      media: MediaLibraryService(),
      catalogue: catalogue,
    );
    final now = DateTime.utc(2026, 11, 30);
    Fingerprint fingerprint(String id) => Fingerprint(
      id: id,
      mediaFileId: id,
      mediaType: MediaType.video,
      algorithmKey: VideoFingerprintEngine.key,
      algorithmVersion: VideoFingerprintEngine.version,
      fingerprintFormat: 'studio-video-frame-dhash-v1',
      dataFilePath: '/unused/$id.bin',
      checksumSha256: 'unused-in-memory-test',
      frameCount: 12,
      status: FingerprintStatus.generated,
      createdAt: now,
      updatedAt: now,
    );

    final result = await engine.comparePrepared(
      fingerprint('query-fingerprint'),
      fingerprint('reference-fingerprint'),
      queryArtifact: queryBytes,
    );

    expect(result.isMatch, isTrue);
    expect(result.matches, 12);
    expect(result.offsetMs, 3000);
    expect(catalogue.readCount, 1);
    expect(catalogue.readIds, ['reference-fingerprint']);
  });

  test('reuses checksum-verified artifacts across prepared comparisons', () async {
    final queryBytes = _videoArtifact([
      for (var i = 0; i < 12; i++)
        (i * 2000, 0x123456789abcdef0 ^ (i * 0x101010101010101)),
    ]);
    final referenceBytes = _videoArtifact([
      for (var i = 0; i < 12; i++)
        (3000 + i * 2000, 0x123456789abcdef0 ^ (i * 0x101010101010101)),
    ]);
    final catalogue = _MemoryFingerprintCatalogue({
      'query-cache': queryBytes,
      'reference-cache': referenceBytes,
    });
    final engine = VideoFingerprintEngine(
      storage: StorageManager(),
      media: MediaLibraryService(),
      catalogue: catalogue,
    );
    final now = DateTime.utc(2026, 11, 30);
    Fingerprint fingerprint(String id) => Fingerprint(
      id: id,
      mediaFileId: id,
      mediaType: MediaType.video,
      algorithmKey: VideoFingerprintEngine.key,
      algorithmVersion: VideoFingerprintEngine.version,
      fingerprintFormat: 'studio-video-frame-dhash-v1',
      dataFilePath: '/unused/$id.bin',
      checksumSha256: 'cache-test',
      frameCount: 12,
      status: FingerprintStatus.generated,
      createdAt: now,
      updatedAt: now,
    );

    final query = fingerprint('query-cache');
    final reference = fingerprint('reference-cache');
    final first = await engine.comparePrepared(query, reference);
    // Mutating caller-owned buffers after verification must not mutate the
    // engine's trusted cache entries.
    queryBytes[8] = queryBytes[8] ^ 0xff;
    referenceBytes[8] = referenceBytes[8] ^ 0xff;
    final second = await engine.comparePrepared(query, reference);

    expect(first.matches, 12);
    expect(second.matches, 12);
    expect(catalogue.readIds, ['query-cache', 'reference-cache']);
  });

  test('rejects artifacts with mismatched frame counts or duplicate timestamps', () async {
    final now = DateTime.utc(2026, 12, 1);
    Fingerprint fingerprint(String id) => Fingerprint(
      id: id,
      mediaFileId: id,
      mediaType: MediaType.video,
      algorithmKey: VideoFingerprintEngine.key,
      algorithmVersion: VideoFingerprintEngine.version,
      fingerprintFormat: 'studio-video-frame-dhash-v1',
      dataFilePath: '/unused/$id.bin',
      checksumSha256: 'integrity-test',
      frameCount: 12,
      status: FingerprintStatus.generated,
      createdAt: now,
      updatedAt: now,
    );
    final validFrames = [
      for (var i = 0; i < 12; i++)
        (i * 2000, 0x123456789abcdef0 ^ (i * 0x101010101010101)),
    ];
    final malformedArtifacts = <String, Uint8List>{
      'query-count': _videoArtifact(validFrames.take(11).toList()),
      'reference-valid': _videoArtifact(validFrames),
    };
    final countEngine = VideoFingerprintEngine(
      storage: StorageManager(),
      media: MediaLibraryService(),
      catalogue: _MemoryFingerprintCatalogue(malformedArtifacts),
    );
    await expectLater(
      countEngine.comparePrepared(
        fingerprint('query-count'),
        fingerprint('reference-valid'),
      ),
      throwsFormatException,
    );

    final duplicateFrames = [
      (0, validFrames[0].$2),
      (0, validFrames[1].$2),
      ...validFrames.skip(2),
    ];
    final timestampEngine = VideoFingerprintEngine(
      storage: StorageManager(),
      media: MediaLibraryService(),
      catalogue: _MemoryFingerprintCatalogue({
        'query-duplicate': _videoArtifact(duplicateFrames),
        'reference-valid': _videoArtifact(validFrames),
      }),
    );
    await expectLater(
      timestampEngine.comparePrepared(
        fingerprint('query-duplicate'),
        fingerprint('reference-valid'),
      ),
      throwsFormatException,
    );
  });

  group('VideoFingerprintEngine.sampleTimestamps', () {
    test('does not sample at the exact end of a duration divisible by interval', () {
      expect(
        VideoFingerprintEngine.sampleTimestamps(durationMs: 4000),
        [0, 2000],
      );
    });

    test('keeps the final sample strictly before a non-divisible duration', () {
      expect(
        VideoFingerprintEngine.sampleTimestamps(durationMs: 5000),
        [0, 2000, 4000],
      );
    });

    test('limits long videos to the configured maximum frame count', () {
      final timestamps = VideoFingerprintEngine.sampleTimestamps(
        durationMs: 60 * 60 * 1000,
        maxFrames: 30,
      );
      expect(timestamps, hasLength(30));
      expect(timestamps.last, lessThan(60 * 60 * 1000));
    });

    test('uses one initial sample when duration is unavailable', () {
      expect(
        VideoFingerprintEngine.sampleTimestamps(durationMs: 0),
        [0],
      );
    });

    test('rejects invalid sampling configuration', () {
      expect(
        () => VideoFingerprintEngine.sampleTimestamps(
          durationMs: 10000,
          sampleIntervalMs: 0,
        ),
        throwsArgumentError,
      );
    });
  });
}


Uint8List _videoArtifact(List<(int, int)> frames) {
  final bytes = Uint8List(frames.length * 16);
  final data = ByteData.sublistView(bytes);
  for (var i = 0; i < frames.length; i++) {
    data.setInt64(i * 16, frames[i].$1, Endian.little);
    for (var byte = 0; byte < 8; byte++) {
      bytes[i * 16 + 8 + byte] = (frames[i].$2 >> (byte * 8)) & 0xff;
    }
  }
  return bytes;
}

class _MemoryFingerprintCatalogue extends FingerprintCatalogueService {
  _MemoryFingerprintCatalogue(this.artifacts);

  final Map<String, Uint8List> artifacts;
  final List<String> readIds = [];
  int get readCount => readIds.length;

  @override
  Future<Uint8List> readVerifiedArtifact(
    Fingerprint fingerprint, {
    StorageManager? storageManager,
  }) async {
    readIds.add(fingerprint.id);
    return artifacts[fingerprint.id]!;
  }
}


class _MemoryVideoMediaLibrary extends MediaLibraryService {
  _MemoryVideoMediaLibrary(this.media);

  final MediaFile media;
  bool markedMissing = false;

  @override
  Future<MediaFile?> getById(String id) async =>
      id == media.id ? media : null;

  @override
  Future<void> markImportStatus(String id, MediaImportStatus status) async {
    if (id == media.id && status == MediaImportStatus.missing) {
      markedMissing = true;
    }
  }
}

class _ExistingVideoFingerprintCatalogue extends FingerprintCatalogueService {
  _ExistingVideoFingerprintCatalogue(this.fingerprint, this.bytes);

  final Fingerprint fingerprint;
  final Uint8List bytes;
  int readCount = 0;

  @override
  Future<Fingerprint?> getForMedia({
    required String mediaFileId,
    required String algorithmKey,
    required String algorithmVersion,
  }) async =>
      mediaFileId == fingerprint.mediaFileId &&
              algorithmKey == fingerprint.algorithmKey &&
              algorithmVersion == fingerprint.algorithmVersion
          ? fingerprint
          : null;

  @override
  Future<Uint8List> readVerifiedArtifact(
    Fingerprint requested, {
    StorageManager? storageManager,
  }) async {
    readCount++;
    return Uint8List.fromList(bytes);
  }
}
