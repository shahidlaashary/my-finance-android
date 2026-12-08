import 'package:sqflite/sqflite.dart';

import 'package:my_finance/modules/space/services/my_space_service.dart';
import 'id3_metadata_reader.dart';

/// Persists technical audio tags separately from the media-file record.
class MediaMetadataService {
  MediaMetadataService({Database? database}) : _database = database;

  final Database? _database;

  Future<Database> get _db async =>
      _database ?? await MySpaceService.instance.database;

  Future<void> saveAudioTags(String mediaFileId, AudioMetadata metadata,
      {String source = 'id3'}) async {
    final db = await _db;
    await db.insert(
      'media_metadata',
      {
        'media_file_id': mediaFileId,
        'title': metadata.title,
        'artist': metadata.artist,
        'album': metadata.album,
        'track': metadata.track,
        'year': metadata.year,
        'genre': metadata.genre,
        'metadata_source': source,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<Map<String, Object?>?> getForMedia(String mediaFileId) async {
    final rows = await (await _db).query(
      'media_metadata',
      where: 'media_file_id = ?',
      whereArgs: [mediaFileId],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }
}
