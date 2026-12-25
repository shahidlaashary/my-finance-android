import 'package:sqflite/sqflite.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import 'catalog_service.dart';

/// Manages per-release delivery routes and reads delivery attempt history.
/// A route must reference a platform selected for that release and an enabled connection.
class DistributionRoutingService {
  final CatalogService _catalog = CatalogService();

  Future<Database> get _db => MySpaceService.instance.database;

  Future<List<Map<String, Object?>>> releases() => _catalog.releaseCatalog();

  Future<List<Map<String, Object?>>> platforms() => _catalog.platforms();

  Future<List<String>> releasePlatformIds(String releaseId) =>
      _catalog.releasePlatformIds(releaseId);

  Future<List<Map<String, Object?>>> routes(String releaseId) async =>
      (await _db).query(
        'release_distribution_routes',
        where: 'release_id = ?',
        whereArgs: [releaseId],
      );

  Future<List<Map<String, Object?>>> deliveryAttempts() async =>
      (await _db).rawQuery('''
        SELECT attempt.id, attempt.release_id, release.title AS release_title,
          attempt.platform_id, platform.name AS platform_name,
          attempt.delivery_method, attempt.attempt_number, attempt.status,
          attempt.request_reference, attempt.response_summary,
          attempt.error_message, attempt.attempted_at,
          connection.name AS integration_name
        FROM distribution_delivery_attempts attempt
        JOIN releases release ON release.id = attempt.release_id
        JOIN catalog_platforms platform ON platform.id = attempt.platform_id
        LEFT JOIN distribution_connections connection
          ON connection.id = attempt.connection_id
        ORDER BY attempt.attempted_at DESC
      ''');

  Future<List<Map<String, Object?>>> deliveryOverview() async =>
      (await _db).rawQuery('''
        SELECT
          route.release_id,
          release.title AS release_title,
          release.release_number,
          route.platform_id,
          platform.name AS platform_name,
          route.delivery_method,
          route.delivery_status,
          route.connection_id,
          connection.name AS integration_name,
          route.updated_at
        FROM release_distribution_routes route
        JOIN releases release ON release.id = route.release_id
        JOIN catalog_platforms platform ON platform.id = route.platform_id
        LEFT JOIN distribution_connections connection
          ON connection.id = route.connection_id
        ORDER BY route.updated_at DESC, release.title COLLATE NOCASE
      ''');

  Future<void> saveRoute({
    required String releaseId,
    required String platformId,
    required String method,
    String? connectionId,
  }) async {
    if (method != 'direct' && method != 'distributor') {
      throw ArgumentError('Select a valid distribution method.');
    }
    final db = await _db;
    final selected = await db.query(
      'release_platforms',
      columns: ['release_id'],
      where: 'release_id = ? AND platform_id = ?',
      whereArgs: [releaseId, platformId],
      limit: 1,
    );
    if (selected.isEmpty) {
      throw ArgumentError('The store is not selected for this release.');
    }

    if (connectionId != null) {
      final connections = await db.query(
        'distribution_connections',
        columns: ['id'],
        where: 'id = ? AND method = ? AND is_enabled = 1',
        whereArgs: [connectionId, method],
        limit: 1,
      );
      if (connections.isEmpty) {
        throw ArgumentError('Select an enabled integration for this route.');
      }
      if (method == 'direct' &&
          connections.first['provider_id'].toString() != platformId) {
        throw ArgumentError('The direct integration does not belong to this store.');
      }
      if (method == 'distributor') {
        final coverage = await db.query(
          'distribution_connection_platforms',
          columns: ['platform_id'],
          where: 'connection_id = ? AND platform_id = ?',
          whereArgs: [connectionId, platformId],
          limit: 1,
        );
        if (coverage.isEmpty) {
          throw ArgumentError('This distributor is not configured for the selected store.');
        }
      }
    }

    await db.insert(
      'release_distribution_routes',
      {
        'release_id': releaseId,
        'platform_id': platformId,
        'delivery_method': method,
        'connection_id': connectionId,
        'delivery_status': 'awaiting_backend',
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}
