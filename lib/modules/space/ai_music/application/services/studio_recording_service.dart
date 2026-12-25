import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'package:my_finance/modules/space/content_id/infrastructure/storage/storage_manager.dart';
import '../../infrastructure/database/ai_music_database_manager.dart';

/// Metadata for an audio recording stored in the AI Music media directory.
/// The optional Content ID media ID links the same recording to fingerprint workflows.
class StudioRecording {
  const StudioRecording({
    required this.id,
    required this.originalName,
    required this.storagePath,
    required this.fileSizeBytes,
    required this.createdAt,
    required this.updatedAt,
    this.durationMs,
    this.checksumSha256,
    this.contentIdMediaFileId,
  });

  final String id;
  final String originalName;
  final String storagePath;
  final int fileSizeBytes;
  final int? durationMs;
  final String? checksumSha256;
  final String? contentIdMediaFileId;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory StudioRecording.fromMap(Map<String, Object?> map) {
    return StudioRecording(
      id: map['id'] as String,
      originalName: map['original_name'] as String,
      storagePath: map['storage_path'] as String,
      fileSizeBytes: (map['file_size_bytes'] as num).toInt(),
      durationMs: (map['duration_ms'] as num?)?.toInt(),
      checksumSha256: map['checksum_sha256'] as String?,
      contentIdMediaFileId: map['content_id_media_file_id'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
    );
  }
}

/// Owns Studio recordings in Studio's independent database.
/// Persists recorded audio files and their metadata in the AI Music library.
/// Recording bytes stay in managed storage; SQLite stores paths, checksums and links.
class StudioRecordingService {
  StudioRecordingService({
    Database? database,
    StorageManager? storageManager,
  })  : _providedDatabase = database,
        _storageManager = storageManager ?? StorageManager();

  final Database? _providedDatabase;
  final StorageManager _storageManager;

  Future<Database> get _database async =>
      _providedDatabase ?? AiMusicDatabaseManager.instance.initialize();

  Future<StudioRecording> saveRecording({
    required String sourcePath,
    required int durationMs,
  }) async {
    final source = File(sourcePath);
    if (!await source.exists()) {
      throw FileSystemException('Recording file was not found.', sourcePath);
    }
    final bytes = await source.length();
    if (bytes <= 0) throw FileSystemException('Empty recordings cannot be saved.', sourcePath);
    if (durationMs < 0) throw ArgumentError.value(durationMs, 'durationMs');

    final id = p.basenameWithoutExtension(sourcePath);
    if (!id.startsWith('studio_recording_') ||
        !RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(id)) {
      throw ArgumentError('A valid Studio recording file name is required.');
    }
    final now = DateTime.now().toUtc();
    final checksum = await sha256.bind(source.openRead()).first;
    final row = <String, Object?>{
      'id': id,
      'original_name': p.basename(sourcePath),
      'storage_path': source.absolute.path,
      'file_size_bytes': bytes,
      'duration_ms': durationMs,
      'checksum_sha256': checksum.toString(),
      'content_id_media_file_id': null,
      'created_at': now.toIso8601String(),
      'updated_at': now.toIso8601String(),
    };
    await (await _database).insert(
      'recordings',
      row,
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
    return StudioRecording.fromMap(row);
  }

  Future<int> count() async {
    final rows = await (await _database).rawQuery(
      'SELECT COUNT(*) AS total FROM recordings',
    );
    return (rows.first['total'] as num).toInt();
  }

  Future<List<StudioRecording>> browse({
    int limit = 50,
    int offset = 0,
  }) async {
    if (limit < 1 || offset < 0) {
      throw ArgumentError('limit must be positive and offset cannot be negative.');
    }
    final rows = await (await _database).query(
      'recordings',
      orderBy: 'created_at DESC, id ASC',
      limit: limit,
      offset: offset,
    );
    return rows.map(StudioRecording.fromMap).toList(growable: false);
  }

  Future<void> markSentToContentId(String recordingId, String mediaFileId) async {
    final changed = await (await _database).update(
      'recordings',
      {
        'content_id_media_file_id': mediaFileId,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ? AND content_id_media_file_id IS NULL',
      whereArgs: [recordingId],
    );
    if (changed == 0) {
      throw StateError('Studio recording was not found or is already registered in Content ID.');
    }
  }

  Future<void> delete(String id) async {
    final db = await _database;
    final rows = await db.query(
      'recordings',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) throw StateError('Studio recording not found.');
    if (rows.single['content_id_media_file_id'] != null) {
      throw StateError('Remove this recording from Content ID before deleting it from Studio.');
    }
    await _storageManager.deleteManagedFile(rows.single['storage_path'] as String);
    await db.delete('recordings', where: 'id = ?', whereArgs: [id]);
  }
}
