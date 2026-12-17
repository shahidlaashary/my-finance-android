import 'package:sqflite/sqflite.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';

class DistributionManagementService {
  Future<Database> get _db => MySpaceService.instance.database;
  Future<List<Map<String, Object?>>> connections() async =>
      (await _db).query('distribution_connections', orderBy: 'updated_at DESC');

  Future<void> save({
    String? id, required String method, required String name,
    required String providerId, required String accountLabel,
    required String endpointUrl, required String authType,
    required String clientId, required String scopes, required bool enabled,
    List<String> supportedPlatformIds = const [],
  }) async {
    final db = await _db;
    final now = DateTime.now().toUtc().toIso8601String();
    final values = <String, Object?>{
      'method': method, 'name': name.trim(), 'provider_id': providerId,
      'account_label': accountLabel.trim(), 'endpoint_url': endpointUrl.trim(),
      'auth_type': authType, 'client_id': clientId.trim(), 'scopes': scopes.trim(),
      'is_enabled': enabled ? 1 : 0, 'connection_status': 'backend_pending',
      'updated_at': now,
    };
    final connectionId = id ?? 'distribution_${DateTime.now().microsecondsSinceEpoch}';
    values['id'] = connectionId;
    await db.transaction((txn) async {
      if (id == null) {
        values['created_at'] = now;
        await txn.insert('distribution_connections', values);
      } else {
        values.remove('id');
        await txn.update('distribution_connections', values,
            where: 'id = ?', whereArgs: [connectionId]);
      }
      if (method == 'distributor') {
        await txn.delete('distribution_connection_platforms',
            where: 'connection_id = ?', whereArgs: [connectionId]);
        for (final platformId in supportedPlatformIds.toSet()) {
          await txn.insert('distribution_connection_platforms', {
            'connection_id': connectionId,
            'platform_id': platformId,
            'created_at': now,
          });
        }
      }
    });
  }

  Future<List<String>> supportedPlatformIds(String connectionId) async {\n    final rows = await (await _db).query(\n      'distribution_connection_platforms',\n      columns: ['platform_id'],\n      where: 'connection_id = ?',\n      whereArgs: [connectionId],\n    );\n    return rows.map((row) => row['platform_id'].toString()).toList();\n  }\n\n  Future<void> delete(String id) async =>
      (await _db).delete('distribution_connections', where: 'id = ?', whereArgs: [id]);
}
