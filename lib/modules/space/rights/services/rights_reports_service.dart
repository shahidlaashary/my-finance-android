import 'package:sqflite/sqflite.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';

class RightsReportSummary {
  const RightsReportSummary({
    required this.generatedAt,
    required this.holders,
    required this.ownerships,
    required this.licenses,
    required this.totalClaims,
    required this.openClaims,
    required this.resolvedClaims,
    required this.evidenceItems,
    required this.recentEvidence,
  });

  final DateTime generatedAt;
  final int holders;
  final int ownerships;
  final int licenses;
  final int totalClaims;
  final int openClaims;
  final int resolvedClaims;
  final int evidenceItems;
  final List<Map<String, Object?>> recentEvidence;
}

/// Builds rights ownership, licensing, claims and evidence summaries for reports.
class RightsReportsService {
  RightsReportsService({Future<Database> Function()? databaseProvider})
      : _databaseProvider = databaseProvider ??
            (() => MySpaceService.instance.database);

  final Future<Database> Function() _databaseProvider;

  Future<RightsReportSummary> load() async {
    final db = await _databaseProvider();
    Future<int> count(String table) async {
      const allowed = {
        'rights_holders',
        'ownership_records',
        'licenses',
        'rights_claims',
        'claim_evidence',
      };
      if (!allowed.contains(table)) {
        throw ArgumentError('Unsupported Rights report table');
      }
      final rows = await db.rawQuery('SELECT COUNT(*) AS c FROM $table');
      return (rows.first['c'] as num).toInt();
    }

    final counts = await Future.wait([
      count('rights_holders'),
      count('ownership_records'),
      count('licenses'),
      count('rights_claims'),
      count('claim_evidence'),
    ]);
    final openRows = await db.rawQuery(
      "SELECT COUNT(*) AS c FROM rights_claims WHERE status IN ('submitted', 'under_review')",
    );
    final resolvedRows = await db.rawQuery(
      "SELECT COUNT(*) AS c FROM rights_claims WHERE status IN ('resolved', 'rejected', 'withdrawn')",
    );
    final recentEvidence = await db.rawQuery('''
      SELECT e.id, e.evidence_type, e.title, e.description, e.file_path,
             e.checksum_sha256, e.created_at, c.id AS claim_id,
             c.title AS claim_title, c.claimant_name, c.status AS claim_status
      FROM claim_evidence e
      INNER JOIN rights_claims c ON c.id = e.claim_id
      ORDER BY e.created_at DESC
      LIMIT 20
    ''');
    return RightsReportSummary(
      generatedAt: DateTime.now(),
      holders: counts[0],
      ownerships: counts[1],
      licenses: counts[2],
      totalClaims: counts[3],
      evidenceItems: counts[4],
      openClaims: (openRows.first['c'] as num).toInt(),
      resolvedClaims: (resolvedRows.first['c'] as num).toInt(),
      recentEvidence: recentEvidence,
    );
  }
}
