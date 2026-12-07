import 'package:my_finance/modules/studio/infrastructure/database/database_manager.dart';

class DashboardSummary {
  const DashboardSummary({
    required this.mediaFiles,
    required this.pendingJobs,
    required this.failedJobs,
    required this.contentIdReferences,
  });

  final int mediaFiles;
  final int pendingJobs;
  final int failedJobs;
  final int contentIdReferences;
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
    int count(List<Map<String, Object?>> rows) =>
        (rows.first['total'] as num?)?.toInt() ?? 0;

    return DashboardSummary(
      mediaFiles: count(mediaFiles),
      pendingJobs: count(pendingJobs),
      failedJobs: count(failedJobs),
      contentIdReferences: count(contentIdReferences),
    );
  }
}
