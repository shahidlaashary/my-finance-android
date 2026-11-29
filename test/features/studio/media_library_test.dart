import 'package:flutter_test/flutter_test.dart';
import 'package:my_finance/modules/studio/application/services/media_library_service.dart';
import 'package:my_finance/modules/studio/domain/entities/media_file.dart';
import 'package:my_finance/modules/studio/infrastructure/database/database_schema.dart';
import 'package:my_finance/modules/studio/infrastructure/repositories/sqlite_media_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database database;
  late MediaLibraryService service;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    database = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await DatabaseSchema.create(database, DatabaseSchema.version);
    service = MediaLibraryService(
      repository: SqliteMediaRepository(database),
    );
  });

  tearDown(() async {
    await database.close();
  });

  MediaFile media({
    String id = 'media-1',
    MediaType type = MediaType.audio,
    String name = 'sample-track.wav',
    MediaImportStatus status = MediaImportStatus.imported,
  }) {
    final now = DateTime.utc(2026, 11, 28);
    return MediaFile(
      id: id,
      mediaType: type,
      originalName: name,
      storagePath: '/studio/media/$id',
      mimeType: type == MediaType.audio ? 'audio/wav' : 'video/mp4',
      fileExtension: type == MediaType.audio ? 'wav' : 'mp4',
      fileSizeBytes: 1024,
      durationMs: 12000,
      checksumSha256: 'checksum-$id',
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

  test('filters generated Art Tracks separately from imported videos', () async {
    await service.register(media(
      id: 'imported-video',
      type: MediaType.video,
      name: 'source-video.mp4',
    ));
    await service.register(media(
      id: 'generated-art-track',
      type: MediaType.video,
      name: 'song_Art_Track.mp4',
      status: MediaImportStatus.generated,
    ));

    final generated = await service.browse(
      mediaType: MediaType.video,
      importStatus: MediaImportStatus.generated,
    );
    final imported = await service.browse(
      mediaType: MediaType.video,
      importStatus: MediaImportStatus.imported,
    );

    expect(generated.map((item) => item.id), ['generated-art-track']);
    expect(imported.map((item) => item.id), ['imported-video']);
  });

  test('updates import status and removes only the catalogue record', () async {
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
