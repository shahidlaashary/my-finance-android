import 'package:sqflite/sqflite.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import 'catalogue_service.dart';

class DistributionRoutingService {
  final CatalogueService _catalogue = CatalogueService();

  Future<Database> get _db => MySpaceService.instance.database;

  Future<List<Map<String, Object?>>> releases() => _catalogue.releaseCatalogue();

  Future<List<Map<String, Object?>>> platforms() => _catalogue.platforms();

  Future<List<String>> releasePlatformIds(String releaseId) =>
      _catalogue.releasePlatformIds(releaseId);

  Future<List<Map<String, Object?>>> routes(String releaseId) async =>
      (await _db).query(
        'release_distribution_routes',
        where: 'release_id = ?',
        whereArgs: [releaseId],
      );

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
