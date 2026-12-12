import 'package:sqflite/sqflite.dart';
import 'my_space_service.dart';

/// Vendor-owned visual stamps used only by E-Stamp agreements.
class VendorStampService {
  VendorStampService._();
  static final instance = VendorStampService._();
  static const _table = 'vendor_stamps';
  Future<Database> get _database => MySpaceService.instance.database;

  Future<List<Map<String, Object?>>> getVendorStamps({int? vendorCityId}) async {
    final db = await _database;
    return (await db.query(
      _table,
      where: vendorCityId == null ? null : 'vendor_city_id = ?',
      whereArgs: vendorCityId == null ? null : [vendorCityId],
      orderBy: 'updated_at DESC',
    )).map((row) => Map<String, Object?>.from(row)).toList();
  }

  Future<int> saveVendorStamp(Map<String, Object?> stamp) async {
    final db = await _database;
    final now = DateTime.now().toIso8601String();
    final vendorCityId = (stamp['vendor_city_id'] as num?)?.toInt();
    final values = <String, Object?>{
      'vendor_city_id': vendorCityId,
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
    if (vendorCityId == null || vendorCityId <= 0) {
      throw const FormatException('Please select an E-Stamp vendor for this stamp.');
    }
    final vendors = await db.query('estamp_vendors', columns: ['id'],
        where: 'id = ?', whereArgs: [vendorCityId], limit: 1);
    if (vendors.isEmpty) {
      throw const FormatException('The selected E-Stamp vendor no longer exists.');
    }
    final id = (stamp['id'] as num?)?.toInt();
    if (id == null) {
      values['created_at'] = now;
      return db.insert(_table, values);
    }
    final updated = await db.update(_table, values, where: 'id = ?', whereArgs: [id]);
    if (updated == 0) throw StateError('The vendor stamp no longer exists.');
    return id;
  }

  Future<void> deleteVendorStamp(int id) async {
    final db = await _database;
    await db.delete(_table, where: 'id = ?', whereArgs: [id]);
  }

  Future<Map<String, Object?>?> getVendorStamp(int id) async {
    final db = await _database;
    final rows = await db.query(_table, where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : Map<String, Object?>.from(rows.first);
  }
}
