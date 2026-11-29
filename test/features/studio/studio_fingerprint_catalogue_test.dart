import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_finance/modules/studio/application/services/studio_fingerprint_catalogue_service.dart';
import 'package:my_finance/modules/studio/application/services/studio_media_library_service.dart';
import 'package:my_finance/modules/studio/domain/entities/studio_fingerprint.dart';
import 'package:my_finance/modules/studio/domain/entities/studio_media_file.dart';
import 'package:my_finance/modules/studio/infrastructure/database/studio_database_schema.dart';
import 'package:my_finance/modules/studio/infrastructure/repositories/sqlite_studio_fingerprint_repository.dart';
import 'package:my_finance/modules/studio/infrastructure/repositories/sqlite_studio_media_repository.dart';
import 'package:my_finance/modules/studio/infrastructure/storage/studio_storage_manager.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database database;
  late StudioMediaLibraryService mediaLibrary;
  late StudioFingerprintCatalogueService fingerprints;
  late Directory temporaryRoot;
  late StudioStorageManager storage;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    database = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    temporaryRoot = await Directory.systemTemp.createTemp('studio-fingerprint-catalogue-');
    storage = StudioStorageManager(rootDirectory: temporaryRoot);
    // Match StudioDatabaseManager.onConfigure so SQLite enforces ON DELETE CASCADE.
    await database.execute('PRAGMA foreign_keys = ON');
    await StudioDatabaseSchema.create(database, StudioDatabaseSchema.version);
    mediaLibrary = StudioMediaLibraryService(
      repository: SqliteStudioMediaRepository(database),
    );
    fingerprints = StudioFingerprintCatalogueService(
      repository: SqliteStudioFingerprintRepository(database),
      mediaLibrary: mediaLibrary,
    );
    await mediaLibrary.register(_media());
  });

  tearDown(() async {
    await database.close();
    await temporaryRoot.delete(recursive: true);
  });

  test('registers and retrieves a fingerprint artifact', () async {
    await fingerprints.register(_fingerprint());

    final stored = await fingerprints.getById('fp-audio-1');

    expect(stored, isNotNull);
    expect(stored!.mediaFileId, 'media-audio-1');
    expect(stored.algorithmKey, 'studio.audio.chromaprint-like');
    expect(stored.frameCount, 420);
  });


  test('reads fingerprint artifact only when managed path and checksum are valid', () async {
    final directory = await storage.directoryFor('fingerprints');
    final file = File('${directory.path}/valid.bin');
    final bytes = [1, 2, 3, 4, 5];
    await file.writeAsBytes(bytes);
    final fingerprint = _fingerprint(
      dataFilePath: file.path,
      checksum: sha256.convert(bytes).toString(),
    );
    await fingerprints.register(fingerprint);

    expect(
      await fingerprints.readVerifiedArtifact(fingerprint, storageManager: storage),
      bytes,
    );
  });

  test('rejects a fingerprint artifact whose bytes no longer match checksum', () async {
    final directory = await storage.directoryFor('fingerprints');
    final file = File('${directory.path}/corrupt.bin');
    await file.writeAsBytes([1, 2, 3]);
    final fingerprint = _fingerprint(
      id: 'fp-corrupt',
      dataFilePath: file.path,
      checksum: sha256.convert([9, 9, 9]).toString(),
    );
    await fingerprints.register(fingerprint);

    await expectLater(
      fingerprints.readVerifiedArtifact(fingerprint, storageManager: storage),
      throwsA(isA<StateError>()),
    );
  });

  test('rejects missing artifacts and artifacts outside Studio storage', () async {
    final missing = _fingerprint(
      id: 'fp-missing',
      dataFilePath: '${temporaryRoot.path}/studio/fingerprints/missing.bin',
    );
    await fingerprints.register(missing);
    await expectLater(
      fingerprints.readVerifiedArtifact(missing, storageManager: storage),
      throwsA(isA<FileSystemException>()),
    );
    await fingerprints.remove(missing.id);

    final outside = _fingerprint(
      id: 'fp-outside',
      dataFilePath: '${temporaryRoot.path}/outside.bin',
    );
    await fingerprints.register(outside);
    await expectLater(
      fingerprints.readVerifiedArtifact(outside, storageManager: storage),
      throwsA(isA<StateError>()),
    );
  });

  test('discards invalid fingerprint metadata and removes only managed artifact', () async {
    final directory = await storage.directoryFor('fingerprints');
    final managed = File('${directory.path}/discard.bin');
    await managed.writeAsBytes([1, 2, 3]);
    final fingerprint = _fingerprint(
      id: 'fp-discard',
      dataFilePath: managed.path,
      checksum: sha256.convert([3, 2, 1]).toString(),
    );
    await fingerprints.register(fingerprint);
    await fingerprints.discardInvalidArtifact(fingerprint, storageManager: storage);

    expect(await fingerprints.getById(fingerprint.id), isNull);
    expect(await managed.exists(), isFalse);

    final outsideFile = File('${temporaryRoot.path}/keep.bin');
    await outsideFile.writeAsBytes([4, 5, 6]);
    final outside = _fingerprint(
      id: 'fp-outside-discard',
      dataFilePath: outsideFile.path,
    );
    await fingerprints.register(outside);
    await fingerprints.discardInvalidArtifact(outside, storageManager: storage);

    expect(await outsideFile.exists(), isTrue);
  });

  test('prevents duplicate algorithm versions for one media file', () async {
    await fingerprints.register(_fingerprint());

    await expectLater(
      fingerprints.register(_fingerprint(id: 'fp-audio-duplicate')),
      throwsA(isA<DatabaseException>()),
    );
  });

  test('stores ordered segment metadata and replaces it atomically', () async {
    await fingerprints.register(_fingerprint());
    final segments = [
      _segment(index: 0, start: 0, end: 10000, offset: 0),
      _segment(index: 1, start: 10000, end: 20000, offset: 512),
    ];

    await fingerprints.replaceSegments('fp-audio-1', segments);
    final stored = await fingerprints.getSegments('fp-audio-1');

    expect(stored, hasLength(2));
    expect(stored.map((item) => item.segmentIndex), [0, 1]);
    expect(stored.last.dataOffsetBytes, 512);
  });

  test('rejects unsorted or invalid segment metadata', () async {
    await fingerprints.register(_fingerprint());

    await expectLater(
      fingerprints.replaceSegments('fp-audio-1', [
        _segment(index: 0, start: 10000, end: 20000, offset: 0),
        _segment(index: 1, start: 0, end: 10000, offset: 512),
      ]),
      throwsArgumentError,
    );
  });

  test('requires the fingerprint media type to match its source', () async {
    await expectLater(
      fingerprints.register(_fingerprint(mediaType: StudioMediaType.video)),
      throwsArgumentError,
    );
  });

  test('removes a fingerprint and cascades its segment records', () async {
    await fingerprints.register(_fingerprint());
    await fingerprints.replaceSegments('fp-audio-1', [
      _segment(index: 0, start: 0, end: 10000, offset: 0),
    ]);

    await fingerprints.remove('fp-audio-1');

    expect(await fingerprints.getById('fp-audio-1'), isNull);
    expect(await fingerprints.getSegments('fp-audio-1'), isEmpty);
  });

  test('updates fingerprint processing status', () async {
    await fingerprints.register(_fingerprint());
    await fingerprints.updateStatus('fp-audio-1', StudioFingerprintStatus.indexed);

    expect(
      (await fingerprints.getById('fp-audio-1'))!.status,
      StudioFingerprintStatus.indexed,
    );
  });
}

StudioMediaFile _media() {
  final now = DateTime.utc(2026, 11, 28);
  return StudioMediaFile(
    id: 'media-audio-1',
    mediaType: StudioMediaType.audio,
    originalName: 'reference.wav',
    storagePath: '/studio/audio/reference.wav',
    mimeType: 'audio/wav',
    fileExtension: 'wav',
    fileSizeBytes: 4096,
    durationMs: 30000,
    checksumSha256: 'source-checksum',
    importStatus: StudioMediaImportStatus.imported,
    createdAt: now,
    updatedAt: now,
  );
}

StudioFingerprint _fingerprint({
  String id = 'fp-audio-1',
  StudioMediaType mediaType = StudioMediaType.audio,
  String? dataFilePath,
  String? checksum,
}) {
  final now = DateTime.utc(2026, 11, 28);
  return StudioFingerprint(
    id: id,
    mediaFileId: 'media-audio-1',
    mediaType: mediaType,
    algorithmKey: 'studio.audio.chromaprint-like',
    algorithmVersion: '1.0.0',
    fingerprintFormat: 'binary-v1',
    dataFilePath: dataFilePath ?? '/studio/fingerprints/$id.bin',
    checksumSha256: checksum ?? 'fingerprint-checksum',
    sampleRate: mediaType == StudioMediaType.audio ? 11025 : null,
    channels: mediaType == StudioMediaType.audio ? 1 : null,
    durationMs: 30000,
    frameCount: 420,
    status: StudioFingerprintStatus.generated,
    createdAt: now,
    updatedAt: now,
  );
}

StudioFingerprintSegment _segment({
  required int index,
  required int start,
  required int end,
  required int offset,
}) {
  return StudioFingerprintSegment(
    fingerprintId: 'fp-audio-1',
    segmentIndex: index,
    startMs: start,
    endMs: end,
    dataOffsetBytes: offset,
    dataLengthBytes: 512,
    signatureHash: 'segment-$index',
  );
}
