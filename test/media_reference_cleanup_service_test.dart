import 'package:flutter_test/flutter_test.dart';
import 'package:my_finance/modules/space/catalog/services/catalog_database_schema.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_reference_cleanup_service.dart';
import 'package:my_finance/modules/studio/infrastructure/database/ai_music_database_schema.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database spaceDb;
  late Database aiMusicDb;
  late MediaReferenceCleanupService cleanup;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    spaceDb = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    aiMusicDb = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await CatalogDatabaseSchema.ensure(spaceDb);
    await AiMusicDatabaseSchema.create(aiMusicDb, AiMusicDatabaseSchema.version);

    await spaceDb.insert('releases', {
      'id': 'release-1',
      'release_number': 1,
      'title': 'Test Release',
      'release_type': 'single',
      'created_at': '2026-01-01',
      'updated_at': '2026-01-01',
    });
    await spaceDb.insert('release_tracks', {
      'id': 'track-match',
      'release_id': 'release-1',
      'track_number': 1,
      'title': 'Matched Track',
      'media_file_id': 'studio-media-1',
      'created_at': '2026-01-01',
      'updated_at': '2026-01-01',
    });
    await spaceDb.insert('release_tracks', {
      'id': 'track-other',
      'release_id': 'release-1',
      'track_number': 2,
      'title': 'Other Track',
      'media_file_id': 'studio-media-2',
      'created_at': '2026-01-01',
      'updated_at': '2026-01-01',
    });

    await aiMusicDb.insert('ai_music_projects', {
      'id': 'project-match',
      'title': 'Matched Project',
      'genre': 'folk',
      'language': 'Saraiki',
      'mood': 'warm',
      'audio_path': '/audio/matched.wav',
      'content_id_media_file_id': 'studio-media-1',
      'created_at': '2026-01-01',
      'updated_at': '2026-01-01',
    });
    await aiMusicDb.insert('ai_music_projects', {
      'id': 'project-other',
      'title': 'Other Project',
      'genre': 'folk',
      'language': 'Saraiki',
      'mood': 'warm',
      'audio_path': '/audio/other.wav',
      'content_id_media_file_id': 'studio-media-2',
      'created_at': '2026-01-01',
      'updated_at': '2026-01-01',
    });

    cleanup = MediaReferenceCleanupService(
      mySpaceDatabaseProvider: () async => spaceDb,
      aiMusicDatabaseProvider: () async => aiMusicDb,
    );
  });

  tearDown(() async {
    await spaceDb.close();
    await aiMusicDb.close();
  });

  test('detaches only matching Catalog and AI Music references', () async {
    await cleanup.detachMediaFile('studio-media-1');

    final tracks = await spaceDb.query('release_tracks', orderBy: 'id');
    expect(tracks.firstWhere((row) => row['id'] == 'track-match')['media_file_id'], isNull);
    expect(tracks.firstWhere((row) => row['id'] == 'track-other')['media_file_id'], 'studio-media-2');

    final projects = await aiMusicDb.query('ai_music_projects', orderBy: 'id');
    final matched = projects.firstWhere((row) => row['id'] == 'project-match');
    expect(matched['content_id_media_file_id'], isNull);
    expect(matched['audio_path'], isNull);
    final other = projects.firstWhere((row) => row['id'] == 'project-other');
    expect(other['content_id_media_file_id'], 'studio-media-2');
    expect(other['audio_path'], '/audio/other.wav');
  });

  test('rejects an empty media ID without touching either database', () async {
    await expectLater(cleanup.detachMediaFile('  '), throwsArgumentError);
    expect((await spaceDb.query('release_tracks')).every((row) => row['media_file_id'] != null), isTrue);
    expect((await aiMusicDb.query('ai_music_projects')).every((row) => row['content_id_media_file_id'] != null), isTrue);
  });

  test('does not begin AI Music cleanup when My Space is unavailable', () async {
    final failingCleanup = MediaReferenceCleanupService(
      mySpaceDatabaseProvider: () async => throw StateError('My Space unavailable'),
      aiMusicDatabaseProvider: () async => aiMusicDb,
    );

    await expectLater(failingCleanup.detachMediaFile('studio-media-1'), throwsStateError);
    final projects = await aiMusicDb.query('ai_music_projects');
    expect(projects.firstWhere((row) => row['id'] == 'project-match')['content_id_media_file_id'], 'studio-media-1');
  });
}
