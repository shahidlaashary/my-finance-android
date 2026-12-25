import 'dart:math';
import 'package:sqflite/sqflite.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import 'package:my_finance/modules/space/work/services/agreement_territory_service.dart';

/// Manages rights holders, ownership, licenses, claims and territory links.
/// Rights records use the shared Workspace database and agreement territory catalog.
class RightsManagementService {
  RightsManagementService({Future<Database> Function()? databaseProvider})
      : _databaseProvider = databaseProvider ?? (() => MySpaceService.instance.database);

  final Future<Database> Function() _databaseProvider;
  Future<Database> get _db => _databaseProvider();
  String _id(String prefix) => '$prefix${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(99999)}';
  String _now() => DateTime.now().toUtc().toIso8601String();

  Future<void> ensureDefaultTerritories() async {
    final db = await _db;
    final now = _now();
    await db.transaction((txn) async {
      // Add only missing built-in names. Existing records (including user edits)
      // keep their IDs, types, parent regions, and other stored values.
      final existingRows = await txn.query(
        'catalog_territories',
        columns: ['name'],
      );
      final existingNames = existingRows
          .map((row) => row['name'].toString().toLowerCase())
          .toSet();

      for (final entry in AgreementTerritoryService.regions.entries.take(6)) {
        final regionKey = entry.key.toLowerCase();
        if (existingNames.add(regionKey)) {
          await txn.insert('catalog_territories', {
            'id': _id('territory'), 'name': entry.key,
            'territory_type': 'region', 'parent_region': null,
            'created_at': now, 'updated_at': now,
          });
        }

        for (final country in entry.value) {
          // Territory names are globally unique; never duplicate or re-parent
          // a country that already exists in the user's catalog.
          if (!existingNames.add(country.toLowerCase())) continue;
          await txn.insert('catalog_territories', {
            'id': _id('territory'), 'name': country,
            'territory_type': 'country', 'parent_region': entry.key,
            'created_at': now, 'updated_at': now,
          });
        }
      }
    });
  }

  Future<List<Map<String, Object?>>> territories() async {
    await ensureDefaultTerritories();
    return (await _db).query('catalog_territories',
      orderBy: "CASE territory_type WHEN 'region' THEN 0 ELSE 1 END, name COLLATE NOCASE");
  }

  Future<void> saveTerritory({
    String? id, required String name, required String type, String? parentRegion,
  }) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) throw ArgumentError('Territory name is required.');
    if (type != 'region' && type != 'country') {
      throw ArgumentError('Territory type must be Region or Country.');
    }
    final parent = parentRegion?.trim();
    if (type == 'country' && (parent == null || parent.isEmpty)) {
      throw ArgumentError('Select a parent region for this country.');
    }
    final db = await _db;
    if (type == 'country') {
      final parentRows = await db.query('catalog_territories',
        columns: ['id'], where: "name = ? AND territory_type = 'region'",
        whereArgs: [parent], limit: 1);
      if (parentRows.isEmpty) throw ArgumentError('Selected region does not exist.');
    }
    final now = _now();
    if (id == null) {
      await db.insert('catalog_territories', {
        'id': _id('territory'), 'name': cleanName, 'territory_type': type,
        'parent_region': type == 'country' ? parent : null,
        'created_at': now, 'updated_at': now,
      });
    } else {
      await db.transaction((txn) async {
        final current = await txn.query('catalog_territories',
          columns: ['name', 'territory_type'],
          where: 'id = ?', whereArgs: [id], limit: 1);
        if (current.isEmpty) throw ArgumentError('Territory was not found.');
        final oldName = current.first['name'].toString();
        final oldType = current.first['territory_type'].toString();
        if (oldType == 'region' && type == 'country') {
          final children = await txn.query('catalog_territories',
            columns: ['id'], where: 'parent_region = ?', whereArgs: [oldName], limit: 1);
          if (children.isNotEmpty) {
            throw ArgumentError('Move or delete this region’s countries before changing its type.');
          }
        }
        if (oldType == 'region' && type == 'region' && oldName != cleanName) {
          await txn.update('catalog_territories', {'parent_region': cleanName, 'updated_at': now},
            where: 'parent_region = ?', whereArgs: [oldName]);
        }
        await txn.update('catalog_territories', {
          'name': cleanName, 'territory_type': type,
          'parent_region': type == 'country' ? parent : null,
          'updated_at': now,
        }, where: 'id = ?', whereArgs: [id]);
      });
    }
    AppRefreshController.notifyChanged();
  }

  Future<void> deleteTerritory(String id) async {
    final db = await _db;
    await db.transaction((txn) async {
      final rows = await txn.query('catalog_territories',
        columns: ['name', 'territory_type'], where: 'id = ?', whereArgs: [id], limit: 1);
      if (rows.isEmpty) return;
      final name = rows.first['name'].toString();
      if (rows.first['territory_type'] == 'region') {
        await txn.delete('catalog_territories',
          where: 'parent_region = ?', whereArgs: [name]);
      }
      await txn.delete('catalog_territories', where: 'id = ?', whereArgs: [id]);
    });
    AppRefreshController.notifyChanged();
  }

  Future<List<Map<String,Object?>>> holders() async => (await _db).query('rights_holders',orderBy:'name COLLATE NOCASE');
  Future<void> createHolder({required String name,required String type,String? contact,String? notes}) async {
    final now=_now(); await (await _db).insert('rights_holders',{'id':_id('holder'),'name':name.trim(),'holder_type':type,'contact':contact,'notes':notes,'created_at':now,'updated_at':now});
    AppRefreshController.notifyChanged();
  }
  Future<void> updateHolder({required String id, required String name, required String type, String? contact, String? notes}) async {
    if (name.trim().isEmpty) throw ArgumentError('Rights holder name is required.');
    final db = await _db;
    final changed = await db.update('rights_holders', {
      'name': name.trim(), 'holder_type': type.trim(),
      'contact': contact?.trim().isEmpty == true ? null : contact?.trim(),
      'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
      'updated_at': _now(),
    }, where: 'id = ?', whereArgs: [id]);
    if (changed == 0) throw ArgumentError('Rights holder was not found.');
    AppRefreshController.notifyChanged();
  }

  Future<void> deleteHolder(String id) async {
    final db = await _db;
    await db.transaction((txn) async {
      final linked = await txn.query('ownership_records', columns: ['id'], where: 'holder_id = ?', whereArgs: [id], limit: 1);
      if (linked.isNotEmpty) throw StateError('This rights holder has ownership records. Reassign or delete those records first.');
      final count = await txn.delete('rights_holders', where: 'id = ?', whereArgs: [id]);
      if (count == 0) throw ArgumentError('Rights holder was not found.');
    });
    AppRefreshController.notifyChanged();
  }

  Future<void> updateOwnership({
    required String id, required String holderId, required String assetType,
    required String assetId, required double share, required String territory,
    String? startDate, String? endDate, String? notes,
  }) async {
    if (!share.isFinite || share <= 0 || share > 100) {
      throw ArgumentError('Share exceeds the 100% ownership limit.');
    }
    if (assetType.trim().isEmpty || assetId.trim().isEmpty || territory.trim().isEmpty) throw ArgumentError('Asset type, asset ID and territory are required.');
    final start = _ownershipDate(startDate, 'start date');
    final end = _ownershipDate(endDate, 'end date');
    if (start != null && end != null && end.isBefore(start)) throw ArgumentError('Ownership end date cannot be before its start date.');
    final db = await _db;
    await db.transaction((txn) async {
      final target = await txn.query('ownership_records', columns: ['id'], where: 'id = ?', whereArgs: [id], limit: 1);
      if (target.isEmpty) throw ArgumentError('Ownership record was not found.');
      final holder = await txn.query('rights_holders', columns: ['id'], where: 'id = ?', whereArgs: [holderId], limit: 1);
      if (holder.isEmpty) throw ArgumentError('Rights holder was not found.');
      final existing = await txn.query('ownership_records', where: 'asset_type = ? AND asset_id = ? AND id != ?', whereArgs: [assetType.trim(), assetId.trim(), id]);
      final overlaps = <Map<String,Object?>>[];
      final boundaries = <DateTime>{};
      if (start != null) boundaries.add(start);
      if (end != null) boundaries.add(end);
      for (final row in existing) {
        final rowStart = _ownershipDate(row['start_date'] as String?, 'start date');
        final rowEnd = _ownershipDate(row['end_date'] as String?, 'end date');
        if (!_territoriesOverlap(territory, row['territory']?.toString() ?? 'Worldwide') || !_dateRangesOverlap(start, end, rowStart, rowEnd)) continue;
        overlaps.add(row);
        if (rowStart != null) boundaries.add(rowStart);
        if (rowEnd != null) boundaries.add(rowEnd);
      }
      if (boundaries.isEmpty) boundaries.add(DateTime.utc(2000));
      for (final point in boundaries) {
        if ((start != null && point.isBefore(start)) || (end != null && point.isAfter(end))) continue;
        var total = share;
        for (final row in overlaps) {
          final rowStart = _ownershipDate(row['start_date'] as String?, 'start date');
          final rowEnd = _ownershipDate(row['end_date'] as String?, 'end date');
          if ((rowStart == null || !point.isBefore(rowStart)) && (rowEnd == null || !point.isAfter(rowEnd))) total += (row['share_percent'] as num).toDouble();
        }
        if (total > 100 + 0.000001) throw StateError('Ownership shares would exceed the 100% limit for this asset, territory and date range.');
      }
      await txn.update('ownership_records', {
        'holder_id': holderId, 'asset_type': assetType.trim(), 'asset_id': assetId.trim(),
        'share_percent': share, 'territory': territory.trim(),
        'start_date': startDate?.trim().isEmpty == true ? null : startDate?.trim(),
        'end_date': endDate?.trim().isEmpty == true ? null : endDate?.trim(),
        'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
      }, where: 'id = ?', whereArgs: [id]);
    });
    AppRefreshController.notifyChanged();
  }

  Future<void> deleteOwnership(String id) async {
    final count = await (await _db).delete('ownership_records', where: 'id = ?', whereArgs: [id]);
    if (count == 0) throw ArgumentError('Ownership record was not found.');
    AppRefreshController.notifyChanged();
  }

  Future<List<Map<String,Object?>>> ownerships() async => (await _db).rawQuery('SELECT o.*, h.name holder_name FROM ownership_records o JOIN rights_holders h ON h.id=o.holder_id ORDER BY o.created_at DESC');
  DateTime? _ownershipDate(String? value, String field) {
    if (value == null || value.trim().isEmpty) return null;
    final parsed = DateTime.tryParse(value.trim());
    if (parsed == null) throw ArgumentError('Invalid ownership $field.');
    return DateTime.utc(parsed.year, parsed.month, parsed.day);
  }

  bool _territoriesOverlap(String first, String second) {
    final a = first.trim().toLowerCase();
    final b = second.trim().toLowerCase();
    return a == b || a == 'worldwide' || b == 'worldwide';
  }

  bool _dateRangesOverlap(DateTime? aStart, DateTime? aEnd,
      DateTime? bStart, DateTime? bEnd) {
    return (aEnd == null || bStart == null || !aEnd.isBefore(bStart)) &&
        (bEnd == null || aStart == null || !bEnd.isBefore(aStart));
  }

  Future<void> createOwnership({
    required String holderId,
    required String assetType,
    required String assetId,
    required double share,
    required String territory,
    String? startDate,
    String? endDate,
    String? notes,
  }) async {
    if (!share.isFinite || share <= 0 || share > 100) {
      throw ArgumentError('Share exceeds the 100% ownership limit.');
    }
    if (assetType.trim().isEmpty || assetId.trim().isEmpty ||
        territory.trim().isEmpty) {
      throw ArgumentError('Asset type, asset ID and territory are required.');
    }
    final start = _ownershipDate(startDate, 'start date');
    final end = _ownershipDate(endDate, 'end date');
    if (start != null && end != null && end.isBefore(start)) {
      throw ArgumentError('Ownership end date cannot be before its start date.');
    }

    final db = await _db;
    await db.transaction((txn) async {
      final holder = await txn.query('rights_holders',
          columns: ['id'], where: 'id = ?', whereArgs: [holderId], limit: 1);
      if (holder.isEmpty) throw ArgumentError('Rights holder was not found.');

      final existing = await txn.query('ownership_records',
          where: 'asset_type = ? AND asset_id = ?',
          whereArgs: [assetType.trim(), assetId.trim()]);
      final overlapping = <Map<String, Object?>>[];
      final boundaries = <DateTime>{};
      if (start != null) boundaries.add(start);
      if (end != null) boundaries.add(end);

      for (final record in existing) {
        final recordStart = _ownershipDate(record['start_date'] as String?, 'start date');
        final recordEnd = _ownershipDate(record['end_date'] as String?, 'end date');
        if (!_territoriesOverlap(territory, record['territory']?.toString() ?? 'Worldwide') ||
            !_dateRangesOverlap(start, end, recordStart, recordEnd)) {
          continue;
        }
        overlapping.add(record);
        if (recordStart != null) boundaries.add(recordStart);
        if (recordEnd != null) boundaries.add(recordEnd);
      }

      // Ownership shares may not exceed 100% at any point in an overlapping
      // territory. Checking every interval boundary catches staggered terms.
      if (boundaries.isEmpty) boundaries.add(DateTime.utc(2000));
      for (final point in boundaries) {
        if ((start == null || !point.isBefore(start)) &&
            (end == null || !point.isAfter(end))) {
          var total = share;
          for (final record in overlapping) {
            final recordStart =
                _ownershipDate(record['start_date'] as String?, 'start date');
            final recordEnd =
                _ownershipDate(record['end_date'] as String?, 'end date');
            if ((recordStart == null || !point.isBefore(recordStart)) &&
                (recordEnd == null || !point.isAfter(recordEnd))) {
              total += (record['share_percent'] as num).toDouble();
            }
          }
          if (total > 100 + 0.000001) {
            throw StateError(
              'Ownership shares would exceed the 100% limit for this asset, territory and date range.',
            );
          }
        }
      }

      await txn.insert('ownership_records', {
        'id': _id('own'),
        'holder_id': holderId,
        'asset_type': assetType.trim(),
        'asset_id': assetId.trim(),
        'share_percent': share,
        'territory': territory.trim(),
        'start_date': startDate,
        'end_date': endDate,
        'notes': notes,
        'created_at': _now(),
      });
    });
    AppRefreshController.notifyChanged();
  }
  Future<List<Map<String,Object?>>> licenses() async =>
      (await _db).query('licenses', orderBy: 'created_at DESC');

  Future<void> createLicense({
    required String assetType,
    required String assetId,
    required String licensor,
    required String licensee,
    required String usage,
    required String territory,
    String? startDate,
    String? endDate,
    bool exclusive = false,
    String? notes,
    String status = 'active',
  }) async {
    if (assetType.trim().isEmpty || assetId.trim().isEmpty ||
        licensor.trim().isEmpty || licensee.trim().isEmpty ||
        usage.trim().isEmpty || territory.trim().isEmpty) {
      throw ArgumentError('Complete all required license fields.');
    }
    if (!{'active', 'expired', 'terminated'}.contains(status)) {
      throw ArgumentError('Invalid license status.');
    }
    final start = _ownershipDate(startDate, 'license start date');
    final end = _ownershipDate(endDate, 'license end date');
    if (start != null && end != null && end.isBefore(start)) {
      throw ArgumentError('License end date cannot be before its start date.');
    }

    final db = await _db;
    await db.transaction((txn) async {
      if (exclusive && status == 'active') {
        final existing = await txn.query('licenses',
            where: "asset_type = ? AND asset_id = ? AND usage_type = ? AND exclusive = 1 AND status = 'active'",
            whereArgs: [assetType.trim(), assetId.trim(), usage.trim()]);
        for (final license in existing) {
          final existingTerritory = license['territory']?.toString() ?? '';
          if (!_territoriesOverlap(territory, existingTerritory)) continue;
          final existingStart =
              _ownershipDate(license['start_date'] as String?, 'license start date');
          final existingEnd =
              _ownershipDate(license['end_date'] as String?, 'license end date');
          if (_dateRangesOverlap(start, end, existingStart, existingEnd)) {
            throw StateError(
              'An active exclusive license already overlaps this asset, usage, territory and date range.',
            );
          }
        }
      }
      final now = _now();
      await txn.insert('licenses', {
        'id': _id('lic'),
        'asset_type': assetType.trim(),
        'asset_id': assetId.trim(),
        'licensor': licensor.trim(),
        'licensee': licensee.trim(),
        'usage_type': usage.trim(),
        'territory': territory.trim(),
        'start_date': startDate,
        'end_date': endDate,
        'exclusive': exclusive ? 1 : 0,
        'status': status,
        'notes': notes,
        'created_at': now,
        'updated_at': now,
      });
    });
    AppRefreshController.notifyChanged();
  }
  Future<void> updateLicense({
    required String id, required String assetType, required String assetId,
    required String licensor, required String licensee, required String usage,
    required String territory, String? startDate, String? endDate,
    bool exclusive = false, String? notes, String status = 'active',
  }) async {
    if ([assetType, assetId, licensor, licensee, usage, territory].any((v) => v.trim().isEmpty)) throw ArgumentError('Complete all required license fields.');
    if (!{'active','expired','terminated'}.contains(status)) throw ArgumentError('Invalid license status.');
    final start = _ownershipDate(startDate, 'license start date');
    final end = _ownershipDate(endDate, 'license end date');
    if (start != null && end != null && end.isBefore(start)) throw ArgumentError('License end date cannot be before its start date.');
    final db = await _db;
    await db.transaction((txn) async {
      final target = await txn.query('licenses', columns: ['id'], where: 'id = ?', whereArgs: [id], limit: 1);
      if (target.isEmpty) throw ArgumentError('License was not found.');
      if (exclusive && status == 'active') {
        final rows = await txn.query('licenses',
          where: "asset_type = ? AND asset_id = ? AND usage_type = ? AND exclusive = 1 AND status = 'active' AND id != ?",
          whereArgs: [assetType.trim(), assetId.trim(), usage.trim(), id]);
        for (final row in rows) {
          if (!_territoriesOverlap(territory, row['territory']?.toString() ?? '')) continue;
          final rowStart = _ownershipDate(row['start_date'] as String?, 'license start date');
          final rowEnd = _ownershipDate(row['end_date'] as String?, 'license end date');
          if (_dateRangesOverlap(start, end, rowStart, rowEnd)) throw StateError('An active exclusive license already overlaps this asset, usage, territory and date range.');
        }
      }
      await txn.update('licenses', {
        'asset_type': assetType.trim(), 'asset_id': assetId.trim(),
        'licensor': licensor.trim(), 'licensee': licensee.trim(),
        'usage_type': usage.trim(), 'territory': territory.trim(),
        'start_date': startDate?.trim().isEmpty == true ? null : startDate?.trim(),
        'end_date': endDate?.trim().isEmpty == true ? null : endDate?.trim(),
        'exclusive': exclusive ? 1 : 0, 'status': status,
        'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
        'updated_at': _now(),
      }, where: 'id = ?', whereArgs: [id]);
    });
    AppRefreshController.notifyChanged();
  }

  Future<void> deleteLicense(String id) async {
    final count = await (await _db).delete('licenses', where: 'id = ?', whereArgs: [id]);
    if (count == 0) throw ArgumentError('License was not found.');
    AppRefreshController.notifyChanged();
  }

  Future<List<Map<String,Object?>>> claims({String? status}) async {
    final db = await _db;
    return db.rawQuery('''
      SELECT c.*, COUNT(e.id) AS evidence_count
      FROM rights_claims c
      LEFT JOIN claim_evidence e ON e.claim_id = c.id
      WHERE (? IS NULL OR c.status = ?)
      GROUP BY c.id
      ORDER BY c.updated_at DESC
    ''', [status, status]);
  }

  Future<Map<String,Object?>?> claim(String id) async {
    final rows = await (await _db).query(
      'rights_claims', where: 'id = ?', whereArgs: [id], limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<String> createClaim({
    required String claimType,
    required String assetType,
    required String assetId,
    required String claimantName,
    String? respondentName,
    required String title,
    required String description,
    String priority = 'normal',
    String? parentClaimId,
  }) async {
    const types = {'ownership','copyright','licenses','content_match','other'};
    const priorities = {'low','normal','high','urgent'};
    claimType = claimType.trim().toLowerCase();
    priority = priority.trim().toLowerCase();
    if (!types.contains(claimType)) throw ArgumentError('Invalid claim type.');
    if (!priorities.contains(priority)) throw ArgumentError('Invalid priority.');
    if (assetType.trim().isEmpty || assetId.trim().isEmpty ||
        claimantName.trim().isEmpty || title.trim().isEmpty ||
        description.trim().isEmpty) {
      throw ArgumentError('Complete all required claim fields.');
    }
    final db = await _db;
    final now = _now();
    final id = _id('claim');
    await db.transaction((txn) async {
      if (parentClaimId != null) {
        final parent = await txn.query('rights_claims',
            columns: ['id', 'asset_type', 'asset_id', 'status'],
            where: 'id = ?', whereArgs: [parentClaimId], limit: 1);
        if (parent.isEmpty) throw ArgumentError('Original claim was not found.');
        final original = parent.first;
        if ({'resolved', 'rejected', 'withdrawn'}.contains(original['status'])) {
          throw StateError('A counterclaim cannot be filed against a closed claim.');
        }
        if (original['asset_type'] != assetType.trim() ||
            original['asset_id'] != assetId.trim()) {
          throw ArgumentError('A counterclaim must refer to the same asset as its original claim.');
        }
      }
      await txn.insert('rights_claims', {
        'id': id, 'claim_type': claimType, 'asset_type': assetType.trim(),
        'asset_id': assetId.trim(), 'claimant_name': claimantName.trim(),
        'respondent_name': respondentName?.trim(), 'title': title.trim(),
        'description': description.trim(), 'priority': priority,
        'parent_claim_id': parentClaimId, 'status': 'draft',
        'created_at': now, 'updated_at': now,
      });
      await txn.insert('claim_events', {
        'claim_id': id, 'event_type': parentClaimId == null ? 'created' : 'counterclaim_created',
        'to_status': 'draft', 'note': 'Claim created as draft.', 'created_at': now,
      });
    });
    AppRefreshController.notifyChanged();
    return id;
  }

  Future<void> updateClaim({
    required String claimId,
    required String claimType,
    required String assetType,
    required String assetId,
    required String claimantName,
    String? respondentName,
    required String title,
    required String description,
    String priority = 'normal',
  }) async {
    const types = {'ownership','copyright','licenses','content_match','other'};
    const priorities = {'low','normal','high','urgent'};
    final type = claimType.trim().toLowerCase();
    final level = priority.trim().toLowerCase();
    if (!types.contains(type)) throw ArgumentError('Invalid claim type.');
    if (!priorities.contains(level)) throw ArgumentError('Invalid priority.');
    if ([assetType, assetId, claimantName, title, description].any((v) => v.trim().isEmpty)) {
      throw ArgumentError('Complete all required claim fields.');
    }
    final db = await _db;
    final changed = await db.update('rights_claims', {
      'claim_type': type, 'asset_type': assetType.trim(), 'asset_id': assetId.trim(),
      'claimant_name': claimantName.trim(),
      'respondent_name': respondentName?.trim().isEmpty == true ? null : respondentName?.trim(),
      'title': title.trim(), 'description': description.trim(), 'priority': level,
      'updated_at': _now(),
    }, where: "id = ? AND status = 'draft'", whereArgs: [claimId]);
    if (changed == 0) {
      final existing = await db.query('rights_claims', columns: ['status'],
        where: 'id = ?', whereArgs: [claimId], limit: 1);
      if (existing.isEmpty) throw ArgumentError('Claim was not found.');
      throw StateError('Only draft claims can be edited. Submitted or closed claims retain their audit history.');
    }
    AppRefreshController.notifyChanged();
  }

  Future<List<String>> deleteClaim(String claimId) async {
    final db = await _db;
    final paths = await db.transaction((txn) async {
      final rows = await txn.query('rights_claims', columns: ['status'],
        where: 'id = ?', whereArgs: [claimId], limit: 1);
      if (rows.isEmpty) throw ArgumentError('Claim was not found.');
      if (rows.first['status'] != 'draft') {
        throw StateError('Only draft claims can be deleted. Submitted or closed claims retain their audit history.');
      }
      final evidence = await txn.query('claim_evidence', columns: ['file_path'],
        where: 'claim_id = ?', whereArgs: [claimId]);
      final paths = evidence.map((row) => row['file_path']).whereType<String>()
          .where((path) => path.isNotEmpty).toList();
      await txn.delete('rights_claims', where: 'id = ?', whereArgs: [claimId]);
      return paths;
    });
    AppRefreshController.notifyChanged();
    return paths;
  }

  Future<void> createClaimEvidence({
    required String claimId,
    required String evidenceType,
    required String title,
    String? description,
    String? filePath,
    String? checksumSha256,
  }) async {
    if (title.trim().isEmpty || evidenceType.trim().isEmpty) {
      throw ArgumentError('Evidence type and title are required.');
    }
    if (filePath != null && filePath.trim().isEmpty) {
      throw ArgumentError('Evidence file path cannot be blank.');
    }
    if (checksumSha256 != null &&
        !RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(checksumSha256.trim())) {
      throw ArgumentError('Evidence SHA-256 checksum must contain exactly 64 hexadecimal characters.');
    }
    if (checksumSha256 != null && filePath == null) {
      throw ArgumentError('A checksum requires an attached evidence file.');
    }
    final db = await _db;
    final now = _now();
    await db.transaction((txn) async {
      final rows = await txn.query('rights_claims',
          columns: ['status'], where: 'id = ?', whereArgs: [claimId], limit: 1);
      if (rows.isEmpty) throw ArgumentError('Claim not found.');
      if (rows.first['status'] == 'resolved' || rows.first['status'] == 'rejected' ||
          rows.first['status'] == 'withdrawn') {
        throw StateError('Evidence cannot be added to a closed claim.');
      }
      await txn.insert('claim_evidence', {
        'id': _id('evidence'), 'claim_id': claimId,
        'evidence_type': evidenceType.trim(), 'title': title.trim(),
        'description': description?.trim(), 'file_path': filePath,
        'checksum_sha256': checksumSha256, 'created_at': now,
      });
      await txn.insert('claim_events', {
        'claim_id': claimId, 'event_type': 'evidence_added',
        'note': 'Evidence added: ${title.trim()}', 'created_at': now,
      });
      await txn.update('rights_claims', {'updated_at': now},
          where: 'id = ?', whereArgs: [claimId]);
    });
    AppRefreshController.notifyChanged();
  }

  Future<Map<String, Object?>> claimIssueSummary() async {
    final rows = await (await _db).rawQuery('''
      SELECT
        COUNT(*) AS total,
        SUM(CASE WHEN status = 'draft' THEN 1 ELSE 0 END) AS drafts,
        SUM(CASE WHEN status = 'submitted' THEN 1 ELSE 0 END) AS awaiting_review,
        SUM(CASE WHEN status = 'under_review' THEN 1 ELSE 0 END) AS under_review,
        SUM(CASE
          WHEN due_at IS NOT NULL
            AND due_at < ?
            AND status NOT IN ('resolved', 'rejected', 'withdrawn')
          THEN 1 ELSE 0 END) AS overdue
      FROM rights_claims
    ''', [_now()]);
    return rows.isEmpty ? const <String, Object?>{} : rows.first;
  }

  Future<List<Map<String, Object?>>> recentActivity({int limit = 6}) async {
    return (await _db).rawQuery('''
      SELECT kind, title, action, activity_at FROM (
        SELECT
          'Rights Holder' AS kind,
          name AS title,
          CASE WHEN created_at = updated_at THEN 'Added' ELSE 'Updated' END AS action,
          CASE WHEN updated_at > created_at THEN updated_at ELSE created_at END AS activity_at
        FROM rights_holders
        UNION ALL
        SELECT
          'Ownership' AS kind,
          asset_type || ' • ' || asset_id AS title,
          'Added' AS action,
          created_at AS activity_at
        FROM ownership_records
        UNION ALL
        SELECT
          'License' AS kind,
          licensor || ' → ' || licensee AS title,
          CASE WHEN created_at = updated_at THEN 'Added' ELSE 'Updated' END AS action,
          CASE WHEN updated_at > created_at THEN updated_at ELSE created_at END AS activity_at
        FROM licenses
        UNION ALL
        SELECT
          'Claim' AS kind,
          title AS title,
          CASE WHEN created_at = updated_at THEN 'Added' ELSE 'Updated' END AS action,
          CASE WHEN updated_at > created_at THEN updated_at ELSE created_at END AS activity_at
        FROM rights_claims
      )
      ORDER BY activity_at DESC
      LIMIT ?
    ''', [limit]);
  }

  Future<List<Map<String,Object?>>> claimEvidence(String claimId) async =>
      (await _db).query('claim_evidence',
          where: 'claim_id = ?', whereArgs: [claimId], orderBy: 'created_at DESC');

  Future<List<Map<String,Object?>>> claimEvents(String claimId) async =>
      (await _db).query('claim_events',
          where: 'claim_id = ?', whereArgs: [claimId], orderBy: 'created_at DESC');

  Future<void> removeClaimEvidence(String evidenceId) async {
    final db = await _db;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'claim_evidence',
        columns: ['claim_id'],
        where: 'id = ?',
        whereArgs: [evidenceId],
        limit: 1,
      );
      if (rows.isEmpty) throw ArgumentError('Evidence record not found.');
      final claimId = rows.first['claim_id'].toString();
      await txn.delete('claim_evidence',
          where: 'id = ?', whereArgs: [evidenceId]);
      await txn.insert('claim_events', {
        'claim_id': claimId,
        'event_type': 'evidence_removed',
        'note': 'Evidence attachment/record removed.',
        'created_at': _now(),
      });
      await txn.update('rights_claims', {'updated_at': _now()},
          where: 'id = ?', whereArgs: [claimId]);
    });
    AppRefreshController.notifyChanged();
  }

  Future<void> transitionClaim({
    required String claimId,
    required String status,
    String? note,
    String? resolution,
    DateTime? dueAt,
  }) async {
    const allowed = {
      'draft': {'submitted','withdrawn'},
      'submitted': {'under_review','withdrawn'},
      'under_review': {'resolved','rejected','withdrawn'},
      'resolved': <String>{}, 'rejected': <String>{}, 'withdrawn': <String>{},
    };
    if (!allowed.containsKey(status)) throw ArgumentError('Invalid claim status.');
    final db = await _db;
    final now = _now();
    await db.transaction((txn) async {
      final rows = await txn.query('rights_claims',
          where: 'id = ?', whereArgs: [claimId], limit: 1);
      if (rows.isEmpty) throw ArgumentError('Claim not found.');
      final previous = rows.first['status'] as String;
      if (!allowed[previous]!.contains(status)) {
        throw StateError('Cannot move claim from $previous to $status.');
      }
      if ((status == 'resolved' || status == 'rejected') &&
          (resolution == null || resolution.trim().isEmpty)) {
        throw ArgumentError('A decision note is required when resolving or rejecting a claim.');
      }
      await txn.update('rights_claims', {
        'status': status, 'updated_at': now,
        if (status == 'submitted') 'submitted_at': now,
        if (dueAt != null) 'due_at': dueAt.toUtc().toIso8601String(),
        if (status == 'resolved' || status == 'rejected') 'resolved_at': now,
        if (resolution != null) 'resolution': resolution.trim(),
      }, where: 'id = ?', whereArgs: [claimId]);
      await txn.insert('claim_events', {
        'claim_id': claimId, 'event_type': 'status_changed',
        'from_status': previous, 'to_status': status,
        'note': note?.trim() ?? resolution?.trim(), 'created_at': now,
      });
    });
    AppRefreshController.notifyChanged();
  }
}
