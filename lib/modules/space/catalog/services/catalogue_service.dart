import 'dart:math';
import 'package:sqflite/sqflite.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import 'package:my_finance/modules/space/services/agreement_territory_service.dart';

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

  static const List<String> contributorRoleOptions = [
    'Arranger', 'Composer', 'Lyricist',
    'Musician', 'Music Producer', 'Remixer',
  ];

  Future<List<Map<String, Object?>>> contributors() async =>
      (await _db).rawQuery('''
        SELECT c.id, c.display_name, c.legal_name, c.email, c.phone, c.notes,
          (
            SELECT GROUP_CONCAT(role, ', ')
            FROM (
              SELECT role FROM contributor_roles
              WHERE contributor_id = c.id
              ORDER BY role COLLATE NOCASE
            )
          ) AS contributor_roles
        FROM catalog_contributors c
        ORDER BY c.display_name COLLATE NOCASE
      ''');

  Future<void> saveContributor({
    String? id,
    required String displayName,
    String? legalName,
    String? email,
    String? phone,
    String? notes,
  }) async {
    final name = displayName.trim();
    if (name.isEmpty) throw ArgumentError('Contributor name is required.');
    final db = await _db;
    final now = _now();
    final values = <String, Object?>{
      'display_name': name,
      'legal_name': _nullableText(legalName),
      'email': _nullableText(email),
      'phone': _nullableText(phone),
      'notes': _nullableText(notes),
      'updated_at': now,
    };
    if (id == null) {
      await db.insert('catalog_contributors', {
        'id': _id('contributor'),
        ...values,
        'created_at': now,
      });
    } else {
      final updated = await db.update('catalog_contributors', values,
          where: 'id = ?', whereArgs: [id]);
      if (updated == 0) throw ArgumentError('Contributor does not exist.');
    }
  }

  String? _nullableText(String? value) {
    final text = value?.trim();
    return text == null || text.isEmpty ? null : text;
  }

  Future<void> setContributorRoles(String contributorId, List<String> roles) async {
    if (contributorId.trim().isEmpty) throw ArgumentError('Contributor is required.');
    final selected = roles.map((role) => role.trim())
        .where(contributorRoleOptions.contains).toSet();
    final db = await _db;
    final now = _now();
    await db.transaction((txn) async {
      final contributor = await txn.query('catalog_contributors',
          columns: ['id'], where: 'id = ?', whereArgs: [contributorId], limit: 1);
      if (contributor.isEmpty) throw ArgumentError('Selected Contributor does not exist.');
      await txn.delete('contributor_roles',
          where: 'contributor_id = ?', whereArgs: [contributorId]);
      for (final role in selected) {
        await txn.insert('contributor_roles', {
          'contributor_id': contributorId,
          'role': role,
          'created_at': now,
          'updated_at': now,
        });
      }
    });
  }

  Future<void> deleteContributor(String contributorId) async {
    await (await _db).delete('catalog_contributors',
        where: 'id = ?', whereArgs: [contributorId]);
  }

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
          // a country that already exists in the user's catalogue.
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

  Future<void> _ensureDefaultPlatforms() async {
    final db = await _db;
    const seedFlag = 'catalog_default_platforms_seeded_v1';
    final now = _now();
    await db.transaction((txn) async {
      final seeded = await txn.query(
        'catalog_seed_state',
        columns: ['seed_key'],
        where: 'seed_key = ?',
        whereArgs: [seedFlag],
        limit: 1,
      );
      if (seeded.isNotEmpty) return;

      final count = Sqflite.firstIntValue(
        await txn.rawQuery('SELECT COUNT(*) FROM catalog_platforms'),
      ) ?? 0;
      if (count == 0) {
        const entries = <(String, String, String)>[
          ('Spotify', 'streaming', 'https://www.spotify.com'),
          ('Apple Music', 'streaming', 'https://music.apple.com'),
          ('iTunes', 'download_store', 'https://www.apple.com/itunes'),
          ('YouTube Music', 'streaming', 'https://music.youtube.com'),
          ('Amazon Music', 'streaming', 'https://music.amazon.com'),
          ('Deezer', 'streaming', 'https://www.deezer.com'),
          ('TIDAL', 'streaming', 'https://tidal.com'),
          ('Qobuz', 'streaming', 'https://www.qobuz.com'),
          ('Napster', 'streaming', 'https://www.napster.com'),
          ('Pandora', 'streaming', 'https://www.pandora.com'),
          ('iHeartRadio', 'streaming', 'https://www.iheart.com'),
          ('SoundCloud', 'streaming', 'https://soundcloud.com'),
          ('Audiomack', 'streaming', 'https://audiomack.com'),
          ('Bandcamp', 'download_store', 'https://bandcamp.com'),
          ('Boomplay', 'streaming', 'https://www.boomplay.com'),
          ('Claro Música', 'streaming', 'https://www.claromusica.com'),
          ('MediaNet', 'streaming', 'https://www.mndigital.com'),
          ('JioSaavn', 'streaming', 'https://www.jiosaavn.com'),
          ('Gaana', 'streaming', 'https://gaana.com'),
          ('Hungama Music', 'streaming', 'https://www.hungama.com'),
          ('Wynk Music', 'streaming', 'https://wynk.in/music'),
          ('Resso', 'streaming', 'https://www.resso.com'),
          ('Joox', 'streaming', 'https://www.joox.com'),
          ('Tencent Music', 'streaming', 'https://www.tencentmusic.com'),
          ('QQ Music', 'streaming', 'https://y.qq.com'),
          ('Kugou Music', 'streaming', 'https://www.kugou.com'),
          ('Kuwo Music', 'streaming', 'https://www.kuwo.cn'),
          ('NetEase Cloud Music', 'streaming', 'https://music.163.com'),
          ('LINE MUSIC', 'streaming', 'https://music.line.me'),
          ('AWA', 'streaming', 'https://awa.fm'),
          ('Rakuten Music', 'streaming', 'https://music.rakuten.co.jp'),
          ('Melon', 'streaming', 'https://www.melon.com'),
          ('Genie Music', 'streaming', 'https://www.genie.co.kr'),
          ('FLO', 'streaming', 'https://www.music-flo.com'),
          ('Bugs!', 'streaming', 'https://music.bugs.co.kr'),
          ('VIBE', 'streaming', 'https://vibe.naver.com'),
          ('Anghami', 'streaming', 'https://www.anghami.com'),
          ('Mdundo', 'streaming', 'https://mdundo.com'),
          ('MusicTime', 'streaming', 'https://musictime.com'),
          ('Yandex Music', 'streaming', 'https://music.yandex.com'),
          ('VK Music', 'streaming', 'https://vk.com/music'),
          ('TikTok', 'video_platform', 'https://www.tiktok.com'),
          ('Instagram / Facebook', 'video_platform', 'https://www.meta.com'),
          ('YouTube', 'video_platform', 'https://www.youtube.com'),
          ('Snapchat', 'video_platform', 'https://www.snapchat.com'),
          ('Triller', 'video_platform', 'https://triller.co'),
        ];

        for (final entry in entries) {
          await txn.insert('catalog_platforms', {
            'id': _id('catalog_platform'),
            'name': entry.$1,
            'platform_type': entry.$2,
            'website': entry.$3,
            'is_active': 1,
            'created_at': now,
            'updated_at': now,
          });
        }
      }

      await txn.insert('catalog_seed_state', {'seed_key': seedFlag, 'created_at': now});
    });
  }

  Future<void> _ensureApprovedDiscoveryPlatforms() async {
    final db = await _db;
    const seedKey = 'catalog_approved_discovery_platforms_seed_v1';
    final now = _now();
    await db.transaction((txn) async {
      final seeded = await txn.query(
        'catalog_seed_state',
        columns: ['seed_key'],
        where: 'seed_key = ?',
        whereArgs: [seedKey],
        limit: 1,
      );
      if (seeded.isNotEmpty) return;

      const entries = <(String, String, String)>[
        ('Shazam', 'streaming', 'https://www.shazam.com'),
        ('ACRCloud', 'streaming', 'https://www.acrcloud.com'),
      ];
      for (final entry in entries) {
        await txn.insert('catalog_platforms', {
          'id': _id('catalog_platform'),
          'name': entry.$1,
          'platform_type': entry.$2,
          'website': entry.$3,
          'is_active': 1,
          'created_at': now,
          'updated_at': now,
        });
      }
      await txn.insert('catalog_seed_state', {
        'seed_key': seedKey,
        'created_at': now,
      });
    });
  }

  Future<List<Map<String, Object?>>> platforms() async {
    await _ensureDefaultPlatforms();
    await _ensureApprovedDiscoveryPlatforms();
    return (await _db).query(
      'catalog_platforms',
      orderBy: 'name COLLATE NOCASE',
    );
  }

  Future<List<String>> platformTerritoryIds(String platformId) async {
    final rows = await (await _db).query('catalog_platform_territories',
      columns: ['territory_id'], where: 'platform_id = ?', whereArgs: [platformId]);
    return rows.map((row) => row['territory_id'].toString()).toList();
  }

  Future<void> savePlatform({String? id, required String name, required String type,
    String? website, required bool active, List<String> territoryIds = const []}) async {
    final cleanName = name.trim();
    const types = {'streaming', 'download_store', 'video_platform'};
    if (cleanName.isEmpty || !types.contains(type)) {
      throw ArgumentError('Enter a platform name and select a valid platform type.');
    }
    final cleanWebsite = website?.trim();
    final db = await _db;
    final now = _now();
    final platformId = id ?? _id('catalog_platform');
    await db.transaction((txn) async {
      if (id == null) {
        await txn.insert('catalog_platforms', {
          'id': platformId, 'name': cleanName, 'platform_type': type,
          'website': cleanWebsite == null || cleanWebsite.isEmpty ? null : cleanWebsite,
          'is_active': active ? 1 : 0, 'created_at': now, 'updated_at': now,
        });
      } else {
        final changed = await txn.update('catalog_platforms', {
          'name': cleanName, 'platform_type': type,
          'website': cleanWebsite == null || cleanWebsite.isEmpty ? null : cleanWebsite,
          'is_active': active ? 1 : 0, 'updated_at': now,
        }, where: 'id = ?', whereArgs: [id]);
        if (changed == 0) throw ArgumentError('Store / Platform was not found.');
      }
      final selectedIds = territoryIds.map((value) => value.trim())
          .where((value) => value.isNotEmpty).toSet();
      for (final territoryId in selectedIds) {
        final rows = await txn.query('catalog_territories', columns: ['id'],
          where: 'id = ?', whereArgs: [territoryId], limit: 1);
        if (rows.isEmpty) throw ArgumentError('A selected Territory was not found.');
      }
      await txn.delete('catalog_platform_territories',
        where: 'platform_id = ?', whereArgs: [platformId]);
      for (final territoryId in selectedIds) {
        await txn.insert('catalog_platform_territories', {
          'platform_id': platformId, 'territory_id': territoryId, 'created_at': now,
        });
      }
    });
  }

  Future<void> deletePlatform(String id) async {
    if (id.trim().isEmpty) throw ArgumentError('Platform ID is required.');
    await (await _db).delete('catalog_platforms', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<String>> releasePlatformIds(String releaseId) async {
    final rows = await (await _db).query('release_platforms',
      columns: ['platform_id'], where: 'release_id = ?', whereArgs: [releaseId]);
    return rows.map((row) => row['platform_id'].toString()).toList();
  }

  Future<Map<String, Map<String, Object?>>> releasePlatformTerritories(
    String releaseId,
  ) async {
    final db = await _db;
    final distributionRows = await db.query(
      'release_platform_distribution',
      where: 'release_id = ?',
      whereArgs: [releaseId],
    );
    final result = <String, Map<String, Object?>>{};
    for (final row in distributionRows) {
      final platformId = row['platform_id'].toString();
      final territoryRows = await db.query(
        'release_platform_distribution_territories',
        columns: ['territory_id'],
        where: 'release_id = ? AND platform_id = ?',
        whereArgs: [releaseId, platformId],
      );
      result[platformId] = {
        'scope': row['territory_scope'].toString(),
        'territoryIds': territoryRows
            .map((territory) => territory['territory_id'].toString())
            .toList(),
      };
    }
    return result;
  }

  Future<void> replaceReleasePlatforms(
    String releaseId,
    List<String> platformIds, {
    Map<String, Map<String, Object?>> distribution = const {},
  }) async {
    final db = await _db;
    await db.transaction((txn) async {
      final release = await txn.query('releases', columns: ['id'],
        where: 'id = ?', whereArgs: [releaseId], limit: 1);
      if (release.isEmpty) throw ArgumentError('Release was not found.');
      final ids = platformIds.map((id) => id.trim()).where((id) => id.isNotEmpty).toSet();
      for (final id in ids) {
        final rows = await txn.query('catalog_platforms', columns: ['id'],
          where: 'id = ?', whereArgs: [id], limit: 1);
        if (rows.isEmpty) throw ArgumentError('A selected Store / Platform was not found.');
      }

      await txn.delete('release_platforms', where: 'release_id = ?', whereArgs: [releaseId]);
      for (final id in ids) {
        await txn.insert('release_platforms', {
          'release_id': releaseId, 'platform_id': id, 'created_at': _now(),
        });
        final config = distribution[id] ?? const <String, Object?>{};
        final scope = config['scope']?.toString() ?? 'worldwide';
        if (!const {'worldwide', 'regions', 'countries'}.contains(scope)) {
          throw ArgumentError('Invalid distribution territory scope for $id.');
        }
        final territoryIds = scope == 'worldwide'
            ? <String>{}
            : ((config['territoryIds'] as Iterable?)
                    ?.map((value) => value.toString().trim())
                    .where((value) => value.isNotEmpty)
                    .toSet() ??
                <String>{});
        if (scope != 'worldwide' && territoryIds.isEmpty) {
          throw ArgumentError('Select at least one territory for the selected store.');
        }
        final now = _now();
        await txn.insert('release_platform_distribution', {
          'release_id': releaseId,
          'platform_id': id,
          'territory_scope': scope,
          'created_at': now,
          'updated_at': now,
        });
        for (final territoryId in territoryIds) {
          final territoryRows = await txn.query(
            'catalog_territories',
            columns: ['id', 'territory_type'],
            where: 'id = ?',
            whereArgs: [territoryId],
            limit: 1,
          );
          if (territoryRows.isEmpty) {
            throw ArgumentError('A selected distribution territory was not found.');
          }
          final expectedType = scope == 'regions' ? 'region' : 'country';
          if (territoryRows.first['territory_type'] != expectedType) {
            throw ArgumentError('Choose only $expectedType territories for this store.');
          }
          await txn.insert('release_platform_distribution_territories', {
            'release_id': releaseId,
            'platform_id': id,
            'territory_id': territoryId,
            'created_at': now,
          });
        }
      }
    });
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
    String? mainArtistId,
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
        'main_artist_id': mainArtistId?.trim().isNotEmpty == true ? mainArtistId!.trim() : null,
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
    String? distributorId, String? notes, String? artworkPath,
    String? mainArtistId, bool clearArtwork = false,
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
      'main_artist_id': mainArtistId?.trim().isNotEmpty == true ? mainArtistId!.trim() : null,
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
    bool? aiGenerated,
    String? artistSource,
    String? artistId,
    String? composerArtistId,
    String? lyricistArtistId,
    String? featureArtistId,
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
      final releaseRows = await txn.query('releases', columns: ['release_type'],
        where: 'id = ?', whereArgs: [owner], limit: 1);
      final releaseType = releaseRows.first['release_type']?.toString();
      final now = _now();
      await txn.insert('release_tracks', {
        'id': _id('release_tracks'),
        'release_id': owner,
        'title': name,
        'isrc': code == null || code.isEmpty ? null : code,
        'isrc_source': code == null || code.isEmpty ? null : (isrcSource ?? 'existing'),
        'media_file_id': mediaFileId?.trim().isNotEmpty == true ? mediaFileId!.trim() : null,
        'ai_generated': aiGenerated == true ? 1 : aiGenerated == false ? 0 : null,
        'artist_source': releaseType == 'compilation' && artistSource == 'other' ? 'other' : 'release',
        'artist_id': releaseType == 'compilation' && artistSource == 'other'
            ? (artistId?.trim().isNotEmpty == true ? artistId!.trim() : null)
            : null,
        'composer_artist_id': composerArtistId?.trim().isNotEmpty == true ? composerArtistId!.trim() : null,
        'lyricist_artist_id': lyricistArtistId?.trim().isNotEmpty == true ? lyricistArtistId!.trim() : null,
        'feature_artist_id': featureArtistId?.trim().isNotEmpty == true ? featureArtistId!.trim() : null,
        'notes': notes,
        'created_at': now,
        'updated_at': now,
      });
    });
  }

  Future<void> updateReleaseTrack({
    required String id,
    required String title,
    String? isrc,
    String? notes,
    String? mediaFileId,
    bool? aiGenerated,
    String? artistSource,
    String? artistId,
    String? composerArtistId,
    String? lyricistArtistId,
    String? featureArtistId,
    bool updateCredits = false,
  }) async {
    final name = title.trim();
    final code = isrc?.trim().toUpperCase();
    final mediaId = mediaFileId?.trim() ?? '';
    if (id.trim().isEmpty || name.isEmpty) {
      throw ArgumentError('Release Track ID and title are required.');
    }
    if (code != null && code.isNotEmpty &&
        !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}$').hasMatch(code)) {
      throw ArgumentError('ISRC must use the standard 12-character format.');
    }
    final values = <String, Object?>{
      'title': name,
      'isrc': code == null || code.isEmpty ? null : code,
      'media_file_id': mediaId.isEmpty ? null : mediaId,
      'notes': notes?.trim(),
      'updated_at': _now(),
    };
    if (aiGenerated != null) {
      values['ai_generated'] = aiGenerated ? 1 : 0;
    }
    if (updateCredits) {
      values.addAll({
        'artist_source': artistSource == 'other' ? 'other' : 'release',
        'artist_id': artistSource == 'other' && artistId?.trim().isNotEmpty == true
            ? artistId!.trim()
            : null,
        'composer_artist_id': composerArtistId?.trim().isNotEmpty == true
            ? composerArtistId!.trim()
            : null,
        'lyricist_artist_id': lyricistArtistId?.trim().isNotEmpty == true
            ? lyricistArtistId!.trim()
            : null,
        'feature_artist_id': featureArtistId?.trim().isNotEmpty == true
            ? featureArtistId!.trim()
            : null,
      });
    }
    await (await _db).update(
      'release_tracks',
      values,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> replaceReleaseTracks(String releaseId, List<Map<String, Object?>> tracks) async {
    final db = await _db;
    await db.transaction((txn) async {
      final release = await txn.query('releases', columns: ['id', 'release_type'], where: 'id = ?', whereArgs: [releaseId], limit: 1);
      if (release.isEmpty) throw ArgumentError('Release was not found.');
      final isCompilation = release.first['release_type']?.toString() == 'compilation';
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
          'ai_generated': track['aiGenerated'] == true ? 1 : track['aiGenerated'] == false ? 0 : null,
          'artist_source': isCompilation && track['artistSource']?.toString() == 'other' ? 'other' : 'release',
          'artist_id': isCompilation && track['artistSource']?.toString() == 'other'
              ? (track['artistId']?.toString().trim().isNotEmpty == true ? track['artistId'].toString().trim() : null)
              : null,
          'composer_artist_id': track['composerArtistId']?.toString().trim().isNotEmpty == true ? track['composerArtistId'].toString().trim() : null,
          'lyricist_artist_id': track['lyricistArtistId']?.toString().trim().isNotEmpty == true ? track['lyricistArtistId'].toString().trim() : null,
          'feature_artist_id': track['featureArtistId']?.toString().trim().isNotEmpty == true ? track['featureArtistId'].toString().trim() : null,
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
        SELECT rt.*, r.main_artist_id, r.release_type,
          CASE
            WHEN r.release_type = 'compilation' AND rt.artist_source = 'other'
              THEN rt.artist_id
            ELSE r.main_artist_id
          END AS effective_artist_id
        FROM release_tracks rt
        INNER JOIN releases r ON r.id = rt.release_id
        WHERE rt.release_id = ?
        ORDER BY rt.created_at, rt.id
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
        case 'Platform':
          await txn.delete('catalog_platforms', where: 'id = ?', whereArgs: [id]);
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
          case 'Platform':
            await txn.delete('catalog_platforms', where: 'id IN ($marks)', whereArgs: ids);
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
    final values = <String, Object?>{
      'title': name,
      'isrc': code == null || code.isEmpty ? null : code,
      'media_file_id': mediaId.isEmpty ? null : mediaId,
      'notes': notes?.trim(),
      'updated_at': _now(),
    };
    if (aiGenerated != null) {
      values['ai_generated'] = aiGenerated ? 1 : 0;
    }
    if (updateCredits) {
      values.addAll({
        'artist_source': artistSource == 'other' ? 'other' : 'release',
        'artist_id': artistSource == 'other' && artistId?.trim().isNotEmpty == true
            ? artistId!.trim()
            : null,
        'composer_artist_id': composerArtistId?.trim().isNotEmpty == true
            ? composerArtistId!.trim()
            : null,
        'lyricist_artist_id': lyricistArtistId?.trim().isNotEmpty == true
            ? lyricistArtistId!.trim()
            : null,
        'feature_artist_id': featureArtistId?.trim().isNotEmpty == true
            ? featureArtistId!.trim()
            : null,
      });
    }
    await (await _db).update(
      'release_tracks',
      values,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> replaceReleaseTracks(String releaseId, List<Map<String, Object?>> tracks) async {
    final db = await _db;
    await db.transaction((txn) async {
      final release = await txn.query('releases', columns: ['id', 'release_type'], where: 'id = ?', whereArgs: [releaseId], limit: 1);
      if (release.isEmpty) throw ArgumentError('Release was not found.');
      final isCompilation = release.first['release_type']?.toString() == 'compilation';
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
          'ai_generated': track['aiGenerated'] == true ? 1 : track['aiGenerated'] == false ? 0 : null,
          'artist_source': isCompilation && track['artistSource']?.toString() == 'other' ? 'other' : 'release',
          'artist_id': isCompilation && track['artistSource']?.toString() == 'other'
              ? (track['artistId']?.toString().trim().isNotEmpty == true ? track['artistId'].toString().trim() : null)
              : null,
          'composer_artist_id': track['composerArtistId']?.toString().trim().isNotEmpty == true ? track['composerArtistId'].toString().trim() : null,
          'lyricist_artist_id': track['lyricistArtistId']?.toString().trim().isNotEmpty == true ? track['lyricistArtistId'].toString().trim() : null,
          'feature_artist_id': track['featureArtistId']?.toString().trim().isNotEmpty == true ? track['featureArtistId'].toString().trim() : null,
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
        SELECT rt.*, r.main_artist_id, r.release_type,
          CASE
            WHEN r.release_type = 'compilation' AND rt.artist_source = 'other'
              THEN rt.artist_id
            ELSE r.main_artist_id
          END AS effective_artist_id
        FROM release_tracks rt
        INNER JOIN releases r ON r.id = rt.release_id
        WHERE rt.release_id = ?
        ORDER BY rt.created_at, rt.id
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
        case 'Platform':
          await txn.delete('catalog_platforms', where: 'id = ?', whereArgs: [id]);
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
          case 'Platform':
            await txn.delete('catalog_platforms', where: 'id IN ($marks)', whereArgs: ids);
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
