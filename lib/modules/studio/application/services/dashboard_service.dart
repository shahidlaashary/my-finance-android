import 'package:my_finance/modules/studio/infrastructure/database/database_manager.dart';

class DashboardSummary {
  const DashboardSummary({
    required this.mediaFiles,
    required this.pendingJobs,
    required this.failedJobs,
    required this.contentIdReferences,
    required this.catalogueRecords,
  });

  final int mediaFiles;
  final int pendingJobs;
  final int failedJobs;
  final int contentIdReferences;
  final int catalogueRecords;
}

class DashboardService {
  DashboardService._();

  static final DashboardService instance = DashboardService._();

  Future<DashboardSummary> loadSummary() async {
    final db = await DatabaseManager.instance.initialize();

    final mediaFiles = await db.rawQuery(
      'SELECT COUNT(*) AS total FROM media_files',
    );
    final pendingJobs = await db.rawQuery(
      "SELECT COUNT(*) AS total FROM processing_jobs "
      "WHERE status IN ('pending', 'queued', 'running')",
    );
    final failedJobs = await db.rawQuery(
      "SELECT COUNT(*) AS total FROM processing_jobs "
      "WHERE status = 'failed'",
    );
    final contentIdReferences = await db.rawQuery(
      'SELECT COUNT(*) AS total FROM fingerprints',
    );
    final catalogueRecords = await db.rawQuery(
      'SELECT (SELECT COUNT(*) FROM releases) + '
      '(SELECT COUNT(*) FROM compositions) AS total',
    );

    int count(List<Map<String, Object?>> rows) =>
        (rows.first['total'] as num?)?.toInt() ?? 0;

    return DashboardSummary(
      mediaFiles: count(mediaFiles),
      pendingJobs: count(pendingJobs),
      failedJobs: count(failedJobs),
      contentIdReferences: count(contentIdReferences),
      catalogueRecords: count(catalogueRecords),
    );
  }
}
