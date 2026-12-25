import 'package:sqflite/sqflite.dart';

import '../../domain/entities/fingerprint.dart';
import '../../domain/entities/media_file.dart';
import '../../domain/repositories/fingerprint_repository.dart';

/// SQLite adapter for the versioned fingerprint persistence contract.
class SqliteFingerprintRepository
    implements FingerprintRepository {
  const SqliteFingerprintRepository(this._database);

  final Database _database;

  @override
  Future<void> register(Fingerprint fingerprint) async {
    await _database.insert(
      'fingerprints',
      fingerprint.toMap(),
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
  }

  @override
  Future<Fingerprint?> getById(String id) async {
    final rows = await _database.query(
      'fingerprints',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : Fingerprint.fromMap(rows.first);
  }

  @override
  Future<List<Fingerprint>> getAll({
    MediaType? mediaType,
    int limit = 500,
    int offset = 0,
  }) async {
    if (limit < 1 || offset < 0) {
      throw ArgumentError('limit must be positive and offset cannot be negative.');
    }
    final rows = await _database.query(
      'fingerprints',
      where: mediaType == null ? null : 'media_type = ?',
      whereArgs: mediaType == null ? null : [mediaType.name],
      orderBy: 'created_at DESC, id ASC',
      limit: limit,
      offset: offset,
    );
    return rows.map(Fingerprint.fromMap).toList(growable: false);
  }

  @override
  Future<Fingerprint?> getForMedia({
    required String mediaFileId,
    required String algorithmKey,
    required String algorithmVersion,
  }) async {
    final rows = await _database.query(
      'fingerprints',
      where: 'media_file_id = ? AND algorithm_key = ? AND algorithm_version = ?',
      whereArgs: [mediaFileId, algorithmKey, algorithmVersion],
      limit: 1,
    );
    return rows.isEmpty ? null : Fingerprint.fromMap(rows.first);
  }

  @override
  Future<List<Fingerprint>> getForMediaFile(String mediaFileId) async {
    final rows = await _database.query(
      'fingerprints',
      where: 'media_file_id = ?',
      whereArgs: [mediaFileId],
      orderBy: 'created_at DESC, id ASC',
    );
    return rows.map(Fingerprint.fromMap).toList(growable: false);
  }

  @override
  Future<void> replaceSegments(
    String fingerprintId,
    List<FingerprintSegment> segments,
  ) async {
    await _database.transaction((txn) async {
      final parent = await txn.query(
        'fingerprints',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [fingerprintId],
        limit: 1,
      );
      if (parent.isEmpty) {
        throw StateError('Content ID fingerprint not found: $fingerprintId');
      }

      await txn.delete(
        'fingerprint_segments',
        where: 'fingerprint_id = ?',
        whereArgs: [fingerprintId],
      );
      for (final segment in segments) {
        if (segment.fingerprintId != fingerprintId) {
          throw ArgumentError('All segments must belong to $fingerprintId.');
        }
        await txn.insert(
          'fingerprint_segments',
          segment.toMap(),
          conflictAlgorithm: ConflictAlgorithm.abort,
        );
      }
    });
  }

  @override
  Future<bool> hasLandmarkIndex(String fingerprintId) async {
    final rows = await _database.query(
      'fingerprint_indexes',
      columns: ['frequency_bin'],
      where: 'fingerprint_id = ?',
      whereArgs: [fingerprintId],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  @override
  Future<void> replaceLandmarkBins(
    String fingerprintId,
    String algorithmKey,
    String algorithmVersion,
    Set<int> bins,
  ) async {
    await _database.transaction((txn) async {
      final parent = await txn.query(
        'fingerprints',
        columns: ['id'],
        where: 'id = ? AND algorithm_key = ? AND algorithm_version = ?',
        whereArgs: [fingerprintId, algorithmKey, algorithmVersion],
        limit: 1,
      );
      if (parent.isEmpty) {
        throw StateError('Fingerprint does not match the requested index algorithm.');
      }
      await txn.delete(
        'fingerprint_indexes',
        where: 'fingerprint_id = ?',
        whereArgs: [fingerprintId],
      );
      for (final bin in bins) {
        if (bin < 0 || bin > 0xffff) {
          throw ArgumentError.value(bin, 'bins', 'Frequency bins must be unsigned 16-bit values.');
        }
        await txn.insert('fingerprint_indexes', {
          'fingerprint_id': fingerprintId,
          'algorithm_key': algorithmKey,
          'algorithm_version': algorithmVersion,
          'frequency_bin': bin,
        });
      }
    });
  }

  @override
  Future<List<String>> findMediaIdsMissingLandmarkIndex({
    required String algorithmKey,
    required String algorithmVersion,
    required String excludedMediaId,
  }) async {
    final rows = await _database.rawQuery(
      'SELECT media_files.id '
      'FROM media_files '
      'LEFT JOIN fingerprints '
      'ON fingerprints.media_file_id = media_files.id '
      'AND fingerprints.algorithm_key = ? '
      'AND fingerprints.algorithm_version = ? '
      'WHERE media_files.import_status = ? '
      'AND media_files.id != ? '
      'AND (fingerprints.id IS NULL '
      'OR fingerprints.status NOT IN (?, ?) '
      'OR fingerprints.source_checksum_sha256 IS NOT media_files.checksum_sha256 '
      'OR NOT EXISTS ('
      'SELECT 1 FROM fingerprint_indexes '
      'WHERE fingerprint_indexes.fingerprint_id = fingerprints.id'
      ')) '
      'ORDER BY media_files.created_at DESC, media_files.id ASC',
      [
        algorithmKey,
        algorithmVersion,
        'imported',
        excludedMediaId,
        FingerprintStatus.generated.name,
        FingerprintStatus.indexed.name,
      ],
    );
    return rows.map((row) => row['id'] as String).toList(growable: false);
  }

  @override
  Future<Set<String>> findMediaIdsByLandmarkBins({
    required String algorithmKey,
    required String algorithmVersion,
    required Set<int> bins,
  }) async {
    if (bins.isEmpty) return <String>{};
    final counts = <String, int>{};
    final values = bins.toList(growable: false);
    // Stay below SQLite's conservative bind-parameter limit.
    for (var start = 0; start < values.length; start += 400) {
      final chunk = values.skip(start).take(400).toList(growable: false);
      final placeholders = List.filled(chunk.length, '?').join(',');
      final rows = await _database.rawQuery(
        'SELECT fingerprints.media_file_id, COUNT(*) AS overlap_count '
        'FROM fingerprint_indexes '
        'INNER JOIN fingerprints '
        'ON fingerprints.id = fingerprint_indexes.fingerprint_id '
        'INNER JOIN media_files '
        'ON media_files.id = fingerprints.media_file_id '
        'AND media_files.import_status = ? '
        'WHERE fingerprints.status IN (?, ?) '
        'AND fingerprint_indexes.algorithm_key = ? '
        'AND fingerprint_indexes.algorithm_version = ? '
        'AND fingerprint_indexes.frequency_bin IN ($placeholders) '
        'GROUP BY fingerprint_indexes.fingerprint_id, fingerprints.media_file_id',
        [
          'imported',
          FingerprintStatus.generated.name,
          FingerprintStatus.indexed.name,
          algorithmKey,
          algorithmVersion,
          ...chunk,
        ],
      );
      for (final row in rows) {
        final id = row['media_file_id'] as String;
        counts.update(
          id,
          (count) => count + (row['overlap_count'] as num).toInt(),
          ifAbsent: () => (row['overlap_count'] as num).toInt(),
        );
      }
    }
    // A positive audio match requires at least three distinct matched bins.
    // Since each fingerprint stores one posting per bin, this is a safe
    // lower bound that removes impossible candidates before artifact reads.
    return counts.entries
        .where((entry) => entry.value >= 3)
        .map((entry) => entry.key)
        .toSet();
  }

  @override
  Future<List<FingerprintSegment>> getSegments(
    String fingerprintId,
  ) async {
    final rows = await _database.query(
      'fingerprint_segments',
      where: 'fingerprint_id = ?',
      whereArgs: [fingerprintId],
      orderBy: 'segment_index ASC',
    );
    return rows
        .map(FingerprintSegment.fromMap)
        .toList(growable: false);
  }

  @override
  Future<void> remove(String id) async {
    await _database.transaction((txn) async {
      // Delete postings explicitly as well as relying on the FK cascade. This
      // keeps the index correct in test databases and any SQLite setup where
      // foreign-key enforcement has not been enabled.
      await txn.delete(
        'fingerprint_indexes',
        where: 'fingerprint_id = ?',
        whereArgs: [id],
      );
      await txn.delete(
        'fingerprint_segments',
        where: 'fingerprint_id = ?',
        whereArgs: [id],
      );
      await txn.delete(
        'fingerprints',
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }

  @override
  Future<void> updateStatus(
    String id,
    FingerprintStatus status,
  ) async {
    final changed = await _database.update(
      'fingerprints',
      {
        'status': status.name,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    if (changed == 0) {
      throw StateError('Content ID fingerprint not found: $id');
    }
  }
}
