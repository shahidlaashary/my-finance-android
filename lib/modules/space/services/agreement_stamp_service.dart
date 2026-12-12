import 'package:sqflite/sqflite.dart';
import 'my_space_service.dart';

/// Reusable visual stamps stored in the My Space database.
class AgreementStampService {
  AgreementStampService._();
  static final instance = AgreementStampService._();
  static const _table = 'agreement_stamps';
  Future<void>? _ready;

  Future<Database> get _database async {
    final db = await MySpaceService.instance.database;
    _ready ??= _ensureTable(db);
    await _ready;
    return db;
  }

  Future<void> _ensureTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_table (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        vendor_city_id INTEGER NOT NULL,
        stamp_type TEXT NOT NULL DEFAULT 'Rubber Stamp',
        shape TEXT NOT NULL DEFAULT 'Round',
        text_value TEXT NOT NULL DEFAULT '',
        image_data TEXT NOT NULL DEFAULT '',
        ink_color TEXT NOT NULL DEFAULT '#B3261E',
        rotation REAL NOT NULL DEFAULT 0,
        size_scale REAL NOT NULL DEFAULT 1,
        opacity REAL NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    final columns = await db.rawQuery('PRAGMA table_info($_table)');
    if (!columns.any((column) => column['name'] == 'size_scale')) {
      await db.execute('ALTER TABLE $_table ADD COLUMN size_scale REAL NOT NULL DEFAULT 1');
    }
    if (!columns.any((column) => column['name'] == 'vendor_city_id')) {
      // Legacy stamps were created before vendor ownership existed. Keep them
      // unassigned (0) rather than silently attaching them to the wrong vendor.
      await db.execute('ALTER TABLE $_table ADD COLUMN vendor_city_id INTEGER NOT NULL DEFAULT 0');
    }
  }

  Future<List<Map<String, Object?>>> getStamps({int? vendorCityId}) async {
    final db = await _database;
    return (await db.query(
      _table,
      where: vendorCityId == null ? null : 'vendor_city_id = ?',
      whereArgs: vendorCityId == null ? null : [vendorCityId],
      orderBy: 'updated_at DESC',
    ))
        .map((row) => Map<String, Object?>.from(row)).toList();
  }

  Future<int> saveStamp(Map<String, Object?> stamp) async {
    final db = await _database;
    final now = DateTime.now().toIso8601String();
    final values = <String, Object?>{
      'name': (stamp['name'] ?? '').toString().trim(),
      'vendor_city_id': stamp['vendor_city_id'],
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
    if ((values['vendor_city_id'] as int?) == null ||
        (values['vendor_city_id'] as int) <= 0) {
      throw const FormatException('Please select an E-Stamp vendor for this stamp.');
    }
    final id = stamp['id'] as int?;
    if (id == null) {
      values['created_at'] = now;
      return db.insert(_table, values);
    }
    await db.update(_table, values, where: 'id = ?', whereArgs: [id]);
    return id;
  }

  Future<void> deleteStamp(int id) async {
    final db = await _database;
    await db.delete(_table, where: 'id = ?', whereArgs: [id]);
  }

  Future<Map<String, Object?>?> getStamp(int id) async {
    final db = await _database;
    final rows = await db.query(_table, where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : Map<String, Object?>.from(rows.first);
  }
}
