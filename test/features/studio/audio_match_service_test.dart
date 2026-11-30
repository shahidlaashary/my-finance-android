import 'package:flutter_test/flutter_test.dart';
import 'package:my_finance/modules/studio/application/services/audio_match_service.dart';
import 'package:my_finance/modules/studio/application/services/media_library_service.dart';
import 'package:my_finance/modules/studio/application/services/processing_cancelled_exception.dart';
import 'package:my_finance/modules/studio/domain/entities/media_file.dart';
import 'package:my_finance/modules/studio/infrastructure/database/database_schema.dart';
import 'package:my_finance/modules/studio/infrastructure/repositories/sqlite_media_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database database;
  late AudioMatchService service;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    database = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await DatabaseSchema.create(database, DatabaseSchema.version);
    service = AudioMatchService(
      mediaLibrary: MediaLibraryService(
        repository: SqliteMediaRepository(database),
      ),
    );
  });

  tearDown(() async => database.close());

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
