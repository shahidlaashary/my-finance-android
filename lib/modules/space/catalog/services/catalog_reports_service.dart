import 'package:sqflite/sqflite.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';

class CatalogReportSummary {
  const CatalogReportSummary({
    required this.generatedAt,
    required this.artists,
    required this.releases,
    required this.tracks,
    required this.compositions,
    required this.contributors,
    required this.platforms,
    required this.activePlatforms,
    required this.missingUpc,
    required this.missingArtwork,
    required this.missingIsrc,
    required this.releasesWithoutTracks,
    required this.receivedRoyaltyCount,
    required this.payableRoyaltyCount,
    required this.receivedByCurrency,
    required this.payableByCurrency,
    required this.recentReleases,
  });

  final DateTime generatedAt;
  final int artists;
  final int releases;
  final int tracks;
  final int compositions;
  final int contributors;
  final int platforms;
  final int activePlatforms;
  final int missingUpc;
  final int missingArtwork;
  final int missingIsrc;
  final int releasesWithoutTracks;
  final int receivedRoyaltyCount;
  final int payableRoyaltyCount;
  final List<Map<String, Object?>> receivedByCurrency;
  final List<Map<String, Object?>> payableByCurrency;
  final List<Map<String, Object?>> recentReleases;
}

class CatalogReportsService {
  CatalogReportsService({Future<Database> Function()? databaseProvider})
      : _databaseProvider =
            databaseProvider ?? (() async => MySpaceService.instance.database);

  final Future<Database> Function() _databaseProvider;

  Future<CatalogReportSummary> load() async {
    final db = await _databaseProvider();

    Future<int> count(String table) async {
      const allowed = {
        'artists',
        'releases',
        'release_tracks',
        'compositions',
        'catalog_contributors',
        'catalog_platforms',
        'royalty_received',
        'royalty_payable',
      };
      if (!allowed.contains(table)) {
        throw ArgumentError('Unsupported Catalog report table');
      }
      final rows = await db.rawQuery('SELECT COUNT(*) AS c FROM $table');
      return (rows.first['c'] as num).toInt();
    }

    final counts = await Future.wait([
      count('artists'),
      count('releases'),
      count('release_tracks'),
      count('compositions'),
      count('catalog_contributors'),
      count('catalog_platforms'),
      count('royalty_received'),
      count('royalty_payable'),
    ]);

    final quality = await db.rawQuery('''
      SELECT
        COALESCE(SUM(CASE WHEN upc IS NULL OR TRIM(upc) = '' THEN 1 ELSE 0 END), 0) AS missing_upc,
        COALESCE(SUM(CASE WHEN artwork_path IS NULL OR TRIM(artwork_path) = '' THEN 1 ELSE 0 END), 0) AS missing_artwork
      FROM releases
    ''');
    final trackHealth = await db.rawQuery('''
      SELECT
        COALESCE(SUM(CASE WHEN isrc IS NULL OR TRIM(isrc) = '' THEN 1 ELSE 0 END), 0) AS missing_isrc
      FROM release_tracks
    ''');
    final noTrackRows = await db.rawQuery('''
      SELECT COUNT(*) AS c
      FROM releases r
      LEFT JOIN release_tracks t ON t.release_id = r.id
      WHERE t.id IS NULL
    ''');
    final activeRows = await db.rawQuery(
      'SELECT COUNT(*) AS c FROM catalog_platforms WHERE is_active = 1',
    );
    final receivedByCurrency = await db.rawQuery('''
      SELECT currency_code, COUNT(*) AS record_count,
             COALESCE(SUM(gross_amount), 0) AS gross_total,
             COALESCE(SUM(deductions), 0) AS deductions_total,
             COALESCE(SUM(net_amount), 0) AS net_total
      FROM royalty_received
      GROUP BY currency_code
      ORDER BY currency_code
    ''');
    final payableByCurrency = await db.rawQuery('''
      SELECT currency_code, COUNT(*) AS record_count,
             COALESCE(SUM(payable_amount), 0) AS payable_total,
             COALESCE(SUM(paid_amount), 0) AS paid_total,
             COALESCE(SUM(remaining_amount), 0) AS remaining_total
      FROM royalty_payable
      GROUP BY currency_code
      ORDER BY currency_code
    ''');
    final recentReleases = await db.rawQuery('''
      SELECT r.id, r.title, r.release_type, r.release_date, r.upc,
             r.artwork_path, a.display_name AS artist_name,
             COUNT(t.id) AS track_count
      FROM releases r
      LEFT JOIN artists a ON a.id = r.main_artist_id
      LEFT JOIN release_tracks t ON t.release_id = r.id
      GROUP BY r.id
      ORDER BY r.created_at DESC
      LIMIT 10
    ''');

    int value(Map<String, Object?> row, String key) =>
        (row[key] as num?)?.toInt() ?? 0;

    return CatalogReportSummary(
      generatedAt: DateTime.now(),
      artists: counts[0],
      releases: counts[1],
      tracks: counts[2],
      compositions: counts[3],
      contributors: counts[4],
      platforms: counts[5],
      activePlatforms: value(activeRows.first, 'c'),
      receivedRoyaltyCount: counts[6],
      payableRoyaltyCount: counts[7],
      missingUpc: value(quality.first, 'missing_upc'),
      missingArtwork: value(quality.first, 'missing_artwork'),
      missingIsrc: value(trackHealth.first, 'missing_isrc'),
      releasesWithoutTracks: value(noTrackRows.first, 'c'),
      receivedByCurrency: receivedByCurrency,
      payableByCurrency: payableByCurrency,
      recentReleases: recentReleases,
    );
  }
}
