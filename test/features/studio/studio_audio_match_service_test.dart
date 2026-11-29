import 'package:flutter_test/flutter_test.dart';
import 'package:my_finance/modules/studio/application/services/studio_audio_match_service.dart';
import 'package:my_finance/modules/studio/application/services/studio_media_library_service.dart';
import 'package:my_finance/modules/studio/domain/entities/studio_media_file.dart';
import 'package:my_finance/modules/studio/infrastructure/database/studio_database_schema.dart';
import 'package:my_finance/modules/studio/infrastructure/repositories/sqlite_studio_media_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database database;
  late StudioAudioMatchService service;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    database = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await StudioDatabaseSchema.create(database, StudioDatabaseSchema.version);
    service = StudioAudioMatchService(
      mediaLibrary: StudioMediaLibraryService(
        repository: SqliteStudioMediaRepository(database),
      ),
    );
  });

  tearDown(() async => database.close());

  test('includes video sources so embedded audio tracks can be identified', () async {
    final now = DateTime.utc(2026, 11, 29);
    await service.mediaLibrary.register(StudioMediaFile(
      id: 'video-with-audio',
      mediaType: StudioMediaType.video,
      originalName: 'recording.mp4',
      storagePath: '/studio/video/recording.mp4',
      mimeType: 'video/mp4',
      fileExtension: 'mp4',
      fileSizeBytes: 1024,
      importStatus: StudioMediaImportStatus.imported,
      createdAt: now,
      updatedAt: now,
    ));

    final files = await service.audioFiles();
    expect(files.map((item) => item.id), contains('video-with-audio'));
    expect(files.single.mediaType, StudioMediaType.video);
  });

  test('loads more than 100 audio files across pages without truncation', () async {
    final now = DateTime.utc(2026, 11, 28);
    for (var i = 0; i < 101; i++) {
      await service.mediaLibrary.register(StudioMediaFile(
        id: 'audio-${i.toString().padLeft(3, '0')}',
        mediaType: StudioMediaType.audio,
        originalName: 'track-$i.mp3',
        storagePath: '/studio/audio/track-$i.mp3',
        mimeType: 'audio/mpeg',
        fileExtension: 'mp3',
        fileSizeBytes: 100,
        importStatus: StudioMediaImportStatus.imported,
        createdAt: now,
        updatedAt: now,
      ));
    }

    final files = await service.audioFiles();

    expect(files, hasLength(101));
    expect(files.map((item) => item.id).toSet(), hasLength(101));
  });
}
