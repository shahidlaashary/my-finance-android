import 'dart:math';
import 'package:sqflite/sqflite.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';

/// Application service for My Space Business Catalog records.
class CatalogueService {
  CatalogueService({Future<Database> Function()? databaseProvider})
      : _databaseProvider = databaseProvider ??
            (() async => MySpaceService.instance.database);

  final Future<Database> Function() _databaseProvider;
  Future<Database> get _db => _databaseProvider();
  String _id(String prefix) => '$prefix${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(99999)}';
  String _now() => DateTime.now().toUtc().toIso8601String();

  Future<Map<String, Object?>> releaseTrackHealthSummary() async {
    final rows = await (await _db).rawQuery('''
      SELECT COUNT(*) AS total,
             COALESCE(SUM(CASE WHEN isrc IS NULL OR TRIM(isrc) = '' THEN 1 ELSE 0 END), 0) AS missing_isrc
      FROM release_tracks
    ''');
    return rows.first;
  }

  Future<List<Map<String,Object?>>> artists() async =>
      (await _db).query('artists', orderBy: 'display_name COLLATE NOCASE');
  Future<int> _nextCatalogNumber(Transaction txn, String entityType) async {
    final rows = await txn.query(
      'id_sequences',
      columns: ['next_value'],
      where: 'entity_type = ?',
      whereArgs: [entityType],
      limit: 1,
    );
    if (rows.isEmpty) {
      await txn.insert('id_sequences', {
        'entity_type': entityType,
        'next_value': 2,
        'updated_at': _now(),
      });
      return 1;
    }
    final value = (rows.first['next_value'] as num).toInt();
    await txn.update(
      'id_sequences',
      {'next_value': value + 1, 'updated_at': _now()},
      where: 'entity_type = ?',
      whereArgs: [entityType],
    );
    return value;
  }

  /// Reserves the next Catalog-wide ISRC serial number.
  /// The sequence is shared by every Release, regardless of release type.
  Future<String> nextReleaseTrackIsrc() async {
    final db = await _db;
    return db.transaction((txn) async {
      final serial = await _nextCatalogNumber(txn, 'release_track_isrc');
      if (serial > 99999) {
        throw StateError('The five-digit Catalog ISRC serial range is exhausted.');
      }
      final year = (DateTime.now().year % 100).toString().padLeft(2, '0');
      return 'UKJ8H$year${serial.toString().padLeft(5, '0')}';
    });
  }

  Future<void> createArtist(String displayName, {String? legalName, String? photoPath, String? phone, String? email, String? address, String? city, String? country, String? spotifyProfile, String? youtubeChannel, String? appleMusicProfile, String? socialMediaLinks, String? notes}) async {
    final name = displayName.trim();
    if (name.isEmpty) throw ArgumentError('Artist name is required.');
    final now = _now();
    await (await _db).insert('artists', {
      'id': _id('artists'), 'display_name': name, 'legal_name': legalName,
      'photo_path': photoPath, 'phone': phone, 'email': email, 'address': address,
      'city': city, 'country': country, 'spotify_profile': spotifyProfile,
      'youtube_channel': youtubeChannel, 'apple_music_profile': appleMusicProfile,
      'social_media_links': socialMediaLinks, 'notes': notes,
      'created_at': now, 'updated_at': now,
    });
  }

  Future<void> createLabel(String name, {required String companyId, String? website, String? contactPerson, String? email, String? phone, String? notes}) async {
    final value = name.trim();
    if (value.isEmpty || companyId.trim().isEmpty) throw ArgumentError('Label name and Company are required.');
    final now = _now();
    await (await _db).insert('labels', {
      'id': _id('labels'), 'name': value, 'company_id': companyId.trim(),
      'website': website, 'contact_person': contactPerson, 'email': email,
      'phone': phone, 'notes': notes, 'created_at': now, 'updated_at': now,
    });
  }

  Future<void> createPublisher(String name, {String? website, String? contactPerson, String? email, String? phone, String? address, String? country, String? contact, String? notes}) async {
    final value = name.trim();
    if (value.isEmpty) throw ArgumentError('Publisher name is required.');
    final now = _now();
    await (await _db).insert('publishers', {
      'id': _id('publishers'), 'name': value, 'website': website,
      'contact_person': contactPerson, 'email': email, 'phone': phone,
      'address': address, 'country': country, 'contact': contact,
      'notes': notes, 'created_at': now, 'updated_at': now,
    });
  }

  Future<void> createCompany(String name, {String? contactPerson, String? email, String? phone, String? website, String? address, String? country, String? notes}) async {
    final value = name.trim();
    if (value.isEmpty) throw ArgumentError('Company name is required.');
    final now = _now();
    await (await _db).insert('companies', {
      'id': _id('companies'), 'name': value, 'contact_person': contactPerson,
      'email': email, 'phone': phone, 'website': website, 'address': address,
      'country': country, 'notes': notes, 'created_at': now, 'updated_at': now,
    });
  }

  Future<void> createDistributor(String name, {String? website, String? portalUrl, String? contactPerson, String? email, String? phone, String? address, String? country, String? contact, String? notes}) async {
    final value = name.trim();
    if (value.isEmpty) throw ArgumentError('Distributor name is required.');
    final now = _now();
    await (await _db).insert('distributors', {
      'id': _id('distributors'), 'name': value, 'website': website,
      'portal_url': portalUrl, 'contact_person': contactPerson, 'email': email,
      'phone': phone, 'address': address, 'country': country, 'contact': contact,
      'notes': notes, 'created_at': now, 'updated_at': now,
    });
  }

  Future<List<Map<String,Object?>>> labels() async =>
      (await _db).rawQuery('''
        SELECT l.*, c.name AS company_name
        FROM labels l JOIN companies c ON c.id = l.company_id
        ORDER BY l.name COLLATE NOCASE
      ''');
  Future<List<Map<String,Object?>>> companies() async =>
      (await _db).query('companies', orderBy: 'name COLLATE NOCASE');
  Future<List<Map<String,Object?>>> distributors() async =>
      (await _db).query('distributors', orderBy: 'name COLLATE NOCASE');
  Future<List<Map<String,Object?>>> publishers() async =>
      (await _db).query('publishers', orderBy: 'name COLLATE NOCASE');

  Future<void> updateArtist(String id, String displayName, {String? legalName, String? photoPath, String? phone, String? email, String? address, String? city, String? country, String? spotifyProfile, String? youtubeChannel, String? appleMusicProfile, String? socialMediaLinks, String? notes}) async {
    final name = displayName.trim();
    if (id.trim().isEmpty || name.isEmpty) throw ArgumentError('Artist ID and name are required.');
    await (await _db).update('artists', {
      'display_name': name, 'legal_name': legalName?.trim(), 'photo_path': photoPath,
      'phone': phone?.trim(), 'email': email?.trim(), 'address': address?.trim(),
      'city': city?.trim(), 'country': country?.trim(),
      'spotify_profile': spotifyProfile?.trim(), 'youtube_channel': youtubeChannel?.trim(),
      'apple_music_profile': appleMusicProfile?.trim(), 'social_media_links': socialMediaLinks?.trim(),
      'notes': notes?.trim(), 'updated_at': _now(),
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> updateLabel(String id, String name, {required String companyId, String? website, String? contactPerson, String? email, String? phone, String? notes}) async {
    final value = name.trim();
    if (id.trim().isEmpty || value.isEmpty || companyId.trim().isEmpty) throw ArgumentError('Label ID, name and Company are required.');
    final db = await _db;
    await db.transaction((txn) async {
      await txn.update('labels', {
        'name': value, 'company_id': companyId.trim(), 'website': website?.trim(),
        'contact_person': contactPerson?.trim(), 'email': email?.trim(), 'phone': phone?.trim(),
        'notes': notes?.trim(), 'updated_at': _now(),
      }, where: 'id = ?', whereArgs: [id]);
      await txn.update('releases', {'company_id': companyId.trim(), 'updated_at': _now()},
        where: 'label_id = ?', whereArgs: [id]);
    });
  }

  Future<void> updatePublisher(String id, String name, {String? website, String? contactPerson, String? email, String? phone, String? address, String? country, String? contact, String? notes}) async {
    final value = name.trim();
    if (id.trim().isEmpty || value.isEmpty) throw ArgumentError('Publisher ID and name are required.');
    await (await _db).update('publishers', {
      'name': value, 'website': website?.trim(), 'contact_person': contactPerson?.trim(),
      'email': email?.trim(), 'phone': phone?.trim(), 'address': address?.trim(),
      'country': country?.trim(), 'contact': contact?.trim(),
      'notes': notes?.trim(), 'updated_at': _now(),
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> updateCompany(String id, String name, {String? contactPerson, String? email, String? phone, String? website, String? address, String? country, String? notes}) async {
    final value = name.trim();
    if (id.trim().isEmpty || value.isEmpty) throw ArgumentError('Company ID and name are required.');
    await (await _db).update('companies', {
      'name': value, 'contact_person': contactPerson?.trim(), 'email': email?.trim(),
      'phone': phone?.trim(), 'website': website?.trim(), 'address': address?.trim(),
      'country': country?.trim(), 'notes': notes?.trim(), 'updated_at': _now(),
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> updateDistributor(String id, String name, {String? website, String? portalUrl, String? contactPerson, String? email, String? phone, String? address, String? country, String? contact, String? notes}) async {
    final value = name.trim();
    if (id.trim().isEmpty || value.isEmpty) throw ArgumentError('Distributor ID and name are required.');
    await (await _db).update('distributors', {
      'name': value, 'website': website?.trim(), 'portal_url': portalUrl?.trim(),
      'contact_person': contactPerson?.trim(), 'email': email?.trim(), 'phone': phone?.trim(),
      'address': address?.trim(), 'country': country?.trim(), 'contact': contact?.trim(),
      'notes': notes?.trim(), 'updated_at': _now(),
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<String> createRelease({
    required String title,
    required String releaseType,
    String? releaseDate,
    String? upc,
    String? upcSource,
    String? labelId,
    String? companyId,
    String? distributorId,
    String? notes,
    String? artworkPath,
  }) async {
    final name = title.trim();
    final type = releaseType.trim().toLowerCase();
    const types = {'single', 'ep', 'album', 'compilation'};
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
    final id = _id('releases');
    await db.transaction((txn) async {
      final now = _now();
      final number = await _nextCatalogNumber(txn, 'releases');
      var resolvedCompanyId = companyId;
      if (labelId != null && labelId.trim().isNotEmpty) {
        final labelRows = await txn.query('labels', columns: ['company_id'],
          where: 'id = ?', whereArgs: [labelId], limit: 1);
        if (labelRows.isEmpty) throw ArgumentError('Selected Label was not found.');
        resolvedCompanyId = labelRows.first['company_id']?.toString();
      }
      await txn.insert('releases', {
        'id': id,
        'release_number': number,
        'title': name,
        'release_type': type,
        'release_date': releaseDate,
        'upc': code == null || code.isEmpty ? null : code,
        'upc_source': code == null || code.isEmpty ? null : (upcSource ?? 'existing'),
        'label_id': labelId,
        'company_id': resolvedCompanyId,
        'distributor_id': distributorId,
        'notes': notes,
        'created_at': now,
        'updated_at': now,
      });
    });
    return id;
  }

  Future<void> updateRelease({
    required String id, required String title, required String releaseType,
    String? releaseDate, String? upc, String? labelId, String? companyId,
    String? distributorId, String? notes, String? artworkPath, bool clearArtwork = false,
  }) async {
    final name = title.trim();
    final type = releaseType.trim().toLowerCase();
    const types = {'single','ep','album','compilation'};
    final code = upc?.trim();
    if (id.trim().isEmpty || name.isEmpty || !types.contains(type)) throw ArgumentError('Release ID, title and valid release type are required.');
    if (code != null && code.isNotEmpty && !RegExp(r'^(?:[0-9]{8}|[0-9]{12}|[0-9]{13}|[0-9]{14})$').hasMatch(code)) throw ArgumentError('UPC/EAN must contain 8, 12, 13 or 14 digits.');
    if (releaseDate != null && releaseDate.trim().isNotEmpty && DateTime.tryParse(releaseDate.trim()) == null) throw ArgumentError('Release date must use YYYY-MM-DD format.');
    final db = await _db;
    var resolvedCompanyId = companyId;
    if (labelId != null && labelId.trim().isNotEmpty) {
      final labelRows = await db.query('labels', columns: ['company_id'],
        where: 'id = ?', whereArgs: [labelId], limit: 1);
      if (labelRows.isEmpty) throw ArgumentError('Selected Label was not found.');
      resolvedCompanyId = labelRows.first['company_id']?.toString();
    }
    await db.update('releases', {
      'title':name,'release_type':type,'release_date':releaseDate?.trim(),
      'upc':code == null || code.isEmpty ? null : code,
      'upc_source':code == null || code.isEmpty ? null : 'existing',
      'label_id':labelId,'company_id':resolvedCompanyId,'distributor_id':distributorId,
      'notes':notes?.trim(),
      if (artworkPath != null || clearArtwork) 'artwork_path': clearArtwork ? null : artworkPath,
      'updated_at':_now(),
    },where:'id = ?',whereArgs:[id]);
  }

  /// Creates a track row owned by a specific Release.
  Future<void> createReleaseTrack({
    required String title,
    required String releaseId,
    String? isrc,
    String? isrcSource,
    String? mediaFileId,
    String? notes,
  }) async {
    final name = title.trim();
    final owner = releaseId.trim();
    if (name.isEmpty || owner.isEmpty) {
      throw ArgumentError('Track title and Release are required.');
    }
    final code = isrc?.trim().toUpperCase();
    if (code != null && code.isNotEmpty &&
        !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}$').hasMatch(code)) {
      throw ArgumentError('ISRC must use the standard 12-character format.');
    }
    final db = await _db;
    await db.transaction((txn) async {
      final ownerRows = await txn.query('releases', columns: ['id'],
        where: 'id = ?', whereArgs: [owner], limit: 1);
      if (ownerRows.isEmpty) {
        throw ArgumentError('Selected Release was not found.');
      }
      final now = _now();
      await txn.insert('release_tracks', {
        'id': _id('release_tracks'),
        'release_id': owner,
        'title': name,
        'isrc': code == null || code.isEmpty ? null : code,
        'isrc_source': code == null || code.isEmpty ? null : (isrcSource ?? 'existing'),
        'media_file_id': mediaFileId?.trim().isNotEmpty == true ? mediaFileId!.trim() : null,
        'notes': notes,
        'created_at': now,
        'updated_at': now,
      });
    });
  }

  Future<void> updateReleaseTrack({
    required String id, required String title, String? isrc,
    String? notes, String? mediaFileId,
  }) async {
    final name = title.trim(), code = isrc?.trim().toUpperCase(), mediaId = mediaFileId?.trim() ?? '';
    if (id.trim().isEmpty || name.isEmpty) throw ArgumentError('Release Track ID and title are required.');
    if (code != null && code.isNotEmpty && !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}$').hasMatch(code)) throw ArgumentError('ISRC must use the standard 12-character format.');
    await (await _db).update('release_tracks', {
      'title':name,'isrc':code == null || code.isEmpty ? null : code,
      'media_file_id':mediaId.isEmpty ? null : mediaId,
      'notes':notes?.trim(),'updated_at':_now(),
    }, where:'id = ?', whereArgs:[id]);
  }

  Future<void> replaceReleaseTracks(String releaseId, List<Map<String, Object?>> tracks) async {
    final db = await _db;
    await db.transaction((txn) async {
      final release = await txn.query('releases', columns: ['id'], where: 'id = ?', whereArgs: [releaseId], limit: 1);
      if (release.isEmpty) throw ArgumentError('Release was not found.');
      final existing = await txn.query('release_tracks', columns: ['id'],
        where: 'release_id = ?', whereArgs: [releaseId]);
      final existingIds = existing.map((row) => row['id'].toString()).toSet();
      final retainedIds = <String>{};
      for (final track in tracks) {
        final title = (track['title'] ?? '').toString().trim();
        if (title.isEmpty) continue;
        var code = (track['isrc'] ?? '').toString().trim().toUpperCase();
        if (code.isEmpty) {
          final serial = await _nextCatalogNumber(txn, 'release_track_isrc');
          if (serial > 99999) throw StateError('The five-digit Catalog ISRC serial range is exhausted.');
          final year = (DateTime.now().year % 100).toString().padLeft(2, '0');
          code = 'UKJ8H$year${serial.toString().padLeft(5, '0')}';
        }
        if (!RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}$').hasMatch(code)) {
          throw ArgumentError('ISRC must use the standard 12-character format.');
        }
        final mediaId = (track['mediaFileId'] ?? track['media_file_id'] ?? '').toString().trim();
        final suppliedId = (track['id'] ?? '').toString();
        final trackId = suppliedId.isNotEmpty && existingIds.contains(suppliedId)
            ? suppliedId
            : _id('release_tracks');
        final now = _now();
        final values = {
          'release_id': releaseId,
          'title': title,
          'isrc': code.isEmpty ? null : code,
          'isrc_source': code.isEmpty ? null : 'existing',
          'media_file_id': mediaId.isEmpty ? null : mediaId,
          'notes': track['notes'],
          'updated_at': now,
        };
        if (existingIds.contains(trackId)) {
          await txn.update('release_tracks', values, where: 'id = ?', whereArgs: [trackId]);
        } else {
          await txn.insert('release_tracks', {
            'id': trackId, ...values, 'created_at': now,
          });
        }
        retainedIds.add(trackId);
      }
      final removedIds = existingIds.difference(retainedIds).toList();
      if (removedIds.isNotEmpty) {
        final marks = List.filled(removedIds.length, '?').join(',');
        await txn.delete('release_tracks', where: 'id IN ($marks)', whereArgs: removedIds);
      }
      await txn.update('releases', {'updated_at': _now()}, where: 'id = ?', whereArgs: [releaseId]);
    });
  }

  Future<List<Map<String,Object?>>> releaseCatalogue() async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count
        FROM releases r
        LEFT JOIN labels l ON l.id = r.label_id
        LEFT JOIN companies c ON c.id = r.company_id
        LEFT JOIN distributors d ON d.id = r.distributor_id
        ORDER BY r.release_number DESC
      ''');


  Future<List<Map<String,Object?>>> releasesForLabel(String labelId) async =>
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

  Future<List<Map<String,Object?>>> releasesForCompany(String companyId) async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count
        FROM releases r
        LEFT JOIN labels l ON l.id = r.label_id
        LEFT JOIN companies c ON c.id = r.company_id
        LEFT JOIN distributors d ON d.id = r.distributor_id
        WHERE r.company_id = ? ORDER BY r.release_number DESC
      ''', [companyId]);

  Future<List<Map<String,Object?>>> releasesForDistributor(String distributorId) async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count
        FROM releases r
        LEFT JOIN labels l ON l.id = r.label_id
        LEFT JOIN companies c ON c.id = r.company_id
        LEFT JOIN distributors d ON d.id = r.distributor_id
        WHERE r.distributor_id = ? ORDER BY r.release_number DESC
      ''', [distributorId]);

  Future<List<Map<String,Object?>>> releaseTracks(String releaseId) async =>
      (await _db).rawQuery('''
        SELECT rt.*
        FROM release_tracks rt WHERE rt.release_id = ? ORDER BY rt.created_at, rt.id
      ''',[releaseId]);

  Future<List<Map<String,Object?>>> royalties() async =>
      (await _db).query('royalty_records', orderBy: 'period_end DESC, created_at DESC');

  Future<void> createRoyalty({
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
    await (await _db).insert('royalty_records', {
      'id': _id('royalty'), 'asset_type': asset, 'asset_id': assetKey,
      'payee_name': payee, 'period_start': periodStart, 'period_end': periodEnd,
      'gross_amount': grossAmount, 'deductions': deductions,
      'net_amount': grossAmount - deductions, 'currency_code': currency,
      'status': status, 'paid_at': paidDate?.toIso8601String().split('T').first,
      'reference': reference?.trim(), 'notes': notes?.trim(),
      'created_at': now, 'updated_at': now,
    });
  }

  Future<void> updateRoyalty({
    required String id,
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
    if (id.trim().isEmpty || asset.isEmpty || assetKey.isEmpty || payee.isEmpty || currency.length != 3) {
      throw ArgumentError('Record ID, asset, payee and a 3-letter currency code are required.');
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
    await (await _db).update('royalty_records', {
      'asset_type': asset, 'asset_id': assetKey, 'payee_name': payee,
      'period_start': start?.toIso8601String().split('T').first,
      'period_end': end?.toIso8601String().split('T').first,
      'gross_amount': grossAmount, 'deductions': deductions,
      'net_amount': grossAmount - deductions, 'currency_code': currency,
      'status': status, 'paid_at': paidDate?.toIso8601String().split('T').first,
      'reference': reference?.trim(), 'notes': notes?.trim(), 'updated_at': _now(),
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteCatalogueRecord(String kind, String id) async {
    if (id.trim().isEmpty) throw ArgumentError('Record ID is required.');
    final db = await _db;
    await db.transaction((txn) async {
      switch (kind) {
        case 'Artist':
          await txn.delete('composition_credits', where: 'artist_id = ?', whereArgs: [id]);
          await txn.delete('artists', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Release':
          await txn.delete('release_tracks', where: 'release_id = ?', whereArgs: [id]);
          await txn.delete('releases', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Label':
          await txn.update('releases', {'label_id': null, 'company_id': null, 'updated_at': _now()},
            where: 'label_id = ?', whereArgs: [id]);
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
            WHERE id IN (SELECT composition_id FROM composition_publishers WHERE publisher_id = ?)
          ''', [id]);
          await txn.delete('publishers', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Royalty':
          await txn.delete('royalty_records', where: 'id = ?', whereArgs: [id]);
          break;
        default:
          throw ArgumentError('Unsupported catalogue record type.');
      }
    });
  }

  Future<void> bulkDeleteCatalogueRecords(Map<String, List<String>> selections) async {
    final db = await _db;
    await db.transaction((txn) async {
      for (final entry in selections.entries) {
        final ids = entry.value.toSet().where((id) => id.trim().isNotEmpty).toList();
        if (ids.isEmpty) continue;
        final marks = List.filled(ids.length, '?').join(',');
        switch (entry.key) {
          case 'Artist':
            await txn.delete('composition_credits', where: 'artist_id IN ($marks)', whereArgs: ids);
            await txn.delete('artists', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Release':
            await txn.delete('release_tracks', where: 'release_id IN ($marks)', whereArgs: ids);
            await txn.delete('releases', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Label':
            await txn.update('releases', {'label_id': null, 'company_id': null, 'updated_at': _now()},
              where: 'label_id IN ($marks)', whereArgs: ids);
            await txn.delete('labels', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Company':
            await txn.update('releases', {'company_id': null}, where: 'company_id IN ($marks)', whereArgs: ids);
            await txn.delete('companies', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Distributor':
            await txn.update('releases', {'distributor_id': null}, where: 'distributor_id IN ($marks)', whereArgs: ids);
            await txn.delete('distributors', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Publisher':
            await txn.rawUpdate('''
              UPDATE compositions SET publisher_name = NULL
              WHERE id IN (SELECT composition_id FROM composition_publishers WHERE publisher_id IN ($marks))
            ''', ids);
            await txn.update('composition_publishers', {'publisher_id': null}, where: 'publisher_id IN ($marks)', whereArgs: ids);
            await txn.delete('publishers', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Royalty':
            await txn.delete('royalty_records', where: 'id IN ($marks)', whereArgs: ids);
            break;
          default:
            throw ArgumentError('Unsupported catalogue record type: ${entry.key}');
        }
      }
    });
  }

  Future<void> bulkUpdateNotes(String kind, List<String> ids, String notes) async {
    if (ids.isEmpty) return;
    final table = switch (kind) {
      'Artist' => 'artists',
      'Label' => 'labels',
      'Company' => 'companies',
      'Distributor' => 'distributors',
      'Publisher' => 'publishers',
      'Release' => 'releases',
      _ => throw ArgumentError('Bulk notes update is not supported for $kind.'),
    };
    final cleanIds = ids.toSet().toList();
    final marks = List.filled(cleanIds.length, '?').join(',');
    await (await _db).update(table, {'notes': notes.trim().isEmpty ? null : notes.trim(), 'updated_at': _now()},
      where: 'id IN ($marks)', whereArgs: cleanIds);
  }

  Future<List<Map<String, Object?>>> recentCatalogueActivity({int limit = 12}) async =>
      (await _db).rawQuery('''
        SELECT * FROM (
          SELECT 'Artist' AS kind, id, display_name AS title, created_at, updated_at FROM artists
          UNION ALL SELECT 'Label', id, name, created_at, updated_at FROM labels
          UNION ALL SELECT 'Company', id, name, created_at, updated_at FROM companies
          UNION ALL SELECT 'Distributor', id, name, created_at, updated_at FROM distributors
          UNION ALL SELECT 'Publisher', id, name, created_at, updated_at FROM publishers
          UNION ALL SELECT 'Release', id, title, created_at, updated_at FROM releases
          UNION ALL SELECT 'Composition', id, title, created_at, updated_at FROM compositions
        ) ORDER BY COALESCE(updated_at, created_at) DESC LIMIT ?
      ''', [limit]);

  DateTime? _ownershipDate(String? value, String field) {
    if (value == null || value.trim().isEmpty) return null;
    final parsed = DateTime.tryParse(value.trim());
    if (parsed == null) throw ArgumentError('Invalid ownership $field.');
    return DateTime.utc(parsed.year, parsed.month, parsed.day);
  }

}
).hasMatch(code)) {
          throw ArgumentError('ISRC must use the standard 12-character format.');
        }
        final mediaId = (track['mediaFileId'] ?? track['media_file_id'] ?? '').toString().trim();
        final suppliedId = (track['id'] ?? '').toString();
        final trackId = suppliedId.isNotEmpty && existingIds.contains(suppliedId)
            ? suppliedId
            : _id('release_tracks');
        final now = _now();
        final values = {
          'release_id': releaseId,
          'title': title,
          'isrc': code.isEmpty ? null : code,
          'isrc_source': code.isEmpty ? null : 'existing',
          'media_file_id': mediaId.isEmpty ? null : mediaId,
          'notes': track['notes'],
          'updated_at': now,
        };
        if (existingIds.contains(trackId)) {
          await txn.update('release_tracks', values, where: 'id = ?', whereArgs: [trackId]);
        } else {
          await txn.insert('release_tracks', {
            'id': trackId, ...values, 'created_at': now,
          });
        }
        retainedIds.add(trackId);
      }
      final removedIds = existingIds.difference(retainedIds).toList();
      if (removedIds.isNotEmpty) {
        final marks = List.filled(removedIds.length, '?').join(',');
        await txn.delete('release_tracks', where: 'id IN ($marks)', whereArgs: removedIds);
      }
      await txn.update('releases', {'updated_at': _now()}, where: 'id = ?', whereArgs: [releaseId]);
    });
  }

  Future<List<Map<String,Object?>>> releaseCatalogue() async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count
        FROM releases r
        LEFT JOIN labels l ON l.id = r.label_id
        LEFT JOIN companies c ON c.id = r.company_id
        LEFT JOIN distributors d ON d.id = r.distributor_id
        ORDER BY r.release_number DESC
      ''');


  Future<List<Map<String,Object?>>> releasesForLabel(String labelId) async =>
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

  Future<List<Map<String,Object?>>> releasesForCompany(String companyId) async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count
        FROM releases r
        LEFT JOIN labels l ON l.id = r.label_id
        LEFT JOIN companies c ON c.id = r.company_id
        LEFT JOIN distributors d ON d.id = r.distributor_id
        WHERE r.company_id = ? ORDER BY r.release_number DESC
      ''', [companyId]);

  Future<List<Map<String,Object?>>> releasesForDistributor(String distributorId) async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count
        FROM releases r
        LEFT JOIN labels l ON l.id = r.label_id
        LEFT JOIN companies c ON c.id = r.company_id
        LEFT JOIN distributors d ON d.id = r.distributor_id
        WHERE r.distributor_id = ? ORDER BY r.release_number DESC
      ''', [distributorId]);

  Future<List<Map<String,Object?>>> releaseTracks(String releaseId) async =>
      (await _db).rawQuery('''
        SELECT rt.*
        FROM release_tracks rt WHERE rt.release_id = ? ORDER BY rt.created_at, rt.id
      ''',[releaseId]);

  Future<List<Map<String,Object?>>> royalties() async =>
      (await _db).query('royalty_records', orderBy: 'period_end DESC, created_at DESC');

  Future<void> createRoyalty({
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
    await (await _db).insert('royalty_records', {
      'id': _id('royalty'), 'asset_type': asset, 'asset_id': assetKey,
      'payee_name': payee, 'period_start': periodStart, 'period_end': periodEnd,
      'gross_amount': grossAmount, 'deductions': deductions,
      'net_amount': grossAmount - deductions, 'currency_code': currency,
      'status': status, 'paid_at': paidDate?.toIso8601String().split('T').first,
      'reference': reference?.trim(), 'notes': notes?.trim(),
      'created_at': now, 'updated_at': now,
    });
  }

  Future<void> updateRoyalty({
    required String id,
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
    if (id.trim().isEmpty || asset.isEmpty || assetKey.isEmpty || payee.isEmpty || currency.length != 3) {
      throw ArgumentError('Record ID, asset, payee and a 3-letter currency code are required.');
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
    await (await _db).update('royalty_records', {
      'asset_type': asset, 'asset_id': assetKey, 'payee_name': payee,
      'period_start': start?.toIso8601String().split('T').first,
      'period_end': end?.toIso8601String().split('T').first,
      'gross_amount': grossAmount, 'deductions': deductions,
      'net_amount': grossAmount - deductions, 'currency_code': currency,
      'status': status, 'paid_at': paidDate?.toIso8601String().split('T').first,
      'reference': reference?.trim(), 'notes': notes?.trim(), 'updated_at': _now(),
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteCatalogueRecord(String kind, String id) async {
    if (id.trim().isEmpty) throw ArgumentError('Record ID is required.');
    final db = await _db;
    await db.transaction((txn) async {
      switch (kind) {
        case 'Artist':
          await txn.delete('composition_credits', where: 'artist_id = ?', whereArgs: [id]);
          await txn.delete('artists', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Release':
          await txn.delete('release_tracks', where: 'release_id = ?', whereArgs: [id]);
          await txn.delete('releases', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Label':
          await txn.update('releases', {'label_id': null, 'company_id': null, 'updated_at': _now()},
            where: 'label_id = ?', whereArgs: [id]);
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
            WHERE id IN (SELECT composition_id FROM composition_publishers WHERE publisher_id = ?)
          ''', [id]);
          await txn.delete('publishers', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Royalty':
          await txn.delete('royalty_records', where: 'id = ?', whereArgs: [id]);
          break;
        default:
          throw ArgumentError('Unsupported catalogue record type.');
      }
    });
  }

  Future<void> bulkDeleteCatalogueRecords(Map<String, List<String>> selections) async {
    final db = await _db;
    await db.transaction((txn) async {
      for (final entry in selections.entries) {
        final ids = entry.value.toSet().where((id) => id.trim().isNotEmpty).toList();
        if (ids.isEmpty) continue;
        final marks = List.filled(ids.length, '?').join(',');
        switch (entry.key) {
          case 'Artist':
            await txn.delete('composition_credits', where: 'artist_id IN ($marks)', whereArgs: ids);
            await txn.delete('artists', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Release':
            await txn.delete('release_tracks', where: 'release_id IN ($marks)', whereArgs: ids);
            await txn.delete('releases', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Label':
            await txn.update('releases', {'label_id': null, 'company_id': null, 'updated_at': _now()},
              where: 'label_id IN ($marks)', whereArgs: ids);
            await txn.delete('labels', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Company':
            await txn.update('releases', {'company_id': null}, where: 'company_id IN ($marks)', whereArgs: ids);
            await txn.delete('companies', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Distributor':
            await txn.update('releases', {'distributor_id': null}, where: 'distributor_id IN ($marks)', whereArgs: ids);
            await txn.delete('distributors', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Publisher':
            await txn.rawUpdate('''
              UPDATE compositions SET publisher_name = NULL
              WHERE id IN (SELECT composition_id FROM composition_publishers WHERE publisher_id IN ($marks))
            ''', ids);
            await txn.update('composition_publishers', {'publisher_id': null}, where: 'publisher_id IN ($marks)', whereArgs: ids);
            await txn.delete('publishers', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Royalty':
            await txn.delete('royalty_records', where: 'id IN ($marks)', whereArgs: ids);
            break;
          default:
            throw ArgumentError('Unsupported catalogue record type: ${entry.key}');
        }
      }
    });
  }

  Future<void> bulkUpdateNotes(String kind, List<String> ids, String notes) async {
    if (ids.isEmpty) return;
    final table = switch (kind) {
      'Artist' => 'artists',
      'Label' => 'labels',
      'Company' => 'companies',
      'Distributor' => 'distributors',
      'Publisher' => 'publishers',
      'Release' => 'releases',
      _ => throw ArgumentError('Bulk notes update is not supported for $kind.'),
    };
    final cleanIds = ids.toSet().toList();
    final marks = List.filled(cleanIds.length, '?').join(',');
    await (await _db).update(table, {'notes': notes.trim().isEmpty ? null : notes.trim(), 'updated_at': _now()},
      where: 'id IN ($marks)', whereArgs: cleanIds);
  }

  Future<List<Map<String, Object?>>> recentCatalogueActivity({int limit = 12}) async =>
      (await _db).rawQuery('''
        SELECT * FROM (
          SELECT 'Artist' AS kind, id, display_name AS title, created_at, updated_at FROM artists
          UNION ALL SELECT 'Label', id, name, created_at, updated_at FROM labels
          UNION ALL SELECT 'Company', id, name, created_at, updated_at FROM companies
          UNION ALL SELECT 'Distributor', id, name, created_at, updated_at FROM distributors
          UNION ALL SELECT 'Publisher', id, name, created_at, updated_at FROM publishers
          UNION ALL SELECT 'Release', id, title, created_at, updated_at FROM releases
          UNION ALL SELECT 'Composition', id, title, created_at, updated_at FROM compositions
        ) ORDER BY COALESCE(updated_at, created_at) DESC LIMIT ?
      ''', [limit]);

  DateTime? _ownershipDate(String? value, String field) {
    if (value == null || value.trim().isEmpty) return null;
    final parsed = DateTime.tryParse(value.trim());
    if (parsed == null) throw ArgumentError('Invalid ownership $field.');
    return DateTime.utc(parsed.year, parsed.month, parsed.day);
  }

}
).hasMatch(code)) {
          throw ArgumentError('ISRC must use the standard 12-character format.');
        }
        final mediaId = (track['mediaFileId'] ?? track['media_file_id'] ?? '').toString().trim();
        final suppliedId = (track['id'] ?? '').toString();
        final trackId = suppliedId.isNotEmpty && existingIds.contains(suppliedId)
            ? suppliedId
            : _id('release_tracks');
        final now = _now();
        final values = {
          'release_id': releaseId,
          'title': title,
          'isrc': code.isEmpty ? null : code,
          'isrc_source': code.isEmpty ? null : 'existing',
          'media_file_id': mediaId.isEmpty ? null : mediaId,
          'notes': track['notes'],
          'updated_at': now,
        };
        if (existingIds.contains(trackId)) {
          await txn.update('release_tracks', values, where: 'id = ?', whereArgs: [trackId]);
        } else {
          await txn.insert('release_tracks', {
            'id': trackId, ...values, 'created_at': now,
          });
        }
        retainedIds.add(trackId);
      }
      final removedIds = existingIds.difference(retainedIds).toList();
      if (removedIds.isNotEmpty) {
        final marks = List.filled(removedIds.length, '?').join(',');
        await txn.delete('release_tracks', where: 'id IN ($marks)', whereArgs: removedIds);
      }
      await txn.update('releases', {'updated_at': _now()}, where: 'id = ?', whereArgs: [releaseId]);
    });
  }

  Future<List<Map<String,Object?>>> releaseCatalogue() async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count
        FROM releases r
        LEFT JOIN labels l ON l.id = r.label_id
        LEFT JOIN companies c ON c.id = r.company_id
        LEFT JOIN distributors d ON d.id = r.distributor_id
        ORDER BY r.release_number DESC
      ''');


  Future<List<Map<String,Object?>>> releasesForLabel(String labelId) async =>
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

  Future<List<Map<String,Object?>>> releasesForCompany(String companyId) async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count
        FROM releases r
        LEFT JOIN labels l ON l.id = r.label_id
        LEFT JOIN companies c ON c.id = r.company_id
        LEFT JOIN distributors d ON d.id = r.distributor_id
        WHERE r.company_id = ? ORDER BY r.release_number DESC
      ''', [companyId]);

  Future<List<Map<String,Object?>>> releasesForDistributor(String distributorId) async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count
        FROM releases r
        LEFT JOIN labels l ON l.id = r.label_id
        LEFT JOIN companies c ON c.id = r.company_id
        LEFT JOIN distributors d ON d.id = r.distributor_id
        WHERE r.distributor_id = ? ORDER BY r.release_number DESC
      ''', [distributorId]);

  Future<List<Map<String,Object?>>> releaseTracks(String releaseId) async =>
      (await _db).rawQuery('''
        SELECT rt.*
        FROM release_tracks rt WHERE rt.release_id = ? ORDER BY rt.created_at, rt.id
      ''',[releaseId]);

  Future<List<Map<String,Object?>>> royalties() async =>
      (await _db).query('royalty_records', orderBy: 'period_end DESC, created_at DESC');

  Future<void> createRoyalty({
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
    await (await _db).insert('royalty_records', {
      'id': _id('royalty'), 'asset_type': asset, 'asset_id': assetKey,
      'payee_name': payee, 'period_start': periodStart, 'period_end': periodEnd,
      'gross_amount': grossAmount, 'deductions': deductions,
      'net_amount': grossAmount - deductions, 'currency_code': currency,
      'status': status, 'paid_at': paidDate?.toIso8601String().split('T').first,
      'reference': reference?.trim(), 'notes': notes?.trim(),
      'created_at': now, 'updated_at': now,
    });
  }

  Future<void> updateRoyalty({
    required String id,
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
    if (id.trim().isEmpty || asset.isEmpty || assetKey.isEmpty || payee.isEmpty || currency.length != 3) {
      throw ArgumentError('Record ID, asset, payee and a 3-letter currency code are required.');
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
    await (await _db).update('royalty_records', {
      'asset_type': asset, 'asset_id': assetKey, 'payee_name': payee,
      'period_start': start?.toIso8601String().split('T').first,
      'period_end': end?.toIso8601String().split('T').first,
      'gross_amount': grossAmount, 'deductions': deductions,
      'net_amount': grossAmount - deductions, 'currency_code': currency,
      'status': status, 'paid_at': paidDate?.toIso8601String().split('T').first,
      'reference': reference?.trim(), 'notes': notes?.trim(), 'updated_at': _now(),
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteCatalogueRecord(String kind, String id) async {
    if (id.trim().isEmpty) throw ArgumentError('Record ID is required.');
    final db = await _db;
    await db.transaction((txn) async {
      switch (kind) {
        case 'Artist':
          await txn.delete('composition_credits', where: 'artist_id = ?', whereArgs: [id]);
          await txn.delete('artists', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Release':
          await txn.delete('release_tracks', where: 'release_id = ?', whereArgs: [id]);
          await txn.delete('releases', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Label':
          await txn.update('releases', {'label_id': null, 'company_id': null, 'updated_at': _now()},
            where: 'label_id = ?', whereArgs: [id]);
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
            WHERE id IN (SELECT composition_id FROM composition_publishers WHERE publisher_id = ?)
          ''', [id]);
          await txn.delete('publishers', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Royalty':
          await txn.delete('royalty_records', where: 'id = ?', whereArgs: [id]);
          break;
        default:
          throw ArgumentError('Unsupported catalogue record type.');
      }
    });
  }

  Future<void> bulkDeleteCatalogueRecords(Map<String, List<String>> selections) async {
    final db = await _db;
    await db.transaction((txn) async {
      for (final entry in selections.entries) {
        final ids = entry.value.toSet().where((id) => id.trim().isNotEmpty).toList();
        if (ids.isEmpty) continue;
        final marks = List.filled(ids.length, '?').join(',');
        switch (entry.key) {
          case 'Artist':
            await txn.delete('composition_credits', where: 'artist_id IN ($marks)', whereArgs: ids);
            await txn.delete('artists', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Release':
            await txn.delete('release_tracks', where: 'release_id IN ($marks)', whereArgs: ids);
            await txn.delete('releases', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Label':
            await txn.update('releases', {'label_id': null, 'company_id': null, 'updated_at': _now()},
              where: 'label_id IN ($marks)', whereArgs: ids);
            await txn.delete('labels', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Company':
            await txn.update('releases', {'company_id': null}, where: 'company_id IN ($marks)', whereArgs: ids);
            await txn.delete('companies', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Distributor':
            await txn.update('releases', {'distributor_id': null}, where: 'distributor_id IN ($marks)', whereArgs: ids);
            await txn.delete('distributors', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Publisher':
            await txn.rawUpdate('''
              UPDATE compositions SET publisher_name = NULL
              WHERE id IN (SELECT composition_id FROM composition_publishers WHERE publisher_id IN ($marks))
            ''', ids);
            await txn.update('composition_publishers', {'publisher_id': null}, where: 'publisher_id IN ($marks)', whereArgs: ids);
            await txn.delete('publishers', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Royalty':
            await txn.delete('royalty_records', where: 'id IN ($marks)', whereArgs: ids);
            break;
          default:
            throw ArgumentError('Unsupported catalogue record type: ${entry.key}');
        }
      }
    });
  }

  Future<void> bulkUpdateNotes(String kind, List<String> ids, String notes) async {
    if (ids.isEmpty) return;
    final table = switch (kind) {
      'Artist' => 'artists',
      'Label' => 'labels',
      'Company' => 'companies',
      'Distributor' => 'distributors',
      'Publisher' => 'publishers',
      'Release' => 'releases',
      _ => throw ArgumentError('Bulk notes update is not supported for $kind.'),
    };
    final cleanIds = ids.toSet().toList();
    final marks = List.filled(cleanIds.length, '?').join(',');
    await (await _db).update(table, {'notes': notes.trim().isEmpty ? null : notes.trim(), 'updated_at': _now()},
      where: 'id IN ($marks)', whereArgs: cleanIds);
  }

  Future<List<Map<String, Object?>>> recentCatalogueActivity({int limit = 12}) async =>
      (await _db).rawQuery('''
        SELECT * FROM (
          SELECT 'Artist' AS kind, id, display_name AS title, created_at, updated_at FROM artists
          UNION ALL SELECT 'Label', id, name, created_at, updated_at FROM labels
          UNION ALL SELECT 'Company', id, name, created_at, updated_at FROM companies
          UNION ALL SELECT 'Distributor', id, name, created_at, updated_at FROM distributors
          UNION ALL SELECT 'Publisher', id, name, created_at, updated_at FROM publishers
          UNION ALL SELECT 'Release', id, title, created_at, updated_at FROM releases
          UNION ALL SELECT 'Composition', id, title, created_at, updated_at FROM compositions
        ) ORDER BY COALESCE(updated_at, created_at) DESC LIMIT ?
      ''', [limit]);

  DateTime? _ownershipDate(String? value, String field) {
    if (value == null || value.trim().isEmpty) return null;
    final parsed = DateTime.tryParse(value.trim());
    if (parsed == null) throw ArgumentError('Invalid ownership $field.');
    return DateTime.utc(parsed.year, parsed.month, parsed.day);
  }

}
).hasMatch(code)) {
          throw ArgumentError('ISRC must use the standard 12-character format.');
        }
        final mediaId = (track['mediaFileId'] ?? track['media_file_id'] ?? '').toString().trim();
        final suppliedId = (track['id'] ?? '').toString();
        final trackId = suppliedId.isNotEmpty && existingIds.contains(suppliedId)
            ? suppliedId
            : _id('release_tracks');
        final now = _now();
        final values = {
          'release_id': releaseId,
          'title': title,
          'isrc': code.isEmpty ? null : code,
          'isrc_source': code.isEmpty ? null : 'existing',
          'media_file_id': mediaId.isEmpty ? null : mediaId,
          'notes': track['notes'],
          'updated_at': now,
        };
        if (existingIds.contains(trackId)) {
          await txn.update('release_tracks', values, where: 'id = ?', whereArgs: [trackId]);
        } else {
          await txn.insert('release_tracks', {
            'id': trackId, ...values, 'created_at': now,
          });
        }
        retainedIds.add(trackId);
      }
      final removedIds = existingIds.difference(retainedIds).toList();
      if (removedIds.isNotEmpty) {
        final marks = List.filled(removedIds.length, '?').join(',');
        await txn.delete('release_tracks', where: 'id IN ($marks)', whereArgs: removedIds);
      }
      await txn.update('releases', {'updated_at': _now()}, where: 'id = ?', whereArgs: [releaseId]);
    });
  }

  Future<List<Map<String,Object?>>> releaseCatalogue() async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count
        FROM releases r
        LEFT JOIN labels l ON l.id = r.label_id
        LEFT JOIN companies c ON c.id = r.company_id
        LEFT JOIN distributors d ON d.id = r.distributor_id
        ORDER BY r.release_number DESC
      ''');


  Future<List<Map<String,Object?>>> releasesForLabel(String labelId) async =>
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

  Future<List<Map<String,Object?>>> releasesForCompany(String companyId) async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count
        FROM releases r
        LEFT JOIN labels l ON l.id = r.label_id
        LEFT JOIN companies c ON c.id = r.company_id
        LEFT JOIN distributors d ON d.id = r.distributor_id
        WHERE r.company_id = ? ORDER BY r.release_number DESC
      ''', [companyId]);

  Future<List<Map<String,Object?>>> releasesForDistributor(String distributorId) async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count
        FROM releases r
        LEFT JOIN labels l ON l.id = r.label_id
        LEFT JOIN companies c ON c.id = r.company_id
        LEFT JOIN distributors d ON d.id = r.distributor_id
        WHERE r.distributor_id = ? ORDER BY r.release_number DESC
      ''', [distributorId]);

  Future<List<Map<String,Object?>>> releaseTracks(String releaseId) async =>
      (await _db).rawQuery('''
        SELECT rt.*
        FROM release_tracks rt WHERE rt.release_id = ? ORDER BY rt.created_at, rt.id
      ''',[releaseId]);

  Future<List<Map<String,Object?>>> royalties() async =>
      (await _db).query('royalty_records', orderBy: 'period_end DESC, created_at DESC');

  Future<void> createRoyalty({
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
    await (await _db).insert('royalty_records', {
      'id': _id('royalty'), 'asset_type': asset, 'asset_id': assetKey,
      'payee_name': payee, 'period_start': periodStart, 'period_end': periodEnd,
      'gross_amount': grossAmount, 'deductions': deductions,
      'net_amount': grossAmount - deductions, 'currency_code': currency,
      'status': status, 'paid_at': paidDate?.toIso8601String().split('T').first,
      'reference': reference?.trim(), 'notes': notes?.trim(),
      'created_at': now, 'updated_at': now,
    });
  }

  Future<void> updateRoyalty({
    required String id,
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
    if (id.trim().isEmpty || asset.isEmpty || assetKey.isEmpty || payee.isEmpty || currency.length != 3) {
      throw ArgumentError('Record ID, asset, payee and a 3-letter currency code are required.');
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
    await (await _db).update('royalty_records', {
      'asset_type': asset, 'asset_id': assetKey, 'payee_name': payee,
      'period_start': start?.toIso8601String().split('T').first,
      'period_end': end?.toIso8601String().split('T').first,
      'gross_amount': grossAmount, 'deductions': deductions,
      'net_amount': grossAmount - deductions, 'currency_code': currency,
      'status': status, 'paid_at': paidDate?.toIso8601String().split('T').first,
      'reference': reference?.trim(), 'notes': notes?.trim(), 'updated_at': _now(),
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteCatalogueRecord(String kind, String id) async {
    if (id.trim().isEmpty) throw ArgumentError('Record ID is required.');
    final db = await _db;
    await db.transaction((txn) async {
      switch (kind) {
        case 'Artist':
          await txn.delete('composition_credits', where: 'artist_id = ?', whereArgs: [id]);
          await txn.delete('artists', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Release':
          await txn.delete('release_tracks', where: 'release_id = ?', whereArgs: [id]);
          await txn.delete('releases', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Label':
          await txn.update('releases', {'label_id': null, 'company_id': null, 'updated_at': _now()},
            where: 'label_id = ?', whereArgs: [id]);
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
            WHERE id IN (SELECT composition_id FROM composition_publishers WHERE publisher_id = ?)
          ''', [id]);
          await txn.delete('publishers', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Royalty':
          await txn.delete('royalty_records', where: 'id = ?', whereArgs: [id]);
          break;
        default:
          throw ArgumentError('Unsupported catalogue record type.');
      }
    });
  }

  Future<void> bulkDeleteCatalogueRecords(Map<String, List<String>> selections) async {
    final db = await _db;
    await db.transaction((txn) async {
      for (final entry in selections.entries) {
        final ids = entry.value.toSet().where((id) => id.trim().isNotEmpty).toList();
        if (ids.isEmpty) continue;
        final marks = List.filled(ids.length, '?').join(',');
        switch (entry.key) {
          case 'Artist':
            await txn.delete('composition_credits', where: 'artist_id IN ($marks)', whereArgs: ids);
            await txn.delete('artists', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Release':
            await txn.delete('release_tracks', where: 'release_id IN ($marks)', whereArgs: ids);
            await txn.delete('releases', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Label':
            await txn.update('releases', {'label_id': null, 'company_id': null, 'updated_at': _now()},
              where: 'label_id IN ($marks)', whereArgs: ids);
            await txn.delete('labels', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Company':
            await txn.update('releases', {'company_id': null}, where: 'company_id IN ($marks)', whereArgs: ids);
            await txn.delete('companies', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Distributor':
            await txn.update('releases', {'distributor_id': null}, where: 'distributor_id IN ($marks)', whereArgs: ids);
            await txn.delete('distributors', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Publisher':
            await txn.rawUpdate('''
              UPDATE compositions SET publisher_name = NULL
              WHERE id IN (SELECT composition_id FROM composition_publishers WHERE publisher_id IN ($marks))
            ''', ids);
            await txn.update('composition_publishers', {'publisher_id': null}, where: 'publisher_id IN ($marks)', whereArgs: ids);
            await txn.delete('publishers', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Royalty':
            await txn.delete('royalty_records', where: 'id IN ($marks)', whereArgs: ids);
            break;
          default:
            throw ArgumentError('Unsupported catalogue record type: ${entry.key}');
        }
      }
    });
  }

  Future<void> bulkUpdateNotes(String kind, List<String> ids, String notes) async {
    if (ids.isEmpty) return;
    final table = switch (kind) {
      'Artist' => 'artists',
      'Label' => 'labels',
      'Company' => 'companies',
      'Distributor' => 'distributors',
      'Publisher' => 'publishers',
      'Release' => 'releases',
      _ => throw ArgumentError('Bulk notes update is not supported for $kind.'),
    };
    final cleanIds = ids.toSet().toList();
    final marks = List.filled(cleanIds.length, '?').join(',');
    await (await _db).update(table, {'notes': notes.trim().isEmpty ? null : notes.trim(), 'updated_at': _now()},
      where: 'id IN ($marks)', whereArgs: cleanIds);
  }

  Future<List<Map<String, Object?>>> recentCatalogueActivity({int limit = 12}) async =>
      (await _db).rawQuery('''
        SELECT * FROM (
          SELECT 'Artist' AS kind, id, display_name AS title, created_at, updated_at FROM artists
          UNION ALL SELECT 'Label', id, name, created_at, updated_at FROM labels
          UNION ALL SELECT 'Company', id, name, created_at, updated_at FROM companies
          UNION ALL SELECT 'Distributor', id, name, created_at, updated_at FROM distributors
          UNION ALL SELECT 'Publisher', id, name, created_at, updated_at FROM publishers
          UNION ALL SELECT 'Release', id, title, created_at, updated_at FROM releases
          UNION ALL SELECT 'Composition', id, title, created_at, updated_at FROM compositions
        ) ORDER BY COALESCE(updated_at, created_at) DESC LIMIT ?
      ''', [limit]);

  DateTime? _ownershipDate(String? value, String field) {
    if (value == null || value.trim().isEmpty) return null;
    final parsed = DateTime.tryParse(value.trim());
    if (parsed == null) throw ArgumentError('Invalid ownership $field.');
    return DateTime.utc(parsed.year, parsed.month, parsed.day);
  }

}
).hasMatch(code)) {
          throw ArgumentError('ISRC must use the standard 12-character format.');
        }
        final mediaId = (track['mediaFileId'] ?? track['media_file_id'] ?? '').toString().trim();
        final suppliedId = (track['id'] ?? '').toString();
        final trackId = suppliedId.isNotEmpty && existingIds.contains(suppliedId)
            ? suppliedId
            : _id('release_tracks');
        final now = _now();
        final values = {
          'release_id': releaseId,
          'title': title,
          'isrc': code.isEmpty ? null : code,
          'isrc_source': code.isEmpty ? null : 'existing',
          'media_file_id': mediaId.isEmpty ? null : mediaId,
          'notes': track['notes'],
          'updated_at': now,
        };
        if (existingIds.contains(trackId)) {
          await txn.update('release_tracks', values, where: 'id = ?', whereArgs: [trackId]);
        } else {
          await txn.insert('release_tracks', {
            'id': trackId, ...values, 'created_at': now,
          });
        }
        retainedIds.add(trackId);
      }
      final removedIds = existingIds.difference(retainedIds).toList();
      if (removedIds.isNotEmpty) {
        final marks = List.filled(removedIds.length, '?').join(',');
        await txn.delete('release_tracks', where: 'id IN ($marks)', whereArgs: removedIds);
      }
      await txn.update('releases', {'updated_at': _now()}, where: 'id = ?', whereArgs: [releaseId]);
    });
  }

  Future<List<Map<String,Object?>>> releaseCatalogue() async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count
        FROM releases r
        LEFT JOIN labels l ON l.id = r.label_id
        LEFT JOIN companies c ON c.id = r.company_id
        LEFT JOIN distributors d ON d.id = r.distributor_id
        ORDER BY r.release_number DESC
      ''');


  Future<List<Map<String,Object?>>> releasesForLabel(String labelId) async =>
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

  Future<List<Map<String,Object?>>> releasesForCompany(String companyId) async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count
        FROM releases r
        LEFT JOIN labels l ON l.id = r.label_id
        LEFT JOIN companies c ON c.id = r.company_id
        LEFT JOIN distributors d ON d.id = r.distributor_id
        WHERE r.company_id = ? ORDER BY r.release_number DESC
      ''', [companyId]);

  Future<List<Map<String,Object?>>> releasesForDistributor(String distributorId) async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count
        FROM releases r
        LEFT JOIN labels l ON l.id = r.label_id
        LEFT JOIN companies c ON c.id = r.company_id
        LEFT JOIN distributors d ON d.id = r.distributor_id
        WHERE r.distributor_id = ? ORDER BY r.release_number DESC
      ''', [distributorId]);

  Future<List<Map<String,Object?>>> releaseTracks(String releaseId) async =>
      (await _db).rawQuery('''
        SELECT rt.*
        FROM release_tracks rt WHERE rt.release_id = ? ORDER BY rt.created_at, rt.id
      ''',[releaseId]);

  Future<List<Map<String,Object?>>> royalties() async =>
      (await _db).query('royalty_records', orderBy: 'period_end DESC, created_at DESC');

  Future<void> createRoyalty({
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
    await (await _db).insert('royalty_records', {
      'id': _id('royalty'), 'asset_type': asset, 'asset_id': assetKey,
      'payee_name': payee, 'period_start': periodStart, 'period_end': periodEnd,
      'gross_amount': grossAmount, 'deductions': deductions,
      'net_amount': grossAmount - deductions, 'currency_code': currency,
      'status': status, 'paid_at': paidDate?.toIso8601String().split('T').first,
      'reference': reference?.trim(), 'notes': notes?.trim(),
      'created_at': now, 'updated_at': now,
    });
  }

  Future<void> updateRoyalty({
    required String id,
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
    if (id.trim().isEmpty || asset.isEmpty || assetKey.isEmpty || payee.isEmpty || currency.length != 3) {
      throw ArgumentError('Record ID, asset, payee and a 3-letter currency code are required.');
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
    await (await _db).update('royalty_records', {
      'asset_type': asset, 'asset_id': assetKey, 'payee_name': payee,
      'period_start': start?.toIso8601String().split('T').first,
      'period_end': end?.toIso8601String().split('T').first,
      'gross_amount': grossAmount, 'deductions': deductions,
      'net_amount': grossAmount - deductions, 'currency_code': currency,
      'status': status, 'paid_at': paidDate?.toIso8601String().split('T').first,
      'reference': reference?.trim(), 'notes': notes?.trim(), 'updated_at': _now(),
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteCatalogueRecord(String kind, String id) async {
    if (id.trim().isEmpty) throw ArgumentError('Record ID is required.');
    final db = await _db;
    await db.transaction((txn) async {
      switch (kind) {
        case 'Artist':
          await txn.delete('composition_credits', where: 'artist_id = ?', whereArgs: [id]);
          await txn.delete('artists', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Release':
          await txn.delete('release_tracks', where: 'release_id = ?', whereArgs: [id]);
          await txn.delete('releases', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Label':
          await txn.update('releases', {'label_id': null, 'company_id': null, 'updated_at': _now()},
            where: 'label_id = ?', whereArgs: [id]);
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
            WHERE id IN (SELECT composition_id FROM composition_publishers WHERE publisher_id = ?)
          ''', [id]);
          await txn.delete('publishers', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Royalty':
          await txn.delete('royalty_records', where: 'id = ?', whereArgs: [id]);
          break;
        default:
          throw ArgumentError('Unsupported catalogue record type.');
      }
    });
  }

  Future<void> bulkDeleteCatalogueRecords(Map<String, List<String>> selections) async {
    final db = await _db;
    await db.transaction((txn) async {
      for (final entry in selections.entries) {
        final ids = entry.value.toSet().where((id) => id.trim().isNotEmpty).toList();
        if (ids.isEmpty) continue;
        final marks = List.filled(ids.length, '?').join(',');
        switch (entry.key) {
          case 'Artist':
            await txn.delete('composition_credits', where: 'artist_id IN ($marks)', whereArgs: ids);
            await txn.delete('artists', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Release':
            await txn.delete('release_tracks', where: 'release_id IN ($marks)', whereArgs: ids);
            await txn.delete('releases', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Label':
            await txn.update('releases', {'label_id': null, 'company_id': null, 'updated_at': _now()},
              where: 'label_id IN ($marks)', whereArgs: ids);
            await txn.delete('labels', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Company':
            await txn.update('releases', {'company_id': null}, where: 'company_id IN ($marks)', whereArgs: ids);
            await txn.delete('companies', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Distributor':
            await txn.update('releases', {'distributor_id': null}, where: 'distributor_id IN ($marks)', whereArgs: ids);
            await txn.delete('distributors', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Publisher':
            await txn.rawUpdate('''
              UPDATE compositions SET publisher_name = NULL
              WHERE id IN (SELECT composition_id FROM composition_publishers WHERE publisher_id IN ($marks))
            ''', ids);
            await txn.update('composition_publishers', {'publisher_id': null}, where: 'publisher_id IN ($marks)', whereArgs: ids);
            await txn.delete('publishers', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Royalty':
            await txn.delete('royalty_records', where: 'id IN ($marks)', whereArgs: ids);
            break;
          default:
            throw ArgumentError('Unsupported catalogue record type: ${entry.key}');
        }
      }
    });
  }

  Future<void> bulkUpdateNotes(String kind, List<String> ids, String notes) async {
    if (ids.isEmpty) return;
    final table = switch (kind) {
      'Artist' => 'artists',
      'Label' => 'labels',
      'Company' => 'companies',
      'Distributor' => 'distributors',
      'Publisher' => 'publishers',
      'Release' => 'releases',
      _ => throw ArgumentError('Bulk notes update is not supported for $kind.'),
    };
    final cleanIds = ids.toSet().toList();
    final marks = List.filled(cleanIds.length, '?').join(',');
    await (await _db).update(table, {'notes': notes.trim().isEmpty ? null : notes.trim(), 'updated_at': _now()},
      where: 'id IN ($marks)', whereArgs: cleanIds);
  }

  Future<List<Map<String, Object?>>> recentCatalogueActivity({int limit = 12}) async =>
      (await _db).rawQuery('''
        SELECT * FROM (
          SELECT 'Artist' AS kind, id, display_name AS title, created_at, updated_at FROM artists
          UNION ALL SELECT 'Label', id, name, created_at, updated_at FROM labels
          UNION ALL SELECT 'Company', id, name, created_at, updated_at FROM companies
          UNION ALL SELECT 'Distributor', id, name, created_at, updated_at FROM distributors
          UNION ALL SELECT 'Publisher', id, name, created_at, updated_at FROM publishers
          UNION ALL SELECT 'Release', id, title, created_at, updated_at FROM releases
          UNION ALL SELECT 'Composition', id, title, created_at, updated_at FROM compositions
        ) ORDER BY COALESCE(updated_at, created_at) DESC LIMIT ?
      ''', [limit]);

  DateTime? _ownershipDate(String? value, String field) {
    if (value == null || value.trim().isEmpty) return null;
    final parsed = DateTime.tryParse(value.trim());
    if (parsed == null) throw ArgumentError('Invalid ownership $field.');
    return DateTime.utc(parsed.year, parsed.month, parsed.day);
  }

}
).hasMatch(code)) {
          throw ArgumentError('ISRC must use the standard 12-character format.');
        }
        final mediaId = (track['mediaFileId'] ?? track['media_file_id'] ?? '').toString().trim();
        final suppliedId = (track['id'] ?? '').toString();
        final trackId = suppliedId.isNotEmpty && existingIds.contains(suppliedId)
            ? suppliedId
            : _id('release_tracks');
        final now = _now();
        final values = {
          'release_id': releaseId,
          'title': title,
          'isrc': code.isEmpty ? null : code,
          'isrc_source': code.isEmpty ? null : 'existing',
          'media_file_id': mediaId.isEmpty ? null : mediaId,
          'notes': track['notes'],
          'updated_at': now,
        };
        if (existingIds.contains(trackId)) {
          await txn.update('release_tracks', values, where: 'id = ?', whereArgs: [trackId]);
        } else {
          await txn.insert('release_tracks', {
            'id': trackId, ...values, 'created_at': now,
          });
        }
        retainedIds.add(trackId);
      }
      final removedIds = existingIds.difference(retainedIds).toList();
      if (removedIds.isNotEmpty) {
        final marks = List.filled(removedIds.length, '?').join(',');
        await txn.delete('release_tracks', where: 'id IN ($marks)', whereArgs: removedIds);
      }
      await txn.update('releases', {'updated_at': _now()}, where: 'id = ?', whereArgs: [releaseId]);
    });
  }

  Future<List<Map<String,Object?>>> releaseCatalogue() async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count
        FROM releases r
        LEFT JOIN labels l ON l.id = r.label_id
        LEFT JOIN companies c ON c.id = r.company_id
        LEFT JOIN distributors d ON d.id = r.distributor_id
        ORDER BY r.release_number DESC
      ''');


  Future<List<Map<String,Object?>>> releasesForLabel(String labelId) async =>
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

  Future<List<Map<String,Object?>>> releasesForCompany(String companyId) async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count
        FROM releases r
        LEFT JOIN labels l ON l.id = r.label_id
        LEFT JOIN companies c ON c.id = r.company_id
        LEFT JOIN distributors d ON d.id = r.distributor_id
        WHERE r.company_id = ? ORDER BY r.release_number DESC
      ''', [companyId]);

  Future<List<Map<String,Object?>>> releasesForDistributor(String distributorId) async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count
        FROM releases r
        LEFT JOIN labels l ON l.id = r.label_id
        LEFT JOIN companies c ON c.id = r.company_id
        LEFT JOIN distributors d ON d.id = r.distributor_id
        WHERE r.distributor_id = ? ORDER BY r.release_number DESC
      ''', [distributorId]);

  Future<List<Map<String,Object?>>> releaseTracks(String releaseId) async =>
      (await _db).rawQuery('''
        SELECT rt.*
        FROM release_tracks rt WHERE rt.release_id = ? ORDER BY rt.created_at, rt.id
      ''',[releaseId]);

  Future<List<Map<String,Object?>>> royalties() async =>
      (await _db).query('royalty_records', orderBy: 'period_end DESC, created_at DESC');

  Future<void> createRoyalty({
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
    await (await _db).insert('royalty_records', {
      'id': _id('royalty'), 'asset_type': asset, 'asset_id': assetKey,
      'payee_name': payee, 'period_start': periodStart, 'period_end': periodEnd,
      'gross_amount': grossAmount, 'deductions': deductions,
      'net_amount': grossAmount - deductions, 'currency_code': currency,
      'status': status, 'paid_at': paidDate?.toIso8601String().split('T').first,
      'reference': reference?.trim(), 'notes': notes?.trim(),
      'created_at': now, 'updated_at': now,
    });
  }

  Future<void> updateRoyalty({
    required String id,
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
    if (id.trim().isEmpty || asset.isEmpty || assetKey.isEmpty || payee.isEmpty || currency.length != 3) {
      throw ArgumentError('Record ID, asset, payee and a 3-letter currency code are required.');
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
    await (await _db).update('royalty_records', {
      'asset_type': asset, 'asset_id': assetKey, 'payee_name': payee,
      'period_start': start?.toIso8601String().split('T').first,
      'period_end': end?.toIso8601String().split('T').first,
      'gross_amount': grossAmount, 'deductions': deductions,
      'net_amount': grossAmount - deductions, 'currency_code': currency,
      'status': status, 'paid_at': paidDate?.toIso8601String().split('T').first,
      'reference': reference?.trim(), 'notes': notes?.trim(), 'updated_at': _now(),
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteCatalogueRecord(String kind, String id) async {
    if (id.trim().isEmpty) throw ArgumentError('Record ID is required.');
    final db = await _db;
    await db.transaction((txn) async {
      switch (kind) {
        case 'Artist':
          await txn.delete('composition_credits', where: 'artist_id = ?', whereArgs: [id]);
          await txn.delete('artists', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Release':
          await txn.delete('release_tracks', where: 'release_id = ?', whereArgs: [id]);
          await txn.delete('releases', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Label':
          await txn.update('releases', {'label_id': null, 'company_id': null, 'updated_at': _now()},
            where: 'label_id = ?', whereArgs: [id]);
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
            WHERE id IN (SELECT composition_id FROM composition_publishers WHERE publisher_id = ?)
          ''', [id]);
          await txn.delete('publishers', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Royalty':
          await txn.delete('royalty_records', where: 'id = ?', whereArgs: [id]);
          break;
        default:
          throw ArgumentError('Unsupported catalogue record type.');
      }
    });
  }

  Future<void> bulkDeleteCatalogueRecords(Map<String, List<String>> selections) async {
    final db = await _db;
    await db.transaction((txn) async {
      for (final entry in selections.entries) {
        final ids = entry.value.toSet().where((id) => id.trim().isNotEmpty).toList();
        if (ids.isEmpty) continue;
        final marks = List.filled(ids.length, '?').join(',');
        switch (entry.key) {
          case 'Artist':
            await txn.delete('composition_credits', where: 'artist_id IN ($marks)', whereArgs: ids);
            await txn.delete('artists', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Release':
            await txn.delete('release_tracks', where: 'release_id IN ($marks)', whereArgs: ids);
            await txn.delete('releases', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Label':
            await txn.update('releases', {'label_id': null, 'company_id': null, 'updated_at': _now()},
              where: 'label_id IN ($marks)', whereArgs: ids);
            await txn.delete('labels', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Company':
            await txn.update('releases', {'company_id': null}, where: 'company_id IN ($marks)', whereArgs: ids);
            await txn.delete('companies', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Distributor':
            await txn.update('releases', {'distributor_id': null}, where: 'distributor_id IN ($marks)', whereArgs: ids);
            await txn.delete('distributors', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Publisher':
            await txn.rawUpdate('''
              UPDATE compositions SET publisher_name = NULL
              WHERE id IN (SELECT composition_id FROM composition_publishers WHERE publisher_id IN ($marks))
            ''', ids);
            await txn.update('composition_publishers', {'publisher_id': null}, where: 'publisher_id IN ($marks)', whereArgs: ids);
            await txn.delete('publishers', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Royalty':
            await txn.delete('royalty_records', where: 'id IN ($marks)', whereArgs: ids);
            break;
          default:
            throw ArgumentError('Unsupported catalogue record type: ${entry.key}');
        }
      }
    });
  }

  Future<void> bulkUpdateNotes(String kind, List<String> ids, String notes) async {
    if (ids.isEmpty) return;
    final table = switch (kind) {
      'Artist' => 'artists',
      'Label' => 'labels',
      'Company' => 'companies',
      'Distributor' => 'distributors',
      'Publisher' => 'publishers',
      'Release' => 'releases',
      _ => throw ArgumentError('Bulk notes update is not supported for $kind.'),
    };
    final cleanIds = ids.toSet().toList();
    final marks = List.filled(cleanIds.length, '?').join(',');
    await (await _db).update(table, {'notes': notes.trim().isEmpty ? null : notes.trim(), 'updated_at': _now()},
      where: 'id IN ($marks)', whereArgs: cleanIds);
  }

  Future<List<Map<String, Object?>>> recentCatalogueActivity({int limit = 12}) async =>
      (await _db).rawQuery('''
        SELECT * FROM (
          SELECT 'Artist' AS kind, id, display_name AS title, created_at, updated_at FROM artists
          UNION ALL SELECT 'Label', id, name, created_at, updated_at FROM labels
          UNION ALL SELECT 'Company', id, name, created_at, updated_at FROM companies
          UNION ALL SELECT 'Distributor', id, name, created_at, updated_at FROM distributors
          UNION ALL SELECT 'Publisher', id, name, created_at, updated_at FROM publishers
          UNION ALL SELECT 'Release', id, title, created_at, updated_at FROM releases
          UNION ALL SELECT 'Composition', id, title, created_at, updated_at FROM compositions
        ) ORDER BY COALESCE(updated_at, created_at) DESC LIMIT ?
      ''', [limit]);

  DateTime? _ownershipDate(String? value, String field) {
    if (value == null || value.trim().isEmpty) return null;
    final parsed = DateTime.tryParse(value.trim());
    if (parsed == null) throw ArgumentError('Invalid ownership $field.');
    return DateTime.utc(parsed.year, parsed.month, parsed.day);
  }

}
).hasMatch(code)) {
          throw ArgumentError('ISRC must use the standard 12-character format.');
        }
        final mediaId = (track['mediaFileId'] ?? track['media_file_id'] ?? '').toString().trim();
        final suppliedId = (track['id'] ?? '').toString();
        final trackId = suppliedId.isNotEmpty && existingIds.contains(suppliedId)
            ? suppliedId
            : _id('release_tracks');
        final now = _now();
        final values = {
          'release_id': releaseId,
          'title': title,
          'isrc': code.isEmpty ? null : code,
          'isrc_source': code.isEmpty ? null : 'existing',
          'media_file_id': mediaId.isEmpty ? null : mediaId,
          'notes': track['notes'],
          'updated_at': now,
        };
        if (existingIds.contains(trackId)) {
          await txn.update('release_tracks', values, where: 'id = ?', whereArgs: [trackId]);
        } else {
          await txn.insert('release_tracks', {
            'id': trackId, ...values, 'created_at': now,
          });
        }
        retainedIds.add(trackId);
      }
      final removedIds = existingIds.difference(retainedIds).toList();
      if (removedIds.isNotEmpty) {
        final marks = List.filled(removedIds.length, '?').join(',');
        await txn.delete('release_tracks', where: 'id IN ($marks)', whereArgs: removedIds);
      }
      await txn.update('releases', {'updated_at': _now()}, where: 'id = ?', whereArgs: [releaseId]);
    });
  }

  Future<List<Map<String,Object?>>> releaseCatalogue() async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count
        FROM releases r
        LEFT JOIN labels l ON l.id = r.label_id
        LEFT JOIN companies c ON c.id = r.company_id
        LEFT JOIN distributors d ON d.id = r.distributor_id
        ORDER BY r.release_number DESC
      ''');


  Future<List<Map<String,Object?>>> releasesForLabel(String labelId) async =>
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

  Future<List<Map<String,Object?>>> releasesForCompany(String companyId) async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count
        FROM releases r
        LEFT JOIN labels l ON l.id = r.label_id
        LEFT JOIN companies c ON c.id = r.company_id
        LEFT JOIN distributors d ON d.id = r.distributor_id
        WHERE r.company_id = ? ORDER BY r.release_number DESC
      ''', [companyId]);

  Future<List<Map<String,Object?>>> releasesForDistributor(String distributorId) async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count
        FROM releases r
        LEFT JOIN labels l ON l.id = r.label_id
        LEFT JOIN companies c ON c.id = r.company_id
        LEFT JOIN distributors d ON d.id = r.distributor_id
        WHERE r.distributor_id = ? ORDER BY r.release_number DESC
      ''', [distributorId]);

  Future<List<Map<String,Object?>>> releaseTracks(String releaseId) async =>
      (await _db).rawQuery('''
        SELECT rt.*
        FROM release_tracks rt WHERE rt.release_id = ? ORDER BY rt.created_at, rt.id
      ''',[releaseId]);

  Future<List<Map<String,Object?>>> royalties() async =>
      (await _db).query('royalty_records', orderBy: 'period_end DESC, created_at DESC');

  Future<void> createRoyalty({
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
    await (await _db).insert('royalty_records', {
      'id': _id('royalty'), 'asset_type': asset, 'asset_id': assetKey,
      'payee_name': payee, 'period_start': periodStart, 'period_end': periodEnd,
      'gross_amount': grossAmount, 'deductions': deductions,
      'net_amount': grossAmount - deductions, 'currency_code': currency,
      'status': status, 'paid_at': paidDate?.toIso8601String().split('T').first,
      'reference': reference?.trim(), 'notes': notes?.trim(),
      'created_at': now, 'updated_at': now,
    });
  }

  Future<void> updateRoyalty({
    required String id,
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
    if (id.trim().isEmpty || asset.isEmpty || assetKey.isEmpty || payee.isEmpty || currency.length != 3) {
      throw ArgumentError('Record ID, asset, payee and a 3-letter currency code are required.');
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
    await (await _db).update('royalty_records', {
      'asset_type': asset, 'asset_id': assetKey, 'payee_name': payee,
      'period_start': start?.toIso8601String().split('T').first,
      'period_end': end?.toIso8601String().split('T').first,
      'gross_amount': grossAmount, 'deductions': deductions,
      'net_amount': grossAmount - deductions, 'currency_code': currency,
      'status': status, 'paid_at': paidDate?.toIso8601String().split('T').first,
      'reference': reference?.trim(), 'notes': notes?.trim(), 'updated_at': _now(),
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteCatalogueRecord(String kind, String id) async {
    if (id.trim().isEmpty) throw ArgumentError('Record ID is required.');
    final db = await _db;
    await db.transaction((txn) async {
      switch (kind) {
        case 'Artist':
          await txn.delete('composition_credits', where: 'artist_id = ?', whereArgs: [id]);
          await txn.delete('artists', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Release':
          await txn.delete('release_tracks', where: 'release_id = ?', whereArgs: [id]);
          await txn.delete('releases', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Label':
          await txn.update('releases', {'label_id': null, 'company_id': null, 'updated_at': _now()},
            where: 'label_id = ?', whereArgs: [id]);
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
            WHERE id IN (SELECT composition_id FROM composition_publishers WHERE publisher_id = ?)
          ''', [id]);
          await txn.delete('publishers', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Royalty':
          await txn.delete('royalty_records', where: 'id = ?', whereArgs: [id]);
          break;
        default:
          throw ArgumentError('Unsupported catalogue record type.');
      }
    });
  }

  Future<void> bulkDeleteCatalogueRecords(Map<String, List<String>> selections) async {
    final db = await _db;
    await db.transaction((txn) async {
      for (final entry in selections.entries) {
        final ids = entry.value.toSet().where((id) => id.trim().isNotEmpty).toList();
        if (ids.isEmpty) continue;
        final marks = List.filled(ids.length, '?').join(',');
        switch (entry.key) {
          case 'Artist':
            await txn.delete('composition_credits', where: 'artist_id IN ($marks)', whereArgs: ids);
            await txn.delete('artists', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Release':
            await txn.delete('release_tracks', where: 'release_id IN ($marks)', whereArgs: ids);
            await txn.delete('releases', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Label':
            await txn.update('releases', {'label_id': null, 'company_id': null, 'updated_at': _now()},
              where: 'label_id IN ($marks)', whereArgs: ids);
            await txn.delete('labels', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Company':
            await txn.update('releases', {'company_id': null}, where: 'company_id IN ($marks)', whereArgs: ids);
            await txn.delete('companies', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Distributor':
            await txn.update('releases', {'distributor_id': null}, where: 'distributor_id IN ($marks)', whereArgs: ids);
            await txn.delete('distributors', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Publisher':
            await txn.rawUpdate('''
              UPDATE compositions SET publisher_name = NULL
              WHERE id IN (SELECT composition_id FROM composition_publishers WHERE publisher_id IN ($marks))
            ''', ids);
            await txn.update('composition_publishers', {'publisher_id': null}, where: 'publisher_id IN ($marks)', whereArgs: ids);
            await txn.delete('publishers', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Royalty':
            await txn.delete('royalty_records', where: 'id IN ($marks)', whereArgs: ids);
            break;
          default:
            throw ArgumentError('Unsupported catalogue record type: ${entry.key}');
        }
      }
    });
  }

  Future<void> bulkUpdateNotes(String kind, List<String> ids, String notes) async {
    if (ids.isEmpty) return;
    final table = switch (kind) {
      'Artist' => 'artists',
      'Label' => 'labels',
      'Company' => 'companies',
      'Distributor' => 'distributors',
      'Publisher' => 'publishers',
      'Release' => 'releases',
      _ => throw ArgumentError('Bulk notes update is not supported for $kind.'),
    };
    final cleanIds = ids.toSet().toList();
    final marks = List.filled(cleanIds.length, '?').join(',');
    await (await _db).update(table, {'notes': notes.trim().isEmpty ? null : notes.trim(), 'updated_at': _now()},
      where: 'id IN ($marks)', whereArgs: cleanIds);
  }

  Future<List<Map<String, Object?>>> recentCatalogueActivity({int limit = 12}) async =>
      (await _db).rawQuery('''
        SELECT * FROM (
          SELECT 'Artist' AS kind, id, display_name AS title, created_at, updated_at FROM artists
          UNION ALL SELECT 'Label', id, name, created_at, updated_at FROM labels
          UNION ALL SELECT 'Company', id, name, created_at, updated_at FROM companies
          UNION ALL SELECT 'Distributor', id, name, created_at, updated_at FROM distributors
          UNION ALL SELECT 'Publisher', id, name, created_at, updated_at FROM publishers
          UNION ALL SELECT 'Release', id, title, created_at, updated_at FROM releases
          UNION ALL SELECT 'Composition', id, title, created_at, updated_at FROM compositions
        ) ORDER BY COALESCE(updated_at, created_at) DESC LIMIT ?
      ''', [limit]);

  DateTime? _ownershipDate(String? value, String field) {
    if (value == null || value.trim().isEmpty) return null;
    final parsed = DateTime.tryParse(value.trim());
    if (parsed == null) throw ArgumentError('Invalid ownership $field.');
    return DateTime.utc(parsed.year, parsed.month, parsed.day);
  }

}
).hasMatch(code)) {
          throw ArgumentError('ISRC must use the standard 12-character format.');
        }
        final mediaId = (track['mediaFileId'] ?? track['media_file_id'] ?? '').toString().trim();
        final suppliedId = (track['id'] ?? '').toString();
        final trackId = suppliedId.isNotEmpty && existingIds.contains(suppliedId)
            ? suppliedId
            : _id('release_tracks');
        final now = _now();
        final values = {
          'release_id': releaseId,
          'title': title,
          'isrc': code.isEmpty ? null : code,
          'isrc_source': code.isEmpty ? null : 'existing',
          'media_file_id': mediaId.isEmpty ? null : mediaId,
          'notes': track['notes'],
          'updated_at': now,
        };
        if (existingIds.contains(trackId)) {
          await txn.update('release_tracks', values, where: 'id = ?', whereArgs: [trackId]);
        } else {
          await txn.insert('release_tracks', {
            'id': trackId, ...values, 'created_at': now,
          });
        }
        retainedIds.add(trackId);
      }
      final removedIds = existingIds.difference(retainedIds).toList();
      if (removedIds.isNotEmpty) {
        final marks = List.filled(removedIds.length, '?').join(',');
        await txn.delete('release_tracks', where: 'id IN ($marks)', whereArgs: removedIds);
      }
      await txn.update('releases', {'updated_at': _now()}, where: 'id = ?', whereArgs: [releaseId]);
    });
  }

  Future<List<Map<String,Object?>>> releaseCatalogue() async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count
        FROM releases r
        LEFT JOIN labels l ON l.id = r.label_id
        LEFT JOIN companies c ON c.id = r.company_id
        LEFT JOIN distributors d ON d.id = r.distributor_id
        ORDER BY r.release_number DESC
      ''');


  Future<List<Map<String,Object?>>> releasesForLabel(String labelId) async =>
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

  Future<List<Map<String,Object?>>> releasesForCompany(String companyId) async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count
        FROM releases r
        LEFT JOIN labels l ON l.id = r.label_id
        LEFT JOIN companies c ON c.id = r.company_id
        LEFT JOIN distributors d ON d.id = r.distributor_id
        WHERE r.company_id = ? ORDER BY r.release_number DESC
      ''', [companyId]);

  Future<List<Map<String,Object?>>> releasesForDistributor(String distributorId) async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count
        FROM releases r
        LEFT JOIN labels l ON l.id = r.label_id
        LEFT JOIN companies c ON c.id = r.company_id
        LEFT JOIN distributors d ON d.id = r.distributor_id
        WHERE r.distributor_id = ? ORDER BY r.release_number DESC
      ''', [distributorId]);

  Future<List<Map<String,Object?>>> releaseTracks(String releaseId) async =>
      (await _db).rawQuery('''
        SELECT rt.*
        FROM release_tracks rt WHERE rt.release_id = ? ORDER BY rt.created_at, rt.id
      ''',[releaseId]);

  Future<List<Map<String,Object?>>> royalties() async =>
      (await _db).query('royalty_records', orderBy: 'period_end DESC, created_at DESC');

  Future<void> createRoyalty({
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
    await (await _db).insert('royalty_records', {
      'id': _id('royalty'), 'asset_type': asset, 'asset_id': assetKey,
      'payee_name': payee, 'period_start': periodStart, 'period_end': periodEnd,
      'gross_amount': grossAmount, 'deductions': deductions,
      'net_amount': grossAmount - deductions, 'currency_code': currency,
      'status': status, 'paid_at': paidDate?.toIso8601String().split('T').first,
      'reference': reference?.trim(), 'notes': notes?.trim(),
      'created_at': now, 'updated_at': now,
    });
  }

  Future<void> updateRoyalty({
    required String id,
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
    if (id.trim().isEmpty || asset.isEmpty || assetKey.isEmpty || payee.isEmpty || currency.length != 3) {
      throw ArgumentError('Record ID, asset, payee and a 3-letter currency code are required.');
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
    await (await _db).update('royalty_records', {
      'asset_type': asset, 'asset_id': assetKey, 'payee_name': payee,
      'period_start': start?.toIso8601String().split('T').first,
      'period_end': end?.toIso8601String().split('T').first,
      'gross_amount': grossAmount, 'deductions': deductions,
      'net_amount': grossAmount - deductions, 'currency_code': currency,
      'status': status, 'paid_at': paidDate?.toIso8601String().split('T').first,
      'reference': reference?.trim(), 'notes': notes?.trim(), 'updated_at': _now(),
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteCatalogueRecord(String kind, String id) async {
    if (id.trim().isEmpty) throw ArgumentError('Record ID is required.');
    final db = await _db;
    await db.transaction((txn) async {
      switch (kind) {
        case 'Artist':
          await txn.delete('composition_credits', where: 'artist_id = ?', whereArgs: [id]);
          await txn.delete('artists', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Release':
          await txn.delete('release_tracks', where: 'release_id = ?', whereArgs: [id]);
          await txn.delete('releases', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Label':
          await txn.update('releases', {'label_id': null, 'company_id': null, 'updated_at': _now()},
            where: 'label_id = ?', whereArgs: [id]);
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
            WHERE id IN (SELECT composition_id FROM composition_publishers WHERE publisher_id = ?)
          ''', [id]);
          await txn.delete('publishers', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Royalty':
          await txn.delete('royalty_records', where: 'id = ?', whereArgs: [id]);
          break;
        default:
          throw ArgumentError('Unsupported catalogue record type.');
      }
    });
  }

  Future<void> bulkDeleteCatalogueRecords(Map<String, List<String>> selections) async {
    final db = await _db;
    await db.transaction((txn) async {
      for (final entry in selections.entries) {
        final ids = entry.value.toSet().where((id) => id.trim().isNotEmpty).toList();
        if (ids.isEmpty) continue;
        final marks = List.filled(ids.length, '?').join(',');
        switch (entry.key) {
          case 'Artist':
            await txn.delete('composition_credits', where: 'artist_id IN ($marks)', whereArgs: ids);
            await txn.delete('artists', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Release':
            await txn.delete('release_tracks', where: 'release_id IN ($marks)', whereArgs: ids);
            await txn.delete('releases', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Label':
            await txn.update('releases', {'label_id': null, 'company_id': null, 'updated_at': _now()},
              where: 'label_id IN ($marks)', whereArgs: ids);
            await txn.delete('labels', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Company':
            await txn.update('releases', {'company_id': null}, where: 'company_id IN ($marks)', whereArgs: ids);
            await txn.delete('companies', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Distributor':
            await txn.update('releases', {'distributor_id': null}, where: 'distributor_id IN ($marks)', whereArgs: ids);
            await txn.delete('distributors', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Publisher':
            await txn.rawUpdate('''
              UPDATE compositions SET publisher_name = NULL
              WHERE id IN (SELECT composition_id FROM composition_publishers WHERE publisher_id IN ($marks))
            ''', ids);
            await txn.update('composition_publishers', {'publisher_id': null}, where: 'publisher_id IN ($marks)', whereArgs: ids);
            await txn.delete('publishers', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Royalty':
            await txn.delete('royalty_records', where: 'id IN ($marks)', whereArgs: ids);
            break;
          default:
            throw ArgumentError('Unsupported catalogue record type: ${entry.key}');
        }
      }
    });
  }

  Future<void> bulkUpdateNotes(String kind, List<String> ids, String notes) async {
    if (ids.isEmpty) return;
    final table = switch (kind) {
      'Artist' => 'artists',
      'Label' => 'labels',
      'Company' => 'companies',
      'Distributor' => 'distributors',
      'Publisher' => 'publishers',
      'Release' => 'releases',
      _ => throw ArgumentError('Bulk notes update is not supported for $kind.'),
    };
    final cleanIds = ids.toSet().toList();
    final marks = List.filled(cleanIds.length, '?').join(',');
    await (await _db).update(table, {'notes': notes.trim().isEmpty ? null : notes.trim(), 'updated_at': _now()},
      where: 'id IN ($marks)', whereArgs: cleanIds);
  }

  Future<List<Map<String, Object?>>> recentCatalogueActivity({int limit = 12}) async =>
      (await _db).rawQuery('''
        SELECT * FROM (
          SELECT 'Artist' AS kind, id, display_name AS title, created_at, updated_at FROM artists
          UNION ALL SELECT 'Label', id, name, created_at, updated_at FROM labels
          UNION ALL SELECT 'Company', id, name, created_at, updated_at FROM companies
          UNION ALL SELECT 'Distributor', id, name, created_at, updated_at FROM distributors
          UNION ALL SELECT 'Publisher', id, name, created_at, updated_at FROM publishers
          UNION ALL SELECT 'Release', id, title, created_at, updated_at FROM releases
          UNION ALL SELECT 'Composition', id, title, created_at, updated_at FROM compositions
        ) ORDER BY COALESCE(updated_at, created_at) DESC LIMIT ?
      ''', [limit]);

  DateTime? _ownershipDate(String? value, String field) {
    if (value == null || value.trim().isEmpty) return null;
    final parsed = DateTime.tryParse(value.trim());
    if (parsed == null) throw ArgumentError('Invalid ownership $field.');
    return DateTime.utc(parsed.year, parsed.month, parsed.day);
  }

}
