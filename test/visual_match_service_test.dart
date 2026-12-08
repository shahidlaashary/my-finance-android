import 'package:flutter_test/flutter_test.dart';
import 'package:my_finance/modules/space/content_id/application/services/comparison_history_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/visual_match_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/processing_cancelled_exception.dart';
import 'package:my_finance/modules/space/content_id/domain/entities/media_file.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/database/database_schema.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/repositories/sqlite_media_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database database;
  late VisualMatchService service;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    database = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await DatabaseSchema.create(database, DatabaseSchema.version);
    service = VisualMatchService(
      mediaLibrary: MediaLibraryService(
        repository: SqliteMediaRepository(database),
      ),
      comparisonHistory: ComparisonHistoryService(
        databaseProvider: () async => database,
      ),
    );
  });

  tearDown(() async => database.close());

  MediaFile media({
    required String id,
    required String name,
    required MediaType type,
  }) {
    final now = DateTime.utc(2026, 11, 28);
    return MediaFile(
      id: id,
      mediaType: type,
      originalName: name,
      storagePath: '/studio/media/$id',
      mimeType: type == MediaType.video ? 'video/mp4' : 'audio/mpeg',
      fileExtension: type == MediaType.video ? 'mp4' : 'mp3',
      fileSizeBytes: 100,
      importStatus: MediaImportStatus.imported,
      createdAt: now,
      updatedAt: now,
    );
  }

  test('returns only video media, excluding audio records', () async {
    final library = service.mediaLibrary;
    await library.register(media(
      id: 'video-1',
      name: 'clip.mp4',
      type: MediaType.video,
    ));
    await library.register(media(
      id: 'audio-1',
      name: 'track.mp3',
      type: MediaType.audio,
    ));

    final videos = await service.videos();

    expect(videos.map((item) => item.id), ['video-1']);
    expect(videos.every((item) => item.mediaType == MediaType.video), isTrue);
  });

  test('returns video files in the media library ordering', () async {
    final library = service.mediaLibrary;
    await library.register(media(
      id: 'video-old',
      name: 'zeta.mp4',
      type: MediaType.video,
    ));
    await library.register(media(
      id: 'video-new',
      name: 'alpha.mp4',
      type: MediaType.video,
    ));

    final videos = await service.videos();

    expect(videos, hasLength(2));
    // Both records share the same timestamp, so the repository's stable
    // secondary ordering is ID ascending.
    expect(videos.map((item) => item.id), ['video-new', 'video-old']);
  });

  test('loads more than 500 videos across pages without truncation', () async {
    final library = service.mediaLibrary;
    for (var i = 0; i < 501; i++) {
      await library.register(media(
        id: 'video-${i.toString().padLeft(3, '0')}',
        name: 'clip-$i.mp4',
        type: MediaType.video,
      ));
    }

    final videos = await service.videos();

    expect(videos, hasLength(501));
    expect(videos.map((item) => item.id).toSet(), hasLength(501));
  });

  test('excludes failed videos from Visual Match choices', () async {
    final now = DateTime.utc(2026, 11, 28);
    await service.mediaLibrary.register(media(
      id: 'video-ready',
      name: 'ready.mp4',
      type: MediaType.video,
    ));
    await service.mediaLibrary.register(MediaFile(
      id: 'video-failed',
      mediaType: MediaType.video,
      originalName: 'failed.mp4',
      storagePath: '/studio/media/video-failed',
      mimeType: 'video/mp4',
      fileExtension: 'mp4',
      fileSizeBytes: 100,
      importStatus: MediaImportStatus.failed,
      createdAt: now,
      updatedAt: now,
    ));

    final videos = await service.videos();

    expect(videos.map((item) => item.id), ['video-ready']);
  });

  test('rejects scan IDs not present in the library', () async {
    expect(service.scanMatches('missing-video'), throwsArgumentError);
  });

  test('honors cancellation before starting a library scan', () async {
    await service.mediaLibrary.register(media(
      id: 'video-1',
      name: 'clip.mp4',
      type: MediaType.video,
    ));
    var cancelChecks = 0;
    await expectLater(
      service.scanMatches(
        'video-1',
        shouldCancel: () async {
          cancelChecks++;
          return true;
        },
      ),
      throwsA(isA<ProcessingCancelledException>()),
    );
    expect(cancelChecks, 1);
  });

  test('returns an empty list when no videos are registered', () async {
    expect(await service.videos(), isEmpty);
  });

  test('uses the injected catalogue-rights service for comparison history', () async {
    expect(await service.history(), isEmpty);
  });
}
