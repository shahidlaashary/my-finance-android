import 'package:flutter_test/flutter_test.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_reference_cleanup_service.dart';
import 'package:my_finance/modules/space/ai_music/infrastructure/database/ai_music_database_schema.dart';
import 'package:my_finance/modules/space/catalog/services/catalog_database_schema.dart';
import 'package:my_finance/modules/space/content_id/domain/entities/media_file.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/database/database_schema.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/repositories/sqlite_media_repository.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/repositories/sqlite_fingerprint_repository.dart';
import 'package:my_finance/modules/space/content_id/domain/entities/fingerprint.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/storage/storage_manager.dart';
import 'dart:io';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database database;
  late Database mySpaceDatabase;
  late Database aiMusicDatabase;
  late MediaLibraryService service;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    database = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await DatabaseSchema.create(database, DatabaseSchema.version);
    mySpaceDatabase = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await mySpaceDatabase.execute('PRAGMA foreign_keys = ON');
    await CatalogDatabaseSchema.ensure(mySpaceDatabase);
    aiMusicDatabase = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await AiMusicDatabaseSchema.create(aiMusicDatabase, AiMusicDatabaseSchema.version);
    service = MediaLibraryService(
      repository: SqliteMediaRepository(database),
      database: database,
      referenceCleanupService: MediaReferenceCleanupService(
        mySpaceDatabaseProvider: () async => mySpaceDatabase,
        aiMusicDatabaseProvider: () async => aiMusicDatabase,
      ),
    );
  });

  tearDown(() async {
    await aiMusicDatabase.close();
    await mySpaceDatabase.close();
    await database.close();
  });

  MediaFile media({
    String id = 'media-1',
    MediaType type = MediaType.audio,
    String name = 'sample-track.wav',
    String? storagePath,
    MediaImportStatus status = MediaImportStatus.imported,
    bool isSharedSource = false,
  }) {
    final now = DateTime.utc(2026, 11, 28);
    return MediaFile(
      id: id,
      mediaType: type,
      originalName: name,
      storagePath: storagePath ?? '/studio/media/$id',
      mimeType: type == MediaType.audio ? 'audio/wav' : 'video/mp4',
      fileExtension: type == MediaType.audio ? 'wav' : 'mp4',
      fileSizeBytes: 1024,
      durationMs: 12000,
      checksumSha256: 'checksum-$id',
      isSharedSource: isSharedSource,
      importStatus: status,
      createdAt: now,
      updatedAt: now,
    );
  }

  test('registers and retrieves media metadata', () async {
    await service.register(media());

    final stored = await service.getById('media-1');

    expect(stored, isNotNull);
    expect(stored!.originalName, 'sample-track.wav');
    expect(stored.mediaType, MediaType.audio);
    expect(stored.fileSizeBytes, 1024);
  });

  test('browses by media type and filename search', () async {
    await service.register(media());
    await service.register(
      media(
        id: 'media-2',
        type: MediaType.video,
        name: 'sample-video.mp4',
      ),
    );

    final audio = await service.browse(mediaType: MediaType.audio);
    final matchingName = await service.browse(search: 'video');

    expect(audio.map((item) => item.id), ['media-1']);
    expect(matchingName.map((item) => item.id), ['media-2']);
  });

  test('updates import status and removes only the catalog record', () async {
    await service.register(media());

    await service.markImportStatus(
      'media-1',
      MediaImportStatus.missing,
    );
    expect(
      (await service.getById('media-1'))!.importStatus,
      MediaImportStatus.missing,
    );

    await service.removeRecord('media-1');
    expect(await service.getById('media-1'), isNull);
  });

  test('deleting managed media removes its fingerprint, indexes and queue history', () async {
    final root = await Directory.systemTemp.createTemp('studio_media_delete_');
    final storage = StorageManager(rootDirectory: root);
    final source = await storage.allocateMediaFile(
      id: 'studio_recording_1',
      extension: '.wav',
      isVideo: false,
    );
    final artifact = await storage.allocateFingerprintFile(
      fingerprintId: 'fingerprint-1',
      extension: '.bin',
    );
    await source.create(recursive: true);
    await artifact.writeAsBytes([1, 2, 3, 4, 5, 6, 7, 8]);

    await service.register(media(
      id: 'studio_recording_1',
      name: 'studio_recording_1.wav',
      storagePath: source.path,
    ));
    final now = DateTime.utc(2026, 11, 28).toIso8601String();
    await mySpaceDatabase.insert('releases', {
      'id': 'release-1',
      'release_number': 1,
      'title': 'Linked Release',
      'release_type': 'single',
      'created_at': now,
      'updated_at': now,
    });
    await mySpaceDatabase.insert('release_tracks', {
      'id': 'release-track-1',
      'release_id': 'release-1',
      'title': 'Linked Track',
      'media_file_id': 'studio_recording_1',
      'created_at': now,
      'updated_at': now,
    });
    await aiMusicDatabase.insert('ai_music_projects', {
      'id': 'ai-project-1',
      'title': 'Linked AI Project',
      'prompt': 'Test',
      'lyrics': '',
      'genre': 'Pop',
      'language': 'English',
      'mood': 'Calm',
      'audio_path': source.path,
      'content_id_media_file_id': 'studio_recording_1',
      'created_at': now,
      'updated_at': now,
    });
    await database.insert('fingerprints', {
      'id': 'fingerprint-1',
      'media_file_id': 'studio_recording_1',
      'media_type': 'audio',
      'algorithm_key': 'audio-landmark',
      'algorithm_version': '1',
      'fingerprint_format': 'audio-landmark-v1',
      'data_file_path': artifact.path,
      'checksum_sha256': 'checksum',
      'source_checksum_sha256': 'checksum-studio_recording_1',
      'frame_count': 1,
      'status': 'failed',
      'created_at': now,
      'updated_at': now,
    });
    await database.insert('fingerprint_indexes', {
      'fingerprint_id': 'fingerprint-1',
      'algorithm_key': 'audio-landmark',
      'algorithm_version': '1',
      'frequency_bin': 42,
    });
    await database.insert('fingerprint_segments', {
      'fingerprint_id': 'fingerprint-1',
      'segment_index': 0,
      'start_ms': 0,
      'end_ms': 1000,
      'data_offset_bytes': 0,
      'data_length_bytes': 8,
    });
    await database.insert('processing_jobs', {
      'id': 'job-recording-1',
      'job_type': 'audio_fingerprint',
      'target_type': 'media',
      'target_id': 'studio_recording_1',
      'status': 'failed',
      'created_at': now,
      'updated_at': now,
    });

    await service.deleteManagedMedia(
      'studio_recording_1',
      storageManager: storage,
    );

    expect(await service.getById('studio_recording_1'), isNull);
    expect(await database.query('fingerprints'), isEmpty);
    expect(await database.query('fingerprint_indexes'), isEmpty);
    expect(await database.query('fingerprint_segments'), isEmpty);
    expect(await database.query('processing_jobs'), isEmpty);
    final linkedTrack = (await mySpaceDatabase.query('release_tracks')).single;
    expect(linkedTrack['media_file_id'], isNull);
    final linkedProject = (await aiMusicDatabase.query('ai_music_projects')).single;
    expect(linkedProject['content_id_media_file_id'], isNull);
    expect(linkedProject['audio_path'], isNull);
    expect(await artifact.exists(), isFalse);
    expect(await source.exists(), isFalse);
    await root.delete(recursive: true);
  });

  test('deleting a shared Studio source removes Content ID data but keeps original audio', () async {
    final root = await Directory.systemTemp.createTemp('studio_shared_delete_');
    final storage = StorageManager(rootDirectory: root);
    final source = await storage.allocateMediaFile(
      id: 'studio_recording_shared',
      extension: '.wav',
      isVideo: false,
    );
    await source.create(recursive: true);
    await source.writeAsBytes([1, 2, 3, 4]);
    await service.register(media(
      id: 'studio_shared_media',
      name: 'studio_recording_shared.wav',
      storagePath: source.path,
      isSharedSource: true,
    ));
    await service.deleteManagedMedia('studio_shared_media', storageManager: storage);
    expect(await service.getById('studio_shared_media'), isNull);
    expect(await source.exists(), isTrue);
    expect(await storage.calculateTotalBytes(), 4);
    await root.delete(recursive: true);
  });

  test('rejects invalid pagination', () async {
    await expectLater(
      service.browse(limit: 0),
      throwsArgumentError,
    );
    await expectLater(
      service.browse(offset: -1),
      throwsArgumentError,
    );
  });
}
