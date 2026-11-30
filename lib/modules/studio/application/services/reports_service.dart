import 'package:sqflite/sqflite.dart';

import '../../infrastructure/database/database_manager.dart';

class ReportSummary {
  const ReportSummary({
    required this.recentComparisons,
    required this.recentEvidence,
    required this.generatedAt,
    required this.media,
    required this.audio,
    required this.video,
    required this.fingerprints,
    required this.releaseTracks,
    required this.compositions,
    required this.artists,
    required this.releases,
    required this.holders,
    required this.ownerships,
    required this.licenses,
    required this.comparisons,
    required this.pendingJobs,
    required this.failedJobs,
    required this.totalClaims,
    required this.openClaims,
    required this.resolvedClaims,
    required this.evidenceItems,
  });

  final List<Map<String, Object?>> recentComparisons;
  final List<Map<String, Object?>> recentEvidence;

  final DateTime generatedAt;
  final int media;
  final int audio;
  final int video;
  final int fingerprints;
  final int releaseTracks;
  final int compositions;
  final int artists;
  final int releases;
  final int holders;
  final int ownerships;
  final int licenses;
  final int comparisons;
  final int pendingJobs;
  final int failedJobs;
  final int totalClaims;
  final int openClaims;
  final int resolvedClaims;
  final int evidenceItems;
}

class ReportsService {
  ReportsService({Future<Database> Function()? databaseProvider})
      : _databaseProvider = databaseProvider ??
            DatabaseManager.instance.initialize;

  final Future<Database> Function() _databaseProvider;

  Future<ReportSummary> load() async {
    final db = await _databaseProvider();
    final counts = await Future.wait([
      _count(db, 'media_files'),
      _count(db, 'fingerprints'),
      _count(db, 'release_tracks'),
      _count(db, 'compositions'),
      _count(db, 'artists'),
      _count(db, 'releases'),
      _count(db, 'rights_holders'),
      _count(db, 'ownership_records'),
      _count(db, 'licenses'),
      _count(db, 'comparison_histories'),
      _count(db, 'rights_claims'),
      _count(db, 'claim_evidence'),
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
    final openClaims = await _countWhere(
      db,
      'rights_claims',
      "status IN ('submitted', 'under_review')",
    );
    final resolvedClaims = await _countWhere(
      db,
      'rights_claims',
      "status IN ('resolved', 'rejected', 'withdrawn')",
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
    final recentEvidence = await db.rawQuery('''
      SELECT e.id, e.evidence_type, e.title, e.description, e.file_path,
             e.checksum_sha256, e.created_at, c.id AS claim_id,
             c.title AS claim_title, c.claimant_name, c.status AS claim_status
      FROM claim_evidence e
      INNER JOIN rights_claims c ON c.id = e.claim_id
      ORDER BY e.created_at DESC
      LIMIT 20
    ''');

    return ReportSummary(
      recentComparisons: recentComparisons,
      recentEvidence: recentEvidence,
      generatedAt: DateTime.now(),
      media: counts[0],
      audio: audio,
      video: video,
      fingerprints: counts[1],
      releaseTracks: counts[2],
      compositions: counts[3],
      artists: counts[4],
      releases: counts[5],
      holders: counts[6],
      ownerships: counts[7],
      licenses: counts[8],
      comparisons: counts[9],
      totalClaims: counts[10],
      evidenceItems: counts[11],
      pendingJobs: pending,
      failedJobs: failed,
      openClaims: openClaims,
      resolvedClaims: resolvedClaims,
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

  Future<List<Map<String, Object?>>> loadAllEvidence() async {
    final db = await _databaseProvider();
    return db.rawQuery('''
      SELECT e.id, e.evidence_type, e.title, e.description, e.file_path,
             e.checksum_sha256, e.created_at, c.id AS claim_id,
             c.title AS claim_title, c.claimant_name, c.status AS claim_status
      FROM claim_evidence e
      INNER JOIN rights_claims c ON c.id = e.claim_id
      ORDER BY e.created_at ASC
    ''');
  }

  Future<int> _count(Database db, String table) async {
    const allowed = {
      'media_files',
      'fingerprints',
      'release_tracks',
      'compositions',
      'artists',
      'releases',
      'rights_holders',
      'ownership_records',
      'licenses',
      'comparison_histories',
      'rights_claims',
      'claim_evidence',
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
      'rights_claims',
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
