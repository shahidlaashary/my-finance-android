import 'dart:math';

import 'package:sqflite/sqflite.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';

class IndustryPartnersService {
  IndustryPartnersService({Future<Database> Function()? databaseProvider})
      : _databaseProvider = databaseProvider ??
            (() async => MySpaceService.instance.database);

  final Future<Database> Function() _databaseProvider;
  Future<Database> get _db => _databaseProvider();

  String _id(String prefix) =>
      '$prefix${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(99999)}';
  String _now() => DateTime.now().toUtc().toIso8601String();

  Future<void> _validateEmail(String? email) async {
    final preferences = await SharedPreferences.getInstance();
    if (!(preferences.getBool('workspace_partner_require_email') ?? false)) return;
    final value = email?.trim() ?? '';
    if (value.isEmpty || !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value)) {
      throw ArgumentError('A valid contact email is required by Workspace Partner Controls.');
    }
  }

  Future<void> _validateUniqueName(
    DatabaseExecutor executor,
    String table,
    String name, {
    String? excludingId,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    if (!(preferences.getBool('workspace_partner_duplicate_check') ?? true)) return;
    const allowedTables = {'companies', 'labels', 'publishers', 'distributors'};
    if (!allowedTables.contains(table)) {
      throw ArgumentError('Unsupported partner type.');
    }
    final rows = await executor.query(
      table,
      columns: ['id'],
      where: "name = ? COLLATE NOCASE${excludingId == null ? '' : ' AND id != ?'}",
      whereArgs: excludingId == null ? [name.trim()] : [name.trim(), excludingId],
      limit: 1,
    );
    if (rows.isNotEmpty) {
      throw ArgumentError('A $table record with this name already exists.');
    }
  }

  Future<void> _validateCompany(DatabaseExecutor executor, String companyId) async {
    final rows = await executor.query(
      'companies',
      columns: ['id'],
      where: 'id = ?',
      whereArgs: [companyId.trim()],
      limit: 1,
    );
    if (rows.isEmpty) throw ArgumentError('Selected Company does not exist.');
  }

  Future<void> createCompany(
    String name, {
    String? contactPerson,
    String? email,
    String? phone,
    String? website,
    String? address,
    String? country,
    String? notes,
  }) async {
    final value = name.trim();
    if (value.isEmpty) throw ArgumentError('Company name is required.');
    await _validateEmail(email);
    final db = await _db;
    await _validateUniqueName(db, 'companies', value);
    final now = _now();
    await db.insert('companies', {
      'id': _id('companies'),
      'name': value,
      'contact_person': contactPerson,
      'email': email,
      'phone': phone,
      'website': website,
      'address': address,
      'country': country,
      'notes': notes,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> updateCompany(
    String id,
    String name, {
    String? contactPerson,
    String? email,
    String? phone,
    String? website,
    String? address,
    String? country,
    String? notes,
  }) async {
    final value = name.trim();
    if (id.trim().isEmpty || value.isEmpty) {
      throw ArgumentError('Company ID and name are required.');
    }
    await _validateEmail(email);
    final db = await _db;
    await _validateUniqueName(db, 'companies', value, excludingId: id);
    await db.update('companies', {
      'name': value,
      'contact_person': contactPerson?.trim(),
      'email': email?.trim(),
      'phone': phone?.trim(),
      'website': website?.trim(),
      'address': address?.trim(),
      'country': country?.trim(),
      'notes': notes?.trim(),
      'updated_at': _now(),
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> createLabel(
    String name, {
    required String companyId,
    String? website,
    String? contactPerson,
    String? email,
    String? phone,
    String? notes,
  }) async {
    final value = name.trim();
    if (value.isEmpty || companyId.trim().isEmpty) {
      throw ArgumentError('Label name and Company are required.');
    }
    await _validateEmail(email);
    final db = await _db;
    await _validateUniqueName(db, 'labels', value);
    await _validateCompany(db, companyId);
    final now = _now();
    await db.insert('labels', {
      'id': _id('labels'),
      'name': value,
      'company_id': companyId.trim(),
      'website': website,
      'contact_person': contactPerson,
      'email': email,
      'phone': phone,
      'notes': notes,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> updateLabel(
    String id,
    String name, {
    required String companyId,
    String? website,
    String? contactPerson,
    String? email,
    String? phone,
    String? notes,
  }) async {
    final value = name.trim();
    if (id.trim().isEmpty || value.isEmpty || companyId.trim().isEmpty) {
      throw ArgumentError('Label ID, name and Company are required.');
    }
    await _validateEmail(email);
    final db = await _db;
    await _validateUniqueName(db, 'labels', value, excludingId: id);
    await _validateCompany(db, companyId);
    await db.transaction((txn) async {
      await txn.update('labels', {
        'name': value,
        'company_id': companyId.trim(),
        'website': website?.trim(),
        'contact_person': contactPerson?.trim(),
        'email': email?.trim(),
        'phone': phone?.trim(),
        'notes': notes?.trim(),
        'updated_at': _now(),
      }, where: 'id = ?', whereArgs: [id]);
      await txn.update(
        'releases',
        {'company_id': companyId.trim(), 'updated_at': _now()},
        where: 'label_id = ?',
        whereArgs: [id],
      );
    });
  }

  Future<void> createPublisher(
    String name, {
    String? website,
    String? contactPerson,
    String? email,
    String? phone,
    String? address,
    String? country,
    String? contact,
    String? notes,
  }) async {
    final value = name.trim();
    if (value.isEmpty) throw ArgumentError('Publisher name is required.');
    await _validateEmail(email);
    final db = await _db;
    await _validateUniqueName(db, 'publishers', value);
    final now = _now();
    await db.insert('publishers', {
      'id': _id('publishers'),
      'name': value,
      'website': website,
      'contact_person': contactPerson,
      'email': email,
      'phone': phone,
      'address': address,
      'country': country,
      'contact': contact,
      'notes': notes,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> updatePublisher(
    String id,
    String name, {
    String? website,
    String? contactPerson,
    String? email,
    String? phone,
    String? address,
    String? country,
    String? contact,
    String? notes,
  }) async {
    final value = name.trim();
    if (id.trim().isEmpty || value.isEmpty) {
      throw ArgumentError('Publisher ID and name are required.');
    }
    await _validateEmail(email);
    final db = await _db;
    await _validateUniqueName(db, 'publishers', value, excludingId: id);
    await db.update('publishers', {
      'name': value,
      'website': website?.trim(),
      'contact_person': contactPerson?.trim(),
      'email': email?.trim(),
      'phone': phone?.trim(),
      'address': address?.trim(),
      'country': country?.trim(),
      'contact': contact?.trim(),
      'notes': notes?.trim(),
      'updated_at': _now(),
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> createDistributor(
    String name, {
    String? website,
    String? portalUrl,
    String? contactPerson,
    String? email,
    String? phone,
    String? address,
    String? country,
    String? contact,
    String? notes,
  }) async {
    final value = name.trim();
    if (value.isEmpty) throw ArgumentError('Distributor name is required.');
    await _validateEmail(email);
    final db = await _db;
    await _validateUniqueName(db, 'distributors', value);
    final now = _now();
    await db.insert('distributors', {
      'id': _id('distributors'),
      'name': value,
      'website': website,
      'portal_url': portalUrl,
      'contact_person': contactPerson,
      'email': email,
      'phone': phone,
      'address': address,
      'country': country,
      'contact': contact,
      'notes': notes,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> updateDistributor(
    String id,
    String name, {
    String? website,
    String? portalUrl,
    String? contactPerson,
    String? email,
    String? phone,
    String? address,
    String? country,
    String? contact,
    String? notes,
  }) async {
    final value = name.trim();
    if (id.trim().isEmpty || value.isEmpty) {
      throw ArgumentError('Distributor ID and name are required.');
    }
    await _validateEmail(email);
    final db = await _db;
    await _validateUniqueName(db, 'distributors', value, excludingId: id);
    await db.update('distributors', {
      'name': value,
      'website': website?.trim(),
      'portal_url': portalUrl?.trim(),
      'contact_person': contactPerson?.trim(),
      'email': email?.trim(),
      'phone': phone?.trim(),
      'address': address?.trim(),
      'country': country?.trim(),
      'contact': contact?.trim(),
      'notes': notes?.trim(),
      'updated_at': _now(),
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, Object?>>> labels() async =>
      (await _db).rawQuery('''
        SELECT l.*, c.name AS company_name
        FROM labels l JOIN companies c ON c.id = l.company_id
        ORDER BY l.name COLLATE NOCASE
      ''');

  Future<List<Map<String, Object?>>> companies() async =>
      (await _db).query('companies', orderBy: 'name COLLATE NOCASE');

  Future<List<Map<String, Object?>>> publishers() async =>
      (await _db).query('publishers', orderBy: 'name COLLATE NOCASE');

  Future<List<Map<String, Object?>>> distributors() async =>
      (await _db).query('distributors', orderBy: 'name COLLATE NOCASE');


  Future<void> bulkDeleteRecords(Map<String, List<String>> selections) async {
    final db = await _db;
    await db.transaction((txn) async {
      for (final entry in selections.entries) {
        final ids = entry.value.toSet().where((id) => id.trim().isNotEmpty).toList();
        if (ids.isEmpty) continue;
        final marks = List.filled(ids.length, '?').join(',');
        switch (entry.key) {
          case 'Label':
            await txn.update('releases',
              {'label_id': null, 'company_id': null, 'updated_at': _now()},
              where: 'label_id IN ($marks)', whereArgs: ids);
            await txn.delete('labels', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Company':
            await txn.update('releases', {'company_id': null},
              where: 'company_id IN ($marks)', whereArgs: ids);
            await txn.delete('companies', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Distributor':
            await txn.update('releases', {'distributor_id': null},
              where: 'distributor_id IN ($marks)', whereArgs: ids);
            await txn.delete('distributors', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Publisher':
            await txn.rawUpdate('''
              UPDATE compositions SET publisher_name = NULL
              WHERE id IN (
                SELECT composition_id FROM composition_publishers
                WHERE publisher_id IN ($marks)
              )
            ''', ids);
            await txn.update('composition_publishers', {'publisher_id': null},
              where: 'publisher_id IN ($marks)', whereArgs: ids);
            await txn.delete('publishers', where: 'id IN ($marks)', whereArgs: ids);
            break;
          default:
            throw ArgumentError('Unsupported Industry Partner record type: ${entry.key}');
        }
      }
    });
  }

  Future<void> deleteRecord(String kind, String id) async {
    if (id.trim().isEmpty) throw ArgumentError('Record ID is required.');
    final db = await _db;
    await db.transaction((txn) async {
      switch (kind) {
        case 'Label':
          await txn.update(
            'releases',
            {'label_id': null, 'company_id': null, 'updated_at': _now()},
            where: 'label_id = ?',
            whereArgs: [id],
          );
          await txn.delete('labels', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Company':
          await txn.delete('companies', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Distributor':
          await txn.delete('distributors', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Publisher':
          await txn.rawUpdate('''
            UPDATE compositions SET publisher_name = NULL
            WHERE id IN (
              SELECT composition_id FROM composition_publishers
              WHERE publisher_id = ?
            )
          ''', [id]);
          await txn.delete('publishers', where: 'id = ?', whereArgs: [id]);
          break;
        default:
          throw ArgumentError('Unsupported Industry Partner record type.');
      }
    });
  }
  Future<List<Map<String, Object?>>> releasesForLabel(String labelId) async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count
        FROM releases r
        LEFT JOIN labels l ON l.id = r.label_id
        LEFT JOIN companies c ON c.id = r.company_id
        LEFT JOIN distributors d ON d.id = r.distributor_id
        WHERE r.label_id = ? ORDER BY r.release_number DESC
      ''', [labelId]);

}
).hasMatch(value)) {
      throw ArgumentError('A valid contact email is required by Workspace Partner Controls.');
    }
  }

  Future<void> _validateUniqueName(
    DatabaseExecutor executor,
    String table,
    String name, {
    String? excludingId,
  }) async {
    const allowedTables = {'companies', 'labels', 'publishers', 'distributors'};
    if (!allowedTables.contains(table)) {
      throw ArgumentError('Unsupported partner type.');
    }
    final rows = await executor.query(
      table,
      columns: ['id'],
      where: "name = ? COLLATE NOCASE${excludingId == null ? '' : ' AND id != ?'}",
      whereArgs: excludingId == null ? [name.trim()] : [name.trim(), excludingId],
      limit: 1,
    );
    if (rows.isNotEmpty) {
      throw ArgumentError('A $table record with this name already exists.');
    }
  }

  Future<void> _validateCompany(DatabaseExecutor executor, String companyId) async {
    final rows = await executor.query(
      'companies',
      columns: ['id'],
      where: 'id = ?',
      whereArgs: [companyId.trim()],
      limit: 1,
    );
    if (rows.isEmpty) throw ArgumentError('Selected Company does not exist.');
  }

  Future<void> createCompany(
    String name, {
    String? contactPerson,
    String? email,
    String? phone,
    String? website,
    String? address,
    String? country,
    String? notes,
  }) async {
    final value = name.trim();
    if (value.isEmpty) throw ArgumentError('Company name is required.');
    final db = await _db;
    await _validateUniqueName(db, 'companies', value);
    final now = _now();
    await db.insert('companies', {
      'id': _id('companies'),
      'name': value,
      'contact_person': contactPerson,
      'email': email,
      'phone': phone,
      'website': website,
      'address': address,
      'country': country,
      'notes': notes,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> updateCompany(
    String id,
    String name, {
    String? contactPerson,
    String? email,
    String? phone,
    String? website,
    String? address,
    String? country,
    String? notes,
  }) async {
    final value = name.trim();
    if (id.trim().isEmpty || value.isEmpty) {
      throw ArgumentError('Company ID and name are required.');
    }
    final db = await _db;
    await _validateUniqueName(db, 'companies', value, excludingId: id);
    await db.update('companies', {
      'name': value,
      'contact_person': contactPerson?.trim(),
      'email': email?.trim(),
      'phone': phone?.trim(),
      'website': website?.trim(),
      'address': address?.trim(),
      'country': country?.trim(),
      'notes': notes?.trim(),
      'updated_at': _now(),
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> createLabel(
    String name, {
    required String companyId,
    String? website,
    String? contactPerson,
    String? email,
    String? phone,
    String? notes,
  }) async {
    final value = name.trim();
    if (value.isEmpty || companyId.trim().isEmpty) {
      throw ArgumentError('Label name and Company are required.');
    }
    final db = await _db;
    await _validateUniqueName(db, 'labels', value);
    await _validateCompany(db, companyId);
    final now = _now();
    await db.insert('labels', {
      'id': _id('labels'),
      'name': value,
      'company_id': companyId.trim(),
      'website': website,
      'contact_person': contactPerson,
      'email': email,
      'phone': phone,
      'notes': notes,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> updateLabel(
    String id,
    String name, {
    required String companyId,
    String? website,
    String? contactPerson,
    String? email,
    String? phone,
    String? notes,
  }) async {
    final value = name.trim();
    if (id.trim().isEmpty || value.isEmpty || companyId.trim().isEmpty) {
      throw ArgumentError('Label ID, name and Company are required.');
    }
    final db = await _db;
    await _validateUniqueName(db, 'labels', value, excludingId: id);
    await _validateCompany(db, companyId);
    await db.transaction((txn) async {
      await txn.update('labels', {
        'name': value,
        'company_id': companyId.trim(),
        'website': website?.trim(),
        'contact_person': contactPerson?.trim(),
        'email': email?.trim(),
        'phone': phone?.trim(),
        'notes': notes?.trim(),
        'updated_at': _now(),
      }, where: 'id = ?', whereArgs: [id]);
      await txn.update(
        'releases',
        {'company_id': companyId.trim(), 'updated_at': _now()},
        where: 'label_id = ?',
        whereArgs: [id],
      );
    });
  }

  Future<void> createPublisher(
    String name, {
    String? website,
    String? contactPerson,
    String? email,
    String? phone,
    String? address,
    String? country,
    String? contact,
    String? notes,
  }) async {
    final value = name.trim();
    if (value.isEmpty) throw ArgumentError('Publisher name is required.');
    final db = await _db;
    await _validateUniqueName(db, 'publishers', value);
    final now = _now();
    await db.insert('publishers', {
      'id': _id('publishers'),
      'name': value,
      'website': website,
      'contact_person': contactPerson,
      'email': email,
      'phone': phone,
      'address': address,
      'country': country,
      'contact': contact,
      'notes': notes,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> updatePublisher(
    String id,
    String name, {
    String? website,
    String? contactPerson,
    String? email,
    String? phone,
    String? address,
    String? country,
    String? contact,
    String? notes,
  }) async {
    final value = name.trim();
    if (id.trim().isEmpty || value.isEmpty) {
      throw ArgumentError('Publisher ID and name are required.');
    }
    final db = await _db;
    await _validateUniqueName(db, 'publishers', value, excludingId: id);
    await db.update('publishers', {
      'name': value,
      'website': website?.trim(),
      'contact_person': contactPerson?.trim(),
      'email': email?.trim(),
      'phone': phone?.trim(),
      'address': address?.trim(),
      'country': country?.trim(),
      'contact': contact?.trim(),
      'notes': notes?.trim(),
      'updated_at': _now(),
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> createDistributor(
    String name, {
    String? website,
    String? portalUrl,
    String? contactPerson,
    String? email,
    String? phone,
    String? address,
    String? country,
    String? contact,
    String? notes,
  }) async {
    final value = name.trim();
    if (value.isEmpty) throw ArgumentError('Distributor name is required.');
    final db = await _db;
    await _validateUniqueName(db, 'distributors', value);
    final now = _now();
    await db.insert('distributors', {
      'id': _id('distributors'),
      'name': value,
      'website': website,
      'portal_url': portalUrl,
      'contact_person': contactPerson,
      'email': email,
      'phone': phone,
      'address': address,
      'country': country,
      'contact': contact,
      'notes': notes,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> updateDistributor(
    String id,
    String name, {
    String? website,
    String? portalUrl,
    String? contactPerson,
    String? email,
    String? phone,
    String? address,
    String? country,
    String? contact,
    String? notes,
  }) async {
    final value = name.trim();
    if (id.trim().isEmpty || value.isEmpty) {
      throw ArgumentError('Distributor ID and name are required.');
    }
    final db = await _db;
    await _validateUniqueName(db, 'distributors', value, excludingId: id);
    await db.update('distributors', {
      'name': value,
      'website': website?.trim(),
      'portal_url': portalUrl?.trim(),
      'contact_person': contactPerson?.trim(),
      'email': email?.trim(),
      'phone': phone?.trim(),
      'address': address?.trim(),
      'country': country?.trim(),
      'contact': contact?.trim(),
      'notes': notes?.trim(),
      'updated_at': _now(),
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, Object?>>> labels() async =>
      (await _db).rawQuery('''
        SELECT l.*, c.name AS company_name
        FROM labels l JOIN companies c ON c.id = l.company_id
        ORDER BY l.name COLLATE NOCASE
      ''');

  Future<List<Map<String, Object?>>> companies() async =>
      (await _db).query('companies', orderBy: 'name COLLATE NOCASE');

  Future<List<Map<String, Object?>>> publishers() async =>
      (await _db).query('publishers', orderBy: 'name COLLATE NOCASE');

  Future<List<Map<String, Object?>>> distributors() async =>
      (await _db).query('distributors', orderBy: 'name COLLATE NOCASE');


  Future<void> bulkDeleteRecords(Map<String, List<String>> selections) async {
    final db = await _db;
    await db.transaction((txn) async {
      for (final entry in selections.entries) {
        final ids = entry.value.toSet().where((id) => id.trim().isNotEmpty).toList();
        if (ids.isEmpty) continue;
        final marks = List.filled(ids.length, '?').join(',');
        switch (entry.key) {
          case 'Label':
            await txn.update('releases',
              {'label_id': null, 'company_id': null, 'updated_at': _now()},
              where: 'label_id IN ($marks)', whereArgs: ids);
            await txn.delete('labels', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Company':
            await txn.update('releases', {'company_id': null},
              where: 'company_id IN ($marks)', whereArgs: ids);
            await txn.delete('companies', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Distributor':
            await txn.update('releases', {'distributor_id': null},
              where: 'distributor_id IN ($marks)', whereArgs: ids);
            await txn.delete('distributors', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Publisher':
            await txn.rawUpdate('''
              UPDATE compositions SET publisher_name = NULL
              WHERE id IN (
                SELECT composition_id FROM composition_publishers
                WHERE publisher_id IN ($marks)
              )
            ''', ids);
            await txn.update('composition_publishers', {'publisher_id': null},
              where: 'publisher_id IN ($marks)', whereArgs: ids);
            await txn.delete('publishers', where: 'id IN ($marks)', whereArgs: ids);
            break;
          default:
            throw ArgumentError('Unsupported Industry Partner record type: ${entry.key}');
        }
      }
    });
  }

  Future<void> deleteRecord(String kind, String id) async {
    if (id.trim().isEmpty) throw ArgumentError('Record ID is required.');
    final db = await _db;
    await db.transaction((txn) async {
      switch (kind) {
        case 'Label':
          await txn.update(
            'releases',
            {'label_id': null, 'company_id': null, 'updated_at': _now()},
            where: 'label_id = ?',
            whereArgs: [id],
          );
          await txn.delete('labels', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Company':
          await txn.delete('companies', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Distributor':
          await txn.delete('distributors', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Publisher':
          await txn.rawUpdate('''
            UPDATE compositions SET publisher_name = NULL
            WHERE id IN (
              SELECT composition_id FROM composition_publishers
              WHERE publisher_id = ?
            )
          ''', [id]);
          await txn.delete('publishers', where: 'id = ?', whereArgs: [id]);
          break;
        default:
          throw ArgumentError('Unsupported Industry Partner record type.');
      }
    });
  }
  Future<List<Map<String, Object?>>> releasesForLabel(String labelId) async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count
        FROM releases r
        LEFT JOIN labels l ON l.id = r.label_id
        LEFT JOIN companies c ON c.id = r.company_id
        LEFT JOIN distributors d ON d.id = r.distributor_id
        WHERE r.label_id = ? ORDER BY r.release_number DESC
      ''', [labelId]);

}
