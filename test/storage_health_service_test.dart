import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_finance/modules/space/content_id/application/services/fingerprint_catalog_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/storage_health_service.dart';
import 'package:my_finance/modules/space/content_id/domain/entities/fingerprint.dart';
import 'package:my_finance/modules/space/content_id/domain/entities/media_file.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/database/database_schema.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/repositories/sqlite_fingerprint_repository.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/repositories/sqlite_media_repository.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/storage/storage_manager.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory sandbox;
  late Database database;
  late StorageManager storage;
  late MediaLibraryService mediaLibrary;
  late FingerprintCatalogService fingerprints;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    sandbox = await Directory.systemTemp.createTemp('studio_storage_health_');
    storage = StorageManager(rootDirectory: sandbox);
    database = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await database.execute('PRAGMA foreign_keys = ON');
    await DatabaseSchema.create(database, DatabaseSchema.version);
    mediaLibrary = MediaLibraryService(
      repository: SqliteMediaRepository(database),
    );
    fingerprints = FingerprintCatalogService(
      repository: SqliteFingerprintRepository(database),
      mediaLibrary: mediaLibrary,
    );
  });

  tearDown(() async {
    await database.close();
    if (await sandbox.exists()) await sandbox.delete(recursive: true);
  });

  test('reports missing media and fingerprint artifacts and orphan files', () async {
    final mediaFile = await storage.allocateMediaFile(
      id: 'media-1', extension: 'wav', isVideo: false,
    );
    await mediaFile.writeAsBytes([1, 2, 3]);
    await mediaLibrary.register(_media(id: 'media-1', path: mediaFile.path));
    await mediaLibrary.register(_media(
      id: 'media-missing',
      path: '${sandbox.path}/studio/audio/missing.wav',
    ));

    final existingArtifact = await storage.allocateFingerprintFile(
      fingerprintId: 'fp-existing', extension: 'bin',
    );
    await existingArtifact.writeAsBytes([4, 5, 6]);
    final orphanArtifact = await storage.allocateFingerprintFile(
      fingerprintId: 'orphan-file', extension: 'bin',
    );
    await orphanArtifact.writeAsBytes([7, 8, 9]);

    await fingerprints.register(_fingerprint(
      id: 'fp-existing', mediaId: 'media-1', path: existingArtifact.path,
    ));
    await fingerprints.register(_fingerprint(
      id: 'fp-missing',
      mediaId: 'media-1',
      path: '${sandbox.path}/studio/fingerprints/missing.bin',
      algorithmVersion: '2.0.0',
    ));

    final report = await StorageHealthService(
      storageManager: storage,
      mediaLibrary: mediaLibrary,
      fingerprintCatalog: fingerprints,
    ).inspect();

    expect(report.registeredMediaCount, 2);
    expect(report.missingMediaIds, ['media-missing']);
    expect(report.corruptMediaIds, isEmpty);
    expect(report.registeredFingerprintCount, 2);
    expect(report.missingFingerprintIds, ['fp-missing']);
    expect(report.corruptFingerprintIds, isEmpty);
    expect(report.healthyFingerprintCount, 1);
    expect(report.orphanedFingerprintArtifactPaths, [orphanArtifact.path]);
  });

  test('detects corrupted media and fingerprint checksums', () async {
    final mediaFile = await storage.allocateMediaFile(
      id: 'media-corrupt', extension: 'wav', isVideo: false,
    );
    await mediaFile.writeAsBytes([1, 2, 3]);
    await mediaLibrary.register(_media(
      id: 'media-corrupt',
      path: mediaFile.path,
      checksum: sha256.convert([9, 9, 9]).toString(),
    ));

    final artifact = await storage.allocateFingerprintFile(
      fingerprintId: 'fp-corrupt', extension: 'bin',
    );
    await artifact.writeAsBytes([4, 5, 6]);
    await fingerprints.register(_fingerprint(
      id: 'fp-corrupt',
      mediaId: 'media-corrupt',
      path: artifact.path,
      checksum: sha256.convert([8, 8, 8]).toString(),
    ));

    final report = await StorageHealthService(
      storageManager: storage,
      mediaLibrary: mediaLibrary,
      fingerprintCatalog: fingerprints,
    ).inspect();

    expect(report.corruptMediaIds, ['media-corrupt']);
    expect(report.corruptFingerprintIds, ['fp-corrupt']);
    expect(report.healthyMediaCount, 0);
    expect(report.healthyFingerprintCount, 0);
  });

  test('reports a clean fingerprint store when every artifact is registered', () async {
    final mediaFile = await storage.allocateMediaFile(
      id: 'media-1', extension: 'wav', isVideo: false,
    );
    await mediaFile.writeAsBytes([1, 2, 3]);
    await mediaLibrary.register(_media(id: 'media-1', path: mediaFile.path));
    final artifact = await storage.allocateFingerprintFile(
      fingerprintId: 'fp-1', extension: 'bin',
    );
    await artifact.writeAsBytes([2]);
    await fingerprints.register(_fingerprint(
      id: 'fp-1', mediaId: 'media-1', path: artifact.path,
    ));

    final report = await StorageHealthService(
      storageManager: storage,
      mediaLibrary: mediaLibrary,
      fingerprintCatalog: fingerprints,
    ).inspect();

    expect(report.missingFingerprintIds, isEmpty);
    expect(report.corruptFingerprintIds, isEmpty);
    expect(report.orphanedFingerprintArtifactPaths, isEmpty);
    expect(report.healthyMediaCount, 1);
    expect(report.healthyFingerprintCount, 1);
  });

  test('excludes pending failed and stale fingerprints from healthy artifacts', () async {
    final mediaFile = await storage.allocateMediaFile(
      id: 'media-status', extension: 'wav', isVideo: false,
    );
    await mediaFile.writeAsBytes([1, 2, 3]);
    await mediaLibrary.register(_media(id: 'media-status', path: mediaFile.path));

    final statuses = [
      FingerprintStatus.pending,
      FingerprintStatus.failed,
      FingerprintStatus.stale,
    ];
    for (var i = 0; i < statuses.length; i++) {
      final artifact = await storage.allocateFingerprintFile(
        fingerprintId: 'fp-status-$i', extension: 'bin',
      );
      await artifact.writeAsBytes([2]);
      await fingerprints.register(_fingerprint(
        id: 'fp-status-$i',
        mediaId: 'media-status',
        path: artifact.path,
        algorithmVersion: '${i + 1}.0.0',
        status: statuses[i],
      ));
    }

    final report = await StorageHealthService(
      storageManager: storage,
      mediaLibrary: mediaLibrary,
      fingerprintCatalog: fingerprints,
    ).inspect();

    expect(report.unavailableFingerprintIds,
        ['fp-status-0', 'fp-status-1', 'fp-status-2']);
    expect(report.healthyFingerprintCount, 0);
    expect(report.missingFingerprintIds, isEmpty);
    expect(report.corruptFingerprintIds, isEmpty);
  });

  test('rejects catalog paths outside managed storage', () async {
    final mediaFile = await storage.allocateMediaFile(
      id: 'media-1', extension: 'wav', isVideo: false,
    );
    await mediaFile.writeAsBytes([1, 2, 3]);
    await mediaLibrary.register(_media(id: 'media-1', path: mediaFile.path));
    final outside = File('${sandbox.parent.path}/studio-health-outside.bin');
    await outside.writeAsBytes([2]);
    await fingerprints.register(_fingerprint(
      id: 'fp-outside', mediaId: 'media-1', path: outside.path,
    ));

    try {
      final report = await StorageHealthService(
        storageManager: storage,
        mediaLibrary: mediaLibrary,
        fingerprintCatalog: fingerprints,
      ).inspect();
      expect(report.corruptFingerprintIds, ['fp-outside']);
      expect(report.healthyFingerprintCount, 0);
    } finally {
      if (await outside.exists()) await outside.delete();
    }
  });
}

MediaFile _media({
  required String id,
  required String path,
  String? checksum,
}) {
  final now = DateTime.utc(2026, 11, 28);
  return MediaFile(
    id: id,
    mediaType: MediaType.audio,
    originalName: '$id.wav',
    storagePath: path,
    mimeType: 'audio/wav',
    fileExtension: 'wav',
    fileSizeBytes: 3,
    durationMs: 30000,
    checksumSha256: checksum ?? sha256.convert([1, 2, 3]).toString(),
    importStatus: MediaImportStatus.imported,
    createdAt: now,
    updatedAt: now,
  );
}

Fingerprint _fingerprint({
  required String id,
  required String mediaId,
  required String path,
  String algorithmVersion = '1.0.0',
  String? checksum,
  FingerprintStatus status = FingerprintStatus.generated,
}) {
  final now = DateTime.utc(2026, 11, 28);
  final artifactBytes = id == 'fp-existing' ? [4, 5, 6] : [2];
  return Fingerprint(
    id: id,
    mediaFileId: mediaId,
    mediaType: MediaType.audio,
    algorithmKey: 'studio.audio.chromaprint-like',
    algorithmVersion: algorithmVersion,
    fingerprintFormat: 'binary-v1',
    dataFilePath: path,
    checksumSha256: checksum ?? sha256.convert(artifactBytes).toString(),
    sampleRate: 11025,
    channels: 1,
    durationMs: 30000,
    frameCount: 420,
    status: status,
    createdAt: now,
    updatedAt: now,
  );
}
