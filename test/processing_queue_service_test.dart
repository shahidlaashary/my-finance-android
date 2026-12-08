import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_finance/modules/space/content_id/application/services/audio_match_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/processing_queue_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/processing_cancelled_exception.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/database/database_schema.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/storage/storage_manager.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database database;
  late ProcessingQueueService queue;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    database = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await DatabaseSchema.create(database, DatabaseSchema.version);
    queue = ProcessingQueueService(database: database);
  });

  tearDown(() async => database.close());

  Future<void> addJob(String id, String status, {String type = 'audio_fingerprint'}) async {
    final now = DateTime.utc(2026, 11, 28).toIso8601String();
    await database.insert('processing_jobs', {
      'id': id,
      'job_type': type,
      'target_type': 'test',
      'target_id': 'media-$id',
      'status': status,
      'progress': 0,
      'attempts': 0,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<Map<String, Object?>> job(String id) async {
    final rows = await database.query(
      'processing_jobs',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.single;
  }

  test('cancels fingerprint job when caller requests cancellation during decode', () async {
    await expectLater(
      queue.runFingerprintJob(
        mediaId: 'missing-media',
        mediaType: 'audio',
        shouldCancel: () async => true,
      ),
      throwsA(isA<ProcessingCancelledException>()),
    );
    final cancelled = await database.query(
      'processing_jobs',
      where: "target_id = ? AND status = 'cancelled'",
      whereArgs: ['missing-media'],
    );
    expect(cancelled, hasLength(1));
    expect(cancelled.single['error_message'], isNull);
  });

  test('caller cancellation is persisted as cancelled, not failed', () async {
    await expectLater(
      queue.runFingerprintJob(
        mediaId: 'cancel-requested-media',
        mediaType: 'audio',
        shouldCancel: () async => true,
      ),
      throwsA(isA<ProcessingCancelledException>()),
    );
    final rows = await database.query(
      'processing_jobs',
      where: "target_id = ? AND status = 'cancelled'",
      whereArgs: ['cancel-requested-media'],
    );
    expect(rows, hasLength(1));
    expect(rows.single['error_message'], isNull);
  });

  test('lists jobs by status and counts requested statuses', () async {
    await addJob('queued-1', 'queued');
    await addJob('failed-1', 'failed');
    await addJob('done-1', 'completed');

    expect((await queue.jobs(status: 'queued')).map((row) => row['id']), ['queued-1']);
    expect(await queue.count(statuses: ['queued', 'failed']), 2);
    expect(await queue.count(statuses: []), 0);
  });

  test('cancels an unfinished job and records an activity event', () async {
    await addJob('queued-1', 'queued');

    await queue.cancel('queued-1');

    expect((await job('queued-1'))['status'], 'cancelled');
    final events = await database.query(
      'activity_logs',
      where: 'entity_id = ?',
      whereArgs: ['queued-1'],
    );
    expect(events, hasLength(1));
    expect(events.single['event_type'], 'processing_job_cancelled');
  });

  test('does not cancel a completed job', () async {
    await addJob('done-1', 'completed');

    await expectLater(queue.cancel('done-1'), throwsA(isA<StateError>()));
    expect((await job('done-1'))['status'], 'completed');
  });

  test('rejects cancellation for an unknown job', () async {
    await expectLater(queue.cancel('missing'), throwsArgumentError);
  });

  test('retry accepts only failed jobs', () async {
    await addJob('queued-1', 'queued');

    await expectLater(queue.retry('queued-1'), throwsA(isA<StateError>()));
    expect((await job('queued-1'))['status'], 'queued');
  });

  test('retry increments attempts and preserves a new worker failure', () async {
    await addJob('failed-1', 'failed', type: 'unregistered_worker');

    await queue.retry('failed-1');

    final saved = await job('failed-1');
    expect(saved['status'], 'failed');
    expect(saved['attempts'], 1);
    expect(saved['error_message'], contains('No worker is registered'));
    final events = await database.query(
      'activity_logs',
      where: 'entity_id = ?',
      whereArgs: ['failed-1'],
    );
    expect(events, hasLength(1));
    expect(events.single['event_type'], 'processing_job_requeued');
  });

  test('recovers interrupted jobs and resumes queued work after restart', () async {
    await addJob('interrupted-running', 'running', type: 'unregistered_worker');
    await addJob('waiting-queued', 'queued', type: 'unregistered_worker');
    await addJob('already-done', 'completed', type: 'unregistered_worker');

    final recovered = await queue.recoverInterruptedJobs();

    expect(recovered, 2);
    for (final id in ['interrupted-running', 'waiting-queued']) {
      final saved = await job(id);
      expect(saved['status'], 'failed');
      expect(saved['attempts'], 1);
      expect(saved['error_message'], contains('No worker is registered'));
    }
    expect((await job('already-done'))['status'], 'completed');
    final events = await database.query(
      'activity_logs',
      where: 'event_type = ?',
      whereArgs: ['processing_job_recovered'],
    );
    expect(events, hasLength(1));
    expect(events.single['entity_id'], 'interrupted-running');
  });

  test('returns a clean result for an empty library batch', () async {
    final progress = <(int, int)>[];
    final result = await queue.runLibraryBatch(
      onProgress: (completed, total) => progress.add((completed, total)),
    );

    expect(result.total, 0);
    expect(result.succeeded, 0);
    expect(result.failed, 0);
    expect(result.processed, 0);
    expect(result.cancelled, isFalse);
    expect(progress, [(0, 0)]);
    expect(await queue.jobs(), isEmpty);
  });

  test('excludes pending audio and video imports from batch totals', () async {
    final now = DateTime.utc(2026, 11, 28).toIso8601String();
    await database.insert('media_files', {
      'id': 'pending-audio',
      'media_type': 'audio',
      'original_name': 'pending.wav',
      'storage_path': '/missing/pending.wav',
      'mime_type': 'audio/wav',
      'file_extension': 'wav',
      'file_size_bytes': 10,
      'duration_ms': 1000,
      'checksum_sha256': 'pending',
      'import_status': 'pending',
      'created_at': now,
      'updated_at': now,
    });
    await database.insert('media_files', {
      'id': 'pending-video',
      'media_type': 'video',
      'original_name': 'pending.mp4',
      'storage_path': '/missing/pending.mp4',
      'mime_type': 'video/mp4',
      'file_extension': 'mp4',
      'file_size_bytes': 10,
      'duration_ms': 1000,
      'checksum_sha256': 'pending-video',
      'import_status': 'pending',
      'created_at': now,
      'updated_at': now,
    });

    final result = await queue.runLibraryBatch();

    expect(result.total, 0);
    expect(result.processed, 0);
    expect(result.failed, 0);
    expect(await queue.jobs(), isEmpty);
  });

  test('excludes Studio recordings from automatic library fingerprint batches', () async {
    final now = DateTime.utc(2026, 11, 28).toIso8601String();
    for (final entry in [
      ('recording-media', 'studio_recording_12345.wav'),
      ('imported-media', 'song.wav'),
    ]) {
      await database.insert('media_files', {
        'id': entry.$1,
        'media_type': 'audio',
        'original_name': entry.$2,
        'storage_path': '/missing/${entry.$2}',
        'mime_type': 'audio/wav',
        'file_extension': 'wav',
        'file_size_bytes': 100,
        'import_status': 'imported',
        'created_at': now,
        'updated_at': now,
      });
    }

    final result = await queue.runLibraryBatch();

    expect(result.total, 1);
    expect(result.processed, 1);
    final jobs = await queue.jobs();
    expect(jobs, hasLength(1));
    expect(jobs.single['target_id'], 'imported-media');
  });

  test('cancels an active batch fingerprint job when stop is requested mid-processing', () async {
    final now = DateTime.utc(2026, 11, 28).toIso8601String();
    await database.insert('media_files', {
      'id': 'active-cancel-media',
      'media_type': 'audio',
      'original_name': 'active-cancel.wav',
      'storage_path': '/missing/active-cancel.wav',
      'mime_type': 'audio/wav',
      'file_extension': 'wav',
      'file_size_bytes': 100,
      'import_status': 'imported',
      'created_at': now,
      'updated_at': now,
    });
    var cancelChecks = 0;
    final result = await queue.runLibraryBatch(
      shouldCancel: () {
        cancelChecks++;
        return cancelChecks >= 2;
      },
    );
    expect(result.total, 1);
    expect(result.processed, 1);
    expect(result.succeeded, 0);
    expect(result.failed, 0);
    expect(result.cancelled, isTrue);
    final cancelled = await database.query(
      'processing_jobs',
      where: "target_id = ? AND status = 'cancelled'",
      whereArgs: ['active-cancel-media'],
    );
    expect(cancelled, hasLength(1));
  });

  test('stops a library batch when cancellation is requested mid-batch', () async {
    final now = DateTime.utc(2026, 11, 28).toIso8601String();
    final temp = await Directory.systemTemp.createTemp('studio-queue-batch-');
    final storage = StorageManager(rootDirectory: temp);
    queue = ProcessingQueueService(
      database: database,
      storageManager: storage,
    );
    for (final id in ['media-1', 'media-2']) {
      await database.insert('media_files', {
        'id': id,
        'media_type': 'audio',
        'original_name': '$id.wav',
        'storage_path': '/studio/audio/$id.wav',
        'mime_type': 'audio/wav',
        'file_extension': 'wav',
        'file_size_bytes': 100,
        'duration_ms': 1000,
        'checksum_sha256': 'checksum-$id',
        'import_status': 'imported',
        'created_at': now,
        'updated_at': now,
      });
      final artifact = await storage.allocateFingerprintFile(
        fingerprintId: 'fp-$id',
        extension: 'bin',
      );
      final bytes = [1, 2, 3, 4, 5];
      await artifact.writeAsBytes(bytes);
      await database.insert('fingerprints', {
        'id': 'fp-$id',
        'media_file_id': id,
        'media_type': 'audio',
        'algorithm_key': AudioMatchService.algorithmKey,
        'algorithm_version': AudioMatchService.algorithmVersion,
        'fingerprint_format': 'binary-v1',
        'data_file_path': artifact.path,
        'checksum_sha256': sha256.convert(bytes).toString(),
        'sample_rate': 11025,
        'channels': 1,
        'duration_ms': 1000,
        'frame_count': 10,
        'status': 'generated',
        'created_at': now,
        'updated_at': now,
      });
    }

    var cancelRequested = false;
    final progress = <(int, int)>[];
    final result = await queue.runLibraryBatch(
      shouldCancel: () => cancelRequested,
      onProgress: (completed, total) {
        progress.add((completed, total));
        if (completed == 1) cancelRequested = true;
      },
    );

    expect(result.total, 2);
    expect(result.processed, 1);
    expect(result.alreadyFingerprinted, 1);
    expect(result.succeeded, 0);
    expect(result.failed, 0);
    expect(result.cancelled, isTrue);
    expect(progress, [(0, 2), (1, 2)]);
    await temp.delete(recursive: true);
  });
 
  test('does not skip an existing fingerprint when its artifact checksum is invalid', () async {
    final now = DateTime.utc(2026, 11, 28).toIso8601String();
    final temp = await Directory.systemTemp.createTemp('studio-queue-corrupt-');
    final storage = StorageManager(rootDirectory: temp);
    queue = ProcessingQueueService(database: database, storageManager: storage);
    await database.insert('media_files', {
      'id': 'media-corrupt',
      'media_type': 'audio',
      'original_name': 'corrupt.wav',
      'storage_path': '/missing/source.wav',
      'mime_type': 'audio/wav',
      'file_extension': 'wav',
      'file_size_bytes': 100,
      'duration_ms': 1000,
      'checksum_sha256': 'source-checksum',
      'import_status': 'imported',
      'created_at': now,
      'updated_at': now,
    });
    final artifact = await storage.allocateFingerprintFile(
      fingerprintId: 'fp-corrupt',
      extension: 'bin',
    );
    await artifact.writeAsBytes([1, 2, 3]);
    await database.insert('fingerprints', {
      'id': 'fp-corrupt',
      'media_file_id': 'media-corrupt',
      'media_type': 'audio',
      'algorithm_key': AudioMatchService.algorithmKey,
      'algorithm_version': AudioMatchService.algorithmVersion,
      'fingerprint_format': 'binary-v1',
      'data_file_path': artifact.path,
      'checksum_sha256': 'incorrect-checksum',
      'sample_rate': 11025,
      'channels': 1,
      'duration_ms': 1000,
      'frame_count': 10,
      'status': 'generated',
      'created_at': now,
      'updated_at': now,
    });

    final result = await queue.runLibraryBatch();

    expect(result.alreadyFingerprinted, 0);
    expect(result.failed, 1); // Rebuild was attempted; source media is unavailable.
    expect(await database.query('fingerprints', where: 'id = ?', whereArgs: ['fp-corrupt']), isEmpty);
    expect(await artifact.exists(), isFalse);
    await temp.delete(recursive: true);
  });

  test('does not skip a fingerprint whose artifact file is missing', () async {
    final now = DateTime.utc(2026, 11, 28).toIso8601String();
    final temp = await Directory.systemTemp.createTemp('studio-queue-missing-');
    final storage = StorageManager(rootDirectory: temp);
    queue = ProcessingQueueService(database: database, storageManager: storage);
    await database.insert('media_files', {
      'id': 'media-missing',
      'media_type': 'audio',
      'original_name': 'missing.wav',
      'storage_path': '/missing/source.wav',
      'mime_type': 'audio/wav',
      'file_extension': 'wav',
      'file_size_bytes': 100,
      'duration_ms': 1000,
      'checksum_sha256': 'source-checksum',
      'import_status': 'imported',
      'created_at': now,
      'updated_at': now,
    });
    final artifact = await storage.allocateFingerprintFile(
      fingerprintId: 'fp-missing',
      extension: 'bin',
    );
    await database.insert('fingerprints', {
      'id': 'fp-missing',
      'media_file_id': 'media-missing',
      'media_type': 'audio',
      'algorithm_key': AudioMatchService.algorithmKey,
      'algorithm_version': AudioMatchService.algorithmVersion,
      'fingerprint_format': 'binary-v1',
      'data_file_path': artifact.path,
      'checksum_sha256': sha256.convert([1, 2, 3]).toString(),
      'sample_rate': 11025,
      'channels': 1,
      'duration_ms': 1000,
      'frame_count': 10,
      'status': 'indexed',
      'created_at': now,
      'updated_at': now,
    });

    final result = await queue.runLibraryBatch();

    expect(result.alreadyFingerprinted, 0);
    expect(result.failed, 1);
    expect(await database.query('fingerprints', where: 'id = ?', whereArgs: ['fp-missing']), isEmpty);
    await temp.delete(recursive: true);
  });

  test('rejects unsupported media types before creating a job', () async {
    await expectLater(
      queue.runFingerprintJob(mediaId: 'media-1', mediaType: 'image'),
      throwsArgumentError,
    );
    expect(await queue.jobs(), isEmpty);
  });
}
