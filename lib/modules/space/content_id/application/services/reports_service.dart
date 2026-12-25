import 'package:sqflite/sqflite.dart';

import 'package:my_finance/modules/space/services/my_space_service.dart';

/// Immutable Content ID report snapshot covering media and comparison activity.
class ReportSummary {
  const ReportSummary({
    required this.recentComparisons,
    required this.generatedAt,
    required this.media,
    required this.audio,
    required this.video,
    required this.fingerprints,
    required this.comparisons,
    required this.pendingJobs,
    required this.failedJobs,
  });

  final List<Map<String, Object?>> recentComparisons;

  final DateTime generatedAt;
  final int media;
  final int audio;
  final int video;
  final int fingerprints;
  final int comparisons;
  final int pendingJobs;
  final int failedJobs;
}

/// Aggregates Content ID media, fingerprint, processing and comparison activity.
/// Report values are read from saved records and do not run new matching jobs.
/// Builds Content ID library, fingerprint, processing-queue and comparison summaries.
/// Aggregates Content ID media and comparison records into report summaries.
class ReportsService {
  ReportsService({Future<Database> Function()? databaseProvider})
      : _databaseProvider = databaseProvider ??
            (() => MySpaceService.instance.database);

  final Future<Database> Function() _databaseProvider;

  Future<ReportSummary> load() async {
    final db = await _databaseProvider();
    final counts = await Future.wait([
      _count(db, 'media_files'),
      _count(db, 'fingerprints'),
      _count(db, 'comparison_histories'),
    ]);

    final audio = await _countWhere(
      db,
      'media_files',
      "media_type = 'audio'",
    );
    final video = await _countWhere(
      db,
      'media_files',
      "media_type = 'video'",
    );
    final pending = await _countWhere(
      db,
      'processing_jobs',
      "status IN ('pending', 'queued', 'running')",
    );
    final failed = await _countWhere(
      db,
      'processing_jobs',
      "status = 'failed'",
    );
    final recentComparisons = await db.rawQuery('''
      SELECT c.id, c.algorithm_key, c.algorithm_version, c.match_score,
             c.matched_landmarks, c.offset_ms, c.result_json, c.created_at,
             l.original_name AS left_name, r.original_name AS right_name,
             l.media_type AS left_media_type, r.media_type AS right_media_type
      FROM comparison_histories c
      INNER JOIN media_files l ON l.id = c.left_media_id
      INNER JOIN media_files r ON r.id = c.right_media_id
      ORDER BY c.created_at DESC
      LIMIT 20
    ''');


    return ReportSummary(
      recentComparisons: recentComparisons,
      generatedAt: DateTime.now(),
      media: counts[0],
      audio: audio,
      video: video,
      fingerprints: counts[1],
      comparisons: counts[2],
      pendingJobs: pending,
      failedJobs: failed,
    );
  }


  /// Full-history rows are loaded only for explicit PDF export. The on-screen
  /// dashboard remains intentionally limited to the latest 20 entries.
  Future<List<Map<String, Object?>>> loadAllComparisons() async {
    final db = await _databaseProvider();
    return db.rawQuery('''
      SELECT c.id, c.algorithm_key, c.algorithm_version, c.match_score,
             c.matched_landmarks, c.offset_ms, c.result_json, c.created_at,
             l.original_name AS left_name, r.original_name AS right_name,
             l.media_type AS left_media_type, r.media_type AS right_media_type
      FROM comparison_histories c
      INNER JOIN media_files l ON l.id = c.left_media_id
      INNER JOIN media_files r ON r.id = c.right_media_id
      ORDER BY c.created_at ASC
    ''');
  }

  Future<int> _count(Database db, String table) async {
    const allowed = {
      'media_files',
      'fingerprints',
      'comparison_histories',
    };
    if (!allowed.contains(table)) {
      throw ArgumentError('Unsupported report table');
    }
    final rows = await db.rawQuery('SELECT COUNT(*) AS c FROM $table');
    return (rows.first['c'] as num).toInt();
  }

  Future<int> _countWhere(
    Database db,
    String table,
    String where,
  ) async {
    const allowed = {
      'media_files',
      'processing_jobs',
    };
    if (!allowed.contains(table)) {
      throw ArgumentError('Unsupported report table');
    }
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS c FROM $table WHERE $where',
    );
    return (rows.first['c'] as num).toInt();
  }
}
