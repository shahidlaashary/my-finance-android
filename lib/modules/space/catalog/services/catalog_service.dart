import 'dart:convert';
import 'dart:math';
import 'package:sqflite/sqflite.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';

/// Application service for Workspace Business Catalog records.
class CatalogService {
  CatalogService({Future<Database> Function()? databaseProvider})
      : _databaseProvider = databaseProvider ??
            (() async => MySpaceService.instance.database);

  final Future<Database> Function() _databaseProvider;
  Future<Database> get _db => _databaseProvider();
  String _id(String prefix) => '$prefix${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(99999)}';
  String _now() => DateTime.now().toUtc().toIso8601String();
  static const String _isrcPrefixPreferenceKey = 'catalog_isrc_official_prefix';
  static const String _isrcOfficialEnabledKey = 'catalog_isrc_official_enabled';
  static const String _upcPrefixKey = 'catalog_upc_official_company_prefix';
  static const String _upcOfficialEnabledKey = 'catalog_upc_official_enabled';

  static const String _upcProfilesKey = 'catalog_official_upc_profiles';
  static const String _isrcProfilesKey = 'catalog_official_isrc_profiles';

  String _profileSequenceKey(String kind, String id) =>
      'official_${kind}_profile_${id.replaceAll(RegExp(r'[^A-Za-z0-9_]'), '_')}';

  Future<List<Map<String, Object?>>> identifierProfiles(String kind) async {
    if (kind != 'upc' && kind != 'isrc') {
      throw ArgumentError('Unsupported identifier type.');
    }
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(kind == 'upc' ? _upcProfilesKey : _isrcProfilesKey);
    if (raw == null || raw.isEmpty) return <Map<String, Object?>>[];
    final decoded = jsonDecode(raw);
    if (decoded is! List) throw const FormatException('Invalid identifier profiles.');
    final db = await _db;
    final profiles = <Map<String, Object?>>[];
    for (final item in decoded.whereType<Map>()) {
      final profile = Map<String, Object?>.from(item);
      final id = profile['id']?.toString() ?? '';
      final rows = await db.query('id_sequences', columns: ['next_value'],
        where: 'entity_type = ?', whereArgs: [_profileSequenceKey(kind, id)], limit: 1);
      profile['nextSerial'] = rows.isEmpty
          ? (profile['nextSerial'] as num?)?.toInt() ?? 1
          : (rows.first['next_value'] as num).toInt();
      profiles.add(profile);
    }
    return profiles;
  }

  Future<void> saveIdentifierProfiles(
    String kind,
    List<Map<String, Object?>> profiles,
  ) async {
    if (kind != 'upc' && kind != 'isrc') {
      throw ArgumentError('Unsupported identifier type.');
    }
    if (profiles.where((p) => p['enabled'] == true).length > 1) {
      throw ArgumentError('Only one official profile can be active at a time.');
    }
    final normalized = <Map<String, Object?>>[];
    final ids = <String>{};
    for (final item in profiles) {
      final id = item['id']?.toString().trim() ?? '';
      final prefix = item['prefix']?.toString().trim() ?? '';
      final serial = int.tryParse(item['nextSerial']?.toString() ?? '') ?? 1;
      if (id.isEmpty || !ids.add(id)) throw ArgumentError('Each profile needs a unique ID.');
      if (kind == 'upc') {
        if (!RegExp(r'^[0-9]{6,10}
  Future<Map<String, Object>> releaseTrackIsrcSettings() async {
    final db = await _db;
    final rows = await db.query('id_sequences', columns: ['next_value'],
        where: 'entity_type = ?', whereArgs: ['official_release_track_isrc'], limit: 1);
    final preferences = await SharedPreferences.getInstance();
    return <String, Object>{
      'prefix': preferences.getString(_isrcPrefixPreferenceKey) ?? '',
      'officialEnabled': preferences.getBool(_isrcOfficialEnabledKey) ?? false,
      'nextSerial': rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt(),
    };
  }

  Future<void> saveReleaseTrackIsrcSettings({
    required String prefix,
    required int nextSerial,
    required bool officialEnabled,
  }) async {
    final normalizedPrefix = prefix.trim().toUpperCase();
    if (officialEnabled &&
        !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}$').hasMatch(normalizedPrefix)) {
      throw const FormatException('ISRC prefix must contain 2 letters followed by 3 letters or numbers.');
    }
    if (officialEnabled && (nextSerial < 1 || nextSerial > 99999)) {
      throw const FormatException('Next ISRC serial must be between 1 and 99999.');
    }
    if (officialEnabled) {
      final db = await _db;
      await db.transaction((txn) async {
        final rows = await txn.query('id_sequences', columns: ['next_value'],
            where: 'entity_type = ?', whereArgs: ['official_release_track_isrc'], limit: 1);
        final current = rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt();
        if (nextSerial < current) {
          throw FormatException('Next ISRC sequence cannot be lower than the current sequence ($current).');
        }
        final values = <String, Object?>{'next_value': nextSerial, 'updated_at': _now()};
        if (rows.isEmpty) {
          await txn.insert('id_sequences', {'entity_type': 'official_release_track_isrc', ...values});
        } else {
          await txn.update('id_sequences', values,
              where: 'entity_type = ?', whereArgs: ['official_release_track_isrc']);
        }
      });
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_isrcPrefixPreferenceKey, normalizedPrefix);
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_isrcOfficialEnabledKey, officialEnabled);
  }

  Future<Map<String, Object>> upcGenerationSettings() async {
    final rows = await (await _db).query('id_sequences',
        columns: ['next_value'], where: 'entity_type = ?',
        whereArgs: ['official_release_upc'], limit: 1);
    final preferences = await SharedPreferences.getInstance();
    return <String, Object>{
      'prefix': preferences.getString(_upcPrefixKey) ?? '',
      'officialEnabled': preferences.getBool(_upcOfficialEnabledKey) ?? false,
      'nextSerial': rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt(),
    };
  }

  Future<void> saveUpcGenerationSettings({
    required String prefix,
    required int nextSerial,
    required bool officialEnabled,
  }) async {
    final normalizedPrefix = prefix.trim();
    if (officialEnabled && !RegExp(r'^[0-9]{6,10}$').hasMatch(normalizedPrefix)) {
      throw const FormatException('GS1 company prefix must contain 6 to 10 digits.');
    }
    if (officialEnabled && (nextSerial < 1 || nextSerial > (pow(10, 11 - normalizedPrefix.length).toInt() - 1))) {
      throw const FormatException('UPC item sequence is outside the available range for this GS1 prefix.');
    }
    if (officialEnabled) {
      final db = await _db;
      await db.transaction((txn) async {
        final rows = await txn.query('id_sequences', columns: ['next_value'],
            where: 'entity_type = ?', whereArgs: ['official_release_upc'], limit: 1);
        final current = rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt();
        if (nextSerial < current) {
          throw FormatException('Next UPC sequence cannot be lower than the current sequence ($current).');
        }
        final values = <String, Object?>{'next_value': nextSerial, 'updated_at': _now()};
        if (rows.isEmpty) {
          await txn.insert('id_sequences', {'entity_type': 'official_release_upc', ...values});
        } else {
          await txn.update('id_sequences', values,
              where: 'entity_type = ?', whereArgs: ['official_release_upc']);
        }
      });
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_upcPrefixKey, normalizedPrefix);
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_upcOfficialEnabledKey, officialEnabled);
  }

  Future<String> nextReleaseUpc() async {
    final preferences = await SharedPreferences.getInstance();
    final profile = _enabledIdentifierProfile(preferences, 'upc');
    final prefix = profile?['prefix']?.toString() ?? '';
    final id = profile?['id']?.toString() ?? '';
    if (profile == null || !RegExp(r'^[0-9]{6,10}$').hasMatch(prefix)) {
      throw StateError('No official UPC profile is active.');
    }
    return (await _db).transaction((txn) async {
      final serial = await _nextCatalogNumber(txn, _profileSequenceKey('upc', id));
      final itemReferenceLength = 11 - prefix.length;
      if (serial > (pow(10, itemReferenceLength).toInt() - 1)) {
        throw StateError('The UPC item-reference sequence is exhausted for this GS1 prefix length.');
      }
      final body = prefix + serial.toString().padLeft(itemReferenceLength, '0');
      var sum = 0;
      for (var i = 0; i < body.length; i++) {
        final digit = int.parse(body[i]);
        sum += i.isEven ? digit * 3 : digit;
      }
      return body + ((10 - (sum % 10)) % 10).toString();
    });
  }

  Future<String> nextReleaseTrackIsrc() async {
    final preferences = await SharedPreferences.getInstance();
    final profile = _enabledIdentifierProfile(preferences, 'isrc');
    final prefix = profile?['prefix']?.toString().toUpperCase() ?? '';
    final id = profile?['id']?.toString() ?? '';
    if (profile == null || !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}$').hasMatch(prefix)) {
      throw StateError('No official ISRC profile is active.');
    }
    return (await _db).transaction((txn) async {
      final serial = await _nextCatalogNumber(txn, _profileSequenceKey('isrc', id));
      if (serial > 99999) throw StateError('The five-digit ISRC designation range is exhausted.');
      final year = (DateTime.now().year % 100).toString().padLeft(2, '0');
      return '$prefix$year${serial.toString().padLeft(5, '0')}';
    });
  }

  Future<Map<String, Object?>> releaseTrackHealthSummary() async {
    final rows = await (await _db).rawQuery('''
      SELECT COUNT(*) AS total,
             COALESCE(SUM(CASE WHEN isrc IS NULL OR TRIM(isrc) = '' THEN 1 ELSE 0 END), 0) AS missing_isrc
      FROM release_tracks
    ''');
    return rows.first;
  }

  Future<List<Map<String,Object?>>> artists() async =>
      (await _db).rawQuery('''
        SELECT a.*,
          (
            SELECT GROUP_CONCAT(role, ', ')
            FROM (
              SELECT role FROM artist_roles
              WHERE artist_id = a.id
              ORDER BY role COLLATE NOCASE
            )
          ) AS artist_roles
        FROM artists a
        ORDER BY a.display_name COLLATE NOCASE
      ''');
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
    'Arranger', 'Composer', 'Lyricist', 'Musician', 'Music Producer', 'Remixer',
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

  Future<void> setArtistRoles(String artistId, List<String> roles) async {
    if (artistId.trim().isEmpty) throw ArgumentError('Artist is required.');
    final selected = roles.map((role) => role.trim())
        .where(contributorRoleOptions.contains).toSet();
    final db = await _db;
    final now = _now();
    await db.transaction((txn) async {
      final artist = await txn.query('artists',
          columns: ['id'], where: 'id = ?', whereArgs: [artistId], limit: 1);
      if (artist.isEmpty) throw ArgumentError('Selected Artist does not exist.');
      await txn.delete('artist_roles', where: 'artist_id = ?', whereArgs: [artistId]);
      for (final role in selected) {
        await txn.insert('artist_roles', {
          'artist_id': artistId,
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
    final preferences = await SharedPreferences.getInstance();
    final activeUpcProfile = _enabledIdentifierProfile(preferences, 'upc');
    final officialUpcPrefix = activeUpcProfile?['prefix']?.toString().trim() ?? '';
    final officialUpcSequenceKey = activeUpcProfile == null
        ? null
        : _profileSequenceKey('upc', activeUpcProfile['id'].toString());
    final officialUpcEnabled = officialUpcSequenceKey != null &&
        RegExp(r'^[0-9]{6,10}
    final db = await _db;
    final id = _id('releases');
    await db.transaction((txn) async {
      final now = _now();
      final number = await _nextCatalogNumber(txn, 'releases');
      var assignedUpc = code == null || code.isEmpty ? null : code;
      var assignedUpcSource =
          assignedUpc == null ? null : (upcSource ?? 'existing');
      if (assignedUpc == null && officialUpcEnabled) {
        final serial = await _nextCatalogNumber(txn, officialUpcSequenceKey!);
        final itemReferenceLength = 11 - officialUpcPrefix.length;
        if (serial > (pow(10, itemReferenceLength).toInt() - 1)) {
          throw StateError('The UPC item-reference sequence is exhausted for this GS1 prefix length.');
        }
        final body =
            officialUpcPrefix + serial.toString().padLeft(itemReferenceLength, '0');
        var sum = 0;
        for (var i = 0; i < body.length; i++) {
          final digit = int.parse(body[i]);
          sum += i.isEven ? digit * 3 : digit;
        }
        assignedUpc = body + ((10 - (sum % 10)) % 10).toString();
        assignedUpcSource = 'official';
      }
      var resolvedCompanyId = companyId;
      if (labelId != null && labelId.trim().isNotEmpty) {
        final labelRows = await txn.query('labels', columns: ['company_id'],
            where: 'id = ?', whereArgs: [labelId], limit: 1);
        if (labelRows.isEmpty) {
          throw ArgumentError('Selected Label was not found.');
        }
        resolvedCompanyId = labelRows.first['company_id']?.toString();
      }
      await txn.insert('releases', {
        'id': id,
        'release_number': number,
        'title': name,
        'release_type': type,
        'release_date': releaseDate,
        'upc': assignedUpc,
        'upc_source': assignedUpcSource,
        'label_id': labelId,
        'company_id': resolvedCompanyId,
        'distributor_id': distributorId,
        'main_artist_id':
            mainArtistId?.trim().isNotEmpty == true ? mainArtistId!.trim() : null,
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
    String? composerContributorId,
    String? lyricistContributorId,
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
        'composer_contributor_id': composerContributorId?.trim().isNotEmpty == true ? composerContributorId!.trim() : null,
        'lyricist_contributor_id': lyricistContributorId?.trim().isNotEmpty == true ? lyricistContributorId!.trim() : null,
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
    String? composerContributorId,
    String? lyricistContributorId,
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
        'composer_contributor_id': composerContributorId?.trim().isNotEmpty == true
            ? composerContributorId!.trim()
            : null,
        'lyricist_contributor_id': lyricistContributorId?.trim().isNotEmpty == true
            ? lyricistContributorId!.trim()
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
    final preferences = await SharedPreferences.getInstance();
    final activeIsrcProfile = _enabledIdentifierProfile(preferences, 'isrc');
    final isrcPrefix = activeIsrcProfile?['prefix']?.toString().toUpperCase() ?? '';
    final officialIsrcSequenceKey = activeIsrcProfile == null
        ? null
        : _profileSequenceKey('isrc', activeIsrcProfile['id'].toString());
    final officialIsrcEnabled = officialIsrcSequenceKey != null &&
        RegExp(r'^[A-Z]{2}[A-Z0-9]{3}
    await db.transaction((txn) async {
      final release = await txn.query('releases', columns: ['id', 'release_type'],
          where: 'id = ?', whereArgs: [releaseId], limit: 1);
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
        var isrcSource = code.isEmpty ? null : 'existing';
        if (code.isEmpty && officialIsrcEnabled) {
          final serial = await _nextCatalogNumber(txn, officialIsrcSequenceKey!);
          if (serial > 99999) throw StateError('The five-digit ISRC designation range is exhausted.');
          final year = (DateTime.now().year % 100).toString().padLeft(2, '0');
          code = '$isrcPrefix$year${serial.toString().padLeft(5, '0')}';
          isrcSource = 'official';
        }
        if (code.isNotEmpty &&
            !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}$').hasMatch(code)) {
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
          'isrc_source': isrcSource,
          'media_file_id': mediaId.isEmpty ? null : mediaId,
          'ai_generated': track['aiGenerated'] == true ? 1 : track['aiGenerated'] == false ? 0 : null,
          'artist_source': isCompilation && track['artistSource']?.toString() == 'other' ? 'other' : 'release',
          'artist_id': isCompilation && track['artistSource']?.toString() == 'other'
              ? (track['artistId']?.toString().trim().isNotEmpty == true ? track['artistId'].toString().trim() : null)
              : null,
          'composer_contributor_id': track['composerContributorId']?.toString().trim().isNotEmpty == true ? track['composerContributorId'].toString().trim() : null,
          'lyricist_contributor_id': track['lyricistContributorId']?.toString().trim().isNotEmpty == true ? track['lyricistContributorId'].toString().trim() : null,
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
      await txn.update('releases', {'updated_at': _now()},
          where: 'id = ?', whereArgs: [releaseId]);
    });
  }

  Future<List<Map<String, Object?>>> releasePlatforms(String releaseId) async =>
      (await _db).rawQuery('''
        SELECT p.id, p.name
        FROM release_platforms rp
        INNER JOIN catalog_platforms p ON p.id = rp.platform_id
        WHERE rp.release_id = ?
        ORDER BY p.name COLLATE NOCASE
      ''', [releaseId]);

  Future<String> createReleaseTakedownRequest({
    required String releaseId,
    required String reason,
    String? reasonDetails,
    required List<Map<String, Object?>> selectedPlatforms,
  }) async {
    final cleanReason = reason.trim();
    if (releaseId.trim().isEmpty || cleanReason.isEmpty) {
      throw ArgumentError('Release and takedown reason are required.');
    }
    final selected = <String, String>{};
    for (final platform in selectedPlatforms) {
      final id = platform['id']?.toString().trim() ?? '';
      final name = platform['name']?.toString().trim() ?? '';
      if (id.isNotEmpty && name.isNotEmpty) selected[id] = name;
    }
    if (selected.isEmpty) {
      throw ArgumentError('Select at least one Store / Platform.');
    }

    final db = await _db;
    final requestId = _id('release_takedown');
    final now = _now();
    await db.transaction((txn) async {
      final release = await txn.query('releases', columns: ['id'],
        where: 'id = ?', whereArgs: [releaseId], limit: 1);
      if (release.isEmpty) throw ArgumentError('Release was not found.');
      final active = await txn.query('release_takedown_requests',
        columns: ['id'],
        where: "release_id = ? AND status IN ('requested', 'in_progress')",
        whereArgs: [releaseId], limit: 1);
      if (active.isNotEmpty) {
        throw StateError('An active takedown request already exists for this release.');
      }
      for (final platformId in selected.keys) {
        final linked = await txn.query('release_platforms',
          columns: ['platform_id'],
          where: 'release_id = ? AND platform_id = ?',
          whereArgs: [releaseId, platformId], limit: 1);
        if (linked.isEmpty) {
          throw ArgumentError('A selected Store / Platform is not assigned to this release.');
        }
      }
      await txn.insert('release_takedown_requests', {
        'id': requestId,
        'release_id': releaseId,
        'reason': cleanReason,
        'reason_details': _nullableText(reasonDetails),
        'selected_platforms_json': jsonEncode(selected.entries
            .map((entry) => {'id': entry.key, 'name': entry.value}).toList()),
        'status': 'requested',
        'requested_at': now,
        'updated_at': now,
      });
    });
    return requestId;
  }

  Future<List<Map<String, Object?>>> releaseTakedownRequests(
    String releaseId,
  ) async {
    final rows = await (await _db).query(
      'release_takedown_requests',
      where: 'release_id = ?',
      whereArgs: [releaseId],
      orderBy: 'requested_at DESC',
    );
    return rows.map((row) {
      final result = Map<String, Object?>.from(row);
      final raw = row['selected_platforms_json']?.toString() ?? '[]';
      try {
        final decoded = jsonDecode(raw);
        result['selected_platforms'] = decoded is List
            ? decoded.whereType<Map>().map((item) =>
                Map<String, Object?>.from(item)).toList()
            : <Map<String, Object?>>[];
      } catch (_) {
        result['selected_platforms'] = <Map<String, Object?>>[];
      }
      return result;
    }).toList();
  }

  Future<void> updateReleaseTakedownStatus({
    required String requestId,
    required String status,
  }) async {
    const allowed = {'in_progress', 'completed', 'rejected'};
    if (!allowed.contains(status)) {
      throw ArgumentError('Invalid takedown request status.');
    }
    final db = await _db;
    final rows = await db.query('release_takedown_requests',
      columns: ['status'], where: 'id = ?', whereArgs: [requestId], limit: 1);
    if (rows.isEmpty) throw ArgumentError('Takedown request was not found.');
    final current = rows.first['status']?.toString();
    if (current != 'requested' && current != 'in_progress') {
      throw StateError('This takedown request is already closed.');
    }
    final now = _now();
    await db.update('release_takedown_requests', {
      'status': status,
      'updated_at': now,
      if (status == 'completed' || status == 'rejected') 'completed_at': now,
    }, where: 'id = ?', whereArgs: [requestId]);
  }

  Future<void> cancelReleaseTakedownRequest(String requestId) async {
    final changed = await (await _db).update('release_takedown_requests', {
      'status': 'cancelled',
      'updated_at': _now(),
    }, where: "id = ? AND status = 'requested'", whereArgs: [requestId]);
    if (changed == 0) {
      throw StateError('Only a pending takedown request can be cancelled.');
    }
  }

  Future<List<Map<String,Object?>>> releaseCatalog() async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count,
          (SELECT tr.status FROM release_takedown_requests tr
            WHERE tr.release_id = r.id
            ORDER BY tr.requested_at DESC LIMIT 1) AS takedown_status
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

  Future<void> deleteCatalogRecord(String kind, String id) async {
    if (id.trim().isEmpty) throw ArgumentError('Record ID is required.');
    final db = await _db;
    await db.transaction((txn) async {
      switch (kind) {
        case 'Artist':
          await txn.delete('artists', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Release':
          await txn.delete('release_tracks', where: 'release_id = ?', whereArgs: [id]);
          await txn.delete('releases', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Track':
          final track = await txn.query('release_tracks', columns: ['id'], where: 'id = ?', whereArgs: [id], limit: 1);
          if (track.isEmpty) throw ArgumentError('Release Track was not found.');
          await txn.delete('release_tracks', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Platform':
          await txn.delete('catalog_platforms', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Royalty':
          await txn.delete('royalty_records', where: 'id = ?', whereArgs: [id]);
          break;
        default:
          throw ArgumentError('Unsupported catalog record type.');
      }
    });
  }

  Future<void> bulkDeleteCatalogRecords(Map<String, List<String>> selections) async {
    final db = await _db;
    await db.transaction((txn) async {
      for (final entry in selections.entries) {
        final ids = entry.value.toSet().where((id) => id.trim().isNotEmpty).toList();
        if (ids.isEmpty) continue;
        final marks = List.filled(ids.length, '?').join(',');
        switch (entry.key) {
          case 'Artist':
            await txn.delete('artists', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Release':
            await txn.delete('release_tracks', where: 'release_id IN ($marks)', whereArgs: ids);
            await txn.delete('releases', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Platform':
            await txn.delete('catalog_platforms', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Royalty':
            await txn.delete('royalty_records', where: 'id IN ($marks)', whereArgs: ids);
            break;
          default:
            throw ArgumentError('Unsupported catalog record type: ${entry.key}');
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

  Future<List<Map<String, Object?>>> recentCatalogActivity({int limit = 12}) async =>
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
).hasMatch(prefix)) {
          throw FormatException('Enter a valid 6–10 digit GS1 prefix for every UPC profile.');
        }
        if (serial < 1 || serial > (pow(10, 11 - prefix.length).toInt() - 1)) {
          throw const FormatException('A UPC sequence is outside the range allowed by its GS1 prefix.');
        }
      } else {
        if (!RegExp(r'^[A-Z]{2}[A-Z0-9]{3}
  Future<Map<String, Object>> releaseTrackIsrcSettings() async {
    final db = await _db;
    final rows = await db.query('id_sequences', columns: ['next_value'],
        where: 'entity_type = ?', whereArgs: ['official_release_track_isrc'], limit: 1);
    final preferences = await SharedPreferences.getInstance();
    return <String, Object>{
      'prefix': preferences.getString(_isrcPrefixPreferenceKey) ?? '',
      'officialEnabled': preferences.getBool(_isrcOfficialEnabledKey) ?? false,
      'nextSerial': rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt(),
    };
  }

  Future<void> saveReleaseTrackIsrcSettings({
    required String prefix,
    required int nextSerial,
    required bool officialEnabled,
  }) async {
    final normalizedPrefix = prefix.trim().toUpperCase();
    if (officialEnabled &&
        !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}$').hasMatch(normalizedPrefix)) {
      throw const FormatException('ISRC prefix must contain 2 letters followed by 3 letters or numbers.');
    }
    if (officialEnabled && (nextSerial < 1 || nextSerial > 99999)) {
      throw const FormatException('Next ISRC serial must be between 1 and 99999.');
    }
    if (officialEnabled) {
      final db = await _db;
      await db.transaction((txn) async {
        final rows = await txn.query('id_sequences', columns: ['next_value'],
            where: 'entity_type = ?', whereArgs: ['official_release_track_isrc'], limit: 1);
        final current = rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt();
        if (nextSerial < current) {
          throw FormatException('Next ISRC sequence cannot be lower than the current sequence ($current).');
        }
        final values = <String, Object?>{'next_value': nextSerial, 'updated_at': _now()};
        if (rows.isEmpty) {
          await txn.insert('id_sequences', {'entity_type': 'official_release_track_isrc', ...values});
        } else {
          await txn.update('id_sequences', values,
              where: 'entity_type = ?', whereArgs: ['official_release_track_isrc']);
        }
      });
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_isrcPrefixPreferenceKey, normalizedPrefix);
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_isrcOfficialEnabledKey, officialEnabled);
  }

  Future<Map<String, Object>> upcGenerationSettings() async {
    final rows = await (await _db).query('id_sequences',
        columns: ['next_value'], where: 'entity_type = ?',
        whereArgs: ['official_release_upc'], limit: 1);
    final preferences = await SharedPreferences.getInstance();
    return <String, Object>{
      'prefix': preferences.getString(_upcPrefixKey) ?? '',
      'officialEnabled': preferences.getBool(_upcOfficialEnabledKey) ?? false,
      'nextSerial': rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt(),
    };
  }

  Future<void> saveUpcGenerationSettings({
    required String prefix,
    required int nextSerial,
    required bool officialEnabled,
  }) async {
    final normalizedPrefix = prefix.trim();
    if (officialEnabled && !RegExp(r'^[0-9]{6,10}$').hasMatch(normalizedPrefix)) {
      throw const FormatException('GS1 company prefix must contain 6 to 10 digits.');
    }
    if (officialEnabled && (nextSerial < 1 || nextSerial > (pow(10, 11 - normalizedPrefix.length).toInt() - 1))) {
      throw const FormatException('UPC item sequence is outside the available range for this GS1 prefix.');
    }
    if (officialEnabled) {
      final db = await _db;
      await db.transaction((txn) async {
        final rows = await txn.query('id_sequences', columns: ['next_value'],
            where: 'entity_type = ?', whereArgs: ['official_release_upc'], limit: 1);
        final current = rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt();
        if (nextSerial < current) {
          throw FormatException('Next UPC sequence cannot be lower than the current sequence ($current).');
        }
        final values = <String, Object?>{'next_value': nextSerial, 'updated_at': _now()};
        if (rows.isEmpty) {
          await txn.insert('id_sequences', {'entity_type': 'official_release_upc', ...values});
        } else {
          await txn.update('id_sequences', values,
              where: 'entity_type = ?', whereArgs: ['official_release_upc']);
        }
      });
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_upcPrefixKey, normalizedPrefix);
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_upcOfficialEnabledKey, officialEnabled);
  }

  Future<String> nextReleaseUpc() async {
    final preferences = await SharedPreferences.getInstance();
    final prefix = (preferences.getString(_upcPrefixKey) ?? '').trim();
    if (!(preferences.getBool(_upcOfficialEnabledKey) ?? false) ||
        !RegExp(r'^[0-9]{6,10}$').hasMatch(prefix)) {
      throw StateError('Official UPC is not enabled and configured in Catalog Controls.');
    }
    return (await _db).transaction((txn) async {
      final serial = await _nextCatalogNumber(txn, 'official_release_upc');
      final itemReferenceLength = 11 - prefix.length;
      if (serial > (pow(10, itemReferenceLength).toInt() - 1)) throw StateError('The UPC item-reference sequence is exhausted for this GS1 prefix length.');
      final body = prefix + serial.toString().padLeft(itemReferenceLength, '0');
      var sum = 0;
      for (var i = 0; i < body.length; i++) {
        final digit = int.parse(body[i]);
        sum += i.isEven ? digit * 3 : digit;
      }
      final check = (10 - (sum % 10)) % 10;
      return body + check.toString();
    });
  }

  Future<String> nextReleaseTrackIsrc() async {
    final preferences = await SharedPreferences.getInstance();
    final prefix = (preferences.getString(_isrcPrefixPreferenceKey) ?? '').toUpperCase();
    if (!(preferences.getBool(_isrcOfficialEnabledKey) ?? false) ||
        !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}$').hasMatch(prefix)) {
      throw StateError('Official ISRC is not enabled and configured in Catalog Controls.');
    }
    return (await _db).transaction((txn) async {
      final serial = await _nextCatalogNumber(txn, 'official_release_track_isrc');
      if (serial > 99999) throw StateError('The five-digit ISRC designation range is exhausted.');
      final year = (DateTime.now().year % 100).toString().padLeft(2, '0');
      return '$prefix$year${serial.toString().padLeft(5, '0')}';
    });
  }

  Future<Map<String, Object?>> releaseTrackHealthSummary() async {
    final rows = await (await _db).rawQuery('''
      SELECT COUNT(*) AS total,
             COALESCE(SUM(CASE WHEN isrc IS NULL OR TRIM(isrc) = '' THEN 1 ELSE 0 END), 0) AS missing_isrc
      FROM release_tracks
    ''');
    return rows.first;
  }

  Future<List<Map<String,Object?>>> artists() async =>
      (await _db).rawQuery('''
        SELECT a.*,
          (
            SELECT GROUP_CONCAT(role, ', ')
            FROM (
              SELECT role FROM artist_roles
              WHERE artist_id = a.id
              ORDER BY role COLLATE NOCASE
            )
          ) AS artist_roles
        FROM artists a
        ORDER BY a.display_name COLLATE NOCASE
      ''');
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
    'Arranger', 'Composer', 'Lyricist', 'Musician', 'Music Producer', 'Remixer',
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

  Future<void> setArtistRoles(String artistId, List<String> roles) async {
    if (artistId.trim().isEmpty) throw ArgumentError('Artist is required.');
    final selected = roles.map((role) => role.trim())
        .where(contributorRoleOptions.contains).toSet();
    final db = await _db;
    final now = _now();
    await db.transaction((txn) async {
      final artist = await txn.query('artists',
          columns: ['id'], where: 'id = ?', whereArgs: [artistId], limit: 1);
      if (artist.isEmpty) throw ArgumentError('Selected Artist does not exist.');
      await txn.delete('artist_roles', where: 'artist_id = ?', whereArgs: [artistId]);
      for (final role in selected) {
        await txn.insert('artist_roles', {
          'artist_id': artistId,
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
    final preferences = await SharedPreferences.getInstance();
    final officialUpcPrefix =
        (preferences.getString(_upcPrefixKey) ?? '').trim();
    final officialUpcEnabled =
        (preferences.getBool(_upcOfficialEnabledKey) ?? false) &&
        RegExp(r'^[0-9]{6,10}$').hasMatch(officialUpcPrefix);
    final db = await _db;
    final id = _id('releases');
    await db.transaction((txn) async {
      final now = _now();
      final number = await _nextCatalogNumber(txn, 'releases');
      var assignedUpc = code == null || code.isEmpty ? null : code;
      var assignedUpcSource =
          assignedUpc == null ? null : (upcSource ?? 'existing');
      if (assignedUpc == null && officialUpcEnabled) {
        final serial = await _nextCatalogNumber(txn, 'official_release_upc');
        final itemReferenceLength = 11 - officialUpcPrefix.length;
        if (serial > (pow(10, itemReferenceLength).toInt() - 1)) {
          throw StateError('The UPC item-reference sequence is exhausted for this GS1 prefix length.');
        }
        final body =
            officialUpcPrefix + serial.toString().padLeft(itemReferenceLength, '0');
        var sum = 0;
        for (var i = 0; i < body.length; i++) {
          final digit = int.parse(body[i]);
          sum += i.isEven ? digit * 3 : digit;
        }
        assignedUpc = body + ((10 - (sum % 10)) % 10).toString();
        assignedUpcSource = 'official';
      }
      var resolvedCompanyId = companyId;
      if (labelId != null && labelId.trim().isNotEmpty) {
        final labelRows = await txn.query('labels', columns: ['company_id'],
            where: 'id = ?', whereArgs: [labelId], limit: 1);
        if (labelRows.isEmpty) {
          throw ArgumentError('Selected Label was not found.');
        }
        resolvedCompanyId = labelRows.first['company_id']?.toString();
      }
      await txn.insert('releases', {
        'id': id,
        'release_number': number,
        'title': name,
        'release_type': type,
        'release_date': releaseDate,
        'upc': assignedUpc,
        'upc_source': assignedUpcSource,
        'label_id': labelId,
        'company_id': resolvedCompanyId,
        'distributor_id': distributorId,
        'main_artist_id':
            mainArtistId?.trim().isNotEmpty == true ? mainArtistId!.trim() : null,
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
    String? composerContributorId,
    String? lyricistContributorId,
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
        'composer_contributor_id': composerContributorId?.trim().isNotEmpty == true ? composerContributorId!.trim() : null,
        'lyricist_contributor_id': lyricistContributorId?.trim().isNotEmpty == true ? lyricistContributorId!.trim() : null,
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
    String? composerContributorId,
    String? lyricistContributorId,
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
        'composer_contributor_id': composerContributorId?.trim().isNotEmpty == true
            ? composerContributorId!.trim()
            : null,
        'lyricist_contributor_id': lyricistContributorId?.trim().isNotEmpty == true
            ? lyricistContributorId!.trim()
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
    final preferences = await SharedPreferences.getInstance();
    final isrcPrefix = (preferences.getString(_isrcPrefixPreferenceKey) ?? '').toUpperCase();
    final officialIsrcEnabled =
        (preferences.getBool(_isrcOfficialEnabledKey) ?? false) &&
        RegExp(r'^[A-Z]{2}[A-Z0-9]{3}$').hasMatch(isrcPrefix);
    await db.transaction((txn) async {
      final release = await txn.query('releases', columns: ['id', 'release_type'],
          where: 'id = ?', whereArgs: [releaseId], limit: 1);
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
        var isrcSource = code.isEmpty ? null : 'existing';
        if (code.isEmpty && officialIsrcEnabled) {
          final serial = await _nextCatalogNumber(txn, 'official_release_track_isrc');
          if (serial > 99999) throw StateError('The five-digit ISRC designation range is exhausted.');
          final year = (DateTime.now().year % 100).toString().padLeft(2, '0');
          code = '$isrcPrefix$year${serial.toString().padLeft(5, '0')}';
          isrcSource = 'official';
        }
        if (code.isNotEmpty &&
            !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}$').hasMatch(code)) {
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
          'isrc_source': isrcSource,
          'media_file_id': mediaId.isEmpty ? null : mediaId,
          'ai_generated': track['aiGenerated'] == true ? 1 : track['aiGenerated'] == false ? 0 : null,
          'artist_source': isCompilation && track['artistSource']?.toString() == 'other' ? 'other' : 'release',
          'artist_id': isCompilation && track['artistSource']?.toString() == 'other'
              ? (track['artistId']?.toString().trim().isNotEmpty == true ? track['artistId'].toString().trim() : null)
              : null,
          'composer_contributor_id': track['composerContributorId']?.toString().trim().isNotEmpty == true ? track['composerContributorId'].toString().trim() : null,
          'lyricist_contributor_id': track['lyricistContributorId']?.toString().trim().isNotEmpty == true ? track['lyricistContributorId'].toString().trim() : null,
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
      await txn.update('releases', {'updated_at': _now()},
          where: 'id = ?', whereArgs: [releaseId]);
    });
  }

  Future<List<Map<String, Object?>>> releasePlatforms(String releaseId) async =>
      (await _db).rawQuery('''
        SELECT p.id, p.name
        FROM release_platforms rp
        INNER JOIN catalog_platforms p ON p.id = rp.platform_id
        WHERE rp.release_id = ?
        ORDER BY p.name COLLATE NOCASE
      ''', [releaseId]);

  Future<String> createReleaseTakedownRequest({
    required String releaseId,
    required String reason,
    String? reasonDetails,
    required List<Map<String, Object?>> selectedPlatforms,
  }) async {
    final cleanReason = reason.trim();
    if (releaseId.trim().isEmpty || cleanReason.isEmpty) {
      throw ArgumentError('Release and takedown reason are required.');
    }
    final selected = <String, String>{};
    for (final platform in selectedPlatforms) {
      final id = platform['id']?.toString().trim() ?? '';
      final name = platform['name']?.toString().trim() ?? '';
      if (id.isNotEmpty && name.isNotEmpty) selected[id] = name;
    }
    if (selected.isEmpty) {
      throw ArgumentError('Select at least one Store / Platform.');
    }

    final db = await _db;
    final requestId = _id('release_takedown');
    final now = _now();
    await db.transaction((txn) async {
      final release = await txn.query('releases', columns: ['id'],
        where: 'id = ?', whereArgs: [releaseId], limit: 1);
      if (release.isEmpty) throw ArgumentError('Release was not found.');
      final active = await txn.query('release_takedown_requests',
        columns: ['id'],
        where: "release_id = ? AND status IN ('requested', 'in_progress')",
        whereArgs: [releaseId], limit: 1);
      if (active.isNotEmpty) {
        throw StateError('An active takedown request already exists for this release.');
      }
      for (final platformId in selected.keys) {
        final linked = await txn.query('release_platforms',
          columns: ['platform_id'],
          where: 'release_id = ? AND platform_id = ?',
          whereArgs: [releaseId, platformId], limit: 1);
        if (linked.isEmpty) {
          throw ArgumentError('A selected Store / Platform is not assigned to this release.');
        }
      }
      await txn.insert('release_takedown_requests', {
        'id': requestId,
        'release_id': releaseId,
        'reason': cleanReason,
        'reason_details': _nullableText(reasonDetails),
        'selected_platforms_json': jsonEncode(selected.entries
            .map((entry) => {'id': entry.key, 'name': entry.value}).toList()),
        'status': 'requested',
        'requested_at': now,
        'updated_at': now,
      });
    });
    return requestId;
  }

  Future<List<Map<String, Object?>>> releaseTakedownRequests(
    String releaseId,
  ) async {
    final rows = await (await _db).query(
      'release_takedown_requests',
      where: 'release_id = ?',
      whereArgs: [releaseId],
      orderBy: 'requested_at DESC',
    );
    return rows.map((row) {
      final result = Map<String, Object?>.from(row);
      final raw = row['selected_platforms_json']?.toString() ?? '[]';
      try {
        final decoded = jsonDecode(raw);
        result['selected_platforms'] = decoded is List
            ? decoded.whereType<Map>().map((item) =>
                Map<String, Object?>.from(item)).toList()
            : <Map<String, Object?>>[];
      } catch (_) {
        result['selected_platforms'] = <Map<String, Object?>>[];
      }
      return result;
    }).toList();
  }

  Future<void> updateReleaseTakedownStatus({
    required String requestId,
    required String status,
  }) async {
    const allowed = {'in_progress', 'completed', 'rejected'};
    if (!allowed.contains(status)) {
      throw ArgumentError('Invalid takedown request status.');
    }
    final db = await _db;
    final rows = await db.query('release_takedown_requests',
      columns: ['status'], where: 'id = ?', whereArgs: [requestId], limit: 1);
    if (rows.isEmpty) throw ArgumentError('Takedown request was not found.');
    final current = rows.first['status']?.toString();
    if (current != 'requested' && current != 'in_progress') {
      throw StateError('This takedown request is already closed.');
    }
    final now = _now();
    await db.update('release_takedown_requests', {
      'status': status,
      'updated_at': now,
      if (status == 'completed' || status == 'rejected') 'completed_at': now,
    }, where: 'id = ?', whereArgs: [requestId]);
  }

  Future<void> cancelReleaseTakedownRequest(String requestId) async {
    final changed = await (await _db).update('release_takedown_requests', {
      'status': 'cancelled',
      'updated_at': _now(),
    }, where: "id = ? AND status = 'requested'", whereArgs: [requestId]);
    if (changed == 0) {
      throw StateError('Only a pending takedown request can be cancelled.');
    }
  }

  Future<List<Map<String,Object?>>> releaseCatalog() async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count,
          (SELECT tr.status FROM release_takedown_requests tr
            WHERE tr.release_id = r.id
            ORDER BY tr.requested_at DESC LIMIT 1) AS takedown_status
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

  Future<void> deleteCatalogRecord(String kind, String id) async {
    if (id.trim().isEmpty) throw ArgumentError('Record ID is required.');
    final db = await _db;
    await db.transaction((txn) async {
      switch (kind) {
        case 'Artist':
          await txn.delete('artists', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Release':
          await txn.delete('release_tracks', where: 'release_id = ?', whereArgs: [id]);
          await txn.delete('releases', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Track':
          final track = await txn.query('release_tracks', columns: ['id'], where: 'id = ?', whereArgs: [id], limit: 1);
          if (track.isEmpty) throw ArgumentError('Release Track was not found.');
          await txn.delete('release_tracks', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Platform':
          await txn.delete('catalog_platforms', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Royalty':
          await txn.delete('royalty_records', where: 'id = ?', whereArgs: [id]);
          break;
        default:
          throw ArgumentError('Unsupported catalog record type.');
      }
    });
  }

  Future<void> bulkDeleteCatalogRecords(Map<String, List<String>> selections) async {
    final db = await _db;
    await db.transaction((txn) async {
      for (final entry in selections.entries) {
        final ids = entry.value.toSet().where((id) => id.trim().isNotEmpty).toList();
        if (ids.isEmpty) continue;
        final marks = List.filled(ids.length, '?').join(',');
        switch (entry.key) {
          case 'Artist':
            await txn.delete('artists', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Release':
            await txn.delete('release_tracks', where: 'release_id IN ($marks)', whereArgs: ids);
            await txn.delete('releases', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Platform':
            await txn.delete('catalog_platforms', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Royalty':
            await txn.delete('royalty_records', where: 'id IN ($marks)', whereArgs: ids);
            break;
          default:
            throw ArgumentError('Unsupported catalog record type: ${entry.key}');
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

  Future<List<Map<String, Object?>>> recentCatalogActivity({int limit = 12}) async =>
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
).hasMatch(prefix.toUpperCase())) {
          throw FormatException('Enter a valid five-character ISRC registrant prefix for every ISRC profile.');
        }
        if (serial < 1 || serial > 99999) {
          throw const FormatException('ISRC sequence must be between 1 and 99999.');
        }
      }
      normalized.add({
        'id': id,
        'prefix': kind == 'isrc' ? prefix.toUpperCase() : prefix,
        'nextSerial': serial,
        'enabled': item['enabled'] == true,
      });
    }
    final db = await _db;
    await db.transaction((txn) async {
      for (final profile in normalized) {
        final key = _profileSequenceKey(kind, profile['id'].toString());
        final rows = await txn.query('id_sequences', columns: ['next_value'],
          where: 'entity_type = ?', whereArgs: [key], limit: 1);
        final requested = profile['nextSerial'] as int;
        final current = rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt();
        if (requested < current) {
          throw FormatException('Sequence for this profile cannot be lower than its current value ($current).');
        }
        final values = <String, Object?>{'next_value': requested, 'updated_at': _now()};
        if (rows.isEmpty) {
          await txn.insert('id_sequences', {'entity_type': key, ...values});
        } else {
          await txn.update('id_sequences', values, where: 'entity_type = ?', whereArgs: [key]);
        }
      }
    });
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      kind == 'upc' ? _upcProfilesKey : _isrcProfilesKey,
      jsonEncode(normalized),
    );
  }

  Map<String, Object?>? _enabledIdentifierProfile(
    SharedPreferences preferences,
    String kind,
  ) {
    final raw = preferences.getString(kind == 'upc' ? _upcProfilesKey : _isrcProfilesKey);
    if (raw == null || raw.isEmpty) return null;
    final decoded = jsonDecode(raw);
    if (decoded is! List) return null;
    for (final item in decoded.whereType<Map>()) {
      if (item['enabled'] == true) return Map<String, Object?>.from(item);
    }
    return null;
  }

  Future<Map<String, Object>> releaseTrackIsrcSettings() async {
    final db = await _db;
    final rows = await db.query('id_sequences', columns: ['next_value'],
        where: 'entity_type = ?', whereArgs: ['official_release_track_isrc'], limit: 1);
    final preferences = await SharedPreferences.getInstance();
    return <String, Object>{
      'prefix': preferences.getString(_isrcPrefixPreferenceKey) ?? '',
      'officialEnabled': preferences.getBool(_isrcOfficialEnabledKey) ?? false,
      'nextSerial': rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt(),
    };
  }

  Future<void> saveReleaseTrackIsrcSettings({
    required String prefix,
    required int nextSerial,
    required bool officialEnabled,
  }) async {
    final normalizedPrefix = prefix.trim().toUpperCase();
    if (officialEnabled &&
        !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}$').hasMatch(normalizedPrefix)) {
      throw const FormatException('ISRC prefix must contain 2 letters followed by 3 letters or numbers.');
    }
    if (officialEnabled && (nextSerial < 1 || nextSerial > 99999)) {
      throw const FormatException('Next ISRC serial must be between 1 and 99999.');
    }
    if (officialEnabled) {
      final db = await _db;
      await db.transaction((txn) async {
        final rows = await txn.query('id_sequences', columns: ['next_value'],
            where: 'entity_type = ?', whereArgs: ['official_release_track_isrc'], limit: 1);
        final current = rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt();
        if (nextSerial < current) {
          throw FormatException('Next ISRC sequence cannot be lower than the current sequence ($current).');
        }
        final values = <String, Object?>{'next_value': nextSerial, 'updated_at': _now()};
        if (rows.isEmpty) {
          await txn.insert('id_sequences', {'entity_type': 'official_release_track_isrc', ...values});
        } else {
          await txn.update('id_sequences', values,
              where: 'entity_type = ?', whereArgs: ['official_release_track_isrc']);
        }
      });
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_isrcPrefixPreferenceKey, normalizedPrefix);
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_isrcOfficialEnabledKey, officialEnabled);
  }

  Future<Map<String, Object>> upcGenerationSettings() async {
    final rows = await (await _db).query('id_sequences',
        columns: ['next_value'], where: 'entity_type = ?',
        whereArgs: ['official_release_upc'], limit: 1);
    final preferences = await SharedPreferences.getInstance();
    return <String, Object>{
      'prefix': preferences.getString(_upcPrefixKey) ?? '',
      'officialEnabled': preferences.getBool(_upcOfficialEnabledKey) ?? false,
      'nextSerial': rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt(),
    };
  }

  Future<void> saveUpcGenerationSettings({
    required String prefix,
    required int nextSerial,
    required bool officialEnabled,
  }) async {
    final normalizedPrefix = prefix.trim();
    if (officialEnabled && !RegExp(r'^[0-9]{6,10}$').hasMatch(normalizedPrefix)) {
      throw const FormatException('GS1 company prefix must contain 6 to 10 digits.');
    }
    if (officialEnabled && (nextSerial < 1 || nextSerial > (pow(10, 11 - normalizedPrefix.length).toInt() - 1))) {
      throw const FormatException('UPC item sequence is outside the available range for this GS1 prefix.');
    }
    if (officialEnabled) {
      final db = await _db;
      await db.transaction((txn) async {
        final rows = await txn.query('id_sequences', columns: ['next_value'],
            where: 'entity_type = ?', whereArgs: ['official_release_upc'], limit: 1);
        final current = rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt();
        if (nextSerial < current) {
          throw FormatException('Next UPC sequence cannot be lower than the current sequence ($current).');
        }
        final values = <String, Object?>{'next_value': nextSerial, 'updated_at': _now()};
        if (rows.isEmpty) {
          await txn.insert('id_sequences', {'entity_type': 'official_release_upc', ...values});
        } else {
          await txn.update('id_sequences', values,
              where: 'entity_type = ?', whereArgs: ['official_release_upc']);
        }
      });
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_upcPrefixKey, normalizedPrefix);
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_upcOfficialEnabledKey, officialEnabled);
  }

  Future<String> nextReleaseUpc() async {
    final preferences = await SharedPreferences.getInstance();
    final prefix = (preferences.getString(_upcPrefixKey) ?? '').trim();
    if (!(preferences.getBool(_upcOfficialEnabledKey) ?? false) ||
        !RegExp(r'^[0-9]{6,10}$').hasMatch(prefix)) {
      throw StateError('Official UPC is not enabled and configured in Catalog Controls.');
    }
    return (await _db).transaction((txn) async {
      final serial = await _nextCatalogNumber(txn, 'official_release_upc');
      final itemReferenceLength = 11 - prefix.length;
      if (serial > (pow(10, itemReferenceLength).toInt() - 1)) throw StateError('The UPC item-reference sequence is exhausted for this GS1 prefix length.');
      final body = prefix + serial.toString().padLeft(itemReferenceLength, '0');
      var sum = 0;
      for (var i = 0; i < body.length; i++) {
        final digit = int.parse(body[i]);
        sum += i.isEven ? digit * 3 : digit;
      }
      final check = (10 - (sum % 10)) % 10;
      return body + check.toString();
    });
  }

  Future<String> nextReleaseTrackIsrc() async {
    final preferences = await SharedPreferences.getInstance();
    final prefix = (preferences.getString(_isrcPrefixPreferenceKey) ?? '').toUpperCase();
    if (!(preferences.getBool(_isrcOfficialEnabledKey) ?? false) ||
        !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}$').hasMatch(prefix)) {
      throw StateError('Official ISRC is not enabled and configured in Catalog Controls.');
    }
    return (await _db).transaction((txn) async {
      final serial = await _nextCatalogNumber(txn, 'official_release_track_isrc');
      if (serial > 99999) throw StateError('The five-digit ISRC designation range is exhausted.');
      final year = (DateTime.now().year % 100).toString().padLeft(2, '0');
      return '$prefix$year${serial.toString().padLeft(5, '0')}';
    });
  }

  Future<Map<String, Object?>> releaseTrackHealthSummary() async {
    final rows = await (await _db).rawQuery('''
      SELECT COUNT(*) AS total,
             COALESCE(SUM(CASE WHEN isrc IS NULL OR TRIM(isrc) = '' THEN 1 ELSE 0 END), 0) AS missing_isrc
      FROM release_tracks
    ''');
    return rows.first;
  }

  Future<List<Map<String,Object?>>> artists() async =>
      (await _db).rawQuery('''
        SELECT a.*,
          (
            SELECT GROUP_CONCAT(role, ', ')
            FROM (
              SELECT role FROM artist_roles
              WHERE artist_id = a.id
              ORDER BY role COLLATE NOCASE
            )
          ) AS artist_roles
        FROM artists a
        ORDER BY a.display_name COLLATE NOCASE
      ''');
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
    'Arranger', 'Composer', 'Lyricist', 'Musician', 'Music Producer', 'Remixer',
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

  Future<void> setArtistRoles(String artistId, List<String> roles) async {
    if (artistId.trim().isEmpty) throw ArgumentError('Artist is required.');
    final selected = roles.map((role) => role.trim())
        .where(contributorRoleOptions.contains).toSet();
    final db = await _db;
    final now = _now();
    await db.transaction((txn) async {
      final artist = await txn.query('artists',
          columns: ['id'], where: 'id = ?', whereArgs: [artistId], limit: 1);
      if (artist.isEmpty) throw ArgumentError('Selected Artist does not exist.');
      await txn.delete('artist_roles', where: 'artist_id = ?', whereArgs: [artistId]);
      for (final role in selected) {
        await txn.insert('artist_roles', {
          'artist_id': artistId,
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
    final preferences = await SharedPreferences.getInstance();
    final officialUpcPrefix =
        (preferences.getString(_upcPrefixKey) ?? '').trim();
    final officialUpcEnabled =
        (preferences.getBool(_upcOfficialEnabledKey) ?? false) &&
        RegExp(r'^[0-9]{6,10}$').hasMatch(officialUpcPrefix);
    final db = await _db;
    final id = _id('releases');
    await db.transaction((txn) async {
      final now = _now();
      final number = await _nextCatalogNumber(txn, 'releases');
      var assignedUpc = code == null || code.isEmpty ? null : code;
      var assignedUpcSource =
          assignedUpc == null ? null : (upcSource ?? 'existing');
      if (assignedUpc == null && officialUpcEnabled) {
        final serial = await _nextCatalogNumber(txn, 'official_release_upc');
        final itemReferenceLength = 11 - officialUpcPrefix.length;
        if (serial > (pow(10, itemReferenceLength).toInt() - 1)) {
          throw StateError('The UPC item-reference sequence is exhausted for this GS1 prefix length.');
        }
        final body =
            officialUpcPrefix + serial.toString().padLeft(itemReferenceLength, '0');
        var sum = 0;
        for (var i = 0; i < body.length; i++) {
          final digit = int.parse(body[i]);
          sum += i.isEven ? digit * 3 : digit;
        }
        assignedUpc = body + ((10 - (sum % 10)) % 10).toString();
        assignedUpcSource = 'official';
      }
      var resolvedCompanyId = companyId;
      if (labelId != null && labelId.trim().isNotEmpty) {
        final labelRows = await txn.query('labels', columns: ['company_id'],
            where: 'id = ?', whereArgs: [labelId], limit: 1);
        if (labelRows.isEmpty) {
          throw ArgumentError('Selected Label was not found.');
        }
        resolvedCompanyId = labelRows.first['company_id']?.toString();
      }
      await txn.insert('releases', {
        'id': id,
        'release_number': number,
        'title': name,
        'release_type': type,
        'release_date': releaseDate,
        'upc': assignedUpc,
        'upc_source': assignedUpcSource,
        'label_id': labelId,
        'company_id': resolvedCompanyId,
        'distributor_id': distributorId,
        'main_artist_id':
            mainArtistId?.trim().isNotEmpty == true ? mainArtistId!.trim() : null,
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
    String? composerContributorId,
    String? lyricistContributorId,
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
        'composer_contributor_id': composerContributorId?.trim().isNotEmpty == true ? composerContributorId!.trim() : null,
        'lyricist_contributor_id': lyricistContributorId?.trim().isNotEmpty == true ? lyricistContributorId!.trim() : null,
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
    String? composerContributorId,
    String? lyricistContributorId,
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
        'composer_contributor_id': composerContributorId?.trim().isNotEmpty == true
            ? composerContributorId!.trim()
            : null,
        'lyricist_contributor_id': lyricistContributorId?.trim().isNotEmpty == true
            ? lyricistContributorId!.trim()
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
    final preferences = await SharedPreferences.getInstance();
    final isrcPrefix = (preferences.getString(_isrcPrefixPreferenceKey) ?? '').toUpperCase();
    final officialIsrcEnabled =
        (preferences.getBool(_isrcOfficialEnabledKey) ?? false) &&
        RegExp(r'^[A-Z]{2}[A-Z0-9]{3}$').hasMatch(isrcPrefix);
    await db.transaction((txn) async {
      final release = await txn.query('releases', columns: ['id', 'release_type'],
          where: 'id = ?', whereArgs: [releaseId], limit: 1);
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
        var isrcSource = code.isEmpty ? null : 'existing';
        if (code.isEmpty && officialIsrcEnabled) {
          final serial = await _nextCatalogNumber(txn, 'official_release_track_isrc');
          if (serial > 99999) throw StateError('The five-digit ISRC designation range is exhausted.');
          final year = (DateTime.now().year % 100).toString().padLeft(2, '0');
          code = '$isrcPrefix$year${serial.toString().padLeft(5, '0')}';
          isrcSource = 'official';
        }
        if (code.isNotEmpty &&
            !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}$').hasMatch(code)) {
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
          'isrc_source': isrcSource,
          'media_file_id': mediaId.isEmpty ? null : mediaId,
          'ai_generated': track['aiGenerated'] == true ? 1 : track['aiGenerated'] == false ? 0 : null,
          'artist_source': isCompilation && track['artistSource']?.toString() == 'other' ? 'other' : 'release',
          'artist_id': isCompilation && track['artistSource']?.toString() == 'other'
              ? (track['artistId']?.toString().trim().isNotEmpty == true ? track['artistId'].toString().trim() : null)
              : null,
          'composer_contributor_id': track['composerContributorId']?.toString().trim().isNotEmpty == true ? track['composerContributorId'].toString().trim() : null,
          'lyricist_contributor_id': track['lyricistContributorId']?.toString().trim().isNotEmpty == true ? track['lyricistContributorId'].toString().trim() : null,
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
      await txn.update('releases', {'updated_at': _now()},
          where: 'id = ?', whereArgs: [releaseId]);
    });
  }

  Future<List<Map<String, Object?>>> releasePlatforms(String releaseId) async =>
      (await _db).rawQuery('''
        SELECT p.id, p.name
        FROM release_platforms rp
        INNER JOIN catalog_platforms p ON p.id = rp.platform_id
        WHERE rp.release_id = ?
        ORDER BY p.name COLLATE NOCASE
      ''', [releaseId]);

  Future<String> createReleaseTakedownRequest({
    required String releaseId,
    required String reason,
    String? reasonDetails,
    required List<Map<String, Object?>> selectedPlatforms,
  }) async {
    final cleanReason = reason.trim();
    if (releaseId.trim().isEmpty || cleanReason.isEmpty) {
      throw ArgumentError('Release and takedown reason are required.');
    }
    final selected = <String, String>{};
    for (final platform in selectedPlatforms) {
      final id = platform['id']?.toString().trim() ?? '';
      final name = platform['name']?.toString().trim() ?? '';
      if (id.isNotEmpty && name.isNotEmpty) selected[id] = name;
    }
    if (selected.isEmpty) {
      throw ArgumentError('Select at least one Store / Platform.');
    }

    final db = await _db;
    final requestId = _id('release_takedown');
    final now = _now();
    await db.transaction((txn) async {
      final release = await txn.query('releases', columns: ['id'],
        where: 'id = ?', whereArgs: [releaseId], limit: 1);
      if (release.isEmpty) throw ArgumentError('Release was not found.');
      final active = await txn.query('release_takedown_requests',
        columns: ['id'],
        where: "release_id = ? AND status IN ('requested', 'in_progress')",
        whereArgs: [releaseId], limit: 1);
      if (active.isNotEmpty) {
        throw StateError('An active takedown request already exists for this release.');
      }
      for (final platformId in selected.keys) {
        final linked = await txn.query('release_platforms',
          columns: ['platform_id'],
          where: 'release_id = ? AND platform_id = ?',
          whereArgs: [releaseId, platformId], limit: 1);
        if (linked.isEmpty) {
          throw ArgumentError('A selected Store / Platform is not assigned to this release.');
        }
      }
      await txn.insert('release_takedown_requests', {
        'id': requestId,
        'release_id': releaseId,
        'reason': cleanReason,
        'reason_details': _nullableText(reasonDetails),
        'selected_platforms_json': jsonEncode(selected.entries
            .map((entry) => {'id': entry.key, 'name': entry.value}).toList()),
        'status': 'requested',
        'requested_at': now,
        'updated_at': now,
      });
    });
    return requestId;
  }

  Future<List<Map<String, Object?>>> releaseTakedownRequests(
    String releaseId,
  ) async {
    final rows = await (await _db).query(
      'release_takedown_requests',
      where: 'release_id = ?',
      whereArgs: [releaseId],
      orderBy: 'requested_at DESC',
    );
    return rows.map((row) {
      final result = Map<String, Object?>.from(row);
      final raw = row['selected_platforms_json']?.toString() ?? '[]';
      try {
        final decoded = jsonDecode(raw);
        result['selected_platforms'] = decoded is List
            ? decoded.whereType<Map>().map((item) =>
                Map<String, Object?>.from(item)).toList()
            : <Map<String, Object?>>[];
      } catch (_) {
        result['selected_platforms'] = <Map<String, Object?>>[];
      }
      return result;
    }).toList();
  }

  Future<void> updateReleaseTakedownStatus({
    required String requestId,
    required String status,
  }) async {
    const allowed = {'in_progress', 'completed', 'rejected'};
    if (!allowed.contains(status)) {
      throw ArgumentError('Invalid takedown request status.');
    }
    final db = await _db;
    final rows = await db.query('release_takedown_requests',
      columns: ['status'], where: 'id = ?', whereArgs: [requestId], limit: 1);
    if (rows.isEmpty) throw ArgumentError('Takedown request was not found.');
    final current = rows.first['status']?.toString();
    if (current != 'requested' && current != 'in_progress') {
      throw StateError('This takedown request is already closed.');
    }
    final now = _now();
    await db.update('release_takedown_requests', {
      'status': status,
      'updated_at': now,
      if (status == 'completed' || status == 'rejected') 'completed_at': now,
    }, where: 'id = ?', whereArgs: [requestId]);
  }

  Future<void> cancelReleaseTakedownRequest(String requestId) async {
    final changed = await (await _db).update('release_takedown_requests', {
      'status': 'cancelled',
      'updated_at': _now(),
    }, where: "id = ? AND status = 'requested'", whereArgs: [requestId]);
    if (changed == 0) {
      throw StateError('Only a pending takedown request can be cancelled.');
    }
  }

  Future<List<Map<String,Object?>>> releaseCatalog() async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count,
          (SELECT tr.status FROM release_takedown_requests tr
            WHERE tr.release_id = r.id
            ORDER BY tr.requested_at DESC LIMIT 1) AS takedown_status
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

  Future<void> deleteCatalogRecord(String kind, String id) async {
    if (id.trim().isEmpty) throw ArgumentError('Record ID is required.');
    final db = await _db;
    await db.transaction((txn) async {
      switch (kind) {
        case 'Artist':
          await txn.delete('artists', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Release':
          await txn.delete('release_tracks', where: 'release_id = ?', whereArgs: [id]);
          await txn.delete('releases', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Track':
          final track = await txn.query('release_tracks', columns: ['id'], where: 'id = ?', whereArgs: [id], limit: 1);
          if (track.isEmpty) throw ArgumentError('Release Track was not found.');
          await txn.delete('release_tracks', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Platform':
          await txn.delete('catalog_platforms', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Royalty':
          await txn.delete('royalty_records', where: 'id = ?', whereArgs: [id]);
          break;
        default:
          throw ArgumentError('Unsupported catalog record type.');
      }
    });
  }

  Future<void> bulkDeleteCatalogRecords(Map<String, List<String>> selections) async {
    final db = await _db;
    await db.transaction((txn) async {
      for (final entry in selections.entries) {
        final ids = entry.value.toSet().where((id) => id.trim().isNotEmpty).toList();
        if (ids.isEmpty) continue;
        final marks = List.filled(ids.length, '?').join(',');
        switch (entry.key) {
          case 'Artist':
            await txn.delete('artists', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Release':
            await txn.delete('release_tracks', where: 'release_id IN ($marks)', whereArgs: ids);
            await txn.delete('releases', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Platform':
            await txn.delete('catalog_platforms', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Royalty':
            await txn.delete('royalty_records', where: 'id IN ($marks)', whereArgs: ids);
            break;
          default:
            throw ArgumentError('Unsupported catalog record type: ${entry.key}');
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

  Future<List<Map<String, Object?>>> recentCatalogActivity({int limit = 12}) async =>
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
).hasMatch(officialUpcPrefix);
    final db = await _db;
    final id = _id('releases');
    await db.transaction((txn) async {
      final now = _now();
      final number = await _nextCatalogNumber(txn, 'releases');
      var assignedUpc = code == null || code.isEmpty ? null : code;
      var assignedUpcSource =
          assignedUpc == null ? null : (upcSource ?? 'existing');
      if (assignedUpc == null && officialUpcEnabled) {
        final serial = await _nextCatalogNumber(txn, 'official_release_upc');
        final itemReferenceLength = 11 - officialUpcPrefix.length;
        if (serial > (pow(10, itemReferenceLength).toInt() - 1)) {
          throw StateError('The UPC item-reference sequence is exhausted for this GS1 prefix length.');
        }
        final body =
            officialUpcPrefix + serial.toString().padLeft(itemReferenceLength, '0');
        var sum = 0;
        for (var i = 0; i < body.length; i++) {
          final digit = int.parse(body[i]);
          sum += i.isEven ? digit * 3 : digit;
        }
        assignedUpc = body + ((10 - (sum % 10)) % 10).toString();
        assignedUpcSource = 'official';
      }
      var resolvedCompanyId = companyId;
      if (labelId != null && labelId.trim().isNotEmpty) {
        final labelRows = await txn.query('labels', columns: ['company_id'],
            where: 'id = ?', whereArgs: [labelId], limit: 1);
        if (labelRows.isEmpty) {
          throw ArgumentError('Selected Label was not found.');
        }
        resolvedCompanyId = labelRows.first['company_id']?.toString();
      }
      await txn.insert('releases', {
        'id': id,
        'release_number': number,
        'title': name,
        'release_type': type,
        'release_date': releaseDate,
        'upc': assignedUpc,
        'upc_source': assignedUpcSource,
        'label_id': labelId,
        'company_id': resolvedCompanyId,
        'distributor_id': distributorId,
        'main_artist_id':
            mainArtistId?.trim().isNotEmpty == true ? mainArtistId!.trim() : null,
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
    String? composerContributorId,
    String? lyricistContributorId,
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
        'composer_contributor_id': composerContributorId?.trim().isNotEmpty == true ? composerContributorId!.trim() : null,
        'lyricist_contributor_id': lyricistContributorId?.trim().isNotEmpty == true ? lyricistContributorId!.trim() : null,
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
    String? composerContributorId,
    String? lyricistContributorId,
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
        'composer_contributor_id': composerContributorId?.trim().isNotEmpty == true
            ? composerContributorId!.trim()
            : null,
        'lyricist_contributor_id': lyricistContributorId?.trim().isNotEmpty == true
            ? lyricistContributorId!.trim()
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
    final preferences = await SharedPreferences.getInstance();
    final isrcPrefix = (preferences.getString(_isrcPrefixPreferenceKey) ?? '').toUpperCase();
    final officialIsrcEnabled =
        (preferences.getBool(_isrcOfficialEnabledKey) ?? false) &&
        RegExp(r'^[A-Z]{2}[A-Z0-9]{3}$').hasMatch(isrcPrefix);
    await db.transaction((txn) async {
      final release = await txn.query('releases', columns: ['id', 'release_type'],
          where: 'id = ?', whereArgs: [releaseId], limit: 1);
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
        var isrcSource = code.isEmpty ? null : 'existing';
        if (code.isEmpty && officialIsrcEnabled) {
          final serial = await _nextCatalogNumber(txn, 'official_release_track_isrc');
          if (serial > 99999) throw StateError('The five-digit ISRC designation range is exhausted.');
          final year = (DateTime.now().year % 100).toString().padLeft(2, '0');
          code = '$isrcPrefix$year${serial.toString().padLeft(5, '0')}';
          isrcSource = 'official';
        }
        if (code.isNotEmpty &&
            !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}$').hasMatch(code)) {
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
          'isrc_source': isrcSource,
          'media_file_id': mediaId.isEmpty ? null : mediaId,
          'ai_generated': track['aiGenerated'] == true ? 1 : track['aiGenerated'] == false ? 0 : null,
          'artist_source': isCompilation && track['artistSource']?.toString() == 'other' ? 'other' : 'release',
          'artist_id': isCompilation && track['artistSource']?.toString() == 'other'
              ? (track['artistId']?.toString().trim().isNotEmpty == true ? track['artistId'].toString().trim() : null)
              : null,
          'composer_contributor_id': track['composerContributorId']?.toString().trim().isNotEmpty == true ? track['composerContributorId'].toString().trim() : null,
          'lyricist_contributor_id': track['lyricistContributorId']?.toString().trim().isNotEmpty == true ? track['lyricistContributorId'].toString().trim() : null,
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
      await txn.update('releases', {'updated_at': _now()},
          where: 'id = ?', whereArgs: [releaseId]);
    });
  }

  Future<List<Map<String, Object?>>> releasePlatforms(String releaseId) async =>
      (await _db).rawQuery('''
        SELECT p.id, p.name
        FROM release_platforms rp
        INNER JOIN catalog_platforms p ON p.id = rp.platform_id
        WHERE rp.release_id = ?
        ORDER BY p.name COLLATE NOCASE
      ''', [releaseId]);

  Future<String> createReleaseTakedownRequest({
    required String releaseId,
    required String reason,
    String? reasonDetails,
    required List<Map<String, Object?>> selectedPlatforms,
  }) async {
    final cleanReason = reason.trim();
    if (releaseId.trim().isEmpty || cleanReason.isEmpty) {
      throw ArgumentError('Release and takedown reason are required.');
    }
    final selected = <String, String>{};
    for (final platform in selectedPlatforms) {
      final id = platform['id']?.toString().trim() ?? '';
      final name = platform['name']?.toString().trim() ?? '';
      if (id.isNotEmpty && name.isNotEmpty) selected[id] = name;
    }
    if (selected.isEmpty) {
      throw ArgumentError('Select at least one Store / Platform.');
    }

    final db = await _db;
    final requestId = _id('release_takedown');
    final now = _now();
    await db.transaction((txn) async {
      final release = await txn.query('releases', columns: ['id'],
        where: 'id = ?', whereArgs: [releaseId], limit: 1);
      if (release.isEmpty) throw ArgumentError('Release was not found.');
      final active = await txn.query('release_takedown_requests',
        columns: ['id'],
        where: "release_id = ? AND status IN ('requested', 'in_progress')",
        whereArgs: [releaseId], limit: 1);
      if (active.isNotEmpty) {
        throw StateError('An active takedown request already exists for this release.');
      }
      for (final platformId in selected.keys) {
        final linked = await txn.query('release_platforms',
          columns: ['platform_id'],
          where: 'release_id = ? AND platform_id = ?',
          whereArgs: [releaseId, platformId], limit: 1);
        if (linked.isEmpty) {
          throw ArgumentError('A selected Store / Platform is not assigned to this release.');
        }
      }
      await txn.insert('release_takedown_requests', {
        'id': requestId,
        'release_id': releaseId,
        'reason': cleanReason,
        'reason_details': _nullableText(reasonDetails),
        'selected_platforms_json': jsonEncode(selected.entries
            .map((entry) => {'id': entry.key, 'name': entry.value}).toList()),
        'status': 'requested',
        'requested_at': now,
        'updated_at': now,
      });
    });
    return requestId;
  }

  Future<List<Map<String, Object?>>> releaseTakedownRequests(
    String releaseId,
  ) async {
    final rows = await (await _db).query(
      'release_takedown_requests',
      where: 'release_id = ?',
      whereArgs: [releaseId],
      orderBy: 'requested_at DESC',
    );
    return rows.map((row) {
      final result = Map<String, Object?>.from(row);
      final raw = row['selected_platforms_json']?.toString() ?? '[]';
      try {
        final decoded = jsonDecode(raw);
        result['selected_platforms'] = decoded is List
            ? decoded.whereType<Map>().map((item) =>
                Map<String, Object?>.from(item)).toList()
            : <Map<String, Object?>>[];
      } catch (_) {
        result['selected_platforms'] = <Map<String, Object?>>[];
      }
      return result;
    }).toList();
  }

  Future<void> updateReleaseTakedownStatus({
    required String requestId,
    required String status,
  }) async {
    const allowed = {'in_progress', 'completed', 'rejected'};
    if (!allowed.contains(status)) {
      throw ArgumentError('Invalid takedown request status.');
    }
    final db = await _db;
    final rows = await db.query('release_takedown_requests',
      columns: ['status'], where: 'id = ?', whereArgs: [requestId], limit: 1);
    if (rows.isEmpty) throw ArgumentError('Takedown request was not found.');
    final current = rows.first['status']?.toString();
    if (current != 'requested' && current != 'in_progress') {
      throw StateError('This takedown request is already closed.');
    }
    final now = _now();
    await db.update('release_takedown_requests', {
      'status': status,
      'updated_at': now,
      if (status == 'completed' || status == 'rejected') 'completed_at': now,
    }, where: 'id = ?', whereArgs: [requestId]);
  }

  Future<void> cancelReleaseTakedownRequest(String requestId) async {
    final changed = await (await _db).update('release_takedown_requests', {
      'status': 'cancelled',
      'updated_at': _now(),
    }, where: "id = ? AND status = 'requested'", whereArgs: [requestId]);
    if (changed == 0) {
      throw StateError('Only a pending takedown request can be cancelled.');
    }
  }

  Future<List<Map<String,Object?>>> releaseCatalog() async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count,
          (SELECT tr.status FROM release_takedown_requests tr
            WHERE tr.release_id = r.id
            ORDER BY tr.requested_at DESC LIMIT 1) AS takedown_status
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

  Future<void> deleteCatalogRecord(String kind, String id) async {
    if (id.trim().isEmpty) throw ArgumentError('Record ID is required.');
    final db = await _db;
    await db.transaction((txn) async {
      switch (kind) {
        case 'Artist':
          await txn.delete('artists', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Release':
          await txn.delete('release_tracks', where: 'release_id = ?', whereArgs: [id]);
          await txn.delete('releases', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Track':
          final track = await txn.query('release_tracks', columns: ['id'], where: 'id = ?', whereArgs: [id], limit: 1);
          if (track.isEmpty) throw ArgumentError('Release Track was not found.');
          await txn.delete('release_tracks', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Platform':
          await txn.delete('catalog_platforms', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Royalty':
          await txn.delete('royalty_records', where: 'id = ?', whereArgs: [id]);
          break;
        default:
          throw ArgumentError('Unsupported catalog record type.');
      }
    });
  }

  Future<void> bulkDeleteCatalogRecords(Map<String, List<String>> selections) async {
    final db = await _db;
    await db.transaction((txn) async {
      for (final entry in selections.entries) {
        final ids = entry.value.toSet().where((id) => id.trim().isNotEmpty).toList();
        if (ids.isEmpty) continue;
        final marks = List.filled(ids.length, '?').join(',');
        switch (entry.key) {
          case 'Artist':
            await txn.delete('artists', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Release':
            await txn.delete('release_tracks', where: 'release_id IN ($marks)', whereArgs: ids);
            await txn.delete('releases', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Platform':
            await txn.delete('catalog_platforms', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Royalty':
            await txn.delete('royalty_records', where: 'id IN ($marks)', whereArgs: ids);
            break;
          default:
            throw ArgumentError('Unsupported catalog record type: ${entry.key}');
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

  Future<List<Map<String, Object?>>> recentCatalogActivity({int limit = 12}) async =>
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
).hasMatch(prefix)) {
          throw FormatException('Enter a valid 6–10 digit GS1 prefix for every UPC profile.');
        }
        if (serial < 1 || serial > (pow(10, 11 - prefix.length).toInt() - 1)) {
          throw const FormatException('A UPC sequence is outside the range allowed by its GS1 prefix.');
        }
      } else {
        if (!RegExp(r'^[A-Z]{2}[A-Z0-9]{3}
  Future<Map<String, Object>> releaseTrackIsrcSettings() async {
    final db = await _db;
    final rows = await db.query('id_sequences', columns: ['next_value'],
        where: 'entity_type = ?', whereArgs: ['official_release_track_isrc'], limit: 1);
    final preferences = await SharedPreferences.getInstance();
    return <String, Object>{
      'prefix': preferences.getString(_isrcPrefixPreferenceKey) ?? '',
      'officialEnabled': preferences.getBool(_isrcOfficialEnabledKey) ?? false,
      'nextSerial': rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt(),
    };
  }

  Future<void> saveReleaseTrackIsrcSettings({
    required String prefix,
    required int nextSerial,
    required bool officialEnabled,
  }) async {
    final normalizedPrefix = prefix.trim().toUpperCase();
    if (officialEnabled &&
        !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}$').hasMatch(normalizedPrefix)) {
      throw const FormatException('ISRC prefix must contain 2 letters followed by 3 letters or numbers.');
    }
    if (officialEnabled && (nextSerial < 1 || nextSerial > 99999)) {
      throw const FormatException('Next ISRC serial must be between 1 and 99999.');
    }
    if (officialEnabled) {
      final db = await _db;
      await db.transaction((txn) async {
        final rows = await txn.query('id_sequences', columns: ['next_value'],
            where: 'entity_type = ?', whereArgs: ['official_release_track_isrc'], limit: 1);
        final current = rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt();
        if (nextSerial < current) {
          throw FormatException('Next ISRC sequence cannot be lower than the current sequence ($current).');
        }
        final values = <String, Object?>{'next_value': nextSerial, 'updated_at': _now()};
        if (rows.isEmpty) {
          await txn.insert('id_sequences', {'entity_type': 'official_release_track_isrc', ...values});
        } else {
          await txn.update('id_sequences', values,
              where: 'entity_type = ?', whereArgs: ['official_release_track_isrc']);
        }
      });
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_isrcPrefixPreferenceKey, normalizedPrefix);
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_isrcOfficialEnabledKey, officialEnabled);
  }

  Future<Map<String, Object>> upcGenerationSettings() async {
    final rows = await (await _db).query('id_sequences',
        columns: ['next_value'], where: 'entity_type = ?',
        whereArgs: ['official_release_upc'], limit: 1);
    final preferences = await SharedPreferences.getInstance();
    return <String, Object>{
      'prefix': preferences.getString(_upcPrefixKey) ?? '',
      'officialEnabled': preferences.getBool(_upcOfficialEnabledKey) ?? false,
      'nextSerial': rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt(),
    };
  }

  Future<void> saveUpcGenerationSettings({
    required String prefix,
    required int nextSerial,
    required bool officialEnabled,
  }) async {
    final normalizedPrefix = prefix.trim();
    if (officialEnabled && !RegExp(r'^[0-9]{6,10}$').hasMatch(normalizedPrefix)) {
      throw const FormatException('GS1 company prefix must contain 6 to 10 digits.');
    }
    if (officialEnabled && (nextSerial < 1 || nextSerial > (pow(10, 11 - normalizedPrefix.length).toInt() - 1))) {
      throw const FormatException('UPC item sequence is outside the available range for this GS1 prefix.');
    }
    if (officialEnabled) {
      final db = await _db;
      await db.transaction((txn) async {
        final rows = await txn.query('id_sequences', columns: ['next_value'],
            where: 'entity_type = ?', whereArgs: ['official_release_upc'], limit: 1);
        final current = rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt();
        if (nextSerial < current) {
          throw FormatException('Next UPC sequence cannot be lower than the current sequence ($current).');
        }
        final values = <String, Object?>{'next_value': nextSerial, 'updated_at': _now()};
        if (rows.isEmpty) {
          await txn.insert('id_sequences', {'entity_type': 'official_release_upc', ...values});
        } else {
          await txn.update('id_sequences', values,
              where: 'entity_type = ?', whereArgs: ['official_release_upc']);
        }
      });
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_upcPrefixKey, normalizedPrefix);
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_upcOfficialEnabledKey, officialEnabled);
  }

  Future<String> nextReleaseUpc() async {
    final preferences = await SharedPreferences.getInstance();
    final prefix = (preferences.getString(_upcPrefixKey) ?? '').trim();
    if (!(preferences.getBool(_upcOfficialEnabledKey) ?? false) ||
        !RegExp(r'^[0-9]{6,10}$').hasMatch(prefix)) {
      throw StateError('Official UPC is not enabled and configured in Catalog Controls.');
    }
    return (await _db).transaction((txn) async {
      final serial = await _nextCatalogNumber(txn, 'official_release_upc');
      final itemReferenceLength = 11 - prefix.length;
      if (serial > (pow(10, itemReferenceLength).toInt() - 1)) throw StateError('The UPC item-reference sequence is exhausted for this GS1 prefix length.');
      final body = prefix + serial.toString().padLeft(itemReferenceLength, '0');
      var sum = 0;
      for (var i = 0; i < body.length; i++) {
        final digit = int.parse(body[i]);
        sum += i.isEven ? digit * 3 : digit;
      }
      final check = (10 - (sum % 10)) % 10;
      return body + check.toString();
    });
  }

  Future<String> nextReleaseTrackIsrc() async {
    final preferences = await SharedPreferences.getInstance();
    final prefix = (preferences.getString(_isrcPrefixPreferenceKey) ?? '').toUpperCase();
    if (!(preferences.getBool(_isrcOfficialEnabledKey) ?? false) ||
        !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}$').hasMatch(prefix)) {
      throw StateError('Official ISRC is not enabled and configured in Catalog Controls.');
    }
    return (await _db).transaction((txn) async {
      final serial = await _nextCatalogNumber(txn, 'official_release_track_isrc');
      if (serial > 99999) throw StateError('The five-digit ISRC designation range is exhausted.');
      final year = (DateTime.now().year % 100).toString().padLeft(2, '0');
      return '$prefix$year${serial.toString().padLeft(5, '0')}';
    });
  }

  Future<Map<String, Object?>> releaseTrackHealthSummary() async {
    final rows = await (await _db).rawQuery('''
      SELECT COUNT(*) AS total,
             COALESCE(SUM(CASE WHEN isrc IS NULL OR TRIM(isrc) = '' THEN 1 ELSE 0 END), 0) AS missing_isrc
      FROM release_tracks
    ''');
    return rows.first;
  }

  Future<List<Map<String,Object?>>> artists() async =>
      (await _db).rawQuery('''
        SELECT a.*,
          (
            SELECT GROUP_CONCAT(role, ', ')
            FROM (
              SELECT role FROM artist_roles
              WHERE artist_id = a.id
              ORDER BY role COLLATE NOCASE
            )
          ) AS artist_roles
        FROM artists a
        ORDER BY a.display_name COLLATE NOCASE
      ''');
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
    'Arranger', 'Composer', 'Lyricist', 'Musician', 'Music Producer', 'Remixer',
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

  Future<void> setArtistRoles(String artistId, List<String> roles) async {
    if (artistId.trim().isEmpty) throw ArgumentError('Artist is required.');
    final selected = roles.map((role) => role.trim())
        .where(contributorRoleOptions.contains).toSet();
    final db = await _db;
    final now = _now();
    await db.transaction((txn) async {
      final artist = await txn.query('artists',
          columns: ['id'], where: 'id = ?', whereArgs: [artistId], limit: 1);
      if (artist.isEmpty) throw ArgumentError('Selected Artist does not exist.');
      await txn.delete('artist_roles', where: 'artist_id = ?', whereArgs: [artistId]);
      for (final role in selected) {
        await txn.insert('artist_roles', {
          'artist_id': artistId,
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
    final preferences = await SharedPreferences.getInstance();
    final officialUpcPrefix =
        (preferences.getString(_upcPrefixKey) ?? '').trim();
    final officialUpcEnabled =
        (preferences.getBool(_upcOfficialEnabledKey) ?? false) &&
        RegExp(r'^[0-9]{6,10}$').hasMatch(officialUpcPrefix);
    final db = await _db;
    final id = _id('releases');
    await db.transaction((txn) async {
      final now = _now();
      final number = await _nextCatalogNumber(txn, 'releases');
      var assignedUpc = code == null || code.isEmpty ? null : code;
      var assignedUpcSource =
          assignedUpc == null ? null : (upcSource ?? 'existing');
      if (assignedUpc == null && officialUpcEnabled) {
        final serial = await _nextCatalogNumber(txn, 'official_release_upc');
        final itemReferenceLength = 11 - officialUpcPrefix.length;
        if (serial > (pow(10, itemReferenceLength).toInt() - 1)) {
          throw StateError('The UPC item-reference sequence is exhausted for this GS1 prefix length.');
        }
        final body =
            officialUpcPrefix + serial.toString().padLeft(itemReferenceLength, '0');
        var sum = 0;
        for (var i = 0; i < body.length; i++) {
          final digit = int.parse(body[i]);
          sum += i.isEven ? digit * 3 : digit;
        }
        assignedUpc = body + ((10 - (sum % 10)) % 10).toString();
        assignedUpcSource = 'official';
      }
      var resolvedCompanyId = companyId;
      if (labelId != null && labelId.trim().isNotEmpty) {
        final labelRows = await txn.query('labels', columns: ['company_id'],
            where: 'id = ?', whereArgs: [labelId], limit: 1);
        if (labelRows.isEmpty) {
          throw ArgumentError('Selected Label was not found.');
        }
        resolvedCompanyId = labelRows.first['company_id']?.toString();
      }
      await txn.insert('releases', {
        'id': id,
        'release_number': number,
        'title': name,
        'release_type': type,
        'release_date': releaseDate,
        'upc': assignedUpc,
        'upc_source': assignedUpcSource,
        'label_id': labelId,
        'company_id': resolvedCompanyId,
        'distributor_id': distributorId,
        'main_artist_id':
            mainArtistId?.trim().isNotEmpty == true ? mainArtistId!.trim() : null,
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
    String? composerContributorId,
    String? lyricistContributorId,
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
        'composer_contributor_id': composerContributorId?.trim().isNotEmpty == true ? composerContributorId!.trim() : null,
        'lyricist_contributor_id': lyricistContributorId?.trim().isNotEmpty == true ? lyricistContributorId!.trim() : null,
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
    String? composerContributorId,
    String? lyricistContributorId,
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
        'composer_contributor_id': composerContributorId?.trim().isNotEmpty == true
            ? composerContributorId!.trim()
            : null,
        'lyricist_contributor_id': lyricistContributorId?.trim().isNotEmpty == true
            ? lyricistContributorId!.trim()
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
    final preferences = await SharedPreferences.getInstance();
    final isrcPrefix = (preferences.getString(_isrcPrefixPreferenceKey) ?? '').toUpperCase();
    final officialIsrcEnabled =
        (preferences.getBool(_isrcOfficialEnabledKey) ?? false) &&
        RegExp(r'^[A-Z]{2}[A-Z0-9]{3}$').hasMatch(isrcPrefix);
    await db.transaction((txn) async {
      final release = await txn.query('releases', columns: ['id', 'release_type'],
          where: 'id = ?', whereArgs: [releaseId], limit: 1);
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
        var isrcSource = code.isEmpty ? null : 'existing';
        if (code.isEmpty && officialIsrcEnabled) {
          final serial = await _nextCatalogNumber(txn, 'official_release_track_isrc');
          if (serial > 99999) throw StateError('The five-digit ISRC designation range is exhausted.');
          final year = (DateTime.now().year % 100).toString().padLeft(2, '0');
          code = '$isrcPrefix$year${serial.toString().padLeft(5, '0')}';
          isrcSource = 'official';
        }
        if (code.isNotEmpty &&
            !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}$').hasMatch(code)) {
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
          'isrc_source': isrcSource,
          'media_file_id': mediaId.isEmpty ? null : mediaId,
          'ai_generated': track['aiGenerated'] == true ? 1 : track['aiGenerated'] == false ? 0 : null,
          'artist_source': isCompilation && track['artistSource']?.toString() == 'other' ? 'other' : 'release',
          'artist_id': isCompilation && track['artistSource']?.toString() == 'other'
              ? (track['artistId']?.toString().trim().isNotEmpty == true ? track['artistId'].toString().trim() : null)
              : null,
          'composer_contributor_id': track['composerContributorId']?.toString().trim().isNotEmpty == true ? track['composerContributorId'].toString().trim() : null,
          'lyricist_contributor_id': track['lyricistContributorId']?.toString().trim().isNotEmpty == true ? track['lyricistContributorId'].toString().trim() : null,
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
      await txn.update('releases', {'updated_at': _now()},
          where: 'id = ?', whereArgs: [releaseId]);
    });
  }

  Future<List<Map<String, Object?>>> releasePlatforms(String releaseId) async =>
      (await _db).rawQuery('''
        SELECT p.id, p.name
        FROM release_platforms rp
        INNER JOIN catalog_platforms p ON p.id = rp.platform_id
        WHERE rp.release_id = ?
        ORDER BY p.name COLLATE NOCASE
      ''', [releaseId]);

  Future<String> createReleaseTakedownRequest({
    required String releaseId,
    required String reason,
    String? reasonDetails,
    required List<Map<String, Object?>> selectedPlatforms,
  }) async {
    final cleanReason = reason.trim();
    if (releaseId.trim().isEmpty || cleanReason.isEmpty) {
      throw ArgumentError('Release and takedown reason are required.');
    }
    final selected = <String, String>{};
    for (final platform in selectedPlatforms) {
      final id = platform['id']?.toString().trim() ?? '';
      final name = platform['name']?.toString().trim() ?? '';
      if (id.isNotEmpty && name.isNotEmpty) selected[id] = name;
    }
    if (selected.isEmpty) {
      throw ArgumentError('Select at least one Store / Platform.');
    }

    final db = await _db;
    final requestId = _id('release_takedown');
    final now = _now();
    await db.transaction((txn) async {
      final release = await txn.query('releases', columns: ['id'],
        where: 'id = ?', whereArgs: [releaseId], limit: 1);
      if (release.isEmpty) throw ArgumentError('Release was not found.');
      final active = await txn.query('release_takedown_requests',
        columns: ['id'],
        where: "release_id = ? AND status IN ('requested', 'in_progress')",
        whereArgs: [releaseId], limit: 1);
      if (active.isNotEmpty) {
        throw StateError('An active takedown request already exists for this release.');
      }
      for (final platformId in selected.keys) {
        final linked = await txn.query('release_platforms',
          columns: ['platform_id'],
          where: 'release_id = ? AND platform_id = ?',
          whereArgs: [releaseId, platformId], limit: 1);
        if (linked.isEmpty) {
          throw ArgumentError('A selected Store / Platform is not assigned to this release.');
        }
      }
      await txn.insert('release_takedown_requests', {
        'id': requestId,
        'release_id': releaseId,
        'reason': cleanReason,
        'reason_details': _nullableText(reasonDetails),
        'selected_platforms_json': jsonEncode(selected.entries
            .map((entry) => {'id': entry.key, 'name': entry.value}).toList()),
        'status': 'requested',
        'requested_at': now,
        'updated_at': now,
      });
    });
    return requestId;
  }

  Future<List<Map<String, Object?>>> releaseTakedownRequests(
    String releaseId,
  ) async {
    final rows = await (await _db).query(
      'release_takedown_requests',
      where: 'release_id = ?',
      whereArgs: [releaseId],
      orderBy: 'requested_at DESC',
    );
    return rows.map((row) {
      final result = Map<String, Object?>.from(row);
      final raw = row['selected_platforms_json']?.toString() ?? '[]';
      try {
        final decoded = jsonDecode(raw);
        result['selected_platforms'] = decoded is List
            ? decoded.whereType<Map>().map((item) =>
                Map<String, Object?>.from(item)).toList()
            : <Map<String, Object?>>[];
      } catch (_) {
        result['selected_platforms'] = <Map<String, Object?>>[];
      }
      return result;
    }).toList();
  }

  Future<void> updateReleaseTakedownStatus({
    required String requestId,
    required String status,
  }) async {
    const allowed = {'in_progress', 'completed', 'rejected'};
    if (!allowed.contains(status)) {
      throw ArgumentError('Invalid takedown request status.');
    }
    final db = await _db;
    final rows = await db.query('release_takedown_requests',
      columns: ['status'], where: 'id = ?', whereArgs: [requestId], limit: 1);
    if (rows.isEmpty) throw ArgumentError('Takedown request was not found.');
    final current = rows.first['status']?.toString();
    if (current != 'requested' && current != 'in_progress') {
      throw StateError('This takedown request is already closed.');
    }
    final now = _now();
    await db.update('release_takedown_requests', {
      'status': status,
      'updated_at': now,
      if (status == 'completed' || status == 'rejected') 'completed_at': now,
    }, where: 'id = ?', whereArgs: [requestId]);
  }

  Future<void> cancelReleaseTakedownRequest(String requestId) async {
    final changed = await (await _db).update('release_takedown_requests', {
      'status': 'cancelled',
      'updated_at': _now(),
    }, where: "id = ? AND status = 'requested'", whereArgs: [requestId]);
    if (changed == 0) {
      throw StateError('Only a pending takedown request can be cancelled.');
    }
  }

  Future<List<Map<String,Object?>>> releaseCatalog() async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count,
          (SELECT tr.status FROM release_takedown_requests tr
            WHERE tr.release_id = r.id
            ORDER BY tr.requested_at DESC LIMIT 1) AS takedown_status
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

  Future<void> deleteCatalogRecord(String kind, String id) async {
    if (id.trim().isEmpty) throw ArgumentError('Record ID is required.');
    final db = await _db;
    await db.transaction((txn) async {
      switch (kind) {
        case 'Artist':
          await txn.delete('artists', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Release':
          await txn.delete('release_tracks', where: 'release_id = ?', whereArgs: [id]);
          await txn.delete('releases', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Track':
          final track = await txn.query('release_tracks', columns: ['id'], where: 'id = ?', whereArgs: [id], limit: 1);
          if (track.isEmpty) throw ArgumentError('Release Track was not found.');
          await txn.delete('release_tracks', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Platform':
          await txn.delete('catalog_platforms', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Royalty':
          await txn.delete('royalty_records', where: 'id = ?', whereArgs: [id]);
          break;
        default:
          throw ArgumentError('Unsupported catalog record type.');
      }
    });
  }

  Future<void> bulkDeleteCatalogRecords(Map<String, List<String>> selections) async {
    final db = await _db;
    await db.transaction((txn) async {
      for (final entry in selections.entries) {
        final ids = entry.value.toSet().where((id) => id.trim().isNotEmpty).toList();
        if (ids.isEmpty) continue;
        final marks = List.filled(ids.length, '?').join(',');
        switch (entry.key) {
          case 'Artist':
            await txn.delete('artists', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Release':
            await txn.delete('release_tracks', where: 'release_id IN ($marks)', whereArgs: ids);
            await txn.delete('releases', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Platform':
            await txn.delete('catalog_platforms', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Royalty':
            await txn.delete('royalty_records', where: 'id IN ($marks)', whereArgs: ids);
            break;
          default:
            throw ArgumentError('Unsupported catalog record type: ${entry.key}');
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

  Future<List<Map<String, Object?>>> recentCatalogActivity({int limit = 12}) async =>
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
).hasMatch(prefix.toUpperCase())) {
          throw FormatException('Enter a valid five-character ISRC registrant prefix for every ISRC profile.');
        }
        if (serial < 1 || serial > 99999) {
          throw const FormatException('ISRC sequence must be between 1 and 99999.');
        }
      }
      normalized.add({
        'id': id,
        'prefix': kind == 'isrc' ? prefix.toUpperCase() : prefix,
        'nextSerial': serial,
        'enabled': item['enabled'] == true,
      });
    }
    final db = await _db;
    await db.transaction((txn) async {
      for (final profile in normalized) {
        final key = _profileSequenceKey(kind, profile['id'].toString());
        final rows = await txn.query('id_sequences', columns: ['next_value'],
          where: 'entity_type = ?', whereArgs: [key], limit: 1);
        final requested = profile['nextSerial'] as int;
        final current = rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt();
        if (requested < current) {
          throw FormatException('Sequence for this profile cannot be lower than its current value ($current).');
        }
        final values = <String, Object?>{'next_value': requested, 'updated_at': _now()};
        if (rows.isEmpty) {
          await txn.insert('id_sequences', {'entity_type': key, ...values});
        } else {
          await txn.update('id_sequences', values, where: 'entity_type = ?', whereArgs: [key]);
        }
      }
    });
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      kind == 'upc' ? _upcProfilesKey : _isrcProfilesKey,
      jsonEncode(normalized),
    );
  }

  Map<String, Object?>? _enabledIdentifierProfile(
    SharedPreferences preferences,
    String kind,
  ) {
    final raw = preferences.getString(kind == 'upc' ? _upcProfilesKey : _isrcProfilesKey);
    if (raw == null || raw.isEmpty) return null;
    final decoded = jsonDecode(raw);
    if (decoded is! List) return null;
    for (final item in decoded.whereType<Map>()) {
      if (item['enabled'] == true) return Map<String, Object?>.from(item);
    }
    return null;
  }

  Future<Map<String, Object>> releaseTrackIsrcSettings() async {
    final db = await _db;
    final rows = await db.query('id_sequences', columns: ['next_value'],
        where: 'entity_type = ?', whereArgs: ['official_release_track_isrc'], limit: 1);
    final preferences = await SharedPreferences.getInstance();
    return <String, Object>{
      'prefix': preferences.getString(_isrcPrefixPreferenceKey) ?? '',
      'officialEnabled': preferences.getBool(_isrcOfficialEnabledKey) ?? false,
      'nextSerial': rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt(),
    };
  }

  Future<void> saveReleaseTrackIsrcSettings({
    required String prefix,
    required int nextSerial,
    required bool officialEnabled,
  }) async {
    final normalizedPrefix = prefix.trim().toUpperCase();
    if (officialEnabled &&
        !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}$').hasMatch(normalizedPrefix)) {
      throw const FormatException('ISRC prefix must contain 2 letters followed by 3 letters or numbers.');
    }
    if (officialEnabled && (nextSerial < 1 || nextSerial > 99999)) {
      throw const FormatException('Next ISRC serial must be between 1 and 99999.');
    }
    if (officialEnabled) {
      final db = await _db;
      await db.transaction((txn) async {
        final rows = await txn.query('id_sequences', columns: ['next_value'],
            where: 'entity_type = ?', whereArgs: ['official_release_track_isrc'], limit: 1);
        final current = rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt();
        if (nextSerial < current) {
          throw FormatException('Next ISRC sequence cannot be lower than the current sequence ($current).');
        }
        final values = <String, Object?>{'next_value': nextSerial, 'updated_at': _now()};
        if (rows.isEmpty) {
          await txn.insert('id_sequences', {'entity_type': 'official_release_track_isrc', ...values});
        } else {
          await txn.update('id_sequences', values,
              where: 'entity_type = ?', whereArgs: ['official_release_track_isrc']);
        }
      });
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_isrcPrefixPreferenceKey, normalizedPrefix);
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_isrcOfficialEnabledKey, officialEnabled);
  }

  Future<Map<String, Object>> upcGenerationSettings() async {
    final rows = await (await _db).query('id_sequences',
        columns: ['next_value'], where: 'entity_type = ?',
        whereArgs: ['official_release_upc'], limit: 1);
    final preferences = await SharedPreferences.getInstance();
    return <String, Object>{
      'prefix': preferences.getString(_upcPrefixKey) ?? '',
      'officialEnabled': preferences.getBool(_upcOfficialEnabledKey) ?? false,
      'nextSerial': rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt(),
    };
  }

  Future<void> saveUpcGenerationSettings({
    required String prefix,
    required int nextSerial,
    required bool officialEnabled,
  }) async {
    final normalizedPrefix = prefix.trim();
    if (officialEnabled && !RegExp(r'^[0-9]{6,10}$').hasMatch(normalizedPrefix)) {
      throw const FormatException('GS1 company prefix must contain 6 to 10 digits.');
    }
    if (officialEnabled && (nextSerial < 1 || nextSerial > (pow(10, 11 - normalizedPrefix.length).toInt() - 1))) {
      throw const FormatException('UPC item sequence is outside the available range for this GS1 prefix.');
    }
    if (officialEnabled) {
      final db = await _db;
      await db.transaction((txn) async {
        final rows = await txn.query('id_sequences', columns: ['next_value'],
            where: 'entity_type = ?', whereArgs: ['official_release_upc'], limit: 1);
        final current = rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt();
        if (nextSerial < current) {
          throw FormatException('Next UPC sequence cannot be lower than the current sequence ($current).');
        }
        final values = <String, Object?>{'next_value': nextSerial, 'updated_at': _now()};
        if (rows.isEmpty) {
          await txn.insert('id_sequences', {'entity_type': 'official_release_upc', ...values});
        } else {
          await txn.update('id_sequences', values,
              where: 'entity_type = ?', whereArgs: ['official_release_upc']);
        }
      });
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_upcPrefixKey, normalizedPrefix);
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_upcOfficialEnabledKey, officialEnabled);
  }

  Future<String> nextReleaseUpc() async {
    final preferences = await SharedPreferences.getInstance();
    final prefix = (preferences.getString(_upcPrefixKey) ?? '').trim();
    if (!(preferences.getBool(_upcOfficialEnabledKey) ?? false) ||
        !RegExp(r'^[0-9]{6,10}$').hasMatch(prefix)) {
      throw StateError('Official UPC is not enabled and configured in Catalog Controls.');
    }
    return (await _db).transaction((txn) async {
      final serial = await _nextCatalogNumber(txn, 'official_release_upc');
      final itemReferenceLength = 11 - prefix.length;
      if (serial > (pow(10, itemReferenceLength).toInt() - 1)) throw StateError('The UPC item-reference sequence is exhausted for this GS1 prefix length.');
      final body = prefix + serial.toString().padLeft(itemReferenceLength, '0');
      var sum = 0;
      for (var i = 0; i < body.length; i++) {
        final digit = int.parse(body[i]);
        sum += i.isEven ? digit * 3 : digit;
      }
      final check = (10 - (sum % 10)) % 10;
      return body + check.toString();
    });
  }

  Future<String> nextReleaseTrackIsrc() async {
    final preferences = await SharedPreferences.getInstance();
    final prefix = (preferences.getString(_isrcPrefixPreferenceKey) ?? '').toUpperCase();
    if (!(preferences.getBool(_isrcOfficialEnabledKey) ?? false) ||
        !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}$').hasMatch(prefix)) {
      throw StateError('Official ISRC is not enabled and configured in Catalog Controls.');
    }
    return (await _db).transaction((txn) async {
      final serial = await _nextCatalogNumber(txn, 'official_release_track_isrc');
      if (serial > 99999) throw StateError('The five-digit ISRC designation range is exhausted.');
      final year = (DateTime.now().year % 100).toString().padLeft(2, '0');
      return '$prefix$year${serial.toString().padLeft(5, '0')}';
    });
  }

  Future<Map<String, Object?>> releaseTrackHealthSummary() async {
    final rows = await (await _db).rawQuery('''
      SELECT COUNT(*) AS total,
             COALESCE(SUM(CASE WHEN isrc IS NULL OR TRIM(isrc) = '' THEN 1 ELSE 0 END), 0) AS missing_isrc
      FROM release_tracks
    ''');
    return rows.first;
  }

  Future<List<Map<String,Object?>>> artists() async =>
      (await _db).rawQuery('''
        SELECT a.*,
          (
            SELECT GROUP_CONCAT(role, ', ')
            FROM (
              SELECT role FROM artist_roles
              WHERE artist_id = a.id
              ORDER BY role COLLATE NOCASE
            )
          ) AS artist_roles
        FROM artists a
        ORDER BY a.display_name COLLATE NOCASE
      ''');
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
    'Arranger', 'Composer', 'Lyricist', 'Musician', 'Music Producer', 'Remixer',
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

  Future<void> setArtistRoles(String artistId, List<String> roles) async {
    if (artistId.trim().isEmpty) throw ArgumentError('Artist is required.');
    final selected = roles.map((role) => role.trim())
        .where(contributorRoleOptions.contains).toSet();
    final db = await _db;
    final now = _now();
    await db.transaction((txn) async {
      final artist = await txn.query('artists',
          columns: ['id'], where: 'id = ?', whereArgs: [artistId], limit: 1);
      if (artist.isEmpty) throw ArgumentError('Selected Artist does not exist.');
      await txn.delete('artist_roles', where: 'artist_id = ?', whereArgs: [artistId]);
      for (final role in selected) {
        await txn.insert('artist_roles', {
          'artist_id': artistId,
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
    final preferences = await SharedPreferences.getInstance();
    final officialUpcPrefix =
        (preferences.getString(_upcPrefixKey) ?? '').trim();
    final officialUpcEnabled =
        (preferences.getBool(_upcOfficialEnabledKey) ?? false) &&
        RegExp(r'^[0-9]{6,10}$').hasMatch(officialUpcPrefix);
    final db = await _db;
    final id = _id('releases');
    await db.transaction((txn) async {
      final now = _now();
      final number = await _nextCatalogNumber(txn, 'releases');
      var assignedUpc = code == null || code.isEmpty ? null : code;
      var assignedUpcSource =
          assignedUpc == null ? null : (upcSource ?? 'existing');
      if (assignedUpc == null && officialUpcEnabled) {
        final serial = await _nextCatalogNumber(txn, 'official_release_upc');
        final itemReferenceLength = 11 - officialUpcPrefix.length;
        if (serial > (pow(10, itemReferenceLength).toInt() - 1)) {
          throw StateError('The UPC item-reference sequence is exhausted for this GS1 prefix length.');
        }
        final body =
            officialUpcPrefix + serial.toString().padLeft(itemReferenceLength, '0');
        var sum = 0;
        for (var i = 0; i < body.length; i++) {
          final digit = int.parse(body[i]);
          sum += i.isEven ? digit * 3 : digit;
        }
        assignedUpc = body + ((10 - (sum % 10)) % 10).toString();
        assignedUpcSource = 'official';
      }
      var resolvedCompanyId = companyId;
      if (labelId != null && labelId.trim().isNotEmpty) {
        final labelRows = await txn.query('labels', columns: ['company_id'],
            where: 'id = ?', whereArgs: [labelId], limit: 1);
        if (labelRows.isEmpty) {
          throw ArgumentError('Selected Label was not found.');
        }
        resolvedCompanyId = labelRows.first['company_id']?.toString();
      }
      await txn.insert('releases', {
        'id': id,
        'release_number': number,
        'title': name,
        'release_type': type,
        'release_date': releaseDate,
        'upc': assignedUpc,
        'upc_source': assignedUpcSource,
        'label_id': labelId,
        'company_id': resolvedCompanyId,
        'distributor_id': distributorId,
        'main_artist_id':
            mainArtistId?.trim().isNotEmpty == true ? mainArtistId!.trim() : null,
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
    String? composerContributorId,
    String? lyricistContributorId,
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
        'composer_contributor_id': composerContributorId?.trim().isNotEmpty == true ? composerContributorId!.trim() : null,
        'lyricist_contributor_id': lyricistContributorId?.trim().isNotEmpty == true ? lyricistContributorId!.trim() : null,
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
    String? composerContributorId,
    String? lyricistContributorId,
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
        'composer_contributor_id': composerContributorId?.trim().isNotEmpty == true
            ? composerContributorId!.trim()
            : null,
        'lyricist_contributor_id': lyricistContributorId?.trim().isNotEmpty == true
            ? lyricistContributorId!.trim()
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
    final preferences = await SharedPreferences.getInstance();
    final isrcPrefix = (preferences.getString(_isrcPrefixPreferenceKey) ?? '').toUpperCase();
    final officialIsrcEnabled =
        (preferences.getBool(_isrcOfficialEnabledKey) ?? false) &&
        RegExp(r'^[A-Z]{2}[A-Z0-9]{3}$').hasMatch(isrcPrefix);
    await db.transaction((txn) async {
      final release = await txn.query('releases', columns: ['id', 'release_type'],
          where: 'id = ?', whereArgs: [releaseId], limit: 1);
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
        var isrcSource = code.isEmpty ? null : 'existing';
        if (code.isEmpty && officialIsrcEnabled) {
          final serial = await _nextCatalogNumber(txn, 'official_release_track_isrc');
          if (serial > 99999) throw StateError('The five-digit ISRC designation range is exhausted.');
          final year = (DateTime.now().year % 100).toString().padLeft(2, '0');
          code = '$isrcPrefix$year${serial.toString().padLeft(5, '0')}';
          isrcSource = 'official';
        }
        if (code.isNotEmpty &&
            !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}$').hasMatch(code)) {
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
          'isrc_source': isrcSource,
          'media_file_id': mediaId.isEmpty ? null : mediaId,
          'ai_generated': track['aiGenerated'] == true ? 1 : track['aiGenerated'] == false ? 0 : null,
          'artist_source': isCompilation && track['artistSource']?.toString() == 'other' ? 'other' : 'release',
          'artist_id': isCompilation && track['artistSource']?.toString() == 'other'
              ? (track['artistId']?.toString().trim().isNotEmpty == true ? track['artistId'].toString().trim() : null)
              : null,
          'composer_contributor_id': track['composerContributorId']?.toString().trim().isNotEmpty == true ? track['composerContributorId'].toString().trim() : null,
          'lyricist_contributor_id': track['lyricistContributorId']?.toString().trim().isNotEmpty == true ? track['lyricistContributorId'].toString().trim() : null,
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
      await txn.update('releases', {'updated_at': _now()},
          where: 'id = ?', whereArgs: [releaseId]);
    });
  }

  Future<List<Map<String, Object?>>> releasePlatforms(String releaseId) async =>
      (await _db).rawQuery('''
        SELECT p.id, p.name
        FROM release_platforms rp
        INNER JOIN catalog_platforms p ON p.id = rp.platform_id
        WHERE rp.release_id = ?
        ORDER BY p.name COLLATE NOCASE
      ''', [releaseId]);

  Future<String> createReleaseTakedownRequest({
    required String releaseId,
    required String reason,
    String? reasonDetails,
    required List<Map<String, Object?>> selectedPlatforms,
  }) async {
    final cleanReason = reason.trim();
    if (releaseId.trim().isEmpty || cleanReason.isEmpty) {
      throw ArgumentError('Release and takedown reason are required.');
    }
    final selected = <String, String>{};
    for (final platform in selectedPlatforms) {
      final id = platform['id']?.toString().trim() ?? '';
      final name = platform['name']?.toString().trim() ?? '';
      if (id.isNotEmpty && name.isNotEmpty) selected[id] = name;
    }
    if (selected.isEmpty) {
      throw ArgumentError('Select at least one Store / Platform.');
    }

    final db = await _db;
    final requestId = _id('release_takedown');
    final now = _now();
    await db.transaction((txn) async {
      final release = await txn.query('releases', columns: ['id'],
        where: 'id = ?', whereArgs: [releaseId], limit: 1);
      if (release.isEmpty) throw ArgumentError('Release was not found.');
      final active = await txn.query('release_takedown_requests',
        columns: ['id'],
        where: "release_id = ? AND status IN ('requested', 'in_progress')",
        whereArgs: [releaseId], limit: 1);
      if (active.isNotEmpty) {
        throw StateError('An active takedown request already exists for this release.');
      }
      for (final platformId in selected.keys) {
        final linked = await txn.query('release_platforms',
          columns: ['platform_id'],
          where: 'release_id = ? AND platform_id = ?',
          whereArgs: [releaseId, platformId], limit: 1);
        if (linked.isEmpty) {
          throw ArgumentError('A selected Store / Platform is not assigned to this release.');
        }
      }
      await txn.insert('release_takedown_requests', {
        'id': requestId,
        'release_id': releaseId,
        'reason': cleanReason,
        'reason_details': _nullableText(reasonDetails),
        'selected_platforms_json': jsonEncode(selected.entries
            .map((entry) => {'id': entry.key, 'name': entry.value}).toList()),
        'status': 'requested',
        'requested_at': now,
        'updated_at': now,
      });
    });
    return requestId;
  }

  Future<List<Map<String, Object?>>> releaseTakedownRequests(
    String releaseId,
  ) async {
    final rows = await (await _db).query(
      'release_takedown_requests',
      where: 'release_id = ?',
      whereArgs: [releaseId],
      orderBy: 'requested_at DESC',
    );
    return rows.map((row) {
      final result = Map<String, Object?>.from(row);
      final raw = row['selected_platforms_json']?.toString() ?? '[]';
      try {
        final decoded = jsonDecode(raw);
        result['selected_platforms'] = decoded is List
            ? decoded.whereType<Map>().map((item) =>
                Map<String, Object?>.from(item)).toList()
            : <Map<String, Object?>>[];
      } catch (_) {
        result['selected_platforms'] = <Map<String, Object?>>[];
      }
      return result;
    }).toList();
  }

  Future<void> updateReleaseTakedownStatus({
    required String requestId,
    required String status,
  }) async {
    const allowed = {'in_progress', 'completed', 'rejected'};
    if (!allowed.contains(status)) {
      throw ArgumentError('Invalid takedown request status.');
    }
    final db = await _db;
    final rows = await db.query('release_takedown_requests',
      columns: ['status'], where: 'id = ?', whereArgs: [requestId], limit: 1);
    if (rows.isEmpty) throw ArgumentError('Takedown request was not found.');
    final current = rows.first['status']?.toString();
    if (current != 'requested' && current != 'in_progress') {
      throw StateError('This takedown request is already closed.');
    }
    final now = _now();
    await db.update('release_takedown_requests', {
      'status': status,
      'updated_at': now,
      if (status == 'completed' || status == 'rejected') 'completed_at': now,
    }, where: 'id = ?', whereArgs: [requestId]);
  }

  Future<void> cancelReleaseTakedownRequest(String requestId) async {
    final changed = await (await _db).update('release_takedown_requests', {
      'status': 'cancelled',
      'updated_at': _now(),
    }, where: "id = ? AND status = 'requested'", whereArgs: [requestId]);
    if (changed == 0) {
      throw StateError('Only a pending takedown request can be cancelled.');
    }
  }

  Future<List<Map<String,Object?>>> releaseCatalog() async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count,
          (SELECT tr.status FROM release_takedown_requests tr
            WHERE tr.release_id = r.id
            ORDER BY tr.requested_at DESC LIMIT 1) AS takedown_status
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

  Future<void> deleteCatalogRecord(String kind, String id) async {
    if (id.trim().isEmpty) throw ArgumentError('Record ID is required.');
    final db = await _db;
    await db.transaction((txn) async {
      switch (kind) {
        case 'Artist':
          await txn.delete('artists', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Release':
          await txn.delete('release_tracks', where: 'release_id = ?', whereArgs: [id]);
          await txn.delete('releases', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Track':
          final track = await txn.query('release_tracks', columns: ['id'], where: 'id = ?', whereArgs: [id], limit: 1);
          if (track.isEmpty) throw ArgumentError('Release Track was not found.');
          await txn.delete('release_tracks', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Platform':
          await txn.delete('catalog_platforms', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Royalty':
          await txn.delete('royalty_records', where: 'id = ?', whereArgs: [id]);
          break;
        default:
          throw ArgumentError('Unsupported catalog record type.');
      }
    });
  }

  Future<void> bulkDeleteCatalogRecords(Map<String, List<String>> selections) async {
    final db = await _db;
    await db.transaction((txn) async {
      for (final entry in selections.entries) {
        final ids = entry.value.toSet().where((id) => id.trim().isNotEmpty).toList();
        if (ids.isEmpty) continue;
        final marks = List.filled(ids.length, '?').join(',');
        switch (entry.key) {
          case 'Artist':
            await txn.delete('artists', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Release':
            await txn.delete('release_tracks', where: 'release_id IN ($marks)', whereArgs: ids);
            await txn.delete('releases', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Platform':
            await txn.delete('catalog_platforms', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Royalty':
            await txn.delete('royalty_records', where: 'id IN ($marks)', whereArgs: ids);
            break;
          default:
            throw ArgumentError('Unsupported catalog record type: ${entry.key}');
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

  Future<List<Map<String, Object?>>> recentCatalogActivity({int limit = 12}) async =>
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
).hasMatch(isrcPrefix);
    await db.transaction((txn) async {
      final release = await txn.query('releases', columns: ['id', 'release_type'],
          where: 'id = ?', whereArgs: [releaseId], limit: 1);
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
        var isrcSource = code.isEmpty ? null : 'existing';
        if (code.isEmpty && officialIsrcEnabled) {
          final serial = await _nextCatalogNumber(txn, 'official_release_track_isrc');
          if (serial > 99999) throw StateError('The five-digit ISRC designation range is exhausted.');
          final year = (DateTime.now().year % 100).toString().padLeft(2, '0');
          code = '$isrcPrefix$year${serial.toString().padLeft(5, '0')}';
          isrcSource = 'official';
        }
        if (code.isNotEmpty &&
            !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}$').hasMatch(code)) {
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
          'isrc_source': isrcSource,
          'media_file_id': mediaId.isEmpty ? null : mediaId,
          'ai_generated': track['aiGenerated'] == true ? 1 : track['aiGenerated'] == false ? 0 : null,
          'artist_source': isCompilation && track['artistSource']?.toString() == 'other' ? 'other' : 'release',
          'artist_id': isCompilation && track['artistSource']?.toString() == 'other'
              ? (track['artistId']?.toString().trim().isNotEmpty == true ? track['artistId'].toString().trim() : null)
              : null,
          'composer_contributor_id': track['composerContributorId']?.toString().trim().isNotEmpty == true ? track['composerContributorId'].toString().trim() : null,
          'lyricist_contributor_id': track['lyricistContributorId']?.toString().trim().isNotEmpty == true ? track['lyricistContributorId'].toString().trim() : null,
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
      await txn.update('releases', {'updated_at': _now()},
          where: 'id = ?', whereArgs: [releaseId]);
    });
  }

  Future<List<Map<String, Object?>>> releasePlatforms(String releaseId) async =>
      (await _db).rawQuery('''
        SELECT p.id, p.name
        FROM release_platforms rp
        INNER JOIN catalog_platforms p ON p.id = rp.platform_id
        WHERE rp.release_id = ?
        ORDER BY p.name COLLATE NOCASE
      ''', [releaseId]);

  Future<String> createReleaseTakedownRequest({
    required String releaseId,
    required String reason,
    String? reasonDetails,
    required List<Map<String, Object?>> selectedPlatforms,
  }) async {
    final cleanReason = reason.trim();
    if (releaseId.trim().isEmpty || cleanReason.isEmpty) {
      throw ArgumentError('Release and takedown reason are required.');
    }
    final selected = <String, String>{};
    for (final platform in selectedPlatforms) {
      final id = platform['id']?.toString().trim() ?? '';
      final name = platform['name']?.toString().trim() ?? '';
      if (id.isNotEmpty && name.isNotEmpty) selected[id] = name;
    }
    if (selected.isEmpty) {
      throw ArgumentError('Select at least one Store / Platform.');
    }

    final db = await _db;
    final requestId = _id('release_takedown');
    final now = _now();
    await db.transaction((txn) async {
      final release = await txn.query('releases', columns: ['id'],
        where: 'id = ?', whereArgs: [releaseId], limit: 1);
      if (release.isEmpty) throw ArgumentError('Release was not found.');
      final active = await txn.query('release_takedown_requests',
        columns: ['id'],
        where: "release_id = ? AND status IN ('requested', 'in_progress')",
        whereArgs: [releaseId], limit: 1);
      if (active.isNotEmpty) {
        throw StateError('An active takedown request already exists for this release.');
      }
      for (final platformId in selected.keys) {
        final linked = await txn.query('release_platforms',
          columns: ['platform_id'],
          where: 'release_id = ? AND platform_id = ?',
          whereArgs: [releaseId, platformId], limit: 1);
        if (linked.isEmpty) {
          throw ArgumentError('A selected Store / Platform is not assigned to this release.');
        }
      }
      await txn.insert('release_takedown_requests', {
        'id': requestId,
        'release_id': releaseId,
        'reason': cleanReason,
        'reason_details': _nullableText(reasonDetails),
        'selected_platforms_json': jsonEncode(selected.entries
            .map((entry) => {'id': entry.key, 'name': entry.value}).toList()),
        'status': 'requested',
        'requested_at': now,
        'updated_at': now,
      });
    });
    return requestId;
  }

  Future<List<Map<String, Object?>>> releaseTakedownRequests(
    String releaseId,
  ) async {
    final rows = await (await _db).query(
      'release_takedown_requests',
      where: 'release_id = ?',
      whereArgs: [releaseId],
      orderBy: 'requested_at DESC',
    );
    return rows.map((row) {
      final result = Map<String, Object?>.from(row);
      final raw = row['selected_platforms_json']?.toString() ?? '[]';
      try {
        final decoded = jsonDecode(raw);
        result['selected_platforms'] = decoded is List
            ? decoded.whereType<Map>().map((item) =>
                Map<String, Object?>.from(item)).toList()
            : <Map<String, Object?>>[];
      } catch (_) {
        result['selected_platforms'] = <Map<String, Object?>>[];
      }
      return result;
    }).toList();
  }

  Future<void> updateReleaseTakedownStatus({
    required String requestId,
    required String status,
  }) async {
    const allowed = {'in_progress', 'completed', 'rejected'};
    if (!allowed.contains(status)) {
      throw ArgumentError('Invalid takedown request status.');
    }
    final db = await _db;
    final rows = await db.query('release_takedown_requests',
      columns: ['status'], where: 'id = ?', whereArgs: [requestId], limit: 1);
    if (rows.isEmpty) throw ArgumentError('Takedown request was not found.');
    final current = rows.first['status']?.toString();
    if (current != 'requested' && current != 'in_progress') {
      throw StateError('This takedown request is already closed.');
    }
    final now = _now();
    await db.update('release_takedown_requests', {
      'status': status,
      'updated_at': now,
      if (status == 'completed' || status == 'rejected') 'completed_at': now,
    }, where: 'id = ?', whereArgs: [requestId]);
  }

  Future<void> cancelReleaseTakedownRequest(String requestId) async {
    final changed = await (await _db).update('release_takedown_requests', {
      'status': 'cancelled',
      'updated_at': _now(),
    }, where: "id = ? AND status = 'requested'", whereArgs: [requestId]);
    if (changed == 0) {
      throw StateError('Only a pending takedown request can be cancelled.');
    }
  }

  Future<List<Map<String,Object?>>> releaseCatalog() async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count,
          (SELECT tr.status FROM release_takedown_requests tr
            WHERE tr.release_id = r.id
            ORDER BY tr.requested_at DESC LIMIT 1) AS takedown_status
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

  Future<void> deleteCatalogRecord(String kind, String id) async {
    if (id.trim().isEmpty) throw ArgumentError('Record ID is required.');
    final db = await _db;
    await db.transaction((txn) async {
      switch (kind) {
        case 'Artist':
          await txn.delete('artists', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Release':
          await txn.delete('release_tracks', where: 'release_id = ?', whereArgs: [id]);
          await txn.delete('releases', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Track':
          final track = await txn.query('release_tracks', columns: ['id'], where: 'id = ?', whereArgs: [id], limit: 1);
          if (track.isEmpty) throw ArgumentError('Release Track was not found.');
          await txn.delete('release_tracks', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Platform':
          await txn.delete('catalog_platforms', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Royalty':
          await txn.delete('royalty_records', where: 'id = ?', whereArgs: [id]);
          break;
        default:
          throw ArgumentError('Unsupported catalog record type.');
      }
    });
  }

  Future<void> bulkDeleteCatalogRecords(Map<String, List<String>> selections) async {
    final db = await _db;
    await db.transaction((txn) async {
      for (final entry in selections.entries) {
        final ids = entry.value.toSet().where((id) => id.trim().isNotEmpty).toList();
        if (ids.isEmpty) continue;
        final marks = List.filled(ids.length, '?').join(',');
        switch (entry.key) {
          case 'Artist':
            await txn.delete('artists', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Release':
            await txn.delete('release_tracks', where: 'release_id IN ($marks)', whereArgs: ids);
            await txn.delete('releases', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Platform':
            await txn.delete('catalog_platforms', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Royalty':
            await txn.delete('royalty_records', where: 'id IN ($marks)', whereArgs: ids);
            break;
          default:
            throw ArgumentError('Unsupported catalog record type: ${entry.key}');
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

  Future<List<Map<String, Object?>>> recentCatalogActivity({int limit = 12}) async =>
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
).hasMatch(prefix)) {
          throw FormatException('Enter a valid 6–10 digit GS1 prefix for every UPC profile.');
        }
        if (serial < 1 || serial > (pow(10, 11 - prefix.length).toInt() - 1)) {
          throw const FormatException('A UPC sequence is outside the range allowed by its GS1 prefix.');
        }
      } else {
        if (!RegExp(r'^[A-Z]{2}[A-Z0-9]{3}
  Future<Map<String, Object>> releaseTrackIsrcSettings() async {
    final db = await _db;
    final rows = await db.query('id_sequences', columns: ['next_value'],
        where: 'entity_type = ?', whereArgs: ['official_release_track_isrc'], limit: 1);
    final preferences = await SharedPreferences.getInstance();
    return <String, Object>{
      'prefix': preferences.getString(_isrcPrefixPreferenceKey) ?? '',
      'officialEnabled': preferences.getBool(_isrcOfficialEnabledKey) ?? false,
      'nextSerial': rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt(),
    };
  }

  Future<void> saveReleaseTrackIsrcSettings({
    required String prefix,
    required int nextSerial,
    required bool officialEnabled,
  }) async {
    final normalizedPrefix = prefix.trim().toUpperCase();
    if (officialEnabled &&
        !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}$').hasMatch(normalizedPrefix)) {
      throw const FormatException('ISRC prefix must contain 2 letters followed by 3 letters or numbers.');
    }
    if (officialEnabled && (nextSerial < 1 || nextSerial > 99999)) {
      throw const FormatException('Next ISRC serial must be between 1 and 99999.');
    }
    if (officialEnabled) {
      final db = await _db;
      await db.transaction((txn) async {
        final rows = await txn.query('id_sequences', columns: ['next_value'],
            where: 'entity_type = ?', whereArgs: ['official_release_track_isrc'], limit: 1);
        final current = rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt();
        if (nextSerial < current) {
          throw FormatException('Next ISRC sequence cannot be lower than the current sequence ($current).');
        }
        final values = <String, Object?>{'next_value': nextSerial, 'updated_at': _now()};
        if (rows.isEmpty) {
          await txn.insert('id_sequences', {'entity_type': 'official_release_track_isrc', ...values});
        } else {
          await txn.update('id_sequences', values,
              where: 'entity_type = ?', whereArgs: ['official_release_track_isrc']);
        }
      });
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_isrcPrefixPreferenceKey, normalizedPrefix);
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_isrcOfficialEnabledKey, officialEnabled);
  }

  Future<Map<String, Object>> upcGenerationSettings() async {
    final rows = await (await _db).query('id_sequences',
        columns: ['next_value'], where: 'entity_type = ?',
        whereArgs: ['official_release_upc'], limit: 1);
    final preferences = await SharedPreferences.getInstance();
    return <String, Object>{
      'prefix': preferences.getString(_upcPrefixKey) ?? '',
      'officialEnabled': preferences.getBool(_upcOfficialEnabledKey) ?? false,
      'nextSerial': rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt(),
    };
  }

  Future<void> saveUpcGenerationSettings({
    required String prefix,
    required int nextSerial,
    required bool officialEnabled,
  }) async {
    final normalizedPrefix = prefix.trim();
    if (officialEnabled && !RegExp(r'^[0-9]{6,10}$').hasMatch(normalizedPrefix)) {
      throw const FormatException('GS1 company prefix must contain 6 to 10 digits.');
    }
    if (officialEnabled && (nextSerial < 1 || nextSerial > (pow(10, 11 - normalizedPrefix.length).toInt() - 1))) {
      throw const FormatException('UPC item sequence is outside the available range for this GS1 prefix.');
    }
    if (officialEnabled) {
      final db = await _db;
      await db.transaction((txn) async {
        final rows = await txn.query('id_sequences', columns: ['next_value'],
            where: 'entity_type = ?', whereArgs: ['official_release_upc'], limit: 1);
        final current = rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt();
        if (nextSerial < current) {
          throw FormatException('Next UPC sequence cannot be lower than the current sequence ($current).');
        }
        final values = <String, Object?>{'next_value': nextSerial, 'updated_at': _now()};
        if (rows.isEmpty) {
          await txn.insert('id_sequences', {'entity_type': 'official_release_upc', ...values});
        } else {
          await txn.update('id_sequences', values,
              where: 'entity_type = ?', whereArgs: ['official_release_upc']);
        }
      });
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_upcPrefixKey, normalizedPrefix);
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_upcOfficialEnabledKey, officialEnabled);
  }

  Future<String> nextReleaseUpc() async {
    final preferences = await SharedPreferences.getInstance();
    final prefix = (preferences.getString(_upcPrefixKey) ?? '').trim();
    if (!(preferences.getBool(_upcOfficialEnabledKey) ?? false) ||
        !RegExp(r'^[0-9]{6,10}$').hasMatch(prefix)) {
      throw StateError('Official UPC is not enabled and configured in Catalog Controls.');
    }
    return (await _db).transaction((txn) async {
      final serial = await _nextCatalogNumber(txn, 'official_release_upc');
      final itemReferenceLength = 11 - prefix.length;
      if (serial > (pow(10, itemReferenceLength).toInt() - 1)) throw StateError('The UPC item-reference sequence is exhausted for this GS1 prefix length.');
      final body = prefix + serial.toString().padLeft(itemReferenceLength, '0');
      var sum = 0;
      for (var i = 0; i < body.length; i++) {
        final digit = int.parse(body[i]);
        sum += i.isEven ? digit * 3 : digit;
      }
      final check = (10 - (sum % 10)) % 10;
      return body + check.toString();
    });
  }

  Future<String> nextReleaseTrackIsrc() async {
    final preferences = await SharedPreferences.getInstance();
    final prefix = (preferences.getString(_isrcPrefixPreferenceKey) ?? '').toUpperCase();
    if (!(preferences.getBool(_isrcOfficialEnabledKey) ?? false) ||
        !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}$').hasMatch(prefix)) {
      throw StateError('Official ISRC is not enabled and configured in Catalog Controls.');
    }
    return (await _db).transaction((txn) async {
      final serial = await _nextCatalogNumber(txn, 'official_release_track_isrc');
      if (serial > 99999) throw StateError('The five-digit ISRC designation range is exhausted.');
      final year = (DateTime.now().year % 100).toString().padLeft(2, '0');
      return '$prefix$year${serial.toString().padLeft(5, '0')}';
    });
  }

  Future<Map<String, Object?>> releaseTrackHealthSummary() async {
    final rows = await (await _db).rawQuery('''
      SELECT COUNT(*) AS total,
             COALESCE(SUM(CASE WHEN isrc IS NULL OR TRIM(isrc) = '' THEN 1 ELSE 0 END), 0) AS missing_isrc
      FROM release_tracks
    ''');
    return rows.first;
  }

  Future<List<Map<String,Object?>>> artists() async =>
      (await _db).rawQuery('''
        SELECT a.*,
          (
            SELECT GROUP_CONCAT(role, ', ')
            FROM (
              SELECT role FROM artist_roles
              WHERE artist_id = a.id
              ORDER BY role COLLATE NOCASE
            )
          ) AS artist_roles
        FROM artists a
        ORDER BY a.display_name COLLATE NOCASE
      ''');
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
    'Arranger', 'Composer', 'Lyricist', 'Musician', 'Music Producer', 'Remixer',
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

  Future<void> setArtistRoles(String artistId, List<String> roles) async {
    if (artistId.trim().isEmpty) throw ArgumentError('Artist is required.');
    final selected = roles.map((role) => role.trim())
        .where(contributorRoleOptions.contains).toSet();
    final db = await _db;
    final now = _now();
    await db.transaction((txn) async {
      final artist = await txn.query('artists',
          columns: ['id'], where: 'id = ?', whereArgs: [artistId], limit: 1);
      if (artist.isEmpty) throw ArgumentError('Selected Artist does not exist.');
      await txn.delete('artist_roles', where: 'artist_id = ?', whereArgs: [artistId]);
      for (final role in selected) {
        await txn.insert('artist_roles', {
          'artist_id': artistId,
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
    final preferences = await SharedPreferences.getInstance();
    final officialUpcPrefix =
        (preferences.getString(_upcPrefixKey) ?? '').trim();
    final officialUpcEnabled =
        (preferences.getBool(_upcOfficialEnabledKey) ?? false) &&
        RegExp(r'^[0-9]{6,10}$').hasMatch(officialUpcPrefix);
    final db = await _db;
    final id = _id('releases');
    await db.transaction((txn) async {
      final now = _now();
      final number = await _nextCatalogNumber(txn, 'releases');
      var assignedUpc = code == null || code.isEmpty ? null : code;
      var assignedUpcSource =
          assignedUpc == null ? null : (upcSource ?? 'existing');
      if (assignedUpc == null && officialUpcEnabled) {
        final serial = await _nextCatalogNumber(txn, 'official_release_upc');
        final itemReferenceLength = 11 - officialUpcPrefix.length;
        if (serial > (pow(10, itemReferenceLength).toInt() - 1)) {
          throw StateError('The UPC item-reference sequence is exhausted for this GS1 prefix length.');
        }
        final body =
            officialUpcPrefix + serial.toString().padLeft(itemReferenceLength, '0');
        var sum = 0;
        for (var i = 0; i < body.length; i++) {
          final digit = int.parse(body[i]);
          sum += i.isEven ? digit * 3 : digit;
        }
        assignedUpc = body + ((10 - (sum % 10)) % 10).toString();
        assignedUpcSource = 'official';
      }
      var resolvedCompanyId = companyId;
      if (labelId != null && labelId.trim().isNotEmpty) {
        final labelRows = await txn.query('labels', columns: ['company_id'],
            where: 'id = ?', whereArgs: [labelId], limit: 1);
        if (labelRows.isEmpty) {
          throw ArgumentError('Selected Label was not found.');
        }
        resolvedCompanyId = labelRows.first['company_id']?.toString();
      }
      await txn.insert('releases', {
        'id': id,
        'release_number': number,
        'title': name,
        'release_type': type,
        'release_date': releaseDate,
        'upc': assignedUpc,
        'upc_source': assignedUpcSource,
        'label_id': labelId,
        'company_id': resolvedCompanyId,
        'distributor_id': distributorId,
        'main_artist_id':
            mainArtistId?.trim().isNotEmpty == true ? mainArtistId!.trim() : null,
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
    String? composerContributorId,
    String? lyricistContributorId,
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
        'composer_contributor_id': composerContributorId?.trim().isNotEmpty == true ? composerContributorId!.trim() : null,
        'lyricist_contributor_id': lyricistContributorId?.trim().isNotEmpty == true ? lyricistContributorId!.trim() : null,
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
    String? composerContributorId,
    String? lyricistContributorId,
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
        'composer_contributor_id': composerContributorId?.trim().isNotEmpty == true
            ? composerContributorId!.trim()
            : null,
        'lyricist_contributor_id': lyricistContributorId?.trim().isNotEmpty == true
            ? lyricistContributorId!.trim()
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
    final preferences = await SharedPreferences.getInstance();
    final isrcPrefix = (preferences.getString(_isrcPrefixPreferenceKey) ?? '').toUpperCase();
    final officialIsrcEnabled =
        (preferences.getBool(_isrcOfficialEnabledKey) ?? false) &&
        RegExp(r'^[A-Z]{2}[A-Z0-9]{3}$').hasMatch(isrcPrefix);
    await db.transaction((txn) async {
      final release = await txn.query('releases', columns: ['id', 'release_type'],
          where: 'id = ?', whereArgs: [releaseId], limit: 1);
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
        var isrcSource = code.isEmpty ? null : 'existing';
        if (code.isEmpty && officialIsrcEnabled) {
          final serial = await _nextCatalogNumber(txn, 'official_release_track_isrc');
          if (serial > 99999) throw StateError('The five-digit ISRC designation range is exhausted.');
          final year = (DateTime.now().year % 100).toString().padLeft(2, '0');
          code = '$isrcPrefix$year${serial.toString().padLeft(5, '0')}';
          isrcSource = 'official';
        }
        if (code.isNotEmpty &&
            !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}$').hasMatch(code)) {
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
          'isrc_source': isrcSource,
          'media_file_id': mediaId.isEmpty ? null : mediaId,
          'ai_generated': track['aiGenerated'] == true ? 1 : track['aiGenerated'] == false ? 0 : null,
          'artist_source': isCompilation && track['artistSource']?.toString() == 'other' ? 'other' : 'release',
          'artist_id': isCompilation && track['artistSource']?.toString() == 'other'
              ? (track['artistId']?.toString().trim().isNotEmpty == true ? track['artistId'].toString().trim() : null)
              : null,
          'composer_contributor_id': track['composerContributorId']?.toString().trim().isNotEmpty == true ? track['composerContributorId'].toString().trim() : null,
          'lyricist_contributor_id': track['lyricistContributorId']?.toString().trim().isNotEmpty == true ? track['lyricistContributorId'].toString().trim() : null,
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
      await txn.update('releases', {'updated_at': _now()},
          where: 'id = ?', whereArgs: [releaseId]);
    });
  }

  Future<List<Map<String, Object?>>> releasePlatforms(String releaseId) async =>
      (await _db).rawQuery('''
        SELECT p.id, p.name
        FROM release_platforms rp
        INNER JOIN catalog_platforms p ON p.id = rp.platform_id
        WHERE rp.release_id = ?
        ORDER BY p.name COLLATE NOCASE
      ''', [releaseId]);

  Future<String> createReleaseTakedownRequest({
    required String releaseId,
    required String reason,
    String? reasonDetails,
    required List<Map<String, Object?>> selectedPlatforms,
  }) async {
    final cleanReason = reason.trim();
    if (releaseId.trim().isEmpty || cleanReason.isEmpty) {
      throw ArgumentError('Release and takedown reason are required.');
    }
    final selected = <String, String>{};
    for (final platform in selectedPlatforms) {
      final id = platform['id']?.toString().trim() ?? '';
      final name = platform['name']?.toString().trim() ?? '';
      if (id.isNotEmpty && name.isNotEmpty) selected[id] = name;
    }
    if (selected.isEmpty) {
      throw ArgumentError('Select at least one Store / Platform.');
    }

    final db = await _db;
    final requestId = _id('release_takedown');
    final now = _now();
    await db.transaction((txn) async {
      final release = await txn.query('releases', columns: ['id'],
        where: 'id = ?', whereArgs: [releaseId], limit: 1);
      if (release.isEmpty) throw ArgumentError('Release was not found.');
      final active = await txn.query('release_takedown_requests',
        columns: ['id'],
        where: "release_id = ? AND status IN ('requested', 'in_progress')",
        whereArgs: [releaseId], limit: 1);
      if (active.isNotEmpty) {
        throw StateError('An active takedown request already exists for this release.');
      }
      for (final platformId in selected.keys) {
        final linked = await txn.query('release_platforms',
          columns: ['platform_id'],
          where: 'release_id = ? AND platform_id = ?',
          whereArgs: [releaseId, platformId], limit: 1);
        if (linked.isEmpty) {
          throw ArgumentError('A selected Store / Platform is not assigned to this release.');
        }
      }
      await txn.insert('release_takedown_requests', {
        'id': requestId,
        'release_id': releaseId,
        'reason': cleanReason,
        'reason_details': _nullableText(reasonDetails),
        'selected_platforms_json': jsonEncode(selected.entries
            .map((entry) => {'id': entry.key, 'name': entry.value}).toList()),
        'status': 'requested',
        'requested_at': now,
        'updated_at': now,
      });
    });
    return requestId;
  }

  Future<List<Map<String, Object?>>> releaseTakedownRequests(
    String releaseId,
  ) async {
    final rows = await (await _db).query(
      'release_takedown_requests',
      where: 'release_id = ?',
      whereArgs: [releaseId],
      orderBy: 'requested_at DESC',
    );
    return rows.map((row) {
      final result = Map<String, Object?>.from(row);
      final raw = row['selected_platforms_json']?.toString() ?? '[]';
      try {
        final decoded = jsonDecode(raw);
        result['selected_platforms'] = decoded is List
            ? decoded.whereType<Map>().map((item) =>
                Map<String, Object?>.from(item)).toList()
            : <Map<String, Object?>>[];
      } catch (_) {
        result['selected_platforms'] = <Map<String, Object?>>[];
      }
      return result;
    }).toList();
  }

  Future<void> updateReleaseTakedownStatus({
    required String requestId,
    required String status,
  }) async {
    const allowed = {'in_progress', 'completed', 'rejected'};
    if (!allowed.contains(status)) {
      throw ArgumentError('Invalid takedown request status.');
    }
    final db = await _db;
    final rows = await db.query('release_takedown_requests',
      columns: ['status'], where: 'id = ?', whereArgs: [requestId], limit: 1);
    if (rows.isEmpty) throw ArgumentError('Takedown request was not found.');
    final current = rows.first['status']?.toString();
    if (current != 'requested' && current != 'in_progress') {
      throw StateError('This takedown request is already closed.');
    }
    final now = _now();
    await db.update('release_takedown_requests', {
      'status': status,
      'updated_at': now,
      if (status == 'completed' || status == 'rejected') 'completed_at': now,
    }, where: 'id = ?', whereArgs: [requestId]);
  }

  Future<void> cancelReleaseTakedownRequest(String requestId) async {
    final changed = await (await _db).update('release_takedown_requests', {
      'status': 'cancelled',
      'updated_at': _now(),
    }, where: "id = ? AND status = 'requested'", whereArgs: [requestId]);
    if (changed == 0) {
      throw StateError('Only a pending takedown request can be cancelled.');
    }
  }

  Future<List<Map<String,Object?>>> releaseCatalog() async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count,
          (SELECT tr.status FROM release_takedown_requests tr
            WHERE tr.release_id = r.id
            ORDER BY tr.requested_at DESC LIMIT 1) AS takedown_status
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

  Future<void> deleteCatalogRecord(String kind, String id) async {
    if (id.trim().isEmpty) throw ArgumentError('Record ID is required.');
    final db = await _db;
    await db.transaction((txn) async {
      switch (kind) {
        case 'Artist':
          await txn.delete('artists', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Release':
          await txn.delete('release_tracks', where: 'release_id = ?', whereArgs: [id]);
          await txn.delete('releases', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Track':
          final track = await txn.query('release_tracks', columns: ['id'], where: 'id = ?', whereArgs: [id], limit: 1);
          if (track.isEmpty) throw ArgumentError('Release Track was not found.');
          await txn.delete('release_tracks', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Platform':
          await txn.delete('catalog_platforms', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Royalty':
          await txn.delete('royalty_records', where: 'id = ?', whereArgs: [id]);
          break;
        default:
          throw ArgumentError('Unsupported catalog record type.');
      }
    });
  }

  Future<void> bulkDeleteCatalogRecords(Map<String, List<String>> selections) async {
    final db = await _db;
    await db.transaction((txn) async {
      for (final entry in selections.entries) {
        final ids = entry.value.toSet().where((id) => id.trim().isNotEmpty).toList();
        if (ids.isEmpty) continue;
        final marks = List.filled(ids.length, '?').join(',');
        switch (entry.key) {
          case 'Artist':
            await txn.delete('artists', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Release':
            await txn.delete('release_tracks', where: 'release_id IN ($marks)', whereArgs: ids);
            await txn.delete('releases', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Platform':
            await txn.delete('catalog_platforms', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Royalty':
            await txn.delete('royalty_records', where: 'id IN ($marks)', whereArgs: ids);
            break;
          default:
            throw ArgumentError('Unsupported catalog record type: ${entry.key}');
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

  Future<List<Map<String, Object?>>> recentCatalogActivity({int limit = 12}) async =>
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
).hasMatch(prefix.toUpperCase())) {
          throw FormatException('Enter a valid five-character ISRC registrant prefix for every ISRC profile.');
        }
        if (serial < 1 || serial > 99999) {
          throw const FormatException('ISRC sequence must be between 1 and 99999.');
        }
      }
      normalized.add({
        'id': id,
        'prefix': kind == 'isrc' ? prefix.toUpperCase() : prefix,
        'nextSerial': serial,
        'enabled': item['enabled'] == true,
      });
    }
    final db = await _db;
    await db.transaction((txn) async {
      for (final profile in normalized) {
        final key = _profileSequenceKey(kind, profile['id'].toString());
        final rows = await txn.query('id_sequences', columns: ['next_value'],
          where: 'entity_type = ?', whereArgs: [key], limit: 1);
        final requested = profile['nextSerial'] as int;
        final current = rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt();
        if (requested < current) {
          throw FormatException('Sequence for this profile cannot be lower than its current value ($current).');
        }
        final values = <String, Object?>{'next_value': requested, 'updated_at': _now()};
        if (rows.isEmpty) {
          await txn.insert('id_sequences', {'entity_type': key, ...values});
        } else {
          await txn.update('id_sequences', values, where: 'entity_type = ?', whereArgs: [key]);
        }
      }
    });
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      kind == 'upc' ? _upcProfilesKey : _isrcProfilesKey,
      jsonEncode(normalized),
    );
  }

  Map<String, Object?>? _enabledIdentifierProfile(
    SharedPreferences preferences,
    String kind,
  ) {
    final raw = preferences.getString(kind == 'upc' ? _upcProfilesKey : _isrcProfilesKey);
    if (raw == null || raw.isEmpty) return null;
    final decoded = jsonDecode(raw);
    if (decoded is! List) return null;
    for (final item in decoded.whereType<Map>()) {
      if (item['enabled'] == true) return Map<String, Object?>.from(item);
    }
    return null;
  }

  Future<Map<String, Object>> releaseTrackIsrcSettings() async {
    final db = await _db;
    final rows = await db.query('id_sequences', columns: ['next_value'],
        where: 'entity_type = ?', whereArgs: ['official_release_track_isrc'], limit: 1);
    final preferences = await SharedPreferences.getInstance();
    return <String, Object>{
      'prefix': preferences.getString(_isrcPrefixPreferenceKey) ?? '',
      'officialEnabled': preferences.getBool(_isrcOfficialEnabledKey) ?? false,
      'nextSerial': rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt(),
    };
  }

  Future<void> saveReleaseTrackIsrcSettings({
    required String prefix,
    required int nextSerial,
    required bool officialEnabled,
  }) async {
    final normalizedPrefix = prefix.trim().toUpperCase();
    if (officialEnabled &&
        !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}$').hasMatch(normalizedPrefix)) {
      throw const FormatException('ISRC prefix must contain 2 letters followed by 3 letters or numbers.');
    }
    if (officialEnabled && (nextSerial < 1 || nextSerial > 99999)) {
      throw const FormatException('Next ISRC serial must be between 1 and 99999.');
    }
    if (officialEnabled) {
      final db = await _db;
      await db.transaction((txn) async {
        final rows = await txn.query('id_sequences', columns: ['next_value'],
            where: 'entity_type = ?', whereArgs: ['official_release_track_isrc'], limit: 1);
        final current = rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt();
        if (nextSerial < current) {
          throw FormatException('Next ISRC sequence cannot be lower than the current sequence ($current).');
        }
        final values = <String, Object?>{'next_value': nextSerial, 'updated_at': _now()};
        if (rows.isEmpty) {
          await txn.insert('id_sequences', {'entity_type': 'official_release_track_isrc', ...values});
        } else {
          await txn.update('id_sequences', values,
              where: 'entity_type = ?', whereArgs: ['official_release_track_isrc']);
        }
      });
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_isrcPrefixPreferenceKey, normalizedPrefix);
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_isrcOfficialEnabledKey, officialEnabled);
  }

  Future<Map<String, Object>> upcGenerationSettings() async {
    final rows = await (await _db).query('id_sequences',
        columns: ['next_value'], where: 'entity_type = ?',
        whereArgs: ['official_release_upc'], limit: 1);
    final preferences = await SharedPreferences.getInstance();
    return <String, Object>{
      'prefix': preferences.getString(_upcPrefixKey) ?? '',
      'officialEnabled': preferences.getBool(_upcOfficialEnabledKey) ?? false,
      'nextSerial': rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt(),
    };
  }

  Future<void> saveUpcGenerationSettings({
    required String prefix,
    required int nextSerial,
    required bool officialEnabled,
  }) async {
    final normalizedPrefix = prefix.trim();
    if (officialEnabled && !RegExp(r'^[0-9]{6,10}$').hasMatch(normalizedPrefix)) {
      throw const FormatException('GS1 company prefix must contain 6 to 10 digits.');
    }
    if (officialEnabled && (nextSerial < 1 || nextSerial > (pow(10, 11 - normalizedPrefix.length).toInt() - 1))) {
      throw const FormatException('UPC item sequence is outside the available range for this GS1 prefix.');
    }
    if (officialEnabled) {
      final db = await _db;
      await db.transaction((txn) async {
        final rows = await txn.query('id_sequences', columns: ['next_value'],
            where: 'entity_type = ?', whereArgs: ['official_release_upc'], limit: 1);
        final current = rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt();
        if (nextSerial < current) {
          throw FormatException('Next UPC sequence cannot be lower than the current sequence ($current).');
        }
        final values = <String, Object?>{'next_value': nextSerial, 'updated_at': _now()};
        if (rows.isEmpty) {
          await txn.insert('id_sequences', {'entity_type': 'official_release_upc', ...values});
        } else {
          await txn.update('id_sequences', values,
              where: 'entity_type = ?', whereArgs: ['official_release_upc']);
        }
      });
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_upcPrefixKey, normalizedPrefix);
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_upcOfficialEnabledKey, officialEnabled);
  }

  Future<String> nextReleaseUpc() async {
    final preferences = await SharedPreferences.getInstance();
    final prefix = (preferences.getString(_upcPrefixKey) ?? '').trim();
    if (!(preferences.getBool(_upcOfficialEnabledKey) ?? false) ||
        !RegExp(r'^[0-9]{6,10}$').hasMatch(prefix)) {
      throw StateError('Official UPC is not enabled and configured in Catalog Controls.');
    }
    return (await _db).transaction((txn) async {
      final serial = await _nextCatalogNumber(txn, 'official_release_upc');
      final itemReferenceLength = 11 - prefix.length;
      if (serial > (pow(10, itemReferenceLength).toInt() - 1)) throw StateError('The UPC item-reference sequence is exhausted for this GS1 prefix length.');
      final body = prefix + serial.toString().padLeft(itemReferenceLength, '0');
      var sum = 0;
      for (var i = 0; i < body.length; i++) {
        final digit = int.parse(body[i]);
        sum += i.isEven ? digit * 3 : digit;
      }
      final check = (10 - (sum % 10)) % 10;
      return body + check.toString();
    });
  }

  Future<String> nextReleaseTrackIsrc() async {
    final preferences = await SharedPreferences.getInstance();
    final prefix = (preferences.getString(_isrcPrefixPreferenceKey) ?? '').toUpperCase();
    if (!(preferences.getBool(_isrcOfficialEnabledKey) ?? false) ||
        !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}$').hasMatch(prefix)) {
      throw StateError('Official ISRC is not enabled and configured in Catalog Controls.');
    }
    return (await _db).transaction((txn) async {
      final serial = await _nextCatalogNumber(txn, 'official_release_track_isrc');
      if (serial > 99999) throw StateError('The five-digit ISRC designation range is exhausted.');
      final year = (DateTime.now().year % 100).toString().padLeft(2, '0');
      return '$prefix$year${serial.toString().padLeft(5, '0')}';
    });
  }

  Future<Map<String, Object?>> releaseTrackHealthSummary() async {
    final rows = await (await _db).rawQuery('''
      SELECT COUNT(*) AS total,
             COALESCE(SUM(CASE WHEN isrc IS NULL OR TRIM(isrc) = '' THEN 1 ELSE 0 END), 0) AS missing_isrc
      FROM release_tracks
    ''');
    return rows.first;
  }

  Future<List<Map<String,Object?>>> artists() async =>
      (await _db).rawQuery('''
        SELECT a.*,
          (
            SELECT GROUP_CONCAT(role, ', ')
            FROM (
              SELECT role FROM artist_roles
              WHERE artist_id = a.id
              ORDER BY role COLLATE NOCASE
            )
          ) AS artist_roles
        FROM artists a
        ORDER BY a.display_name COLLATE NOCASE
      ''');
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
    'Arranger', 'Composer', 'Lyricist', 'Musician', 'Music Producer', 'Remixer',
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

  Future<void> setArtistRoles(String artistId, List<String> roles) async {
    if (artistId.trim().isEmpty) throw ArgumentError('Artist is required.');
    final selected = roles.map((role) => role.trim())
        .where(contributorRoleOptions.contains).toSet();
    final db = await _db;
    final now = _now();
    await db.transaction((txn) async {
      final artist = await txn.query('artists',
          columns: ['id'], where: 'id = ?', whereArgs: [artistId], limit: 1);
      if (artist.isEmpty) throw ArgumentError('Selected Artist does not exist.');
      await txn.delete('artist_roles', where: 'artist_id = ?', whereArgs: [artistId]);
      for (final role in selected) {
        await txn.insert('artist_roles', {
          'artist_id': artistId,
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
    final preferences = await SharedPreferences.getInstance();
    final officialUpcPrefix =
        (preferences.getString(_upcPrefixKey) ?? '').trim();
    final officialUpcEnabled =
        (preferences.getBool(_upcOfficialEnabledKey) ?? false) &&
        RegExp(r'^[0-9]{6,10}$').hasMatch(officialUpcPrefix);
    final db = await _db;
    final id = _id('releases');
    await db.transaction((txn) async {
      final now = _now();
      final number = await _nextCatalogNumber(txn, 'releases');
      var assignedUpc = code == null || code.isEmpty ? null : code;
      var assignedUpcSource =
          assignedUpc == null ? null : (upcSource ?? 'existing');
      if (assignedUpc == null && officialUpcEnabled) {
        final serial = await _nextCatalogNumber(txn, 'official_release_upc');
        final itemReferenceLength = 11 - officialUpcPrefix.length;
        if (serial > (pow(10, itemReferenceLength).toInt() - 1)) {
          throw StateError('The UPC item-reference sequence is exhausted for this GS1 prefix length.');
        }
        final body =
            officialUpcPrefix + serial.toString().padLeft(itemReferenceLength, '0');
        var sum = 0;
        for (var i = 0; i < body.length; i++) {
          final digit = int.parse(body[i]);
          sum += i.isEven ? digit * 3 : digit;
        }
        assignedUpc = body + ((10 - (sum % 10)) % 10).toString();
        assignedUpcSource = 'official';
      }
      var resolvedCompanyId = companyId;
      if (labelId != null && labelId.trim().isNotEmpty) {
        final labelRows = await txn.query('labels', columns: ['company_id'],
            where: 'id = ?', whereArgs: [labelId], limit: 1);
        if (labelRows.isEmpty) {
          throw ArgumentError('Selected Label was not found.');
        }
        resolvedCompanyId = labelRows.first['company_id']?.toString();
      }
      await txn.insert('releases', {
        'id': id,
        'release_number': number,
        'title': name,
        'release_type': type,
        'release_date': releaseDate,
        'upc': assignedUpc,
        'upc_source': assignedUpcSource,
        'label_id': labelId,
        'company_id': resolvedCompanyId,
        'distributor_id': distributorId,
        'main_artist_id':
            mainArtistId?.trim().isNotEmpty == true ? mainArtistId!.trim() : null,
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
    String? composerContributorId,
    String? lyricistContributorId,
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
        'composer_contributor_id': composerContributorId?.trim().isNotEmpty == true ? composerContributorId!.trim() : null,
        'lyricist_contributor_id': lyricistContributorId?.trim().isNotEmpty == true ? lyricistContributorId!.trim() : null,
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
    String? composerContributorId,
    String? lyricistContributorId,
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
        'composer_contributor_id': composerContributorId?.trim().isNotEmpty == true
            ? composerContributorId!.trim()
            : null,
        'lyricist_contributor_id': lyricistContributorId?.trim().isNotEmpty == true
            ? lyricistContributorId!.trim()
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
    final preferences = await SharedPreferences.getInstance();
    final isrcPrefix = (preferences.getString(_isrcPrefixPreferenceKey) ?? '').toUpperCase();
    final officialIsrcEnabled =
        (preferences.getBool(_isrcOfficialEnabledKey) ?? false) &&
        RegExp(r'^[A-Z]{2}[A-Z0-9]{3}$').hasMatch(isrcPrefix);
    await db.transaction((txn) async {
      final release = await txn.query('releases', columns: ['id', 'release_type'],
          where: 'id = ?', whereArgs: [releaseId], limit: 1);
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
        var isrcSource = code.isEmpty ? null : 'existing';
        if (code.isEmpty && officialIsrcEnabled) {
          final serial = await _nextCatalogNumber(txn, 'official_release_track_isrc');
          if (serial > 99999) throw StateError('The five-digit ISRC designation range is exhausted.');
          final year = (DateTime.now().year % 100).toString().padLeft(2, '0');
          code = '$isrcPrefix$year${serial.toString().padLeft(5, '0')}';
          isrcSource = 'official';
        }
        if (code.isNotEmpty &&
            !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}$').hasMatch(code)) {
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
          'isrc_source': isrcSource,
          'media_file_id': mediaId.isEmpty ? null : mediaId,
          'ai_generated': track['aiGenerated'] == true ? 1 : track['aiGenerated'] == false ? 0 : null,
          'artist_source': isCompilation && track['artistSource']?.toString() == 'other' ? 'other' : 'release',
          'artist_id': isCompilation && track['artistSource']?.toString() == 'other'
              ? (track['artistId']?.toString().trim().isNotEmpty == true ? track['artistId'].toString().trim() : null)
              : null,
          'composer_contributor_id': track['composerContributorId']?.toString().trim().isNotEmpty == true ? track['composerContributorId'].toString().trim() : null,
          'lyricist_contributor_id': track['lyricistContributorId']?.toString().trim().isNotEmpty == true ? track['lyricistContributorId'].toString().trim() : null,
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
      await txn.update('releases', {'updated_at': _now()},
          where: 'id = ?', whereArgs: [releaseId]);
    });
  }

  Future<List<Map<String, Object?>>> releasePlatforms(String releaseId) async =>
      (await _db).rawQuery('''
        SELECT p.id, p.name
        FROM release_platforms rp
        INNER JOIN catalog_platforms p ON p.id = rp.platform_id
        WHERE rp.release_id = ?
        ORDER BY p.name COLLATE NOCASE
      ''', [releaseId]);

  Future<String> createReleaseTakedownRequest({
    required String releaseId,
    required String reason,
    String? reasonDetails,
    required List<Map<String, Object?>> selectedPlatforms,
  }) async {
    final cleanReason = reason.trim();
    if (releaseId.trim().isEmpty || cleanReason.isEmpty) {
      throw ArgumentError('Release and takedown reason are required.');
    }
    final selected = <String, String>{};
    for (final platform in selectedPlatforms) {
      final id = platform['id']?.toString().trim() ?? '';
      final name = platform['name']?.toString().trim() ?? '';
      if (id.isNotEmpty && name.isNotEmpty) selected[id] = name;
    }
    if (selected.isEmpty) {
      throw ArgumentError('Select at least one Store / Platform.');
    }

    final db = await _db;
    final requestId = _id('release_takedown');
    final now = _now();
    await db.transaction((txn) async {
      final release = await txn.query('releases', columns: ['id'],
        where: 'id = ?', whereArgs: [releaseId], limit: 1);
      if (release.isEmpty) throw ArgumentError('Release was not found.');
      final active = await txn.query('release_takedown_requests',
        columns: ['id'],
        where: "release_id = ? AND status IN ('requested', 'in_progress')",
        whereArgs: [releaseId], limit: 1);
      if (active.isNotEmpty) {
        throw StateError('An active takedown request already exists for this release.');
      }
      for (final platformId in selected.keys) {
        final linked = await txn.query('release_platforms',
          columns: ['platform_id'],
          where: 'release_id = ? AND platform_id = ?',
          whereArgs: [releaseId, platformId], limit: 1);
        if (linked.isEmpty) {
          throw ArgumentError('A selected Store / Platform is not assigned to this release.');
        }
      }
      await txn.insert('release_takedown_requests', {
        'id': requestId,
        'release_id': releaseId,
        'reason': cleanReason,
        'reason_details': _nullableText(reasonDetails),
        'selected_platforms_json': jsonEncode(selected.entries
            .map((entry) => {'id': entry.key, 'name': entry.value}).toList()),
        'status': 'requested',
        'requested_at': now,
        'updated_at': now,
      });
    });
    return requestId;
  }

  Future<List<Map<String, Object?>>> releaseTakedownRequests(
    String releaseId,
  ) async {
    final rows = await (await _db).query(
      'release_takedown_requests',
      where: 'release_id = ?',
      whereArgs: [releaseId],
      orderBy: 'requested_at DESC',
    );
    return rows.map((row) {
      final result = Map<String, Object?>.from(row);
      final raw = row['selected_platforms_json']?.toString() ?? '[]';
      try {
        final decoded = jsonDecode(raw);
        result['selected_platforms'] = decoded is List
            ? decoded.whereType<Map>().map((item) =>
                Map<String, Object?>.from(item)).toList()
            : <Map<String, Object?>>[];
      } catch (_) {
        result['selected_platforms'] = <Map<String, Object?>>[];
      }
      return result;
    }).toList();
  }

  Future<void> updateReleaseTakedownStatus({
    required String requestId,
    required String status,
  }) async {
    const allowed = {'in_progress', 'completed', 'rejected'};
    if (!allowed.contains(status)) {
      throw ArgumentError('Invalid takedown request status.');
    }
    final db = await _db;
    final rows = await db.query('release_takedown_requests',
      columns: ['status'], where: 'id = ?', whereArgs: [requestId], limit: 1);
    if (rows.isEmpty) throw ArgumentError('Takedown request was not found.');
    final current = rows.first['status']?.toString();
    if (current != 'requested' && current != 'in_progress') {
      throw StateError('This takedown request is already closed.');
    }
    final now = _now();
    await db.update('release_takedown_requests', {
      'status': status,
      'updated_at': now,
      if (status == 'completed' || status == 'rejected') 'completed_at': now,
    }, where: 'id = ?', whereArgs: [requestId]);
  }

  Future<void> cancelReleaseTakedownRequest(String requestId) async {
    final changed = await (await _db).update('release_takedown_requests', {
      'status': 'cancelled',
      'updated_at': _now(),
    }, where: "id = ? AND status = 'requested'", whereArgs: [requestId]);
    if (changed == 0) {
      throw StateError('Only a pending takedown request can be cancelled.');
    }
  }

  Future<List<Map<String,Object?>>> releaseCatalog() async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count,
          (SELECT tr.status FROM release_takedown_requests tr
            WHERE tr.release_id = r.id
            ORDER BY tr.requested_at DESC LIMIT 1) AS takedown_status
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

  Future<void> deleteCatalogRecord(String kind, String id) async {
    if (id.trim().isEmpty) throw ArgumentError('Record ID is required.');
    final db = await _db;
    await db.transaction((txn) async {
      switch (kind) {
        case 'Artist':
          await txn.delete('artists', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Release':
          await txn.delete('release_tracks', where: 'release_id = ?', whereArgs: [id]);
          await txn.delete('releases', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Track':
          final track = await txn.query('release_tracks', columns: ['id'], where: 'id = ?', whereArgs: [id], limit: 1);
          if (track.isEmpty) throw ArgumentError('Release Track was not found.');
          await txn.delete('release_tracks', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Platform':
          await txn.delete('catalog_platforms', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Royalty':
          await txn.delete('royalty_records', where: 'id = ?', whereArgs: [id]);
          break;
        default:
          throw ArgumentError('Unsupported catalog record type.');
      }
    });
  }

  Future<void> bulkDeleteCatalogRecords(Map<String, List<String>> selections) async {
    final db = await _db;
    await db.transaction((txn) async {
      for (final entry in selections.entries) {
        final ids = entry.value.toSet().where((id) => id.trim().isNotEmpty).toList();
        if (ids.isEmpty) continue;
        final marks = List.filled(ids.length, '?').join(',');
        switch (entry.key) {
          case 'Artist':
            await txn.delete('artists', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Release':
            await txn.delete('release_tracks', where: 'release_id IN ($marks)', whereArgs: ids);
            await txn.delete('releases', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Platform':
            await txn.delete('catalog_platforms', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Royalty':
            await txn.delete('royalty_records', where: 'id IN ($marks)', whereArgs: ids);
            break;
          default:
            throw ArgumentError('Unsupported catalog record type: ${entry.key}');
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

  Future<List<Map<String, Object?>>> recentCatalogActivity({int limit = 12}) async =>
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
).hasMatch(officialUpcPrefix);
    final db = await _db;
    final id = _id('releases');
    await db.transaction((txn) async {
      final now = _now();
      final number = await _nextCatalogNumber(txn, 'releases');
      var assignedUpc = code == null || code.isEmpty ? null : code;
      var assignedUpcSource =
          assignedUpc == null ? null : (upcSource ?? 'existing');
      if (assignedUpc == null && officialUpcEnabled) {
        final serial = await _nextCatalogNumber(txn, 'official_release_upc');
        final itemReferenceLength = 11 - officialUpcPrefix.length;
        if (serial > (pow(10, itemReferenceLength).toInt() - 1)) {
          throw StateError('The UPC item-reference sequence is exhausted for this GS1 prefix length.');
        }
        final body =
            officialUpcPrefix + serial.toString().padLeft(itemReferenceLength, '0');
        var sum = 0;
        for (var i = 0; i < body.length; i++) {
          final digit = int.parse(body[i]);
          sum += i.isEven ? digit * 3 : digit;
        }
        assignedUpc = body + ((10 - (sum % 10)) % 10).toString();
        assignedUpcSource = 'official';
      }
      var resolvedCompanyId = companyId;
      if (labelId != null && labelId.trim().isNotEmpty) {
        final labelRows = await txn.query('labels', columns: ['company_id'],
            where: 'id = ?', whereArgs: [labelId], limit: 1);
        if (labelRows.isEmpty) {
          throw ArgumentError('Selected Label was not found.');
        }
        resolvedCompanyId = labelRows.first['company_id']?.toString();
      }
      await txn.insert('releases', {
        'id': id,
        'release_number': number,
        'title': name,
        'release_type': type,
        'release_date': releaseDate,
        'upc': assignedUpc,
        'upc_source': assignedUpcSource,
        'label_id': labelId,
        'company_id': resolvedCompanyId,
        'distributor_id': distributorId,
        'main_artist_id':
            mainArtistId?.trim().isNotEmpty == true ? mainArtistId!.trim() : null,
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
    String? composerContributorId,
    String? lyricistContributorId,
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
        'composer_contributor_id': composerContributorId?.trim().isNotEmpty == true ? composerContributorId!.trim() : null,
        'lyricist_contributor_id': lyricistContributorId?.trim().isNotEmpty == true ? lyricistContributorId!.trim() : null,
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
    String? composerContributorId,
    String? lyricistContributorId,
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
        'composer_contributor_id': composerContributorId?.trim().isNotEmpty == true
            ? composerContributorId!.trim()
            : null,
        'lyricist_contributor_id': lyricistContributorId?.trim().isNotEmpty == true
            ? lyricistContributorId!.trim()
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
    final preferences = await SharedPreferences.getInstance();
    final isrcPrefix = (preferences.getString(_isrcPrefixPreferenceKey) ?? '').toUpperCase();
    final officialIsrcEnabled =
        (preferences.getBool(_isrcOfficialEnabledKey) ?? false) &&
        RegExp(r'^[A-Z]{2}[A-Z0-9]{3}$').hasMatch(isrcPrefix);
    await db.transaction((txn) async {
      final release = await txn.query('releases', columns: ['id', 'release_type'],
          where: 'id = ?', whereArgs: [releaseId], limit: 1);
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
        var isrcSource = code.isEmpty ? null : 'existing';
        if (code.isEmpty && officialIsrcEnabled) {
          final serial = await _nextCatalogNumber(txn, 'official_release_track_isrc');
          if (serial > 99999) throw StateError('The five-digit ISRC designation range is exhausted.');
          final year = (DateTime.now().year % 100).toString().padLeft(2, '0');
          code = '$isrcPrefix$year${serial.toString().padLeft(5, '0')}';
          isrcSource = 'official';
        }
        if (code.isNotEmpty &&
            !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}$').hasMatch(code)) {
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
          'isrc_source': isrcSource,
          'media_file_id': mediaId.isEmpty ? null : mediaId,
          'ai_generated': track['aiGenerated'] == true ? 1 : track['aiGenerated'] == false ? 0 : null,
          'artist_source': isCompilation && track['artistSource']?.toString() == 'other' ? 'other' : 'release',
          'artist_id': isCompilation && track['artistSource']?.toString() == 'other'
              ? (track['artistId']?.toString().trim().isNotEmpty == true ? track['artistId'].toString().trim() : null)
              : null,
          'composer_contributor_id': track['composerContributorId']?.toString().trim().isNotEmpty == true ? track['composerContributorId'].toString().trim() : null,
          'lyricist_contributor_id': track['lyricistContributorId']?.toString().trim().isNotEmpty == true ? track['lyricistContributorId'].toString().trim() : null,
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
      await txn.update('releases', {'updated_at': _now()},
          where: 'id = ?', whereArgs: [releaseId]);
    });
  }

  Future<List<Map<String, Object?>>> releasePlatforms(String releaseId) async =>
      (await _db).rawQuery('''
        SELECT p.id, p.name
        FROM release_platforms rp
        INNER JOIN catalog_platforms p ON p.id = rp.platform_id
        WHERE rp.release_id = ?
        ORDER BY p.name COLLATE NOCASE
      ''', [releaseId]);

  Future<String> createReleaseTakedownRequest({
    required String releaseId,
    required String reason,
    String? reasonDetails,
    required List<Map<String, Object?>> selectedPlatforms,
  }) async {
    final cleanReason = reason.trim();
    if (releaseId.trim().isEmpty || cleanReason.isEmpty) {
      throw ArgumentError('Release and takedown reason are required.');
    }
    final selected = <String, String>{};
    for (final platform in selectedPlatforms) {
      final id = platform['id']?.toString().trim() ?? '';
      final name = platform['name']?.toString().trim() ?? '';
      if (id.isNotEmpty && name.isNotEmpty) selected[id] = name;
    }
    if (selected.isEmpty) {
      throw ArgumentError('Select at least one Store / Platform.');
    }

    final db = await _db;
    final requestId = _id('release_takedown');
    final now = _now();
    await db.transaction((txn) async {
      final release = await txn.query('releases', columns: ['id'],
        where: 'id = ?', whereArgs: [releaseId], limit: 1);
      if (release.isEmpty) throw ArgumentError('Release was not found.');
      final active = await txn.query('release_takedown_requests',
        columns: ['id'],
        where: "release_id = ? AND status IN ('requested', 'in_progress')",
        whereArgs: [releaseId], limit: 1);
      if (active.isNotEmpty) {
        throw StateError('An active takedown request already exists for this release.');
      }
      for (final platformId in selected.keys) {
        final linked = await txn.query('release_platforms',
          columns: ['platform_id'],
          where: 'release_id = ? AND platform_id = ?',
          whereArgs: [releaseId, platformId], limit: 1);
        if (linked.isEmpty) {
          throw ArgumentError('A selected Store / Platform is not assigned to this release.');
        }
      }
      await txn.insert('release_takedown_requests', {
        'id': requestId,
        'release_id': releaseId,
        'reason': cleanReason,
        'reason_details': _nullableText(reasonDetails),
        'selected_platforms_json': jsonEncode(selected.entries
            .map((entry) => {'id': entry.key, 'name': entry.value}).toList()),
        'status': 'requested',
        'requested_at': now,
        'updated_at': now,
      });
    });
    return requestId;
  }

  Future<List<Map<String, Object?>>> releaseTakedownRequests(
    String releaseId,
  ) async {
    final rows = await (await _db).query(
      'release_takedown_requests',
      where: 'release_id = ?',
      whereArgs: [releaseId],
      orderBy: 'requested_at DESC',
    );
    return rows.map((row) {
      final result = Map<String, Object?>.from(row);
      final raw = row['selected_platforms_json']?.toString() ?? '[]';
      try {
        final decoded = jsonDecode(raw);
        result['selected_platforms'] = decoded is List
            ? decoded.whereType<Map>().map((item) =>
                Map<String, Object?>.from(item)).toList()
            : <Map<String, Object?>>[];
      } catch (_) {
        result['selected_platforms'] = <Map<String, Object?>>[];
      }
      return result;
    }).toList();
  }

  Future<void> updateReleaseTakedownStatus({
    required String requestId,
    required String status,
  }) async {
    const allowed = {'in_progress', 'completed', 'rejected'};
    if (!allowed.contains(status)) {
      throw ArgumentError('Invalid takedown request status.');
    }
    final db = await _db;
    final rows = await db.query('release_takedown_requests',
      columns: ['status'], where: 'id = ?', whereArgs: [requestId], limit: 1);
    if (rows.isEmpty) throw ArgumentError('Takedown request was not found.');
    final current = rows.first['status']?.toString();
    if (current != 'requested' && current != 'in_progress') {
      throw StateError('This takedown request is already closed.');
    }
    final now = _now();
    await db.update('release_takedown_requests', {
      'status': status,
      'updated_at': now,
      if (status == 'completed' || status == 'rejected') 'completed_at': now,
    }, where: 'id = ?', whereArgs: [requestId]);
  }

  Future<void> cancelReleaseTakedownRequest(String requestId) async {
    final changed = await (await _db).update('release_takedown_requests', {
      'status': 'cancelled',
      'updated_at': _now(),
    }, where: "id = ? AND status = 'requested'", whereArgs: [requestId]);
    if (changed == 0) {
      throw StateError('Only a pending takedown request can be cancelled.');
    }
  }

  Future<List<Map<String,Object?>>> releaseCatalog() async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count,
          (SELECT tr.status FROM release_takedown_requests tr
            WHERE tr.release_id = r.id
            ORDER BY tr.requested_at DESC LIMIT 1) AS takedown_status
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

  Future<void> deleteCatalogRecord(String kind, String id) async {
    if (id.trim().isEmpty) throw ArgumentError('Record ID is required.');
    final db = await _db;
    await db.transaction((txn) async {
      switch (kind) {
        case 'Artist':
          await txn.delete('artists', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Release':
          await txn.delete('release_tracks', where: 'release_id = ?', whereArgs: [id]);
          await txn.delete('releases', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Track':
          final track = await txn.query('release_tracks', columns: ['id'], where: 'id = ?', whereArgs: [id], limit: 1);
          if (track.isEmpty) throw ArgumentError('Release Track was not found.');
          await txn.delete('release_tracks', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Platform':
          await txn.delete('catalog_platforms', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Royalty':
          await txn.delete('royalty_records', where: 'id = ?', whereArgs: [id]);
          break;
        default:
          throw ArgumentError('Unsupported catalog record type.');
      }
    });
  }

  Future<void> bulkDeleteCatalogRecords(Map<String, List<String>> selections) async {
    final db = await _db;
    await db.transaction((txn) async {
      for (final entry in selections.entries) {
        final ids = entry.value.toSet().where((id) => id.trim().isNotEmpty).toList();
        if (ids.isEmpty) continue;
        final marks = List.filled(ids.length, '?').join(',');
        switch (entry.key) {
          case 'Artist':
            await txn.delete('artists', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Release':
            await txn.delete('release_tracks', where: 'release_id IN ($marks)', whereArgs: ids);
            await txn.delete('releases', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Platform':
            await txn.delete('catalog_platforms', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Royalty':
            await txn.delete('royalty_records', where: 'id IN ($marks)', whereArgs: ids);
            break;
          default:
            throw ArgumentError('Unsupported catalog record type: ${entry.key}');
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

  Future<List<Map<String, Object?>>> recentCatalogActivity({int limit = 12}) async =>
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
).hasMatch(prefix)) {
          throw FormatException('Enter a valid 6–10 digit GS1 prefix for every UPC profile.');
        }
        if (serial < 1 || serial > (pow(10, 11 - prefix.length).toInt() - 1)) {
          throw const FormatException('A UPC sequence is outside the range allowed by its GS1 prefix.');
        }
      } else {
        if (!RegExp(r'^[A-Z]{2}[A-Z0-9]{3}
  Future<Map<String, Object>> releaseTrackIsrcSettings() async {
    final db = await _db;
    final rows = await db.query('id_sequences', columns: ['next_value'],
        where: 'entity_type = ?', whereArgs: ['official_release_track_isrc'], limit: 1);
    final preferences = await SharedPreferences.getInstance();
    return <String, Object>{
      'prefix': preferences.getString(_isrcPrefixPreferenceKey) ?? '',
      'officialEnabled': preferences.getBool(_isrcOfficialEnabledKey) ?? false,
      'nextSerial': rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt(),
    };
  }

  Future<void> saveReleaseTrackIsrcSettings({
    required String prefix,
    required int nextSerial,
    required bool officialEnabled,
  }) async {
    final normalizedPrefix = prefix.trim().toUpperCase();
    if (officialEnabled &&
        !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}$').hasMatch(normalizedPrefix)) {
      throw const FormatException('ISRC prefix must contain 2 letters followed by 3 letters or numbers.');
    }
    if (officialEnabled && (nextSerial < 1 || nextSerial > 99999)) {
      throw const FormatException('Next ISRC serial must be between 1 and 99999.');
    }
    if (officialEnabled) {
      final db = await _db;
      await db.transaction((txn) async {
        final rows = await txn.query('id_sequences', columns: ['next_value'],
            where: 'entity_type = ?', whereArgs: ['official_release_track_isrc'], limit: 1);
        final current = rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt();
        if (nextSerial < current) {
          throw FormatException('Next ISRC sequence cannot be lower than the current sequence ($current).');
        }
        final values = <String, Object?>{'next_value': nextSerial, 'updated_at': _now()};
        if (rows.isEmpty) {
          await txn.insert('id_sequences', {'entity_type': 'official_release_track_isrc', ...values});
        } else {
          await txn.update('id_sequences', values,
              where: 'entity_type = ?', whereArgs: ['official_release_track_isrc']);
        }
      });
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_isrcPrefixPreferenceKey, normalizedPrefix);
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_isrcOfficialEnabledKey, officialEnabled);
  }

  Future<Map<String, Object>> upcGenerationSettings() async {
    final rows = await (await _db).query('id_sequences',
        columns: ['next_value'], where: 'entity_type = ?',
        whereArgs: ['official_release_upc'], limit: 1);
    final preferences = await SharedPreferences.getInstance();
    return <String, Object>{
      'prefix': preferences.getString(_upcPrefixKey) ?? '',
      'officialEnabled': preferences.getBool(_upcOfficialEnabledKey) ?? false,
      'nextSerial': rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt(),
    };
  }

  Future<void> saveUpcGenerationSettings({
    required String prefix,
    required int nextSerial,
    required bool officialEnabled,
  }) async {
    final normalizedPrefix = prefix.trim();
    if (officialEnabled && !RegExp(r'^[0-9]{6,10}$').hasMatch(normalizedPrefix)) {
      throw const FormatException('GS1 company prefix must contain 6 to 10 digits.');
    }
    if (officialEnabled && (nextSerial < 1 || nextSerial > (pow(10, 11 - normalizedPrefix.length).toInt() - 1))) {
      throw const FormatException('UPC item sequence is outside the available range for this GS1 prefix.');
    }
    if (officialEnabled) {
      final db = await _db;
      await db.transaction((txn) async {
        final rows = await txn.query('id_sequences', columns: ['next_value'],
            where: 'entity_type = ?', whereArgs: ['official_release_upc'], limit: 1);
        final current = rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt();
        if (nextSerial < current) {
          throw FormatException('Next UPC sequence cannot be lower than the current sequence ($current).');
        }
        final values = <String, Object?>{'next_value': nextSerial, 'updated_at': _now()};
        if (rows.isEmpty) {
          await txn.insert('id_sequences', {'entity_type': 'official_release_upc', ...values});
        } else {
          await txn.update('id_sequences', values,
              where: 'entity_type = ?', whereArgs: ['official_release_upc']);
        }
      });
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_upcPrefixKey, normalizedPrefix);
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_upcOfficialEnabledKey, officialEnabled);
  }

  Future<String> nextReleaseUpc() async {
    final preferences = await SharedPreferences.getInstance();
    final prefix = (preferences.getString(_upcPrefixKey) ?? '').trim();
    if (!(preferences.getBool(_upcOfficialEnabledKey) ?? false) ||
        !RegExp(r'^[0-9]{6,10}$').hasMatch(prefix)) {
      throw StateError('Official UPC is not enabled and configured in Catalog Controls.');
    }
    return (await _db).transaction((txn) async {
      final serial = await _nextCatalogNumber(txn, 'official_release_upc');
      final itemReferenceLength = 11 - prefix.length;
      if (serial > (pow(10, itemReferenceLength).toInt() - 1)) throw StateError('The UPC item-reference sequence is exhausted for this GS1 prefix length.');
      final body = prefix + serial.toString().padLeft(itemReferenceLength, '0');
      var sum = 0;
      for (var i = 0; i < body.length; i++) {
        final digit = int.parse(body[i]);
        sum += i.isEven ? digit * 3 : digit;
      }
      final check = (10 - (sum % 10)) % 10;
      return body + check.toString();
    });
  }

  Future<String> nextReleaseTrackIsrc() async {
    final preferences = await SharedPreferences.getInstance();
    final prefix = (preferences.getString(_isrcPrefixPreferenceKey) ?? '').toUpperCase();
    if (!(preferences.getBool(_isrcOfficialEnabledKey) ?? false) ||
        !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}$').hasMatch(prefix)) {
      throw StateError('Official ISRC is not enabled and configured in Catalog Controls.');
    }
    return (await _db).transaction((txn) async {
      final serial = await _nextCatalogNumber(txn, 'official_release_track_isrc');
      if (serial > 99999) throw StateError('The five-digit ISRC designation range is exhausted.');
      final year = (DateTime.now().year % 100).toString().padLeft(2, '0');
      return '$prefix$year${serial.toString().padLeft(5, '0')}';
    });
  }

  Future<Map<String, Object?>> releaseTrackHealthSummary() async {
    final rows = await (await _db).rawQuery('''
      SELECT COUNT(*) AS total,
             COALESCE(SUM(CASE WHEN isrc IS NULL OR TRIM(isrc) = '' THEN 1 ELSE 0 END), 0) AS missing_isrc
      FROM release_tracks
    ''');
    return rows.first;
  }

  Future<List<Map<String,Object?>>> artists() async =>
      (await _db).rawQuery('''
        SELECT a.*,
          (
            SELECT GROUP_CONCAT(role, ', ')
            FROM (
              SELECT role FROM artist_roles
              WHERE artist_id = a.id
              ORDER BY role COLLATE NOCASE
            )
          ) AS artist_roles
        FROM artists a
        ORDER BY a.display_name COLLATE NOCASE
      ''');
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
    'Arranger', 'Composer', 'Lyricist', 'Musician', 'Music Producer', 'Remixer',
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

  Future<void> setArtistRoles(String artistId, List<String> roles) async {
    if (artistId.trim().isEmpty) throw ArgumentError('Artist is required.');
    final selected = roles.map((role) => role.trim())
        .where(contributorRoleOptions.contains).toSet();
    final db = await _db;
    final now = _now();
    await db.transaction((txn) async {
      final artist = await txn.query('artists',
          columns: ['id'], where: 'id = ?', whereArgs: [artistId], limit: 1);
      if (artist.isEmpty) throw ArgumentError('Selected Artist does not exist.');
      await txn.delete('artist_roles', where: 'artist_id = ?', whereArgs: [artistId]);
      for (final role in selected) {
        await txn.insert('artist_roles', {
          'artist_id': artistId,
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
    final preferences = await SharedPreferences.getInstance();
    final officialUpcPrefix =
        (preferences.getString(_upcPrefixKey) ?? '').trim();
    final officialUpcEnabled =
        (preferences.getBool(_upcOfficialEnabledKey) ?? false) &&
        RegExp(r'^[0-9]{6,10}$').hasMatch(officialUpcPrefix);
    final db = await _db;
    final id = _id('releases');
    await db.transaction((txn) async {
      final now = _now();
      final number = await _nextCatalogNumber(txn, 'releases');
      var assignedUpc = code == null || code.isEmpty ? null : code;
      var assignedUpcSource =
          assignedUpc == null ? null : (upcSource ?? 'existing');
      if (assignedUpc == null && officialUpcEnabled) {
        final serial = await _nextCatalogNumber(txn, 'official_release_upc');
        final itemReferenceLength = 11 - officialUpcPrefix.length;
        if (serial > (pow(10, itemReferenceLength).toInt() - 1)) {
          throw StateError('The UPC item-reference sequence is exhausted for this GS1 prefix length.');
        }
        final body =
            officialUpcPrefix + serial.toString().padLeft(itemReferenceLength, '0');
        var sum = 0;
        for (var i = 0; i < body.length; i++) {
          final digit = int.parse(body[i]);
          sum += i.isEven ? digit * 3 : digit;
        }
        assignedUpc = body + ((10 - (sum % 10)) % 10).toString();
        assignedUpcSource = 'official';
      }
      var resolvedCompanyId = companyId;
      if (labelId != null && labelId.trim().isNotEmpty) {
        final labelRows = await txn.query('labels', columns: ['company_id'],
            where: 'id = ?', whereArgs: [labelId], limit: 1);
        if (labelRows.isEmpty) {
          throw ArgumentError('Selected Label was not found.');
        }
        resolvedCompanyId = labelRows.first['company_id']?.toString();
      }
      await txn.insert('releases', {
        'id': id,
        'release_number': number,
        'title': name,
        'release_type': type,
        'release_date': releaseDate,
        'upc': assignedUpc,
        'upc_source': assignedUpcSource,
        'label_id': labelId,
        'company_id': resolvedCompanyId,
        'distributor_id': distributorId,
        'main_artist_id':
            mainArtistId?.trim().isNotEmpty == true ? mainArtistId!.trim() : null,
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
    String? composerContributorId,
    String? lyricistContributorId,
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
        'composer_contributor_id': composerContributorId?.trim().isNotEmpty == true ? composerContributorId!.trim() : null,
        'lyricist_contributor_id': lyricistContributorId?.trim().isNotEmpty == true ? lyricistContributorId!.trim() : null,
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
    String? composerContributorId,
    String? lyricistContributorId,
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
        'composer_contributor_id': composerContributorId?.trim().isNotEmpty == true
            ? composerContributorId!.trim()
            : null,
        'lyricist_contributor_id': lyricistContributorId?.trim().isNotEmpty == true
            ? lyricistContributorId!.trim()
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
    final preferences = await SharedPreferences.getInstance();
    final isrcPrefix = (preferences.getString(_isrcPrefixPreferenceKey) ?? '').toUpperCase();
    final officialIsrcEnabled =
        (preferences.getBool(_isrcOfficialEnabledKey) ?? false) &&
        RegExp(r'^[A-Z]{2}[A-Z0-9]{3}$').hasMatch(isrcPrefix);
    await db.transaction((txn) async {
      final release = await txn.query('releases', columns: ['id', 'release_type'],
          where: 'id = ?', whereArgs: [releaseId], limit: 1);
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
        var isrcSource = code.isEmpty ? null : 'existing';
        if (code.isEmpty && officialIsrcEnabled) {
          final serial = await _nextCatalogNumber(txn, 'official_release_track_isrc');
          if (serial > 99999) throw StateError('The five-digit ISRC designation range is exhausted.');
          final year = (DateTime.now().year % 100).toString().padLeft(2, '0');
          code = '$isrcPrefix$year${serial.toString().padLeft(5, '0')}';
          isrcSource = 'official';
        }
        if (code.isNotEmpty &&
            !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}$').hasMatch(code)) {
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
          'isrc_source': isrcSource,
          'media_file_id': mediaId.isEmpty ? null : mediaId,
          'ai_generated': track['aiGenerated'] == true ? 1 : track['aiGenerated'] == false ? 0 : null,
          'artist_source': isCompilation && track['artistSource']?.toString() == 'other' ? 'other' : 'release',
          'artist_id': isCompilation && track['artistSource']?.toString() == 'other'
              ? (track['artistId']?.toString().trim().isNotEmpty == true ? track['artistId'].toString().trim() : null)
              : null,
          'composer_contributor_id': track['composerContributorId']?.toString().trim().isNotEmpty == true ? track['composerContributorId'].toString().trim() : null,
          'lyricist_contributor_id': track['lyricistContributorId']?.toString().trim().isNotEmpty == true ? track['lyricistContributorId'].toString().trim() : null,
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
      await txn.update('releases', {'updated_at': _now()},
          where: 'id = ?', whereArgs: [releaseId]);
    });
  }

  Future<List<Map<String, Object?>>> releasePlatforms(String releaseId) async =>
      (await _db).rawQuery('''
        SELECT p.id, p.name
        FROM release_platforms rp
        INNER JOIN catalog_platforms p ON p.id = rp.platform_id
        WHERE rp.release_id = ?
        ORDER BY p.name COLLATE NOCASE
      ''', [releaseId]);

  Future<String> createReleaseTakedownRequest({
    required String releaseId,
    required String reason,
    String? reasonDetails,
    required List<Map<String, Object?>> selectedPlatforms,
  }) async {
    final cleanReason = reason.trim();
    if (releaseId.trim().isEmpty || cleanReason.isEmpty) {
      throw ArgumentError('Release and takedown reason are required.');
    }
    final selected = <String, String>{};
    for (final platform in selectedPlatforms) {
      final id = platform['id']?.toString().trim() ?? '';
      final name = platform['name']?.toString().trim() ?? '';
      if (id.isNotEmpty && name.isNotEmpty) selected[id] = name;
    }
    if (selected.isEmpty) {
      throw ArgumentError('Select at least one Store / Platform.');
    }

    final db = await _db;
    final requestId = _id('release_takedown');
    final now = _now();
    await db.transaction((txn) async {
      final release = await txn.query('releases', columns: ['id'],
        where: 'id = ?', whereArgs: [releaseId], limit: 1);
      if (release.isEmpty) throw ArgumentError('Release was not found.');
      final active = await txn.query('release_takedown_requests',
        columns: ['id'],
        where: "release_id = ? AND status IN ('requested', 'in_progress')",
        whereArgs: [releaseId], limit: 1);
      if (active.isNotEmpty) {
        throw StateError('An active takedown request already exists for this release.');
      }
      for (final platformId in selected.keys) {
        final linked = await txn.query('release_platforms',
          columns: ['platform_id'],
          where: 'release_id = ? AND platform_id = ?',
          whereArgs: [releaseId, platformId], limit: 1);
        if (linked.isEmpty) {
          throw ArgumentError('A selected Store / Platform is not assigned to this release.');
        }
      }
      await txn.insert('release_takedown_requests', {
        'id': requestId,
        'release_id': releaseId,
        'reason': cleanReason,
        'reason_details': _nullableText(reasonDetails),
        'selected_platforms_json': jsonEncode(selected.entries
            .map((entry) => {'id': entry.key, 'name': entry.value}).toList()),
        'status': 'requested',
        'requested_at': now,
        'updated_at': now,
      });
    });
    return requestId;
  }

  Future<List<Map<String, Object?>>> releaseTakedownRequests(
    String releaseId,
  ) async {
    final rows = await (await _db).query(
      'release_takedown_requests',
      where: 'release_id = ?',
      whereArgs: [releaseId],
      orderBy: 'requested_at DESC',
    );
    return rows.map((row) {
      final result = Map<String, Object?>.from(row);
      final raw = row['selected_platforms_json']?.toString() ?? '[]';
      try {
        final decoded = jsonDecode(raw);
        result['selected_platforms'] = decoded is List
            ? decoded.whereType<Map>().map((item) =>
                Map<String, Object?>.from(item)).toList()
            : <Map<String, Object?>>[];
      } catch (_) {
        result['selected_platforms'] = <Map<String, Object?>>[];
      }
      return result;
    }).toList();
  }

  Future<void> updateReleaseTakedownStatus({
    required String requestId,
    required String status,
  }) async {
    const allowed = {'in_progress', 'completed', 'rejected'};
    if (!allowed.contains(status)) {
      throw ArgumentError('Invalid takedown request status.');
    }
    final db = await _db;
    final rows = await db.query('release_takedown_requests',
      columns: ['status'], where: 'id = ?', whereArgs: [requestId], limit: 1);
    if (rows.isEmpty) throw ArgumentError('Takedown request was not found.');
    final current = rows.first['status']?.toString();
    if (current != 'requested' && current != 'in_progress') {
      throw StateError('This takedown request is already closed.');
    }
    final now = _now();
    await db.update('release_takedown_requests', {
      'status': status,
      'updated_at': now,
      if (status == 'completed' || status == 'rejected') 'completed_at': now,
    }, where: 'id = ?', whereArgs: [requestId]);
  }

  Future<void> cancelReleaseTakedownRequest(String requestId) async {
    final changed = await (await _db).update('release_takedown_requests', {
      'status': 'cancelled',
      'updated_at': _now(),
    }, where: "id = ? AND status = 'requested'", whereArgs: [requestId]);
    if (changed == 0) {
      throw StateError('Only a pending takedown request can be cancelled.');
    }
  }

  Future<List<Map<String,Object?>>> releaseCatalog() async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count,
          (SELECT tr.status FROM release_takedown_requests tr
            WHERE tr.release_id = r.id
            ORDER BY tr.requested_at DESC LIMIT 1) AS takedown_status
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

  Future<void> deleteCatalogRecord(String kind, String id) async {
    if (id.trim().isEmpty) throw ArgumentError('Record ID is required.');
    final db = await _db;
    await db.transaction((txn) async {
      switch (kind) {
        case 'Artist':
          await txn.delete('artists', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Release':
          await txn.delete('release_tracks', where: 'release_id = ?', whereArgs: [id]);
          await txn.delete('releases', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Track':
          final track = await txn.query('release_tracks', columns: ['id'], where: 'id = ?', whereArgs: [id], limit: 1);
          if (track.isEmpty) throw ArgumentError('Release Track was not found.');
          await txn.delete('release_tracks', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Platform':
          await txn.delete('catalog_platforms', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Royalty':
          await txn.delete('royalty_records', where: 'id = ?', whereArgs: [id]);
          break;
        default:
          throw ArgumentError('Unsupported catalog record type.');
      }
    });
  }

  Future<void> bulkDeleteCatalogRecords(Map<String, List<String>> selections) async {
    final db = await _db;
    await db.transaction((txn) async {
      for (final entry in selections.entries) {
        final ids = entry.value.toSet().where((id) => id.trim().isNotEmpty).toList();
        if (ids.isEmpty) continue;
        final marks = List.filled(ids.length, '?').join(',');
        switch (entry.key) {
          case 'Artist':
            await txn.delete('artists', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Release':
            await txn.delete('release_tracks', where: 'release_id IN ($marks)', whereArgs: ids);
            await txn.delete('releases', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Platform':
            await txn.delete('catalog_platforms', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Royalty':
            await txn.delete('royalty_records', where: 'id IN ($marks)', whereArgs: ids);
            break;
          default:
            throw ArgumentError('Unsupported catalog record type: ${entry.key}');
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

  Future<List<Map<String, Object?>>> recentCatalogActivity({int limit = 12}) async =>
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
).hasMatch(prefix.toUpperCase())) {
          throw FormatException('Enter a valid five-character ISRC registrant prefix for every ISRC profile.');
        }
        if (serial < 1 || serial > 99999) {
          throw const FormatException('ISRC sequence must be between 1 and 99999.');
        }
      }
      normalized.add({
        'id': id,
        'prefix': kind == 'isrc' ? prefix.toUpperCase() : prefix,
        'nextSerial': serial,
        'enabled': item['enabled'] == true,
      });
    }
    final db = await _db;
    await db.transaction((txn) async {
      for (final profile in normalized) {
        final key = _profileSequenceKey(kind, profile['id'].toString());
        final rows = await txn.query('id_sequences', columns: ['next_value'],
          where: 'entity_type = ?', whereArgs: [key], limit: 1);
        final requested = profile['nextSerial'] as int;
        final current = rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt();
        if (requested < current) {
          throw FormatException('Sequence for this profile cannot be lower than its current value ($current).');
        }
        final values = <String, Object?>{'next_value': requested, 'updated_at': _now()};
        if (rows.isEmpty) {
          await txn.insert('id_sequences', {'entity_type': key, ...values});
        } else {
          await txn.update('id_sequences', values, where: 'entity_type = ?', whereArgs: [key]);
        }
      }
    });
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      kind == 'upc' ? _upcProfilesKey : _isrcProfilesKey,
      jsonEncode(normalized),
    );
  }

  Map<String, Object?>? _enabledIdentifierProfile(
    SharedPreferences preferences,
    String kind,
  ) {
    final raw = preferences.getString(kind == 'upc' ? _upcProfilesKey : _isrcProfilesKey);
    if (raw == null || raw.isEmpty) return null;
    final decoded = jsonDecode(raw);
    if (decoded is! List) return null;
    for (final item in decoded.whereType<Map>()) {
      if (item['enabled'] == true) return Map<String, Object?>.from(item);
    }
    return null;
  }

  Future<Map<String, Object>> releaseTrackIsrcSettings() async {
    final db = await _db;
    final rows = await db.query('id_sequences', columns: ['next_value'],
        where: 'entity_type = ?', whereArgs: ['official_release_track_isrc'], limit: 1);
    final preferences = await SharedPreferences.getInstance();
    return <String, Object>{
      'prefix': preferences.getString(_isrcPrefixPreferenceKey) ?? '',
      'officialEnabled': preferences.getBool(_isrcOfficialEnabledKey) ?? false,
      'nextSerial': rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt(),
    };
  }

  Future<void> saveReleaseTrackIsrcSettings({
    required String prefix,
    required int nextSerial,
    required bool officialEnabled,
  }) async {
    final normalizedPrefix = prefix.trim().toUpperCase();
    if (officialEnabled &&
        !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}$').hasMatch(normalizedPrefix)) {
      throw const FormatException('ISRC prefix must contain 2 letters followed by 3 letters or numbers.');
    }
    if (officialEnabled && (nextSerial < 1 || nextSerial > 99999)) {
      throw const FormatException('Next ISRC serial must be between 1 and 99999.');
    }
    if (officialEnabled) {
      final db = await _db;
      await db.transaction((txn) async {
        final rows = await txn.query('id_sequences', columns: ['next_value'],
            where: 'entity_type = ?', whereArgs: ['official_release_track_isrc'], limit: 1);
        final current = rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt();
        if (nextSerial < current) {
          throw FormatException('Next ISRC sequence cannot be lower than the current sequence ($current).');
        }
        final values = <String, Object?>{'next_value': nextSerial, 'updated_at': _now()};
        if (rows.isEmpty) {
          await txn.insert('id_sequences', {'entity_type': 'official_release_track_isrc', ...values});
        } else {
          await txn.update('id_sequences', values,
              where: 'entity_type = ?', whereArgs: ['official_release_track_isrc']);
        }
      });
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_isrcPrefixPreferenceKey, normalizedPrefix);
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_isrcOfficialEnabledKey, officialEnabled);
  }

  Future<Map<String, Object>> upcGenerationSettings() async {
    final rows = await (await _db).query('id_sequences',
        columns: ['next_value'], where: 'entity_type = ?',
        whereArgs: ['official_release_upc'], limit: 1);
    final preferences = await SharedPreferences.getInstance();
    return <String, Object>{
      'prefix': preferences.getString(_upcPrefixKey) ?? '',
      'officialEnabled': preferences.getBool(_upcOfficialEnabledKey) ?? false,
      'nextSerial': rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt(),
    };
  }

  Future<void> saveUpcGenerationSettings({
    required String prefix,
    required int nextSerial,
    required bool officialEnabled,
  }) async {
    final normalizedPrefix = prefix.trim();
    if (officialEnabled && !RegExp(r'^[0-9]{6,10}$').hasMatch(normalizedPrefix)) {
      throw const FormatException('GS1 company prefix must contain 6 to 10 digits.');
    }
    if (officialEnabled && (nextSerial < 1 || nextSerial > (pow(10, 11 - normalizedPrefix.length).toInt() - 1))) {
      throw const FormatException('UPC item sequence is outside the available range for this GS1 prefix.');
    }
    if (officialEnabled) {
      final db = await _db;
      await db.transaction((txn) async {
        final rows = await txn.query('id_sequences', columns: ['next_value'],
            where: 'entity_type = ?', whereArgs: ['official_release_upc'], limit: 1);
        final current = rows.isEmpty ? 1 : (rows.first['next_value'] as num).toInt();
        if (nextSerial < current) {
          throw FormatException('Next UPC sequence cannot be lower than the current sequence ($current).');
        }
        final values = <String, Object?>{'next_value': nextSerial, 'updated_at': _now()};
        if (rows.isEmpty) {
          await txn.insert('id_sequences', {'entity_type': 'official_release_upc', ...values});
        } else {
          await txn.update('id_sequences', values,
              where: 'entity_type = ?', whereArgs: ['official_release_upc']);
        }
      });
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(_upcPrefixKey, normalizedPrefix);
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_upcOfficialEnabledKey, officialEnabled);
  }

  Future<String> nextReleaseUpc() async {
    final preferences = await SharedPreferences.getInstance();
    final prefix = (preferences.getString(_upcPrefixKey) ?? '').trim();
    if (!(preferences.getBool(_upcOfficialEnabledKey) ?? false) ||
        !RegExp(r'^[0-9]{6,10}$').hasMatch(prefix)) {
      throw StateError('Official UPC is not enabled and configured in Catalog Controls.');
    }
    return (await _db).transaction((txn) async {
      final serial = await _nextCatalogNumber(txn, 'official_release_upc');
      final itemReferenceLength = 11 - prefix.length;
      if (serial > (pow(10, itemReferenceLength).toInt() - 1)) throw StateError('The UPC item-reference sequence is exhausted for this GS1 prefix length.');
      final body = prefix + serial.toString().padLeft(itemReferenceLength, '0');
      var sum = 0;
      for (var i = 0; i < body.length; i++) {
        final digit = int.parse(body[i]);
        sum += i.isEven ? digit * 3 : digit;
      }
      final check = (10 - (sum % 10)) % 10;
      return body + check.toString();
    });
  }

  Future<String> nextReleaseTrackIsrc() async {
    final preferences = await SharedPreferences.getInstance();
    final prefix = (preferences.getString(_isrcPrefixPreferenceKey) ?? '').toUpperCase();
    if (!(preferences.getBool(_isrcOfficialEnabledKey) ?? false) ||
        !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}$').hasMatch(prefix)) {
      throw StateError('Official ISRC is not enabled and configured in Catalog Controls.');
    }
    return (await _db).transaction((txn) async {
      final serial = await _nextCatalogNumber(txn, 'official_release_track_isrc');
      if (serial > 99999) throw StateError('The five-digit ISRC designation range is exhausted.');
      final year = (DateTime.now().year % 100).toString().padLeft(2, '0');
      return '$prefix$year${serial.toString().padLeft(5, '0')}';
    });
  }

  Future<Map<String, Object?>> releaseTrackHealthSummary() async {
    final rows = await (await _db).rawQuery('''
      SELECT COUNT(*) AS total,
             COALESCE(SUM(CASE WHEN isrc IS NULL OR TRIM(isrc) = '' THEN 1 ELSE 0 END), 0) AS missing_isrc
      FROM release_tracks
    ''');
    return rows.first;
  }

  Future<List<Map<String,Object?>>> artists() async =>
      (await _db).rawQuery('''
        SELECT a.*,
          (
            SELECT GROUP_CONCAT(role, ', ')
            FROM (
              SELECT role FROM artist_roles
              WHERE artist_id = a.id
              ORDER BY role COLLATE NOCASE
            )
          ) AS artist_roles
        FROM artists a
        ORDER BY a.display_name COLLATE NOCASE
      ''');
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
    'Arranger', 'Composer', 'Lyricist', 'Musician', 'Music Producer', 'Remixer',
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

  Future<void> setArtistRoles(String artistId, List<String> roles) async {
    if (artistId.trim().isEmpty) throw ArgumentError('Artist is required.');
    final selected = roles.map((role) => role.trim())
        .where(contributorRoleOptions.contains).toSet();
    final db = await _db;
    final now = _now();
    await db.transaction((txn) async {
      final artist = await txn.query('artists',
          columns: ['id'], where: 'id = ?', whereArgs: [artistId], limit: 1);
      if (artist.isEmpty) throw ArgumentError('Selected Artist does not exist.');
      await txn.delete('artist_roles', where: 'artist_id = ?', whereArgs: [artistId]);
      for (final role in selected) {
        await txn.insert('artist_roles', {
          'artist_id': artistId,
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
    final preferences = await SharedPreferences.getInstance();
    final officialUpcPrefix =
        (preferences.getString(_upcPrefixKey) ?? '').trim();
    final officialUpcEnabled =
        (preferences.getBool(_upcOfficialEnabledKey) ?? false) &&
        RegExp(r'^[0-9]{6,10}$').hasMatch(officialUpcPrefix);
    final db = await _db;
    final id = _id('releases');
    await db.transaction((txn) async {
      final now = _now();
      final number = await _nextCatalogNumber(txn, 'releases');
      var assignedUpc = code == null || code.isEmpty ? null : code;
      var assignedUpcSource =
          assignedUpc == null ? null : (upcSource ?? 'existing');
      if (assignedUpc == null && officialUpcEnabled) {
        final serial = await _nextCatalogNumber(txn, 'official_release_upc');
        final itemReferenceLength = 11 - officialUpcPrefix.length;
        if (serial > (pow(10, itemReferenceLength).toInt() - 1)) {
          throw StateError('The UPC item-reference sequence is exhausted for this GS1 prefix length.');
        }
        final body =
            officialUpcPrefix + serial.toString().padLeft(itemReferenceLength, '0');
        var sum = 0;
        for (var i = 0; i < body.length; i++) {
          final digit = int.parse(body[i]);
          sum += i.isEven ? digit * 3 : digit;
        }
        assignedUpc = body + ((10 - (sum % 10)) % 10).toString();
        assignedUpcSource = 'official';
      }
      var resolvedCompanyId = companyId;
      if (labelId != null && labelId.trim().isNotEmpty) {
        final labelRows = await txn.query('labels', columns: ['company_id'],
            where: 'id = ?', whereArgs: [labelId], limit: 1);
        if (labelRows.isEmpty) {
          throw ArgumentError('Selected Label was not found.');
        }
        resolvedCompanyId = labelRows.first['company_id']?.toString();
      }
      await txn.insert('releases', {
        'id': id,
        'release_number': number,
        'title': name,
        'release_type': type,
        'release_date': releaseDate,
        'upc': assignedUpc,
        'upc_source': assignedUpcSource,
        'label_id': labelId,
        'company_id': resolvedCompanyId,
        'distributor_id': distributorId,
        'main_artist_id':
            mainArtistId?.trim().isNotEmpty == true ? mainArtistId!.trim() : null,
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
    String? composerContributorId,
    String? lyricistContributorId,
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
        'composer_contributor_id': composerContributorId?.trim().isNotEmpty == true ? composerContributorId!.trim() : null,
        'lyricist_contributor_id': lyricistContributorId?.trim().isNotEmpty == true ? lyricistContributorId!.trim() : null,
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
    String? composerContributorId,
    String? lyricistContributorId,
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
        'composer_contributor_id': composerContributorId?.trim().isNotEmpty == true
            ? composerContributorId!.trim()
            : null,
        'lyricist_contributor_id': lyricistContributorId?.trim().isNotEmpty == true
            ? lyricistContributorId!.trim()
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
    final preferences = await SharedPreferences.getInstance();
    final isrcPrefix = (preferences.getString(_isrcPrefixPreferenceKey) ?? '').toUpperCase();
    final officialIsrcEnabled =
        (preferences.getBool(_isrcOfficialEnabledKey) ?? false) &&
        RegExp(r'^[A-Z]{2}[A-Z0-9]{3}$').hasMatch(isrcPrefix);
    await db.transaction((txn) async {
      final release = await txn.query('releases', columns: ['id', 'release_type'],
          where: 'id = ?', whereArgs: [releaseId], limit: 1);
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
        var isrcSource = code.isEmpty ? null : 'existing';
        if (code.isEmpty && officialIsrcEnabled) {
          final serial = await _nextCatalogNumber(txn, 'official_release_track_isrc');
          if (serial > 99999) throw StateError('The five-digit ISRC designation range is exhausted.');
          final year = (DateTime.now().year % 100).toString().padLeft(2, '0');
          code = '$isrcPrefix$year${serial.toString().padLeft(5, '0')}';
          isrcSource = 'official';
        }
        if (code.isNotEmpty &&
            !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}$').hasMatch(code)) {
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
          'isrc_source': isrcSource,
          'media_file_id': mediaId.isEmpty ? null : mediaId,
          'ai_generated': track['aiGenerated'] == true ? 1 : track['aiGenerated'] == false ? 0 : null,
          'artist_source': isCompilation && track['artistSource']?.toString() == 'other' ? 'other' : 'release',
          'artist_id': isCompilation && track['artistSource']?.toString() == 'other'
              ? (track['artistId']?.toString().trim().isNotEmpty == true ? track['artistId'].toString().trim() : null)
              : null,
          'composer_contributor_id': track['composerContributorId']?.toString().trim().isNotEmpty == true ? track['composerContributorId'].toString().trim() : null,
          'lyricist_contributor_id': track['lyricistContributorId']?.toString().trim().isNotEmpty == true ? track['lyricistContributorId'].toString().trim() : null,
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
      await txn.update('releases', {'updated_at': _now()},
          where: 'id = ?', whereArgs: [releaseId]);
    });
  }

  Future<List<Map<String, Object?>>> releasePlatforms(String releaseId) async =>
      (await _db).rawQuery('''
        SELECT p.id, p.name
        FROM release_platforms rp
        INNER JOIN catalog_platforms p ON p.id = rp.platform_id
        WHERE rp.release_id = ?
        ORDER BY p.name COLLATE NOCASE
      ''', [releaseId]);

  Future<String> createReleaseTakedownRequest({
    required String releaseId,
    required String reason,
    String? reasonDetails,
    required List<Map<String, Object?>> selectedPlatforms,
  }) async {
    final cleanReason = reason.trim();
    if (releaseId.trim().isEmpty || cleanReason.isEmpty) {
      throw ArgumentError('Release and takedown reason are required.');
    }
    final selected = <String, String>{};
    for (final platform in selectedPlatforms) {
      final id = platform['id']?.toString().trim() ?? '';
      final name = platform['name']?.toString().trim() ?? '';
      if (id.isNotEmpty && name.isNotEmpty) selected[id] = name;
    }
    if (selected.isEmpty) {
      throw ArgumentError('Select at least one Store / Platform.');
    }

    final db = await _db;
    final requestId = _id('release_takedown');
    final now = _now();
    await db.transaction((txn) async {
      final release = await txn.query('releases', columns: ['id'],
        where: 'id = ?', whereArgs: [releaseId], limit: 1);
      if (release.isEmpty) throw ArgumentError('Release was not found.');
      final active = await txn.query('release_takedown_requests',
        columns: ['id'],
        where: "release_id = ? AND status IN ('requested', 'in_progress')",
        whereArgs: [releaseId], limit: 1);
      if (active.isNotEmpty) {
        throw StateError('An active takedown request already exists for this release.');
      }
      for (final platformId in selected.keys) {
        final linked = await txn.query('release_platforms',
          columns: ['platform_id'],
          where: 'release_id = ? AND platform_id = ?',
          whereArgs: [releaseId, platformId], limit: 1);
        if (linked.isEmpty) {
          throw ArgumentError('A selected Store / Platform is not assigned to this release.');
        }
      }
      await txn.insert('release_takedown_requests', {
        'id': requestId,
        'release_id': releaseId,
        'reason': cleanReason,
        'reason_details': _nullableText(reasonDetails),
        'selected_platforms_json': jsonEncode(selected.entries
            .map((entry) => {'id': entry.key, 'name': entry.value}).toList()),
        'status': 'requested',
        'requested_at': now,
        'updated_at': now,
      });
    });
    return requestId;
  }

  Future<List<Map<String, Object?>>> releaseTakedownRequests(
    String releaseId,
  ) async {
    final rows = await (await _db).query(
      'release_takedown_requests',
      where: 'release_id = ?',
      whereArgs: [releaseId],
      orderBy: 'requested_at DESC',
    );
    return rows.map((row) {
      final result = Map<String, Object?>.from(row);
      final raw = row['selected_platforms_json']?.toString() ?? '[]';
      try {
        final decoded = jsonDecode(raw);
        result['selected_platforms'] = decoded is List
            ? decoded.whereType<Map>().map((item) =>
                Map<String, Object?>.from(item)).toList()
            : <Map<String, Object?>>[];
      } catch (_) {
        result['selected_platforms'] = <Map<String, Object?>>[];
      }
      return result;
    }).toList();
  }

  Future<void> updateReleaseTakedownStatus({
    required String requestId,
    required String status,
  }) async {
    const allowed = {'in_progress', 'completed', 'rejected'};
    if (!allowed.contains(status)) {
      throw ArgumentError('Invalid takedown request status.');
    }
    final db = await _db;
    final rows = await db.query('release_takedown_requests',
      columns: ['status'], where: 'id = ?', whereArgs: [requestId], limit: 1);
    if (rows.isEmpty) throw ArgumentError('Takedown request was not found.');
    final current = rows.first['status']?.toString();
    if (current != 'requested' && current != 'in_progress') {
      throw StateError('This takedown request is already closed.');
    }
    final now = _now();
    await db.update('release_takedown_requests', {
      'status': status,
      'updated_at': now,
      if (status == 'completed' || status == 'rejected') 'completed_at': now,
    }, where: 'id = ?', whereArgs: [requestId]);
  }

  Future<void> cancelReleaseTakedownRequest(String requestId) async {
    final changed = await (await _db).update('release_takedown_requests', {
      'status': 'cancelled',
      'updated_at': _now(),
    }, where: "id = ? AND status = 'requested'", whereArgs: [requestId]);
    if (changed == 0) {
      throw StateError('Only a pending takedown request can be cancelled.');
    }
  }

  Future<List<Map<String,Object?>>> releaseCatalog() async =>
      (await _db).rawQuery('''
        SELECT r.*, l.name AS label_name, c.name AS company_name,
          d.name AS distributor_name,
          (SELECT COUNT(*) FROM release_tracks rt WHERE rt.release_id = r.id) AS track_count,
          (SELECT tr.status FROM release_takedown_requests tr
            WHERE tr.release_id = r.id
            ORDER BY tr.requested_at DESC LIMIT 1) AS takedown_status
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

  Future<void> deleteCatalogRecord(String kind, String id) async {
    if (id.trim().isEmpty) throw ArgumentError('Record ID is required.');
    final db = await _db;
    await db.transaction((txn) async {
      switch (kind) {
        case 'Artist':
          await txn.delete('artists', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Release':
          await txn.delete('release_tracks', where: 'release_id = ?', whereArgs: [id]);
          await txn.delete('releases', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Track':
          final track = await txn.query('release_tracks', columns: ['id'], where: 'id = ?', whereArgs: [id], limit: 1);
          if (track.isEmpty) throw ArgumentError('Release Track was not found.');
          await txn.delete('release_tracks', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Platform':
          await txn.delete('catalog_platforms', where: 'id = ?', whereArgs: [id]);
          break;
        case 'Royalty':
          await txn.delete('royalty_records', where: 'id = ?', whereArgs: [id]);
          break;
        default:
          throw ArgumentError('Unsupported catalog record type.');
      }
    });
  }

  Future<void> bulkDeleteCatalogRecords(Map<String, List<String>> selections) async {
    final db = await _db;
    await db.transaction((txn) async {
      for (final entry in selections.entries) {
        final ids = entry.value.toSet().where((id) => id.trim().isNotEmpty).toList();
        if (ids.isEmpty) continue;
        final marks = List.filled(ids.length, '?').join(',');
        switch (entry.key) {
          case 'Artist':
            await txn.delete('artists', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Release':
            await txn.delete('release_tracks', where: 'release_id IN ($marks)', whereArgs: ids);
            await txn.delete('releases', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Platform':
            await txn.delete('catalog_platforms', where: 'id IN ($marks)', whereArgs: ids);
            break;
          case 'Royalty':
            await txn.delete('royalty_records', where: 'id IN ($marks)', whereArgs: ids);
            break;
          default:
            throw ArgumentError('Unsupported catalog record type: ${entry.key}');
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

  Future<List<Map<String, Object?>>> recentCatalogActivity({int limit = 12}) async =>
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
