import 'dart:math';

import 'package:sqflite/sqflite.dart';

import 'package:my_finance/modules/space/services/my_space_service.dart';

/// Independent composition registry for musical works.
class CompositionService {
  CompositionService({Future<Database> Function()? databaseProvider})
      : _databaseProvider = databaseProvider ?? (() async => MySpaceService.instance.database);

  final Future<Database> Function() _databaseProvider;
  Future<Database> get _db => _databaseProvider();

  String _id() => 'compositions${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(99999)}';
  String _now() => DateTime.now().toUtc().toIso8601String();

  Future<int> _nextNumber(Transaction txn) async {
    final rows = await txn.query('id_sequences',
      columns: ['next_value'], where: 'entity_type = ?', whereArgs: ['compositions'], limit: 1);
    if (rows.isEmpty) {
      await txn.insert('id_sequences', {
        'entity_type': 'compositions', 'next_value': 2, 'updated_at': _now(),
      });
      return 1;
    }
    final value = (rows.first['next_value'] as num).toInt();
    await txn.update('id_sequences', {'next_value': value + 1, 'updated_at': _now()},
      where: 'entity_type = ?', whereArgs: ['compositions']);
    return value;
  }

  Future<List<Map<String, Object?>>> compositions() async =>
      (await _db).rawQuery('''
        SELECT c.*,
          (SELECT GROUP_CONCAT(a.display_name, ', ')
           FROM composition_credits cc JOIN artists a ON a.id = cc.artist_id
           WHERE cc.composition_id = c.id AND cc.credit_role = 'composer') AS composers,
          (SELECT GROUP_CONCAT(a.display_name, ', ')
           FROM composition_credits cc JOIN artists a ON a.id = cc.artist_id
           WHERE cc.composition_id = c.id AND cc.credit_role = 'lyricist') AS lyricists,
          cp.company_id AS publisher_company_id,
          COALESCE(pc.name, c.publisher_name) AS publisher_name
        FROM compositions c
        LEFT JOIN composition_publishers cp ON cp.composition_id = c.id
        LEFT JOIN companies pc ON pc.id = cp.company_id
        LEFT JOIN composition_publishers cp ON cp.composition_id = c.id
        LEFT JOIN companies pc ON pc.id = cp.company_id
        ORDER BY c.composition_number DESC
      ''');

  Future<String> createComposition({
    required String title,
    String? iswc,
    String? publisherName,
    String? publisherCompanyId,
    String? notes,
    Map<String, List<String>> credits = const {},
  }) async {
    final name = title.trim();
    final code = iswc?.trim().toUpperCase();
    if (name.isEmpty) throw ArgumentError('Composition title is required.');
    if (code != null && code.isNotEmpty &&
        !RegExp(r'^T-[0-9]{3}\.[0-9]{3}\.[0-9]{3}-[0-9X]$').hasMatch(code)) {
      throw ArgumentError('ISWC must use the standard T-XXX.XXX.XXX-X format.');
    }
    final db = await _db;
    final id = _id();
    await db.transaction((txn) async {
      final now = _now();
      final number = await _nextNumber(txn);
      await txn.insert('compositions', {
        'id': id, 'composition_number': number, 'title': name,
        'iswc': code == null || code.isEmpty ? null : code,
        'publisher_name': publisherName?.trim().isEmpty == true ? null : publisherName?.trim(),
        'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
        'created_at': now, 'updated_at': now,
      });
      if (publisherCompanyId != null && publisherCompanyId.trim().isNotEmpty) {
        await txn.insert('composition_publishers', {
          'composition_id': id, 'company_id': publisherCompanyId.trim(),
        });
      }
      await _replaceCredits(txn, id, credits);
    });
    return id;
  }

  Future<void> updateComposition({
    required String id,
    required String title,
    String? iswc,
    String? publisherName,
    String? publisherCompanyId,
    String? notes,
    Map<String, List<String>>? credits,
  }) async {
    final name = title.trim();
    final code = iswc?.trim().toUpperCase();
    if (id.trim().isEmpty || name.isEmpty) throw ArgumentError('Composition ID and title are required.');
    if (code != null && code.isNotEmpty &&
        !RegExp(r'^T-[0-9]{3}\.[0-9]{3}\.[0-9]{3}-[0-9X]$').hasMatch(code)) {
      throw ArgumentError('ISWC must use the standard T-XXX.XXX.XXX-X format.');
    }
    final db = await _db;
    await db.transaction((txn) async {
      final changed = await txn.update('compositions', {
        'title': name,
        'iswc': code == null || code.isEmpty ? null : code,
        'publisher_name': publisherName?.trim().isEmpty == true ? null : publisherName?.trim(),
        'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
        'updated_at': _now(),
      }, where: 'id = ?', whereArgs: [id]);
      if (changed == 0) throw ArgumentError('Composition was not found.');
      await txn.delete('composition_publishers', where: 'composition_id = ?', whereArgs: [id]);
      if (publisherCompanyId != null && publisherCompanyId.trim().isNotEmpty) {
        await txn.insert('composition_publishers', {
          'composition_id': id, 'company_id': publisherCompanyId.trim(),
        });
      }
      if (credits != null) await _replaceCredits(txn, id, credits);
    });
  }

  Future<List<Map<String, Object?>>> creditsForComposition(String id) async =>
      (await _db).rawQuery('''
        SELECT a.id AS artist_id, a.display_name, cc.credit_role, cc.position
        FROM composition_credits cc JOIN artists a ON a.id = cc.artist_id
        WHERE cc.composition_id = ? ORDER BY cc.credit_role, cc.position
      ''', [id]);

  Future<void> replaceCompositionCredits(String id, Map<String, List<String>> credits) async {
    final db = await _db;
    await db.transaction((txn) async {
      await _replaceCredits(txn, id, credits);
      await txn.update('compositions', {'updated_at': _now()}, where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<void> _replaceCredits(Transaction txn, String id, Map<String, List<String>> credits) async {
    await txn.delete('composition_credits', where: 'composition_id = ?', whereArgs: [id]);
    for (final role in ['composer', 'lyricist']) {
      var position = 0;
      for (final artistId in (credits[role] ?? const <String>[]).toSet()) {
        await txn.insert('composition_credits', {
          'composition_id': id, 'artist_id': artistId,
          'credit_role': role, 'position': position++,
        });
      }
    }
  }

  Future<void> deleteComposition(String id) async =>
      (await _db).delete('compositions', where: 'id = ?', whereArgs: [id]);

  Future<void> bulkUpdateNotes(List<String> ids, String notes) async {
    final values = ids.toSet().where((id) => id.trim().isNotEmpty).toList();
    if (values.isEmpty) return;
    final marks = List.filled(values.length, '?').join(',');
    await (await _db).update('compositions', {
      'notes': notes.trim().isEmpty ? null : notes.trim(),
      'updated_at': _now(),
    }, where: 'id IN ($marks)', whereArgs: values);
  }

  Future<void> deleteCompositions(List<String> ids) async {
    final values = ids.toSet().where((id) => id.trim().isNotEmpty).toList();
    if (values.isEmpty) return;
    final marks = List.filled(values.length, '?').join(',');
    await (await _db).delete('compositions', where: 'id IN ($marks)', whereArgs: values);
  }
}
