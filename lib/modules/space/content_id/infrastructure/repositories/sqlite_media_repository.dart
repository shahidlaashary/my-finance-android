import 'package:sqflite/sqflite.dart';

import '../../domain/entities/media_file.dart';
import '../../domain/repositories/media_repository.dart';

/// SQLite adapter for Content ID media-library records and their search queries.
class SqliteMediaRepository implements MediaRepository {
  const SqliteMediaRepository(this._database);

  final Database _database;

  @override
  Future<void> register(MediaFile mediaFile) async {
    await _database.insert(
      'media_files',
      mediaFile.toMap(),
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
  }

  @override
  Future<MediaFile?> getById(String id) async {
    final rows = await _database.query(
      'media_files',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return MediaFile.fromMap(rows.first);
  }

  @override
  Future<int> count({
    MediaType? mediaType,
    MediaImportStatus? importStatus,
    String? search,
  }) async {
    final conditions = <String>[];
    final arguments = <Object?>[];
    if (mediaType != null) {
      conditions.add('media_type = ?');
      arguments.add(mediaType.name);
    }
    if (importStatus != null) {
      conditions.add('import_status = ?');
      arguments.add(importStatus.name);
    }
    final normalizedSearch = search?.trim();
    if (normalizedSearch != null && normalizedSearch.isNotEmpty) {
      conditions.add('(original_name LIKE ? OR storage_path LIKE ?)');
      final pattern = '%$normalizedSearch%';
      arguments..add(pattern)..add(pattern);
    }
    final where = conditions.isEmpty ? '' : ' WHERE ${conditions.join(' AND ')}';
    final rows = await _database.rawQuery(
      'SELECT COUNT(*) AS total FROM media_files$where',
      arguments.isEmpty ? null : arguments,
    );
    return (rows.first['total'] as num).toInt();
  }

  @override
  Future<List<MediaFile>> getAll({
    MediaType? mediaType,
    MediaImportStatus? importStatus,
    String? search,
    int limit = 50,
    int offset = 0,
  }) async {
    if (limit < 1 || offset < 0) {
      throw ArgumentError('limit must be positive and offset cannot be negative.');
    }

    final conditions = <String>[];
    final arguments = <Object?>[];

    if (mediaType != null) {
      conditions.add('media_type = ?');
      arguments.add(mediaType.name);
    }

    if (importStatus != null) {
      conditions.add('import_status = ?');
      arguments.add(importStatus.name);
    }

    final normalizedSearch = search?.trim();
    if (normalizedSearch != null && normalizedSearch.isNotEmpty) {
      conditions.add('(original_name LIKE ? OR storage_path LIKE ?)');
      final pattern = '%$normalizedSearch%';
      arguments
        ..add(pattern)
        ..add(pattern);
    }

    final rows = await _database.query(
      'media_files',
      where: conditions.isEmpty ? null : conditions.join(' AND '),
      whereArgs: arguments.isEmpty ? null : arguments,
      orderBy: 'created_at DESC, id ASC',
      limit: limit,
      offset: offset,
    );

    return rows.map(MediaFile.fromMap).toList(growable: false);
  }

  @override
  Future<void> updateImportStatus(
    String id,
    MediaImportStatus status,
  ) async {
    final changed = await _database.update(
      'media_files',
      {
        'import_status': status.name,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    if (changed == 0) {
      throw StateError('Content ID media file not found: $id');
    }
  }

  @override
  Future<void> removeRecord(String id) async {
    await _database.delete(
      'media_files',
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
