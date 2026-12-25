import 'package:sqflite/sqflite.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';

/// Vendor-owned visual stamps used only by E-Stamp agreements.
class VendorStampService {
  VendorStampService._();
  static final instance = VendorStampService._();
  static const _table = 'vendor_stamps';
  static const int maxStampsPerVendor = 5;
  Future<Database> get _database => MySpaceService.instance.database;

  Future<List<Map<String, Object?>>> getVendorStamps({int? vendorId}) async {
    final db = await _database;
    return (await db.query(
      _table,
      where: vendorId == null ? null : 'vendor_id = ?',
      whereArgs: vendorId == null ? null : [vendorId],
      orderBy: 'updated_at DESC',
    )).map((row) => Map<String, Object?>.from(row)).toList();
  }

  Future<int> getVendorStampCount(int vendorId) async {
    final db = await _database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) AS count FROM $_table WHERE vendor_id = ?',
      [vendorId],
    );
    return (result.first['count'] as num?)?.toInt() ?? 0;
  }

  Future<int> saveVendorStamp(Map<String, Object?> stamp) async {
    final db = await _database;
    final now = DateTime.now().toIso8601String();
    final vendorId = (stamp['vendor_id'] as num?)?.toInt();
    final values = <String, Object?>{
      'vendor_id': vendorId,
      'name': (stamp['name'] ?? '').toString().trim(),
      'stamp_type': stamp['stamp_type'] ?? 'Rubber Stamp',
      'shape': stamp['shape'] ?? 'Round',
      'text_value': stamp['text_value'] ?? '',
      'image_data': stamp['image_data'] ?? '',
      'ink_color': stamp['ink_color'] ?? '#B3261E',
      'rotation': stamp['rotation'] ?? 0,
      'size_scale': stamp['size_scale'] ?? 1,
      'opacity': stamp['opacity'] ?? 1,
      'updated_at': now,
    };
    if ((values['name'] as String).isEmpty) {
      throw const FormatException('Stamp name is required.');
    }
    if (vendorId == null || vendorId <= 0) {
      throw const FormatException('Please select an E-Stamp vendor for this stamp.');
    }
    final vendors = await db.query('estamp_vendors', columns: ['id'],
        where: 'id = ?', whereArgs: [vendorId], limit: 1);
    if (vendors.isEmpty) {
      throw const FormatException('The selected E-Stamp vendor no longer exists.');
    }
    final id = (stamp['id'] as num?)?.toInt();
    final savedId = await db.transaction((txn) async {
      final countRows = await txn.rawQuery(
        'SELECT COUNT(*) AS count FROM $_table WHERE vendor_id = ?${id == null ? '' : ' AND id != ?'}',
        id == null ? [vendorId] : [vendorId, id],
      );
      final count = (countRows.first['count'] as num?)?.toInt() ?? 0;
      if (count >= maxStampsPerVendor) {
        throw const FormatException('A vendor can have a maximum of 5 stamps.');
      }
      if (id == null) {
        values['created_at'] = now;
        return txn.insert(_table, values);
      }
      final updated = await txn.update(_table, values, where: 'id = ?', whereArgs: [id]);
      if (updated == 0) throw StateError('The vendor stamp no longer exists.');
      return id;
    });
    AppRefreshController.notifyChanged();
    return savedId;
  }

  Future<void> deleteVendorStamp(int id) async {
    final db = await _database;
    await db.delete(_table, where: 'id = ?', whereArgs: [id]);
    AppRefreshController.notifyChanged();
  }

  Future<Map<String, Object?>?> getVendorStamp(int id) async {
    final db = await _database;
    final rows = await db.query(_table, where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : Map<String, Object?>.from(rows.first);
  }
}
