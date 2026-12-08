import 'package:sqflite/sqflite.dart';

import 'package:my_finance/modules/space/services/my_space_service.dart';
import 'package:my_finance/modules/studio/infrastructure/database/ai_music_database_manager.dart';

/// Clears foreign-key-like media references owned by databases other than
/// Content ID. SQLite cannot enforce these relationships across database files.
class MediaReferenceCleanupService {
  MediaReferenceCleanupService({
    Future<Database> Function()? mySpaceDatabaseProvider,
    Future<Database> Function()? aiMusicDatabaseProvider,
  })  : _mySpaceDatabaseProvider =
            mySpaceDatabaseProvider ?? (() async => MySpaceService.instance.database),
        _aiMusicDatabaseProvider = aiMusicDatabaseProvider ??
            (() async => AiMusicDatabaseManager.instance.initialize());

  final Future<Database> Function() _mySpaceDatabaseProvider;
  final Future<Database> Function() _aiMusicDatabaseProvider;

  /// Detaches a deleted Content ID media ID while retaining its owning records.
  ///
  /// These updates run in their respective database transactions. The
  /// databases are independent, so they cannot share one atomic transaction.
  Future<void> detachMediaFile(String mediaFileId) async {
    if (mediaFileId.trim().isEmpty) {
      throw ArgumentError('Media file ID is required.');
    }

    final mySpaceDatabase = await _mySpaceDatabaseProvider();
    await mySpaceDatabase.transaction((txn) async {
      await txn.update(
        'release_tracks',
        {'media_file_id': null},
        where: 'media_file_id = ?',
        whereArgs: [mediaFileId],
      );
    });

    final aiMusicDatabase = await _aiMusicDatabaseProvider();
    await aiMusicDatabase.transaction((txn) async {
      await txn.update(
        'ai_music_projects',
        {
          'content_id_media_file_id': null,
          'audio_path': null,
        },
        where: 'content_id_media_file_id = ?',
        whereArgs: [mediaFileId],
      );
    });
  }
}
