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
    if (id == null) {
      values['id'] = 'distribution_${DateTime.now().microsecondsSinceEpoch}';
      values['created_at'] = now;
      await db.insert('distribution_connections', values);
    } else {
      await db.update('distribution_connections', values, where: 'id = ?', whereArgs: [id]);
    }
  }

  Future<void> delete(String id) async =>
      (await _db).delete('distribution_connections', where: 'id = ?', whereArgs: [id]);
}
