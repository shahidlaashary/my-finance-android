import 'package:sqflite/sqflite.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';

/// Stores distributor/integration connection settings and supported platform links.
/// Credential values are kept in secure storage, separate from ordinary catalog metadata.
class DistributionManagementService {
  Future<Database> get _db => MySpaceService.instance.database;
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();

  Future<bool> hasSecret(String connectionId, String field) async =>
      (await _secureStorage.read(key: 'distribution.$connectionId.$field'))?.isNotEmpty == true;
  Future<List<Map<String, Object?>>> connections() async =>
      (await _db).query('distribution_connections', orderBy: 'updated_at DESC');

  Future<void> save({
    String? id, required String method, required String name,
    required String providerId, required String accountLabel,
    required String endpointUrl, required String authType,
    required String clientId, required String scopes, required bool enabled,
    String authorizationUrl = '', String tokenUrl = '', String redirectUri = '',
    String apiKey = '', String clientSecret = '', String username = '', String password = '',
    List<String> supportedPlatformIds = const [],
  }) async {
    final db = await _db;
    final now = DateTime.now().toUtc().toIso8601String();
    final values = <String, Object?>{
      'method': method, 'name': name.trim(), 'provider_id': providerId,
      'account_label': accountLabel.trim(), 'endpoint_url': endpointUrl.trim(),
      'auth_type': authType, 'client_id': clientId.trim(),
      'authorization_url': authorizationUrl.trim(), 'token_url': tokenUrl.trim(),
      'redirect_uri': redirectUri.trim(), 'scopes': scopes.trim(),
      'is_enabled': enabled ? 1 : 0, 'connection_status': 'backend_pending',
      'updated_at': now,
    };
    final connectionId = id ?? 'distribution_${DateTime.now().microsecondsSinceEpoch}';
    values['id'] = connectionId;
    final secrets = <String, String>{
      'api_key': apiKey, 'client_secret': clientSecret,
      'username': username, 'password': password,
    };
    for (final entry in secrets.entries) {
      if (entry.value.isNotEmpty) {
        await _secureStorage.write(
          key: 'distribution.$connectionId.${entry.key}', value: entry.value);
      }
    }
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

  Future<List<String>> supportedPlatformIds(String connectionId) async {
    final rows = await (await _db).query(
      'distribution_connection_platforms',
      columns: ['platform_id'],
      where: 'connection_id = ?',
      whereArgs: [connectionId],
    );
    return rows.map((row) => row['platform_id'].toString()).toList();
  }

  Future<void> delete(String id) async {
    await (await _db).delete('distribution_connections', where: 'id = ?', whereArgs: [id]);
    for (final field in ['api_key', 'client_secret', 'username', 'password']) {
      await _secureStorage.delete(key: 'distribution.$id.$field');
    }
  }
}
