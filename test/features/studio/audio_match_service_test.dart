import 'package:flutter_test/flutter_test.dart';
import 'package:my_finance/modules/studio/application/services/audio_match_service.dart';
import 'package:my_finance/modules/studio/application/services/fingerprint_catalogue_service.dart';
import 'package:my_finance/modules/studio/application/services/media_library_service.dart';
import 'package:my_finance/modules/studio/application/services/processing_cancelled_exception.dart';
import 'package:my_finance/modules/studio/domain/entities/fingerprint.dart';
import 'package:my_finance/modules/studio/domain/entities/media_file.dart';
import 'package:my_finance/modules/studio/infrastructure/database/database_schema.dart';
import 'package:my_finance/modules/studio/infrastructure/repositories/sqlite_media_repository.dart';
import 'package:my_finance/modules/studio/infrastructure/repositories/sqlite_fingerprint_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database database;
  late AudioMatchService service;
  late MediaLibraryService mediaLibrary;
  late FingerprintCatalogueService catalogue;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    database = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await DatabaseSchema.create(database, DatabaseSchema.version);
    mediaLibrary = MediaLibraryService(
      repository: SqliteMediaRepository(database),
    );
    catalogue = FingerprintCatalogueService(
      repository: SqliteFingerprintRepository(database),
      mediaLibrary: mediaLibrary,
    );
    service = AudioMatchService(
      mediaLibrary: mediaLibrary,
      fingerprints: catalogue,
    );
  });

  tearDown(() async => database.close());

  test('persists and queries audio fingerprint landmark-bin postings', () async {
    final now = DateTime.utc(2026, 11, 30);
    await mediaLibrary.register(MediaFile(
      id: 'indexed-audio',
      mediaType: MediaType.audio,
      originalName: 'indexed.mp3',
      storagePath: '/studio/audio/indexed.mp3',
      mimeType: 'audio/mpeg',
      fileExtension: 'mp3',
      fileSizeBytes: 100,
      importStatus: MediaImportStatus.imported,
      createdAt: now,
      updatedAt: now,
    ));
    await mediaLibrary.register(MediaFile(
      id: 'audio-without-index',
      mediaType: MediaType.audio,
      originalName: 'pending.mp3',
      storagePath: '/studio/audio/pending.mp3',
      mimeType: 'audio/mpeg',
      fileExtension: 'mp3',
      fileSizeBytes: 100,
      importStatus: MediaImportStatus.imported,
      createdAt: now,
      updatedAt: now,
    ));
    await mediaLibrary.register(MediaFile(
      id: 'failed-audio-without-index',
      mediaType: MediaType.audio,
      originalName: 'failed.mp3',
      storagePath: '/studio/audio/failed.mp3',
      mimeType: 'audio/mpeg',
      fileExtension: 'mp3',
      fileSizeBytes: 100,
      importStatus: MediaImportStatus.failed,
      createdAt: now,
      updatedAt: now,
    ));
    final fingerprint = Fingerprint(
      id: 'fingerprint-indexed-audio',
      mediaFileId: 'indexed-audio',
      mediaType: MediaType.audio,
      algorithmKey: AudioMatchService.algorithmKey,
      algorithmVersion: AudioMatchService.algorithmVersion,
      fingerprintFormat: 'spectral-landmark-v1',
      dataFilePath: '/studio/fingerprints/indexed.bin',
      checksumSha256: 'unused-in-repository-unit-test',
      frameCount: 20,
      status: FingerprintStatus.generated,
      createdAt: now,
      updatedAt: now,
    );
    await catalogue.register(fingerprint);
    final repository = SqliteFingerprintRepository(database);
    await repository.replaceLandmarkBins(
      fingerprint.id,
      AudioMatchService.algorithmKey,
      AudioMatchService.algorithmVersion,
      {12, 24, 48},
    );

    expect(await repository.hasLandmarkIndex(fingerprint.id), isTrue);
    expect(
      await repository.findMediaIdsMissingLandmarkIndex(
        algorithmKey: AudioMatchService.algorithmKey,
        algorithmVersion: AudioMatchService.algorithmVersion,
        excludedMediaId: 'indexed-audio',
      ),
      ['audio-without-index'],
    );
    expect(
      await repository.findMediaIdsMissingLandmarkIndex(
        algorithmKey: AudioMatchService.algorithmKey,
        algorithmVersion: AudioMatchService.algorithmVersion,
        excludedMediaId: 'audio-without-index',
      ),
      isEmpty,
    );
    expect(
      await repository.findMediaIdsByLandmarkBins(
        algorithmKey: AudioMatchService.algorithmKey,
        algorithmVersion: AudioMatchService.algorithmVersion,
        bins: {12, 24, 48, 100},
      ),
      contains('indexed-audio'),
    );
    expect(
      await repository.findMediaIdsByLandmarkBins(
        algorithmKey: AudioMatchService.algorithmKey,
        algorithmVersion: AudioMatchService.algorithmVersion,
        bins: {24, 100},
      ),
      isEmpty,
    );
    expect(
      await repository.findMediaIdsByLandmarkBins(
        algorithmKey: AudioMatchService.algorithmKey,
        algorithmVersion: 'different-version',
        bins: {12, 24, 48},
      ),
      isEmpty,
    );

    await repository.updateStatus(fingerprint.id, FingerprintStatus.stale);
    expect(
      await repository.findMediaIdsByLandmarkBins(
        algorithmKey: AudioMatchService.algorithmKey,
        algorithmVersion: AudioMatchService.algorithmVersion,
        bins: {12, 24, 48},
      ),
      isEmpty,
    );
    await repository.updateStatus(fingerprint.id, FingerprintStatus.generated);
    await mediaLibrary.markImportStatus(
      'indexed-audio',
      MediaImportStatus.failed,
    );
    expect(
      await repository.findMediaIdsByLandmarkBins(
        algorithmKey: AudioMatchService.algorithmKey,
        algorithmVersion: AudioMatchService.algorithmVersion,
        bins: {12, 24, 48},
      ),
      isEmpty,
    );

    await repository.remove(fingerprint.id);
    expect(await repository.hasLandmarkIndex(fingerprint.id), isFalse);
  });

  test('honors cancellation before starting an audio library scan', () async {
    final now = DateTime.utc(2026, 11, 28);
    await service.mediaLibrary.register(MediaFile(
      id: 'audio-cancel',
      mediaType: MediaType.audio,
      originalName: 'cancel.mp3',
      storagePath: '/studio/audio/cancel.mp3',
      mimeType: 'audio/mpeg',
      fileExtension: 'mp3',
      fileSizeBytes: 100,
      importStatus: MediaImportStatus.imported,
      createdAt: now,
      updatedAt: now,
    ));
    var cancelChecks = 0;
    await expectLater(
      service.scanMatches('audio-cancel', shouldCancel: () async {
        cancelChecks++;
        return true;
      }),
      throwsA(isA<ProcessingCancelledException>()),
    );
    expect(cancelChecks, 1);
  });

  test('includes video sources so embedded audio tracks can be identified', () async {
    final now = DateTime.utc(2026, 11, 29);
    await service.mediaLibrary.register(MediaFile(
      id: 'video-with-audio',
      mediaType: MediaType.video,
      originalName: 'recording.mp4',
      storagePath: '/studio/video/recording.mp4',
      mimeType: 'video/mp4',
      fileExtension: 'mp4',
      fileSizeBytes: 1024,
      importStatus: MediaImportStatus.imported,
      createdAt: now,
      updatedAt: now,
    ));

    final files = await service.audioFiles();
    expect(files.map((item) => item.id), contains('video-with-audio'));
    expect(files.single.mediaType, MediaType.video);
  });

  test('excludes failed media from Content ID scan choices and totals', () async {
    final now = DateTime.utc(2026, 11, 28);
    await service.mediaLibrary.register(MediaFile(
      id: 'audio-ready',
      mediaType: MediaType.audio,
      originalName: 'ready.mp3',
      storagePath: '/studio/audio/ready.mp3',
      mimeType: 'audio/mpeg',
      fileExtension: 'mp3',
      fileSizeBytes: 100,
      importStatus: MediaImportStatus.imported,
      createdAt: now,
      updatedAt: now,
    ));
    await service.mediaLibrary.register(MediaFile(
      id: 'audio-failed',
      mediaType: MediaType.audio,
      originalName: 'failed.mp3',
      storagePath: '/studio/audio/failed.mp3',
      mimeType: 'audio/mpeg',
      fileExtension: 'mp3',
      fileSizeBytes: 100,
      importStatus: MediaImportStatus.failed,
      createdAt: now,
      updatedAt: now,
    ));

    final files = await service.audioFiles();

    expect(files.map((item) => item.id), ['audio-ready']);
    expect(
      await service.mediaLibrary.count(
        mediaType: MediaType.audio,
        importStatus: MediaImportStatus.imported,
      ),
      1,
    );
  });

  test('loads more than 100 audio files across pages without truncation', () async {
    final now = DateTime.utc(2026, 11, 28);
    for (var i = 0; i < 101; i++) {
      await service.mediaLibrary.register(MediaFile(
        id: 'audio-${i.toString().padLeft(3, '0')}',
        mediaType: MediaType.audio,
        originalName: 'track-$i.mp3',
        storagePath: '/studio/audio/track-$i.mp3',
        mimeType: 'audio/mpeg',
        fileExtension: 'mp3',
        fileSizeBytes: 100,
        importStatus: MediaImportStatus.imported,
        createdAt: now,
        updatedAt: now,
      ));
    }

    final files = await service.audioFiles();

    expect(files, hasLength(101));
    expect(files.map((item) => item.id).toSet(), hasLength(101));
  });
}
