import 'dart:convert';
import 'dart:math';
import 'package:sqflite/sqflite.dart';
import '../../infrastructure/database/studio_database_manager.dart';

/// Application service for Studio Catalogue and Rights persistent records.
class StudioCatalogueRightsService {
  StudioCatalogueRightsService({Future<Database> Function()? databaseProvider})
      : _databaseProvider = databaseProvider ??
            StudioDatabaseManager.instance.initialize;

  final Future<Database> Function() _databaseProvider;
  Future<Database> get _db => _databaseProvider();
  String _id(String prefix) => '$prefix${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(99999)}';
  String _now() => DateTime.now().toUtc().toIso8601String();

  Future<List<Map<String,Object?>>> tracks() async =>
      (await _db).rawQuery('''
        SELECT t.*, GROUP_CONCAT(r.title, ', ') AS release_titles
        FROM studio_tracks t
        LEFT JOIN studio_release_tracks rt ON rt.track_id = t.id
        LEFT JOIN studio_releases r ON r.id = rt.release_id
        GROUP BY t.id
        ORDER BY t.track_number
      ''');
  Future<List<Map<String,Object?>>> artists() async =>
      (await _db).query('studio_artists', orderBy: 'display_name COLLATE NOCASE');
  Future<int> _nextCatalogNumber(Transaction txn, String entityType) async {
    final rows = await txn.query(
      'studio_id_sequences',
      columns: ['next_value'],
      where: 'entity_type = ?',
      whereArgs: [entityType],
      limit: 1,
    );
    if (rows.isEmpty) {
      await txn.insert('studio_id_sequences', {
        'entity_type': entityType,
        'next_value': 2,
        'updated_at': _now(),
      });
      return 1;
    }
    final value = (rows.first['next_value'] as num).toInt();
    await txn.update(
      'studio_id_sequences',
      {'next_value': value + 1, 'updated_at': _now()},
      where: 'entity_type = ?',
      whereArgs: [entityType],
    );
    return value;
  }

  Future<void> addArtist(String displayName, {String? legalName, String? notes}) async {
    final name = displayName.trim();
    if (name.isEmpty) throw ArgumentError('Artist name is required.');
    final now = _now();
    await (await _db).insert('studio_artists', {
      'id': _id('artist'), 'display_name': name, 'legal_name': legalName,
      'notes': notes, 'created_at': now, 'updated_at': now,
    });
  }

  Future<void> addLabel(String name, {String? notes}) async {
    final value = name.trim();
    if (value.isEmpty) throw ArgumentError('Label name is required.');
    final now = _now();
    await (await _db).insert('studio_labels', {
      'id': _id('label'), 'name': value, 'notes': notes,
      'created_at': now, 'updated_at': now,
    });
  }

  Future<void> addCompany(String name, {String? notes}) async {
    final value = name.trim();
    if (value.isEmpty) throw ArgumentError('Company name is required.');
    final now = _now();
    await (await _db).insert('studio_companies', {
      'id': _id('company'), 'name': value, 'notes': notes,
      'created_at': now, 'updated_at': now,
    });
  }

  Future<void> addDistributor(String name, {String? website, String? contact, String? notes}) async {
    final value = name.trim();
    if (value.isEmpty) throw ArgumentError('Distributor name is required.');
    final now = _now();
    await (await _db).insert('studio_distributors', {
      'id': _id('distributor'), 'name': value, 'website': website,
      'contact': contact, 'notes': notes, 'created_at': now, 'updated_at': now,
    });
  }

  Future<List<Map<String,Object?>>> labels() async =>
      (await _db).query('studio_labels', orderBy: 'name COLLATE NOCASE');
  Future<List<Map<String,Object?>>> companies() async =>
      (await _db).query('studio_companies', orderBy: 'name COLLATE NOCASE');
  Future<List<Map<String,Object?>>> distributors() async =>
      (await _db).query('studio_distributors', orderBy: 'name COLLATE NOCASE');

  Future<void> updateArtist(String id, String displayName, {String? legalName, String? notes}) async {
    final name = displayName.trim();
    if (id.trim().isEmpty || name.isEmpty) throw ArgumentError('Artist ID and name are required.');
    await (await _db).update('studio_artists', {
      'display_name': name, 'legal_name': legalName?.trim(), 'notes': notes?.trim(),
      'updated_at': _now(),
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> updateLabel(String id, String name, {String? notes}) async {
    final value = name.trim();
    if (id.trim().isEmpty || value.isEmpty) throw ArgumentError('Label ID and name are required.');
    await (await _db).update('studio_labels', {'name': value, 'notes': notes?.trim(), 'updated_at': _now()},
        where: 'id = ?', whereArgs: [id]);
  }

  Future<void> updateCompany(String id, String name, {String? notes}) async {
    final value = name.trim();
    if (id.trim().isEmpty || value.isEmpty) throw ArgumentError('Company ID and name are required.');
    await (await _db).update('studio_companies', {'name': value, 'notes': notes?.trim(), 'updated_at': _now()},
        where: 'id = ?', whereArgs: [id]);
  }

  Future<void> updateDistributor(String id, String name, {String? website, String? contact, String? notes}) async {
    final value = name.trim();
    if (id.trim().isEmpty || value.isEmpty) throw ArgumentError('Distributor ID and name are required.');
    await (await _db).update('studio_distributors', {
      'name': value, 'website': website?.trim(), 'contact': contact?.trim(),
      'notes': notes?.trim(), 'updated_at': _now(),
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> createRelease({
    required String title,
    required String releaseType,
    String? releaseDate,
    String? upc,
    String? upcSource,
    String? labelId,
    String? companyId,
    String? distributorId,
    String? notes,
    Map<String, List<String>> credits = const {},
  }) async {
    final name = title.trim();
    final type = releaseType.trim().toLowerCase();
    const types = {'single', 'ep', 'album', 'compilation', 'other'};
    if (name.isEmpty || !types.contains(type)) {
      throw ArgumentError('Enter a title and a valid release type.');
    }
    final code = upc?.trim();
    if (code != null && code.isNotEmpty &&
        !RegExp(r'^(?:[0-9]{8}|[0-9]{12}|[0-9]{13}|[0-9]{14})$').hasMatch(code)) {
      throw ArgumentError('UPC/EAN must contain 8, 12, 13 or 14 digits.');
    }
    if (releaseDate != null && releaseDate.trim().isNotEmpty &&
        DateTime.tryParse(releaseDate.trim()) == null) {
      throw ArgumentError('Release date must use YYYY-MM-DD format.');
    }

    final db = await _db;
    await db.transaction((txn) async {
      final now = _now();
      final id = _id('release');
      final number = await _nextCatalogNumber(txn, 'release');
      await txn.insert('studio_releases', {
        'id': id,
        'release_number': number,
        'title': name,
        'release_type': type,
        'release_date': releaseDate,
        'upc': code == null || code.isEmpty ? null : code,
        'upc_source': code == null || code.isEmpty ? null : (upcSource ?? 'existing'),
        'label_id': labelId,
        'company_id': companyId,
        'distributor_id': distributorId,
        'notes': notes,
        'created_at': now,
        'updated_at': now,
      });
      for (final entry in credits.entries) {
        final role = entry.key.trim().toLowerCase();
        if (!{'primary', 'featured', 'lyricist', 'composer'}.contains(role)) continue;
        var position = 0;
        for (final artistId in entry.value.toSet()) {
          await txn.insert('studio_release_artists', {
            'release_id': id,
            'artist_id': artistId,
            'credit_role': role,
            'position': position++,
          });
        }
      }
    });
  }

  Future<void> createTrack({
    required String title,
    required String releaseId,
    String? isrc,
    String? isrcSource,
    String? notes,
    Map<String, List<String>> credits = const {},
    int discNumber = 1,
    int? releaseTrackNumber,
  }) async {
    final name = title.trim();
    if (name.isEmpty || releaseId.trim().isEmpty) {
      throw ArgumentError('Track title and release are required.');
    }
    if (discNumber < 1 || (releaseTrackNumber != null && releaseTrackNumber < 1)) {
      throw ArgumentError('Disc and track numbers must be positive.');
    }
    final code = isrc?.trim().toUpperCase();
    if (code != null && code.isNotEmpty &&
        !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}$').hasMatch(code)) {
      throw ArgumentError('ISRC must use the standard 12-character format.');
    }

    final db = await _db;
    await db.transaction((txn) async {
      final release = await txn.query(
        'studio_releases',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [releaseId],
        limit: 1,
      );
      if (release.isEmpty) throw ArgumentError('Selected release was not found.');
      final now = _now();
      final id = _id('track');
      final number = await _nextCatalogNumber(txn, 'track');
      await txn.insert('studio_tracks', {
        'id': id,
        'track_number': number,
        'title': name,
        'isrc': code == null || code.isEmpty ? null : code,
        'isrc_source': code == null || code.isEmpty ? null : (isrcSource ?? 'existing'),
        'notes': notes,
        'created_at': now,
        'updated_at': now,
      });
      final current = await txn.rawQuery(
        'SELECT COALESCE(MAX(track_number), 0) + 1 AS next_no '
        'FROM studio_release_tracks WHERE release_id = ? AND disc_number = ?',
        [releaseId, discNumber],
      );
      final position = releaseTrackNumber ?? (current.first['next_no'] as num).toInt();
      await txn.insert('studio_release_tracks', {
        'release_id': releaseId,
        'track_id': id,
        'disc_number': discNumber,
        'track_number': position,
        'created_at': now,
      });
      for (final entry in credits.entries) {
        final role = entry.key.trim().toLowerCase();
        if (!{'primary', 'featured', 'lyricist', 'composer'}.contains(role)) continue;
        var creditPosition = 0;
        for (final artistId in entry.value.toSet()) {
          await txn.insert('studio_track_artists', {
            'track_id': id,
            'artist_id': artistId,
            'credit_role': role,
            'position': creditPosition++,
          });
        }
      }
    });
  }

  Future<void> updateRelease({
    required String id, required String title, required String releaseType,
    String? releaseDate, String? upc, String? labelId, String? companyId,
    String? distributorId, String? notes,
  }) async {
    final name = title.trim();
    final type = releaseType.trim().toLowerCase();
    const types = {'single','ep','album','compilation','other'};
    final code = upc?.trim();
    if (id.trim().isEmpty || name.isEmpty || !types.contains(type)) throw ArgumentError('Release ID, title and valid release type are required.');
    if (code != null && code.isNotEmpty && !RegExp(r'^(?:[0-9]{8}|[0-9]{12}|[0-9]{13}|[0-9]{14})$').hasMatch(code)) throw ArgumentError('UPC/EAN must contain 8, 12, 13 or 14 digits.');
    if (releaseDate != null && releaseDate.trim().isNotEmpty && DateTime.tryParse(releaseDate.trim()) == null) throw ArgumentError('Release date must use YYYY-MM-DD format.');
    await (await _db).update('studio_releases', {
      'title':name,'release_type':type,'release_date':releaseDate?.trim(),
      'upc':code == null || code.isEmpty ? null : code,
      'upc_source':code == null || code.isEmpty ? null : 'existing',
      'label_id':labelId,'company_id':companyId,'distributor_id':distributorId,
      'notes':notes?.trim(),'updated_at':_now(),
    },where:'id = ?',whereArgs:[id]);
  }

  Future<void> updateTrack({
    required String id, required String title, String? isrc,
    int? durationMs, String? notes,
  }) async {
    final name = title.trim();
    final code = isrc?.trim().toUpperCase();
    if (id.trim().isEmpty || name.isEmpty) throw ArgumentError('Track ID and title are required.');
    if (durationMs != null && durationMs < 0) throw ArgumentError('Duration cannot be negative.');
    if (code != null && code.isNotEmpty && !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}$').hasMatch(code)) throw ArgumentError('ISRC must use the standard 12-character format.');
    await (await _db).update('studio_tracks', {
      'title':name,'isrc':code == null || code.isEmpty ? null : code,
      'duration_ms':durationMs,'notes':notes?.trim(),'updated_at':_now(),
    },where:'id = ?',whereArgs:[id]);
  }

  Future<List<Map<String,Object?>>> releaseCatalogue() async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM studio_release_tracks rt WHERE rt.release_id = r.id) AS track_count
        FROM studio_releases r
        LEFT JOIN studio_labels l ON l.id = r.label_id
        LEFT JOIN studio_companies c ON c.id = r.company_id
        LEFT JOIN studio_distributors d ON d.id = r.distributor_id
        ORDER BY r.release_number DESC
      ''');

  Future<List<Map<String,Object?>>> releaseTracks(String releaseId) async =>
      (await _db).rawQuery('''
        SELECT t.*, rt.disc_number, rt.track_number AS release_track_number
        FROM studio_release_tracks rt JOIN studio_tracks t ON t.id = rt.track_id
        WHERE rt.release_id = ? ORDER BY rt.disc_number, rt.track_number
      ''',[releaseId]);

  Future<List<Map<String,Object?>>> creditsForRelease(String releaseId) async =>
      (await _db).rawQuery('''
        SELECT a.display_name, ra.credit_role, ra.position
        FROM studio_release_artists ra JOIN studio_artists a ON a.id = ra.artist_id
        WHERE ra.release_id = ? ORDER BY ra.credit_role, ra.position
      ''',[releaseId]);

  Future<List<Map<String,Object?>>> creditsForTrack(String trackId) async =>
      (await _db).rawQuery('''
        SELECT a.display_name, ta.credit_role, ta.position
        FROM studio_track_artists ta JOIN studio_artists a ON a.id = ta.artist_id
        WHERE ta.track_id = ? ORDER BY ta.credit_role, ta.position
      ''',[trackId]);

  Future<List<Map<String,Object?>>> royalties() async =>
      (await _db).query('studio_royalty_records', orderBy: 'period_end DESC, created_at DESC');

  Future<void> addRoyalty({
    required String assetType,
    required String assetId,
    required String payeeName,
    required double grossAmount,
    double deductions = 0,
    required String currencyCode,
    String? periodStart,
    String? periodEnd,
    String status = 'pending',
    String? paidAt,
    String? reference,
    String? notes,
  }) async {
    const statuses = {'pending','approved','paid','disputed'};
    final asset = assetType.trim().toLowerCase();
    final assetKey = assetId.trim();
    final payee = payeeName.trim();
    final currency = currencyCode.trim().toUpperCase();
    if (asset.isEmpty || assetKey.isEmpty || payee.isEmpty || currency.length != 3) {
      throw ArgumentError('Asset, payee and a 3-letter currency code are required.');
    }
    if (!grossAmount.isFinite || !deductions.isFinite || grossAmount < 0 || deductions < 0 || deductions > grossAmount) {
      throw ArgumentError('Royalty amounts must be valid and deductions cannot exceed gross.');
    }
    if (!statuses.contains(status)) throw ArgumentError('Invalid royalty status.');
    final start = _ownershipDate(periodStart, 'royalty period start');
    final end = _ownershipDate(periodEnd, 'royalty period end');
    if (start != null && end != null && end.isBefore(start)) throw ArgumentError('Royalty period end cannot be before its start.');
    final paidDate = _ownershipDate(paidAt, 'paid date');
    if (status == 'paid' && paidDate == null) throw ArgumentError('Paid date is required for paid royalties.');
    final now = _now();
    await (await _db).insert('studio_royalty_records', {
      'id': _id('royalty'), 'asset_type': asset, 'asset_id': assetKey,
      'payee_name': payee, 'period_start': periodStart, 'period_end': periodEnd,
      'gross_amount': grossAmount, 'deductions': deductions,
      'net_amount': grossAmount - deductions, 'currency_code': currency,
      'status': status, 'paid_at': paidDate?.toIso8601String().split('T').first,
      'reference': reference?.trim(), 'notes': notes?.trim(),
      'created_at': now, 'updated_at': now,
    });
  }

  Future<List<Map<String,Object?>>> holders() async => (await _db).query('studio_rights_holders',orderBy:'name COLLATE NOCASE');
  Future<void> addHolder({required String name,required String type,String? contact,String? notes}) async {
    final now=_now(); await (await _db).insert('studio_rights_holders',{'id':_id('holder'),'name':name.trim(),'holder_type':type,'contact':contact,'notes':notes,'created_at':now,'updated_at':now});
  }
  Future<List<Map<String,Object?>>> ownerships() async => (await _db).rawQuery('SELECT o.*, h.name holder_name FROM studio_ownership_records o JOIN studio_rights_holders h ON h.id=o.holder_id ORDER BY o.created_at DESC');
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

  Future<void> addOwnership({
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
      throw ArgumentError('Share must be greater than 0 and at most 100.');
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
      final holder = await txn.query('studio_rights_holders',
          columns: ['id'], where: 'id = ?', whereArgs: [holderId], limit: 1);
      if (holder.isEmpty) throw ArgumentError('Rights holder was not found.');

      final existing = await txn.query('studio_ownership_records',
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
          if (total > 100.000001) {
            throw StateError(
              'Ownership shares would exceed 100% for this asset, territory and date range.',
            );
          }
        }
      }

      await txn.insert('studio_ownership_records', {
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
  }
  Future<List<Map<String,Object?>>> licenses() async =>
      (await _db).query('studio_licenses', orderBy: 'created_at DESC');

  Future<void> addLicense({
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
  }) async {
    if (assetType.trim().isEmpty || assetId.trim().isEmpty ||
        licensor.trim().isEmpty || licensee.trim().isEmpty ||
        usage.trim().isEmpty || territory.trim().isEmpty) {
      throw ArgumentError('Complete all required license fields.');
    }
    final start = _ownershipDate(startDate, 'license start date');
    final end = _ownershipDate(endDate, 'license end date');
    if (start != null && end != null && end.isBefore(start)) {
      throw ArgumentError('License end date cannot be before its start date.');
    }

    final db = await _db;
    await db.transaction((txn) async {
      if (exclusive) {
        final existing = await txn.query('studio_licenses',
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
      await txn.insert('studio_licenses', {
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
        'status': 'active',
        'notes': notes,
        'created_at': now,
        'updated_at': now,
      });
    });
  }
  Future<void> saveComparison({required String leftId,required String rightId,required double score,required int matches,required int offsetMs,required String algorithm,required String version,Map<String,Object?>? result}) async {
    await (await _db).insert('studio_comparison_history',{'id':_id('cmp'),'left_media_id':leftId,'right_media_id':rightId,'match_score':score,'matched_landmarks':matches,'offset_ms':offsetMs,'algorithm_key':algorithm,'algorithm_version':version,'result_json':result==null?null:jsonEncode(result),'created_at':_now()});
  }
  Future<List<Map<String,Object?>>> comparisonHistory() async => (await _db).rawQuery('SELECT c.*, l.original_name left_name, r.original_name right_name FROM studio_comparison_history c JOIN studio_media_files l ON l.id=c.left_media_id JOIN studio_media_files r ON r.id=c.right_media_id ORDER BY c.created_at DESC');

  /// Returns claims with evidence counts, newest activity first.
  Future<List<Map<String,Object?>>> claims({String? status}) async {
    final db = await _db;
    return db.rawQuery('''
      SELECT c.*, COUNT(e.id) AS evidence_count
      FROM studio_rights_claims c
      LEFT JOIN studio_claim_evidence e ON e.claim_id = c.id
      WHERE (? IS NULL OR c.status = ?)
      GROUP BY c.id
      ORDER BY c.updated_at DESC
    ''', [status, status]);
  }

  Future<Map<String,Object?>?> claim(String id) async {
    final rows = await (await _db).query(
      'studio_rights_claims', where: 'id = ?', whereArgs: [id], limit: 1,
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
    const types = {'ownership','copyright','license','content_match','other'};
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
        final parent = await txn.query('studio_rights_claims',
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
      await txn.insert('studio_rights_claims', {
        'id': id, 'claim_type': claimType, 'asset_type': assetType.trim(),
        'asset_id': assetId.trim(), 'claimant_name': claimantName.trim(),
        'respondent_name': respondentName?.trim(), 'title': title.trim(),
        'description': description.trim(), 'priority': priority,
        'parent_claim_id': parentClaimId, 'status': 'draft',
        'created_at': now, 'updated_at': now,
      });
      await txn.insert('studio_claim_events', {
        'claim_id': id, 'event_type': parentClaimId == null ? 'created' : 'counterclaim_created',
        'to_status': 'draft', 'note': 'Claim created as draft.', 'created_at': now,
      });
    });
    return id;
  }

  Future<void> addClaimEvidence({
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
      final rows = await txn.query('studio_rights_claims',
          columns: ['status'], where: 'id = ?', whereArgs: [claimId], limit: 1);
      if (rows.isEmpty) throw ArgumentError('Claim not found.');
      if (rows.first['status'] == 'resolved' || rows.first['status'] == 'rejected' ||
          rows.first['status'] == 'withdrawn') {
        throw StateError('Evidence cannot be added to a closed claim.');
      }
      await txn.insert('studio_claim_evidence', {
        'id': _id('evidence'), 'claim_id': claimId,
        'evidence_type': evidenceType.trim(), 'title': title.trim(),
        'description': description?.trim(), 'file_path': filePath,
        'checksum_sha256': checksumSha256, 'created_at': now,
      });
      await txn.insert('studio_claim_events', {
        'claim_id': claimId, 'event_type': 'evidence_added',
        'note': 'Evidence added: ${title.trim()}', 'created_at': now,
      });
      await txn.update('studio_rights_claims', {'updated_at': now},
          where: 'id = ?', whereArgs: [claimId]);
    });
  }

  Future<List<Map<String,Object?>>> claimEvidence(String claimId) async =>
      (await _db).query('studio_claim_evidence',
          where: 'claim_id = ?', whereArgs: [claimId], orderBy: 'created_at DESC');

  Future<List<Map<String,Object?>>> claimEvents(String claimId) async =>
      (await _db).query('studio_claim_events',
          where: 'claim_id = ?', whereArgs: [claimId], orderBy: 'created_at DESC');

  Future<void> removeClaimEvidence(String evidenceId) async {
    final db = await _db;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'studio_claim_evidence',
        columns: ['claim_id'],
        where: 'id = ?',
        whereArgs: [evidenceId],
        limit: 1,
      );
      if (rows.isEmpty) throw ArgumentError('Evidence record not found.');
      final claimId = rows.first['claim_id'].toString();
      await txn.delete('studio_claim_evidence',
          where: 'id = ?', whereArgs: [evidenceId]);
      await txn.insert('studio_claim_events', {
        'claim_id': claimId,
        'event_type': 'evidence_removed',
        'note': 'Evidence attachment/record removed.',
        'created_at': _now(),
      });
      await txn.update('studio_rights_claims', {'updated_at': _now()},
          where: 'id = ?', whereArgs: [claimId]);
    });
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
      final rows = await txn.query('studio_rights_claims',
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
      await txn.update('studio_rights_claims', {
        'status': status, 'updated_at': now,
        if (status == 'submitted') 'submitted_at': now,
        if (dueAt != null) 'due_at': dueAt.toUtc().toIso8601String(),
        if (status == 'resolved' || status == 'rejected') 'resolved_at': now,
        if (resolution != null) 'resolution': resolution.trim(),
      }, where: 'id = ?', whereArgs: [claimId]);
      await txn.insert('studio_claim_events', {
        'claim_id': claimId, 'event_type': 'status_changed',
        'from_status': previous, 'to_status': status,
        'note': note?.trim() ?? resolution?.trim(), 'created_at': now,
      });
    });
  }
}
).hasMatch(code)) {
      throw ArgumentError('UPC/EAN must contain 8, 12, 13 or 14 digits.');
    }
    if (releaseDate != null && releaseDate.trim().isNotEmpty && DateTime.tryParse(releaseDate.trim()) == null) {
      throw ArgumentError('Release date must use YYYY-MM-DD format.');
    }
    await (await _db).update('studio_releases', {
      'title': name, 'release_type': type, 'release_date': releaseDate?.trim(),
      'upc': code == null || code.isEmpty ? null : code,
      'upc_source': code == null || code.isEmpty ? null : 'existing',
      'label_id': labelId, 'company_id': companyId, 'distributor_id': distributorId,
      'notes': notes?.trim(), 'updated_at': _now(),
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> updateTrack({
    required String id,
    required String title,
    String? isrc,
    int? durationMs,
    String? notes,
  }) async {
    final name = title.trim();
    final code = isrc?.trim().toUpperCase();
    if (id.trim().isEmpty || name.isEmpty) throw ArgumentError('Track ID and title are required.');
    if (durationMs != null && durationMs < 0) throw ArgumentError('Duration cannot be negative.');
    if (code != null && code.isNotEmpty && !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM studio_release_tracks rt WHERE rt.release_id = r.id) AS track_count
        FROM studio_releases r
        LEFT JOIN studio_labels l ON l.id = r.label_id
        LEFT JOIN studio_companies c ON c.id = r.company_id
        LEFT JOIN studio_distributors d ON d.id = r.distributor_id
        ORDER BY r.release_number DESC
      ''');

  Future<List<Map<String,Object?>>> releaseTracks(String releaseId) async =>
      (await _db).rawQuery('''
        SELECT t.*, rt.disc_number, rt.track_number AS release_track_number
        FROM studio_release_tracks rt
        JOIN studio_tracks t ON t.id = rt.track_id
        WHERE rt.release_id = ?
        ORDER BY rt.disc_number, rt.track_number
      ''', [releaseId]);

  Future<List<Map<String,Object?>>> creditsForRelease(String releaseId) async =>
      (await _db).rawQuery('''
        SELECT a.display_name, ra.credit_role, ra.position
        FROM studio_release_artists ra
        JOIN studio_artists a ON a.id = ra.artist_id
        WHERE ra.release_id = ?
        ORDER BY ra.credit_role, ra.position
      ''', [releaseId]);

  Future<List<Map<String,Object?>>> creditsForTrack(String trackId) async =>
      (await _db).rawQuery('''
        SELECT a.display_name, ta.credit_role, ta.position
        FROM studio_track_artists ta
        JOIN studio_artists a ON a.id = ta.artist_id
        WHERE ta.track_id = ?
        ORDER BY ta.credit_role, ta.position
      ''', [trackId]);

  Future<List<Map<String,Object?>>> holders() async => (await _db).query('studio_rights_holders',orderBy:'name COLLATE NOCASE');
  Future<void> addHolder({required String name,required String type,String? contact,String? notes}) async {
    final now=_now(); await (await _db).insert('studio_rights_holders',{'id':_id('holder'),'name':name.trim(),'holder_type':type,'contact':contact,'notes':notes,'created_at':now,'updated_at':now});
  }
  Future<List<Map<String,Object?>>> ownerships() async => (await _db).rawQuery('SELECT o.*, h.name holder_name FROM studio_ownership_records o JOIN studio_rights_holders h ON h.id=o.holder_id ORDER BY o.created_at DESC');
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

  Future<void> addOwnership({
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
      throw ArgumentError('Share must be greater than 0 and at most 100.');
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
      final holder = await txn.query('studio_rights_holders',
          columns: ['id'], where: 'id = ?', whereArgs: [holderId], limit: 1);
      if (holder.isEmpty) throw ArgumentError('Rights holder was not found.');

      final existing = await txn.query('studio_ownership_records',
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
          if (total > 100.000001) {
            throw StateError(
              'Ownership shares would exceed 100% for this asset, territory and date range.',
            );
          }
        }
      }

      await txn.insert('studio_ownership_records', {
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
  }
  Future<List<Map<String,Object?>>> licenses() async =>
      (await _db).query('studio_licenses', orderBy: 'created_at DESC');

  Future<void> addLicense({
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
  }) async {
    if (assetType.trim().isEmpty || assetId.trim().isEmpty ||
        licensor.trim().isEmpty || licensee.trim().isEmpty ||
        usage.trim().isEmpty || territory.trim().isEmpty) {
      throw ArgumentError('Complete all required license fields.');
    }
    final start = _ownershipDate(startDate, 'license start date');
    final end = _ownershipDate(endDate, 'license end date');
    if (start != null && end != null && end.isBefore(start)) {
      throw ArgumentError('License end date cannot be before its start date.');
    }

    final db = await _db;
    await db.transaction((txn) async {
      if (exclusive) {
        final existing = await txn.query('studio_licenses',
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
      await txn.insert('studio_licenses', {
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
        'status': 'active',
        'notes': notes,
        'created_at': now,
        'updated_at': now,
      });
    });
  }
  Future<void> saveComparison({required String leftId,required String rightId,required double score,required int matches,required int offsetMs,required String algorithm,required String version,Map<String,Object?>? result}) async {
    await (await _db).insert('studio_comparison_history',{'id':_id('cmp'),'left_media_id':leftId,'right_media_id':rightId,'match_score':score,'matched_landmarks':matches,'offset_ms':offsetMs,'algorithm_key':algorithm,'algorithm_version':version,'result_json':result==null?null:jsonEncode(result),'created_at':_now()});
  }
  Future<List<Map<String,Object?>>> comparisonHistory() async => (await _db).rawQuery('SELECT c.*, l.original_name left_name, r.original_name right_name FROM studio_comparison_history c JOIN studio_media_files l ON l.id=c.left_media_id JOIN studio_media_files r ON r.id=c.right_media_id ORDER BY c.created_at DESC');

  /// Returns claims with evidence counts, newest activity first.
  Future<List<Map<String,Object?>>> claims({String? status}) async {
    final db = await _db;
    return db.rawQuery('''
      SELECT c.*, COUNT(e.id) AS evidence_count
      FROM studio_rights_claims c
      LEFT JOIN studio_claim_evidence e ON e.claim_id = c.id
      WHERE (? IS NULL OR c.status = ?)
      GROUP BY c.id
      ORDER BY c.updated_at DESC
    ''', [status, status]);
  }

  Future<Map<String,Object?>?> claim(String id) async {
    final rows = await (await _db).query(
      'studio_rights_claims', where: 'id = ?', whereArgs: [id], limit: 1,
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
    const types = {'ownership','copyright','license','content_match','other'};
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
        final parent = await txn.query('studio_rights_claims',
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
      await txn.insert('studio_rights_claims', {
        'id': id, 'claim_type': claimType, 'asset_type': assetType.trim(),
        'asset_id': assetId.trim(), 'claimant_name': claimantName.trim(),
        'respondent_name': respondentName?.trim(), 'title': title.trim(),
        'description': description.trim(), 'priority': priority,
        'parent_claim_id': parentClaimId, 'status': 'draft',
        'created_at': now, 'updated_at': now,
      });
      await txn.insert('studio_claim_events', {
        'claim_id': id, 'event_type': parentClaimId == null ? 'created' : 'counterclaim_created',
        'to_status': 'draft', 'note': 'Claim created as draft.', 'created_at': now,
      });
    });
    return id;
  }

  Future<void> addClaimEvidence({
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
      final rows = await txn.query('studio_rights_claims',
          columns: ['status'], where: 'id = ?', whereArgs: [claimId], limit: 1);
      if (rows.isEmpty) throw ArgumentError('Claim not found.');
      if (rows.first['status'] == 'resolved' || rows.first['status'] == 'rejected' ||
          rows.first['status'] == 'withdrawn') {
        throw StateError('Evidence cannot be added to a closed claim.');
      }
      await txn.insert('studio_claim_evidence', {
        'id': _id('evidence'), 'claim_id': claimId,
        'evidence_type': evidenceType.trim(), 'title': title.trim(),
        'description': description?.trim(), 'file_path': filePath,
        'checksum_sha256': checksumSha256, 'created_at': now,
      });
      await txn.insert('studio_claim_events', {
        'claim_id': claimId, 'event_type': 'evidence_added',
        'note': 'Evidence added: ${title.trim()}', 'created_at': now,
      });
      await txn.update('studio_rights_claims', {'updated_at': now},
          where: 'id = ?', whereArgs: [claimId]);
    });
  }

  Future<List<Map<String,Object?>>> claimEvidence(String claimId) async =>
      (await _db).query('studio_claim_evidence',
          where: 'claim_id = ?', whereArgs: [claimId], orderBy: 'created_at DESC');

  Future<List<Map<String,Object?>>> claimEvents(String claimId) async =>
      (await _db).query('studio_claim_events',
          where: 'claim_id = ?', whereArgs: [claimId], orderBy: 'created_at DESC');

  Future<void> removeClaimEvidence(String evidenceId) async {
    final db = await _db;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'studio_claim_evidence',
        columns: ['claim_id'],
        where: 'id = ?',
        whereArgs: [evidenceId],
        limit: 1,
      );
      if (rows.isEmpty) throw ArgumentError('Evidence record not found.');
      final claimId = rows.first['claim_id'].toString();
      await txn.delete('studio_claim_evidence',
          where: 'id = ?', whereArgs: [evidenceId]);
      await txn.insert('studio_claim_events', {
        'claim_id': claimId,
        'event_type': 'evidence_removed',
        'note': 'Evidence attachment/record removed.',
        'created_at': _now(),
      });
      await txn.update('studio_rights_claims', {'updated_at': _now()},
          where: 'id = ?', whereArgs: [claimId]);
    });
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
      final rows = await txn.query('studio_rights_claims',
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
      await txn.update('studio_rights_claims', {
        'status': status, 'updated_at': now,
        if (status == 'submitted') 'submitted_at': now,
        if (dueAt != null) 'due_at': dueAt.toUtc().toIso8601String(),
        if (status == 'resolved' || status == 'rejected') 'resolved_at': now,
        if (resolution != null) 'resolution': resolution.trim(),
      }, where: 'id = ?', whereArgs: [claimId]);
      await txn.insert('studio_claim_events', {
        'claim_id': claimId, 'event_type': 'status_changed',
        'from_status': previous, 'to_status': status,
        'note': note?.trim() ?? resolution?.trim(), 'created_at': now,
      });
    });
  }
}
).hasMatch(code)) {
      throw ArgumentError('ISRC must use the standard 12-character format.');
    }
    await (await _db).update('studio_tracks', {
      'title': name, 'isrc': code == null || code.isEmpty ? null : code,
      'isrc_source': code == null || code.isEmpty ? null : 'existing',
      'duration_ms': durationMs, 'notes': notes?.trim(), 'updated_at': _now(),
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String,Object?>>> releaseCatalogue() async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM studio_release_tracks rt WHERE rt.release_id = r.id) AS track_count
        FROM studio_releases r
        LEFT JOIN studio_labels l ON l.id = r.label_id
        LEFT JOIN studio_companies c ON c.id = r.company_id
        LEFT JOIN studio_distributors d ON d.id = r.distributor_id
        ORDER BY r.release_number DESC
      ''');

  Future<List<Map<String,Object?>>> releaseTracks(String releaseId) async =>
      (await _db).rawQuery('''
        SELECT t.*, rt.disc_number, rt.track_number AS release_track_number
        FROM studio_release_tracks rt
        JOIN studio_tracks t ON t.id = rt.track_id
        WHERE rt.release_id = ?
        ORDER BY rt.disc_number, rt.track_number
      ''', [releaseId]);

  Future<List<Map<String,Object?>>> creditsForRelease(String releaseId) async =>
      (await _db).rawQuery('''
        SELECT a.display_name, ra.credit_role, ra.position
        FROM studio_release_artists ra
        JOIN studio_artists a ON a.id = ra.artist_id
        WHERE ra.release_id = ?
        ORDER BY ra.credit_role, ra.position
      ''', [releaseId]);

  Future<List<Map<String,Object?>>> creditsForTrack(String trackId) async =>
      (await _db).rawQuery('''
        SELECT a.display_name, ta.credit_role, ta.position
        FROM studio_track_artists ta
        JOIN studio_artists a ON a.id = ta.artist_id
        WHERE ta.track_id = ?
        ORDER BY ta.credit_role, ta.position
      ''', [trackId]);

  Future<List<Map<String,Object?>>> holders() async => (await _db).query('studio_rights_holders',orderBy:'name COLLATE NOCASE');
  Future<void> addHolder({required String name,required String type,String? contact,String? notes}) async {
    final now=_now(); await (await _db).insert('studio_rights_holders',{'id':_id('holder'),'name':name.trim(),'holder_type':type,'contact':contact,'notes':notes,'created_at':now,'updated_at':now});
  }
  Future<List<Map<String,Object?>>> ownerships() async => (await _db).rawQuery('SELECT o.*, h.name holder_name FROM studio_ownership_records o JOIN studio_rights_holders h ON h.id=o.holder_id ORDER BY o.created_at DESC');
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

  Future<void> addOwnership({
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
      throw ArgumentError('Share must be greater than 0 and at most 100.');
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
      final holder = await txn.query('studio_rights_holders',
          columns: ['id'], where: 'id = ?', whereArgs: [holderId], limit: 1);
      if (holder.isEmpty) throw ArgumentError('Rights holder was not found.');

      final existing = await txn.query('studio_ownership_records',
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
          if (total > 100.000001) {
            throw StateError(
              'Ownership shares would exceed 100% for this asset, territory and date range.',
            );
          }
        }
      }

      await txn.insert('studio_ownership_records', {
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
  }
  Future<List<Map<String,Object?>>> licenses() async =>
      (await _db).query('studio_licenses', orderBy: 'created_at DESC');

  Future<void> addLicense({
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
  }) async {
    if (assetType.trim().isEmpty || assetId.trim().isEmpty ||
        licensor.trim().isEmpty || licensee.trim().isEmpty ||
        usage.trim().isEmpty || territory.trim().isEmpty) {
      throw ArgumentError('Complete all required license fields.');
    }
    final start = _ownershipDate(startDate, 'license start date');
    final end = _ownershipDate(endDate, 'license end date');
    if (start != null && end != null && end.isBefore(start)) {
      throw ArgumentError('License end date cannot be before its start date.');
    }

    final db = await _db;
    await db.transaction((txn) async {
      if (exclusive) {
        final existing = await txn.query('studio_licenses',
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
      await txn.insert('studio_licenses', {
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
        'status': 'active',
        'notes': notes,
        'created_at': now,
        'updated_at': now,
      });
    });
  }
  Future<void> saveComparison({required String leftId,required String rightId,required double score,required int matches,required int offsetMs,required String algorithm,required String version,Map<String,Object?>? result}) async {
    await (await _db).insert('studio_comparison_history',{'id':_id('cmp'),'left_media_id':leftId,'right_media_id':rightId,'match_score':score,'matched_landmarks':matches,'offset_ms':offsetMs,'algorithm_key':algorithm,'algorithm_version':version,'result_json':result==null?null:jsonEncode(result),'created_at':_now()});
  }
  Future<List<Map<String,Object?>>> comparisonHistory() async => (await _db).rawQuery('SELECT c.*, l.original_name left_name, r.original_name right_name FROM studio_comparison_history c JOIN studio_media_files l ON l.id=c.left_media_id JOIN studio_media_files r ON r.id=c.right_media_id ORDER BY c.created_at DESC');

  /// Returns claims with evidence counts, newest activity first.
  Future<List<Map<String,Object?>>> claims({String? status}) async {
    final db = await _db;
    return db.rawQuery('''
      SELECT c.*, COUNT(e.id) AS evidence_count
      FROM studio_rights_claims c
      LEFT JOIN studio_claim_evidence e ON e.claim_id = c.id
      WHERE (? IS NULL OR c.status = ?)
      GROUP BY c.id
      ORDER BY c.updated_at DESC
    ''', [status, status]);
  }

  Future<Map<String,Object?>?> claim(String id) async {
    final rows = await (await _db).query(
      'studio_rights_claims', where: 'id = ?', whereArgs: [id], limit: 1,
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
    const types = {'ownership','copyright','license','content_match','other'};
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
        final parent = await txn.query('studio_rights_claims',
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
      await txn.insert('studio_rights_claims', {
        'id': id, 'claim_type': claimType, 'asset_type': assetType.trim(),
        'asset_id': assetId.trim(), 'claimant_name': claimantName.trim(),
        'respondent_name': respondentName?.trim(), 'title': title.trim(),
        'description': description.trim(), 'priority': priority,
        'parent_claim_id': parentClaimId, 'status': 'draft',
        'created_at': now, 'updated_at': now,
      });
      await txn.insert('studio_claim_events', {
        'claim_id': id, 'event_type': parentClaimId == null ? 'created' : 'counterclaim_created',
        'to_status': 'draft', 'note': 'Claim created as draft.', 'created_at': now,
      });
    });
    return id;
  }

  Future<void> addClaimEvidence({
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
      final rows = await txn.query('studio_rights_claims',
          columns: ['status'], where: 'id = ?', whereArgs: [claimId], limit: 1);
      if (rows.isEmpty) throw ArgumentError('Claim not found.');
      if (rows.first['status'] == 'resolved' || rows.first['status'] == 'rejected' ||
          rows.first['status'] == 'withdrawn') {
        throw StateError('Evidence cannot be added to a closed claim.');
      }
      await txn.insert('studio_claim_evidence', {
        'id': _id('evidence'), 'claim_id': claimId,
        'evidence_type': evidenceType.trim(), 'title': title.trim(),
        'description': description?.trim(), 'file_path': filePath,
        'checksum_sha256': checksumSha256, 'created_at': now,
      });
      await txn.insert('studio_claim_events', {
        'claim_id': claimId, 'event_type': 'evidence_added',
        'note': 'Evidence added: ${title.trim()}', 'created_at': now,
      });
      await txn.update('studio_rights_claims', {'updated_at': now},
          where: 'id = ?', whereArgs: [claimId]);
    });
  }

  Future<List<Map<String,Object?>>> claimEvidence(String claimId) async =>
      (await _db).query('studio_claim_evidence',
          where: 'claim_id = ?', whereArgs: [claimId], orderBy: 'created_at DESC');

  Future<List<Map<String,Object?>>> claimEvents(String claimId) async =>
      (await _db).query('studio_claim_events',
          where: 'claim_id = ?', whereArgs: [claimId], orderBy: 'created_at DESC');

  Future<void> removeClaimEvidence(String evidenceId) async {
    final db = await _db;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'studio_claim_evidence',
        columns: ['claim_id'],
        where: 'id = ?',
        whereArgs: [evidenceId],
        limit: 1,
      );
      if (rows.isEmpty) throw ArgumentError('Evidence record not found.');
      final claimId = rows.first['claim_id'].toString();
      await txn.delete('studio_claim_evidence',
          where: 'id = ?', whereArgs: [evidenceId]);
      await txn.insert('studio_claim_events', {
        'claim_id': claimId,
        'event_type': 'evidence_removed',
        'note': 'Evidence attachment/record removed.',
        'created_at': _now(),
      });
      await txn.update('studio_rights_claims', {'updated_at': _now()},
          where: 'id = ?', whereArgs: [claimId]);
    });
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
      final rows = await txn.query('studio_rights_claims',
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
      await txn.update('studio_rights_claims', {
        'status': status, 'updated_at': now,
        if (status == 'submitted') 'submitted_at': now,
        if (dueAt != null) 'due_at': dueAt.toUtc().toIso8601String(),
        if (status == 'resolved' || status == 'rejected') 'resolved_at': now,
        if (resolution != null) 'resolution': resolution.trim(),
      }, where: 'id = ?', whereArgs: [claimId]);
      await txn.insert('studio_claim_events', {
        'claim_id': claimId, 'event_type': 'status_changed',
        'from_status': previous, 'to_status': status,
        'note': note?.trim() ?? resolution?.trim(), 'created_at': now,
      });
    });
  }
}
