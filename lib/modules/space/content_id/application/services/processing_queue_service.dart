import 'dart:io';

import 'package:sqflite/sqflite.dart';

import 'package:my_finance/modules/space/services/my_space_service.dart';
import '../../infrastructure/repositories/sqlite_fingerprint_repository.dart';
import '../../infrastructure/storage/storage_manager.dart';
import 'audio_match_service.dart';
import 'fingerprint_catalogue_service.dart';
import 'visual_match_service.dart';
import 'processing_cancelled_exception.dart';

/// Read/write boundary for the Content ID processing queue.
///
/// Executes the supported fingerprint jobs and persists their lifecycle.
class ProcessingQueueService {
  // Shared across service instances so recovery cannot reset a live worker.
  static final Set<String> _activeJobIds = <String>{};

  ProcessingQueueService({
    Database? database,
    StorageManager? storageManager,
  })  : _database = database,
        _storageManager = storageManager;

  final Database? _database;
  final StorageManager? _storageManager;

  Future<Database> get _db async =>
      _database ?? await MySpaceService.instance.database;

  Future<List<Map<String, Object?>>> jobs({String? status, int limit = 100}) async {
    final db = await _db;
    // Clean up queue rows left behind when their media was deleted by an
    // earlier app version that did not remove associated processing jobs.
    await db.delete(
      'processing_jobs',
      where: "target_type = 'media' AND NOT EXISTS ("
          "SELECT 1 FROM media_files WHERE media_files.id = processing_jobs.target_id"
          ")",
    );
    return db.query(
      'processing_jobs',
      where: status == null ? null : 'status = ?',
      whereArgs: status == null ? null : [status],
      orderBy: "CASE status WHEN 'running' THEN 0 WHEN 'queued' THEN 1 WHEN 'pending' THEN 2 WHEN 'failed' THEN 3 ELSE 4 END, created_at DESC",
      limit: limit,
    );
  }

  Future<int> count({required List<String> statuses}) async {
    if (statuses.isEmpty) return 0;
    final db = await _db;
    final placeholders = List.filled(statuses.length, '?').join(',');
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS total FROM processing_jobs WHERE status IN ($placeholders)',
      statuses,
    );
    return (rows.first['total'] as num).toInt();
  }

  Future<void> runFingerprintJob({required String mediaId, required String mediaType, Future<bool> Function()? shouldCancel}) async {
    if (mediaType != 'audio' && mediaType != 'video') {
      throw ArgumentError('Unsupported fingerprint media type.');
    }
    final db = await _db;
    final now = DateTime.now().toUtc().toIso8601String();
    final id = 'job_${DateTime.now().microsecondsSinceEpoch}';
    await db.insert('processing_jobs', {
      'id': id,
      'job_type': mediaType == 'audio' ? 'audio_fingerprint' : 'video_fingerprint',
      'target_type': 'media',
      'target_id': mediaId,
      'status': 'queued',
      'progress': 0,
      'attempts': 0,
      'created_at': now,
      'updated_at': now,
    });
    await _execute(id, shouldCancel: shouldCancel);
    final rows = await db.query('processing_jobs', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) {
      throw StateError('Fingerprint job disappeared before completion.');
    }
    final finalStatus = rows.first['status']?.toString();
    if (finalStatus != 'completed') {
      if (finalStatus == 'cancelled') throw const ProcessingCancelledException();
      if (finalStatus == 'failed') {
        throw StateError(
          rows.first['error_message']?.toString() ?? 'Fingerprint job failed.',
        );
      }
      throw StateError('Fingerprint job did not complete (status: $finalStatus).');
    }
  }

  /// Fingerprints every imported audio/video item in library order.
  /// Each item gets its own persisted job so failures remain independently
  /// retryable and the caller receives progress as work completes.
  Future<LibraryBatchResult> runLibraryBatch({
    void Function(int completed, int total)? onProgress,
    bool Function()? shouldCancel,
  }) async {
    final db = await _db;
    const pageSize = 500;
    // Only imported audio/video files are eligible for fingerprinting.
    // Pending, failed, missing and non-media records must not inflate batch
    // progress or create jobs that can never be processed.
    const eligibleWhere =
        "import_status = 'imported' AND media_type IN ('audio', 'video') "
        "AND lower(original_name) NOT GLOB 'studio_recording_*'";
    final countRows = await db.rawQuery(
      'SELECT COUNT(*) AS total FROM media_files WHERE $eligibleWhere',
    );
    final total = (countRows.first['total'] as num).toInt();
    var offset = 0;
    var completed = 0;
    var succeeded = 0;
    var failed = 0;
    var alreadyFingerprinted = 0;
    var cancelled = false;
    onProgress?.call(0, total);
    while (offset < total) {
      final media = await db.query(
        'media_files',
        columns: ['id', 'media_type'],
        where: eligibleWhere,
        orderBy: 'created_at ASC, id ASC',
        limit: pageSize,
        offset: offset,
      );
      if (media.isEmpty) break;
      for (final item in media) {
      if (shouldCancel?.call() ?? false) {
        cancelled = true;
        break;
      }
      final id = item['id']?.toString();
      final type = item['media_type']?.toString();
      try {
        if (id == null || id.isEmpty || (type != 'audio' && type != 'video')) {
          throw StateError('Library item has invalid media metadata.');
        }
        final algorithmKey = type == 'audio'
            ? AudioMatchService.algorithmKey
            : VisualMatchService.algorithmKey;
        final algorithmVersion = type == 'audio'
            ? AudioMatchService.algorithmVersion
            : VisualMatchService.algorithmVersion;
        final catalogue = FingerprintCatalogueService(
          repository: SqliteFingerprintRepository(db),
        );
        final existing = await catalogue.getForMedia(
          mediaFileId: id,
          algorithmKey: algorithmKey,
          algorithmVersion: algorithmVersion,
        );
        if (existing != null &&
            (existing.status.name == 'generated' ||
                existing.status.name == 'indexed')) {
          var artifactIsValid = false;
          try {
            await catalogue.readVerifiedArtifact(
              existing,
              storageManager: _storageManager,
            );
            artifactIsValid = true;
          } on FileSystemException {
            await catalogue.discardInvalidArtifact(
              existing,
              storageManager: _storageManager,
            );
          } on StateError {
            await catalogue.discardInvalidArtifact(
              existing,
              storageManager: _storageManager,
            );
          } on ArgumentError {
            await catalogue.discardInvalidArtifact(
              existing,
              storageManager: _storageManager,
            );
          }
          if (artifactIsValid) {
            alreadyFingerprinted++;
            continue;
          }
        }
        await runFingerprintJob(
          mediaId: id,
          mediaType: type!,
          shouldCancel: () async => shouldCancel?.call() ?? false,
        );
        succeeded++;
      } catch (error) {
        if (error is ProcessingCancelledException) {
          cancelled = true;
        } else {
          failed++;
        }
      } finally {
        completed++;
        onProgress?.call(completed, total);
      }
      }
      offset += media.length;
      if (cancelled) break;
    }
    return LibraryBatchResult(
      total: total,
      succeeded: succeeded,
      failed: failed,
      alreadyFingerprinted: alreadyFingerprinted,
      processed: completed,
      cancelled: cancelled,
    );
  }

  /// Resumes persisted work after the app process has been restarted.
  /// Running jobs are returned to the queue because their in-memory worker
  /// cannot survive process death; queued and pending jobs are also drained.
  Future<int> recoverInterruptedJobs() async {
    final db = await _db;
    final now = DateTime.now().toUtc().toIso8601String();
    final ids = await db.transaction((txn) async {
      final rows = await txn.query(
        'processing_jobs',
        columns: ['id', 'status'],
        where: "status IN ('running', 'pending', 'queued')",
        orderBy: 'created_at ASC, id ASC',
      );
      final recovered = <String>[];
      for (final row in rows) {
        final id = row['id']?.toString();
        if (id == null || id.isEmpty) continue;
        // A running job is interrupted only after its in-process worker exits.
        if (_activeJobIds.contains(id)) continue;
        final status = row['status']?.toString();
        if (status != 'queued') {
          await txn.update(
            'processing_jobs',
            {
              'status': 'queued',
              'progress': 0,
              'started_at': null,
              'completed_at': null,
              'error_message': 'Recovered after app restart; resuming this job.',
              'updated_at': now,
            },
            where: 'id = ? AND status IN (\'running\', \'pending\')',
            whereArgs: [id],
          );
          await txn.insert('activity_logs', {
            'event_type': 'processing_job_recovered',
            'entity_type': 'processing_jobs',
            'entity_id': id,
            'description': 'Interrupted processing job recovered after app restart.',
            'created_at': now,
          });
        }
        recovered.add(id);
      }
      return recovered;
    });

    for (final id in ids) {
      await _execute(id);
    }
    return ids.length;
  }

  Future<void> _execute(String id, {Future<bool> Function()? shouldCancel}) async {
    if (!_activeJobIds.add(id)) return;
    try {
      await _executeClaimed(id, shouldCancel: shouldCancel);
    } finally {
      _activeJobIds.remove(id);
    }
  }

  Future<void> _executeClaimed(String id, {Future<bool> Function()? shouldCancel}) async {
    final db = await _db;
    Map<String, Object?>? job;
    final now = DateTime.now().toUtc().toIso8601String();

    // Claim the job atomically. If cancellation wins while the job is still
    // queued, the worker must not start decoding or overwrite that state.
    final claimed = await db.transaction((txn) async {
      final rows = await txn.query(
        'processing_jobs',
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) throw ArgumentError('Processing job not found.');
      job = rows.first;
      if (!{'pending', 'queued'}.contains(job!['status'])) return false;
      final changed = await txn.update(
        'processing_jobs',
        {
          'status': 'running',
          'progress': 0,
          'attempts': (job!['attempts'] as num? ?? 0).toInt() + 1,
          'started_at': now,
          'completed_at': null,
          'error_message': null,
          'updated_at': now,
        },
        where: "id = ? AND status IN ('pending', 'queued')",
        whereArgs: [id],
      );
      return changed == 1;
    });
    final claimedJob = job;
    if (!claimed || claimedJob == null) return;

    try {
      final targetId = claimedJob['target_id']?.toString();
      if (targetId == null || targetId.isEmpty) throw StateError('Job target is missing.');
      switch (claimedJob['job_type']) {
        case 'audio_fingerprint':
          await AudioMatchService().identify(
            targetId,
            shouldCancel: () async => await _isCancelled(id) || (shouldCancel != null && await shouldCancel()),
          );
          break;
        case 'video_fingerprint':
          await VisualMatchService().fingerprint(
            targetId,
            shouldCancel: () async => await _isCancelled(id) || (shouldCancel != null && await shouldCancel()),
          );
          break;
        default:
          throw StateError('No worker is registered for ${claimedJob['job_type']}.');
      }
      // Make the final transition atomic with cancellation. A cancel request
      // that commits first must never be overwritten by this completion write.
      await db.transaction((txn) async {
        final current = await txn.query(
          'processing_jobs',
          columns: ['status'],
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        if (current.isEmpty || current.first['status'] == 'cancelled') return;
        final finished = DateTime.now().toUtc().toIso8601String();
        await txn.update(
          'processing_jobs',
          {
            'status': 'completed',
            'progress': 100,
            'completed_at': finished,
            'updated_at': finished,
          },
          where: 'id = ?',
          whereArgs: [id],
        );
      });
    } catch (error) {
      final failed = DateTime.now().toUtc().toIso8601String();
      // A user may mark a running job as cancelled while the native decoder
      // is still executing. Preserve that explicit cancellation if the native
      // operation subsequently throws instead of overwriting it as "failed".
      await db.transaction((txn) async {
        final current = await txn.query(
          'processing_jobs',
          columns: ['status'],
          where: 'id = ?',
          whereArgs: [id],
          limit: 1,
        );
        if (current.isEmpty || current.first['status'] == 'cancelled') return;
        await txn.update(
          'processing_jobs',
          {
            'status': error is ProcessingCancelledException ? 'cancelled' : 'failed',
            'error_message': error is ProcessingCancelledException ? null : error.toString(),
            'updated_at': failed,
          },
          where: 'id = ?',
          whereArgs: [id],
        );
      });
    }
  }

  Future<bool> _isCancelled(String id) async {
    final rows = await (await _db).query(
      'processing_jobs',
      columns: ['status'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty || rows.first['status'] == 'cancelled';
  }

  Future<void> retry(String id) async {
    final db = await _db;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.transaction((txn) async {
      final rows = await txn.query(
        'processing_jobs',
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) throw ArgumentError('Processing job not found.');
      if (rows.first['status'] != 'failed') {
        throw StateError('Only failed jobs can be retried.');
      }
      await txn.update(
        'processing_jobs',
        {
          'status': 'queued',
          'progress': 0,
          'error_message': null,
          'started_at': null,
          'completed_at': null,
          'updated_at': now,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      await txn.insert('activity_logs', {
        'event_type': 'processing_job_requeued',
        'entity_type': 'processing_jobs',
        'entity_id': id,
        'description': 'Failed processing job returned to the queue.',
        'created_at': now,
      });
    });
    await _execute(id);
  }

  /// Marks an unfinished job cancelled. This is a persisted queue-state
  /// transition; it does not interrupt a native operation already executing.
  Future<void> cancel(String id) async {
    final db = await _db;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.transaction((txn) async {
      final rows = await txn.query(
        'processing_jobs',
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) throw ArgumentError('Processing job not found.');
      final status = rows.first['status'] as String;
      if (!{'pending', 'queued', 'running'}.contains(status)) {
        throw StateError('Only unfinished jobs can be cancelled.');
      }
      await txn.update(
        'processing_jobs',
        {'status': 'cancelled', 'updated_at': now},
        where: 'id = ?',
        whereArgs: [id],
      );
      await txn.insert('activity_logs', {
        'event_type': 'processing_job_cancelled',
        'entity_type': 'processing_jobs',
        'entity_id': id,
        'description': 'Processing job marked as cancelled.',
        'created_at': now,
      });
    });
  }
}

/// Outcome of a full-library fingerprint batch.
class LibraryBatchResult {
  const LibraryBatchResult({
    required this.total,
    required this.succeeded,
    required this.failed,
    required this.alreadyFingerprinted,
    required this.processed,
    required this.cancelled,
  });

  final int total;
  final int succeeded;
  final int failed;
  final int alreadyFingerprinted;
  final int processed;
  final bool cancelled;
}
