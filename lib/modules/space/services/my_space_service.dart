import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:my_finance/features/recycle_bin/services/recycle_bin_service.dart';
import 'package:my_finance/modules/space/catalog/services/catalog_database_schema.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/database/database_schema.dart' as content_id;

/// My Space ka independent local data store, including Catalog and Content ID.
/// Finance database aur finance records yahan kabhi open ya modify nahi hote.
class MySpaceService {
  MySpaceService._({Future<Directory> Function()? documentsDirectoryProvider})
      : _documentsDirectoryProvider = documentsDirectoryProvider;

  /// Creates an isolated instance for database tests without touching app data.
  MySpaceService.forTesting({
    required Future<Directory> Function() documentsDirectoryProvider,
  }) : this._(documentsDirectoryProvider: documentsDirectoryProvider);

  static final MySpaceService instance = MySpaceService._();

  final Future<Directory> Function()? _documentsDirectoryProvider;

  static const _databaseName = 'space.db';
  static const _tableName = 'space_items';
  static const _collectionsTable = 'space_collections';
  static const _collectionItemsTable = 'space_collection_items';

  Database? _database;
  Future<Database>? _opening;

  Future<Directory> get spaceDirectory async {
    final provider = _documentsDirectoryProvider;
    final appDir = provider == null
        ? await getApplicationDocumentsDirectory()
        : await provider();
    final directory = Directory(p.join(appDir.path, 'my_space'));
    await directory.create(recursive: true);
    return directory;
  }

  Future<Directory> get filesDirectory async {
    final directory = Directory(p.join((await spaceDirectory).path, 'files'));
    await directory.create(recursive: true);
    return directory;
  }

  Future<Database> get database async {
    final current = _database;
    if (current != null && current.isOpen) return current;
    final pending = _opening;
    if (pending != null) return pending;

    final future = _openDatabase();
    _opening = future;
    try {
      return await future;
    } catch (_) {
      _opening = null;
      rethrow;
    }
  }

  Future<Database> _openDatabase() async {
    final directory = await spaceDirectory;
    final db = await openDatabase(
      p.join(directory.path, _databaseName),
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $_tableName (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            title TEXT NOT NULL,
            file_name TEXT NOT NULL,
            file_path TEXT NOT NULL,
            file_type TEXT NOT NULL,
            file_size INTEGER NOT NULL,
            added_at TEXT NOT NULL,
            last_page INTEGER NOT NULL DEFAULT 1
          )
        ''');
      },
      onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
    );
    // Idempotent add-on tables; no change to the existing Space schema.
    await _ensureCollectionTables(db);
    await _ensureSectionTables(db);
    await _ensureDocumentTables(db);
    await CatalogDatabaseSchema.ensure(db);
    await content_id.DatabaseSchema.create(db, content_id.DatabaseSchema.version);
    await _importLegacyContentIdDatabase(db);
    _database = db;
    return db;
  }



  /// Copies legacy Content ID tables from studio.db into space.db once.
  /// The old file is retained as a safety copy; media/fingerprint file paths
  /// are deliberately left unchanged.
  Future<void> _importLegacyContentIdDatabase(Database target) async {
    const markerKey = 'content_id_studio_db_import_status';
    final marker = await target.query(
      'metadata',
      columns: ['metadata_value'],
      where: 'metadata_key = ?',
      whereArgs: [markerKey],
      limit: 1,
    );
    if (marker.isNotEmpty) return;

    final legacyPath = p.join(await getDatabasesPath(), 'studio.db');
    if (!await File(legacyPath).exists()) {
      await target.insert('metadata', {
        'metadata_key': markerKey,
        'metadata_value': 'no_legacy_database',
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      return;
    }

    var attached = false;
    try {
      await target.execute('ATTACH DATABASE ? AS legacy_content_id', [legacyPath]);
      attached = true;
      final tableRows = await target.rawQuery(
        "SELECT name FROM legacy_content_id.sqlite_master WHERE type = 'table'",
      );
      final legacyTables = tableRows
          .map((row) => row['name']?.toString())
          .whereType<String>()
          .toSet();

      if (!legacyTables.contains('media_files')) {
        await target.insert('metadata', {
          'metadata_key': markerKey,
          'metadata_value': 'no_content_id_tables',
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
        return;
      }

      const tables = [
        'media_files', 'media_metadata', 'processing_jobs', 'fingerprints',
        'fingerprint_segments', 'fingerprint_indexes', 'comparison_histories',
        'activity_logs', 'metadata',
      ];
      await target.transaction((txn) async {
        for (final table in tables) {
          if (!legacyTables.contains(table)) continue;
          await txn.execute('INSERT OR IGNORE INTO $table SELECT * FROM legacy_content_id.$table');
        }
        for (final table in tables) {
          if (!legacyTables.contains(table)) continue;
          final sourceRows = await txn.rawQuery('SELECT COUNT(*) AS total FROM legacy_content_id.$table');
          final targetRows = await txn.rawQuery('SELECT COUNT(*) AS total FROM $table');
          final sourceCount = (sourceRows.first['total'] as num).toInt();
          final targetCount = (targetRows.first['total'] as num).toInt();
          if (targetCount < sourceCount) {
            throw StateError('Content ID database import verification failed for $table.');
          }
        }
        await txn.insert('metadata', {
          'metadata_key': markerKey,
          'metadata_value': 'completed',
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      });
    } finally {
      if (attached) await target.execute('DETACH DATABASE legacy_content_id');
    }
  }

  Future<void> _ensureCollectionTables(Database db) async {
    await db.execute('CREATE TABLE IF NOT EXISTS $_collectionsTable (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE, created_at TEXT NOT NULL)');
    await db.execute('CREATE TABLE IF NOT EXISTS $_collectionItemsTable (collection_id INTEGER NOT NULL, item_id INTEGER NOT NULL UNIQUE, added_at TEXT NOT NULL, PRIMARY KEY (collection_id, item_id), FOREIGN KEY (collection_id) REFERENCES $_collectionsTable(id) ON DELETE CASCADE, FOREIGN KEY (item_id) REFERENCES $_tableName(id) ON DELETE CASCADE)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_space_collection_items_collection ON $_collectionItemsTable(collection_id)');
  }

  Future<void> _ensureDocumentTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS space_documents (
        id INTEGER PRIMARY KEY,
        title TEXT NOT NULL,
        category TEXT NOT NULL DEFAULT 'Other',
        document_number TEXT NOT NULL DEFAULT '',
        issue_date TEXT,
        expiry_date TEXT,
        reminder_days INTEGER NOT NULL DEFAULT 30,
        notes TEXT NOT NULL DEFAULT '',
        is_favorite INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
  }

  Future<void> _ensureSectionTables(Database db) async {
    for (final table in ['space_agreements']) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS $table (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          title TEXT NOT NULL,
          category TEXT NOT NULL DEFAULT '',
          party_one TEXT NOT NULL DEFAULT '',
          party_two TEXT NOT NULL DEFAULT '',
          status TEXT NOT NULL DEFAULT '',
          end_date TEXT NOT NULL DEFAULT '',
          description TEXT NOT NULL DEFAULT '',
          notes TEXT NOT NULL DEFAULT '',
          page_size TEXT NOT NULL DEFAULT 'A4',
          template_id INTEGER,
          template_title_snapshot TEXT NOT NULL DEFAULT '',
          template_body_snapshot TEXT NOT NULL DEFAULT '',
          agreement_stage INTEGER NOT NULL DEFAULT 1,
          agreement_clauses TEXT NOT NULL DEFAULT '',
          signature_label TEXT NOT NULL DEFAULT '',
          label_name TEXT NOT NULL DEFAULT '',
          label_id INTEGER,
          address TEXT NOT NULL DEFAULT '',
          territory TEXT NOT NULL DEFAULT 'Worldwide',
          term_years TEXT NOT NULL DEFAULT '10',
          track_details TEXT NOT NULL DEFAULT '',
          designation TEXT NOT NULL DEFAULT '',
          agreement_date TEXT NOT NULL DEFAULT '',
          witness_name TEXT NOT NULL DEFAULT '',
          signature_data TEXT NOT NULL DEFAULT '',
          signature_data_two TEXT NOT NULL DEFAULT '',
          first_party_signed_at TEXT NOT NULL DEFAULT '',
          second_party_signed_at TEXT NOT NULL DEFAULT '',
          termination_date TEXT NOT NULL DEFAULT '',
          termination_reason TEXT NOT NULL DEFAULT '',
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL
        )
      ''');
    }
    await db.execute('CREATE TABLE IF NOT EXISTS agreement_template_exclusions (title TEXT PRIMARY KEY COLLATE NOCASE)');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS agreement_templates (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        title TEXT NOT NULL,
        body TEXT NOT NULL,
        is_default INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS space_estamp_city_vendors (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        province TEXT NOT NULL,
        province_code TEXT NOT NULL,
        city TEXT NOT NULL COLLATE NOCASE UNIQUE,
        city_code TEXT NOT NULL,
        vendor_name TEXT NOT NULL COLLATE NOCASE UNIQUE,
        next_serial INTEGER NOT NULL
      )
    ''');
    final vendorCityCount = Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM space_estamp_city_vendors')) ?? 0;
    if (vendorCityCount == 0) {
      const defaults = [["Punjab","PB","Dera Ghazi Khan","DGK","Ahmad Ali",1001],["Punjab","PB","Lahore","LHR","Muhammad Usman",2001],["Punjab","PB","Multan","MUL","Ali Hassan",3001],["Punjab","PB","Faisalabad","FSD","Muhammad Ahmed",4001],["Punjab","PB","Rawalpindi","RWP","Usman Tariq",5001],["Punjab","PB","Bahawalpur","BWP","Bilal Hussain",6001],["Punjab","PB","Gujranwala","GRW","Imran Abbas",7001],["Punjab","PB","Sialkot","SKT","Ahsan Raza",8001],["Punjab","PB","Sargodha","SGD","Salman Malik",9001],["Sindh","SD","Karachi","KHI","Hamza Iqbal",10001],["Sindh","SD","Hyderabad","HYD","Shahid Mehmood",11001],["Sindh","SD","Sukkur","SKR","Faisal Ahmed",12001],["Sindh","SD","Larkana","LRK","Naveed Akhtar",13001],["Sindh","SD","Mirpur Khas","MPK","Zeeshan Ali",14001],["Khyber Pakhtunkhwa","KPK","Peshawar","PEW","Fahad Ali",15001],["Khyber Pakhtunkhwa","KPK","Mardan","MRD","Kashif Hussain",16001],["Khyber Pakhtunkhwa","KPK","Abbottabad","ATD","Tariq Mehmood",17001],["Khyber Pakhtunkhwa","KPK","Swat","SWT","Asad Khan",18001],["Khyber Pakhtunkhwa","KPK","Kohat","KHT","Rizwan Ali",19001],["Balochistan","BL","Quetta","UET","Noman Shah",20001],["Balochistan","BL","Gwadar","GWD","Arslan Ahmed",21001],["Balochistan","BL","Khuzdar","KZD","Junaid Iqbal",22001],["Balochistan","BL","Turbat","TBT","Sajid Hussain",23001],["Islamabad Capital Territory","ICT","Islamabad","ISB","Muneeb Ahmed",24001],["Gilgit-Baltistan","GB","Gilgit","GLT","Irfan Ali",25001],["Gilgit-Baltistan","GB","Skardu","SKD","Danish Khan",26001],["Azad Jammu & Kashmir","AJK","Muzaffarabad","MZD","Shahbaz Ahmed",27001],["Azad Jammu & Kashmir","AJK","Mirpur","MPR","Rashid Mehmood",28001],["Azad Jammu & Kashmir","AJK","Kotli","KTL","Adeel Hussain",29001]];
      for (final item in defaults) {
        await db.insert('space_estamp_city_vendors', {
          'province': item[0], 'province_code': item[1], 'city': item[2],
          'city_code': item[3], 'vendor_name': item[4], 'next_serial': item[5],
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
    }
    await db.update('space_estamp_city_vendors', {'province_code': 'KPK'},
      where: 'province = ?', whereArgs: ['Khyber Pakhtunkhwa']);

    final templateCount = Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM agreement_templates')) ?? 0;
    if (templateCount == 0) {
      await db.insert('agreement_templates', {
        'title': 'Music Rights Agreement',
        'body': '''1. Rights Holder & Authorization
This is to certify that I, {{first_party}}, residing at ({{address}}), am the rightful owner and rights holder of the content listed in this agreement, and hereby authorize Label "{{label_name}}" as my exclusive Digital Content Partner to distribute, monetize and administer the content across national and international platforms worldwide, subject to the terms of this agreement.

2. Ownership Declaration
I confirm that I am the Artist, Lyricist, Composer and Copyright Owner of the content and (track)s listed in this agreement, and that the content is my original copyrighted material.

3. Exclusive Authorization
I confirm that no other service provider, party or person is authorized by me to distribute, sell, monetize, administer or claim rights to the content listed in this agreement for any platform during the term of this agreement, except as authorized in writing by me.

4. Authorized Tracks
I hereby authorize {{label_name}} to distribute, release and administer all rights granted under this agreement for the following tracks worldwide:

{{track_details_table}}

5. Rights Granted & Distribution
I hereby grant {{label_name}} the exclusive rights to distribute, monetize, administer and exploit the content listed in this agreement across Audio/Visual platforms, FM Radio, Cable Networks, Television Channel Broadcasting, Publishing, Physical and Digital Formats, Mobile Ring Back Tones (CRBTs) and any future formats or platforms worldwide during the term of this agreement.

No other service provider, party or person shall be authorized to distribute, sell, monetize, offer or claim any rights in the above content during the term of this exclusive authorization, except with my written consent.

6. Responsibility & Indemnification
I acknowledge and accept that I shall be solely responsible for any copyright infringement, rights violation, ownership dispute or legal claim arising from the content or the rights granted under this agreement, and for any legal or financial consequences resulting from such matters.

7. Agreement Term
This agreement is valid for {{term_years}} years from the Agreement Date ({{agreement_date}}).''',
        'is_default': 1,
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      });
    }
  }

  Future<List<Map<String, Object?>>> getAgreements() async {
    final db = await database;
    final rows = (await db.query('space_agreements', orderBy: 'updated_at DESC'))
        .map((row) => Map<String, Object?>.from(row))
        .toList();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    for (final row in rows) {
      final id = row['id'] as int;
      final agreementDate = DateTime.tryParse(row['agreement_date']?.toString() ?? '');
      final explicitEndDate = DateTime.tryParse(row['end_date']?.toString() ?? '');
      final years = int.tryParse(row['term_years']?.toString() ?? '') ?? 10;
      var status = 'Draft';
      if (row['termination_date']?.toString().trim().isNotEmpty == true ||
          row['status']?.toString() == 'Terminated') {
        status = 'Terminated';
      } else if (agreementDate != null) {
        final agreementDay = DateTime(agreementDate.year, agreementDate.month, agreementDate.day);
        final expiry = explicitEndDate != null
            ? DateTime(explicitEndDate.year, explicitEndDate.month, explicitEndDate.day)
            : DateTime(agreementDate.year + years, agreementDate.month, agreementDate.day);
        if (today.isBefore(agreementDay)) {
          status = 'Draft';
        } else if (!today.isBefore(expiry)) {
          status = 'Expired';
        } else {
          status = 'Active';
        }
      }
      if (row['status']?.toString() != status) {
        // A calculated lifecycle status change is not a user edit. Keep updated_at
        // unchanged so automatic expiry/status checks do not distort Recent Activity.
        await db.update('space_agreements', {
          'status': status,
        }, where: 'id = ?', whereArgs: [id]);
        row['status'] = status;
      }
    }
    return rows;
  }

  Future<int> saveAgreement(Map<String, Object?> record) async {
    const table = 'space_agreements';
    final db = await database;
    final now = DateTime.now().toIso8601String();
    final values = <String, Object?>{
      'title': (record['title'] ?? '').toString().trim(),
      'category': (record['category'] ?? '').toString().trim(),
      'party_one': (record['party_one'] ?? '').toString().trim(),
      'party_two': (record['party_two'] ?? '').toString().trim(),
      'status': (record['status'] ?? '').toString().trim(),
      'end_date': (record['end_date'] ?? '').toString().trim(),
      'description': (record['description'] ?? '').toString().trim(),
      'notes': (record['notes'] ?? '').toString().trim(),
      'page_size': (record['page_size'] ?? 'A4').toString().trim(),
      'template_id': record['template_id'],
      'template_title_snapshot': (record['template_title_snapshot'] ?? '').toString(),
      'template_body_snapshot': (record['template_body_snapshot'] ?? '').toString(),
      'agreement_stage': record['agreement_stage'] ?? 1,
      'agreement_clauses': (record['agreement_clauses'] ?? '').toString(),
      'signature_label': (record['signature_label'] ?? '').toString().trim(),
      'label_name': (record['label_name'] ?? '').toString().trim(),
      'label_id': record['label_id'],
      'address': (record['address'] ?? '').toString().trim(),
      'territory': (record['territory'] ?? 'Worldwide').toString().trim(),
      'term_years': (record['term_years'] ?? '10').toString().trim(),
      'track_details': (record['track_details'] ?? '').toString().trim(),
      'designation': (record['designation'] ?? '').toString().trim(),
      'agreement_date': (record['agreement_date'] ?? '').toString().trim(),
      'first_party_signed_at': (record['first_party_signed_at'] ?? '').toString().trim(),
      'second_party_signed_at': (record['second_party_signed_at'] ?? '').toString().trim(),
      'witness_name': (record['witness_name'] ?? '').toString().trim(),
      'signature_data': (record['signature_data'] ?? '').toString(),
      'signature_data_two': (record['signature_data_two'] ?? '').toString(),
      'termination_date': (record['termination_date'] ?? '').toString().trim(),
      'termination_reason': (record['termination_reason'] ?? '').toString().trim(),
      'updated_at': now,
    };
    if ((values['title'] as String).isEmpty) {
      throw const FormatException('Title is required.');
    }
    final id = record['id'] as int?;
    if (id == null) {
      values['created_at'] = now;
      return await db.insert(table, values);
    } else {
      await db.update(table, values, where: 'id = ?', whereArgs: [id]);
      return id;
    }
  }


  Future<List<Map<String, Object?>>> getEStampVendorCities() async =>
      (await database).query('space_estamp_city_vendors', orderBy: 'province COLLATE NOCASE, city COLLATE NOCASE');

  Future<int> addEStampVendorCity({
    required String province,
    required String provinceCode,
    required String city,
    required String cityCode,
    required String vendorName,
  }) async {
    final cleanCity = city.trim();
    final cleanVendor = vendorName.trim();
    if (cleanCity.isEmpty || cleanVendor.isEmpty) {
      throw const FormatException('City and vendor name are required.');
    }
    final db = await database;
    final maxRows = await db.rawQuery('SELECT MAX(next_serial) AS maximum FROM space_estamp_city_vendors');
    final maximum = (maxRows.first['maximum'] as int?) ?? 1;
    return db.insert('space_estamp_city_vendors', {
      'province': province.trim(), 'province_code': provinceCode.trim().toUpperCase(),
      'city': cleanCity, 'city_code': cityCode.trim().toUpperCase(),
      'vendor_name': cleanVendor, 'next_serial': maximum + 1000,
    });
  }

  Future<void> updateEStampVendorCity({
    required int id,
    required String province,
    required String provinceCode,
    required String city,
    required String cityCode,
    required String vendorName,
  }) async {
    final cleanCity = city.trim();
    final cleanVendor = vendorName.trim();
    if (cleanCity.isEmpty || cleanVendor.isEmpty) {
      throw const FormatException('City and vendor name are required.');
    }
    await (await database).update('space_estamp_city_vendors', {
      'province': province.trim(), 'province_code': provinceCode.trim().toUpperCase(),
      'city': cleanCity, 'city_code': cityCode.trim().toUpperCase(),
      'vendor_name': cleanVendor,
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteEStampVendorCity(int id) async =>
      (await database).delete('space_estamp_city_vendors', where: 'id = ?', whereArgs: [id]);

  Future<int> allocateEStampSerial(int cityVendorId) async {
    final db = await database;
    return db.transaction((txn) async {
      final rows = await txn.query('space_estamp_city_vendors',
        columns: ['next_serial'], where: 'id = ?', whereArgs: [cityVendorId], limit: 1);
      if (rows.isEmpty) throw StateError('Selected city/vendor could not be found.');
      final serial = rows.first['next_serial'] as int;
      await txn.update('space_estamp_city_vendors', {'next_serial': serial + 1},
        where: 'id = ?', whereArgs: [cityVendorId]);
      return serial;
    });
  }

  Future<void> terminateAgreement(
    int id, {
    required String terminationDate,
    String reason = '',
  }) async {
    final date = terminationDate.trim();
    if (date.isEmpty) {
      throw const FormatException('Termination date is required.');
    }
    if (reason.trim().isEmpty) {
      throw const FormatException('Termination reason is required.');
    }
    await (await database).update(
      'space_agreements',
      {
        'status': 'Terminated',
        'termination_date': date,
        'termination_reason': reason.trim(),
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> reinstateAgreement(int id) async {
    final db = await database;
    final rows = await db.query(
      'space_agreements',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return;
    final row = rows.first;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final agreementDate = DateTime.tryParse(row['agreement_date']?.toString() ?? '');
    final explicitEndDate = DateTime.tryParse(row['end_date']?.toString() ?? '');
    final years = int.tryParse(row['term_years']?.toString() ?? '') ?? 10;
    var status = 'Draft';
    if (agreementDate != null) {
      final agreementDay = DateTime(agreementDate.year, agreementDate.month, agreementDate.day);
      final expiry = explicitEndDate != null
          ? DateTime(explicitEndDate.year, explicitEndDate.month, explicitEndDate.day)
          : DateTime(agreementDate.year + years, agreementDate.month, agreementDate.day);
      if (today.isBefore(agreementDay)) {
        status = 'Draft';
      } else if (!today.isBefore(expiry)) {
        status = 'Expired';
      } else {
        status = 'Active';
      }
    }
    await db.update(
      'space_agreements',
      {
        'status': status,
        'termination_date': '',
        'termination_reason': '',
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteAgreement(int id) async {
    await (await database).delete('space_agreements', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, Object?>>> getItems({String? fileType}) async {
    final db = await database;
    return db.query(
      _tableName,
      where: fileType == 'book'
          ? "file_type = ? AND lower(file_name) LIKE '%.pdf'"
          : (fileType == null ? null : 'file_type = ?'),
      whereArgs: fileType == null ? null : [fileType],
      orderBy: 'added_at DESC',
    );
  }

  Future<void> addFile(File source, String originalName) async {
    final extension = p.extension(originalName).toLowerCase();
    const bookExtensions = {'.pdf'};
    if (!bookExtensions.contains(extension)) {
      throw const FormatException('Supported format: PDF.');
    }
    if (!await source.exists()) throw Exception('Selected file could not be found.');

    final db = await database;
    final destinationDirectory = await filesDirectory;
    final safeName = '${DateTime.now().microsecondsSinceEpoch}_${p.basename(originalName)}';
    final destination = File(p.join(destinationDirectory.path, safeName));

    try {
      final copied = await source.copy(destination.path);
      final fileSize = await copied.length();
      await db.insert(_tableName, {
        'title': p.basenameWithoutExtension(originalName),
        'file_name': originalName,
        'file_path': copied.path,
        'file_type': 'book',
        'file_size': fileSize,
        'added_at': DateTime.now().toIso8601String(),
        'last_page': 1,
      });
    } catch (_) {
      if (await destination.exists()) await destination.delete();
      rethrow;
    }
  }

  Future<List<Map<String, Object?>>> getCollections() async =>
      (await database).query(_collectionsTable, orderBy: 'name COLLATE NOCASE');

  Future<int> createCollection(String name) async {
    final clean = name.trim();
    if (clean.isEmpty) throw const FormatException('Folder name is required.');
    return (await database).insert(_collectionsTable, {'name': clean, 'created_at': DateTime.now().toIso8601String()});
  }

  Future<void> renameCollection(int id, String name) async {
    final clean = name.trim();
    if (clean.isEmpty) throw const FormatException('Folder name is required.');
    await (await database).update(_collectionsTable, {'name': clean}, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteCollection(int id) async {
    final db = await database;
    final rows = await db.query(_collectionsTable, where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return;
    final record = Map<String,dynamic>.from(rows.first);
    final links = await db.query(_collectionItemsTable, where: 'collection_id = ?', whereArgs: [id]);
    await RecycleBinService.archive(
      type: 'Space Folder', title: record['name']?.toString() ?? 'Folder',
      table: 'space_collections', id: id, record: record,
      related: links.map((e) => Map<String,dynamic>.from(e)).toList(),
    );
    await db.transaction((txn) async {
      await txn.delete(_collectionItemsTable, where: 'collection_id = ?', whereArgs: [id]);
      await txn.delete(_collectionsTable, where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<void> restoreArchivedSpaceCollection(
    Map<String, dynamic> record, List<Map<String, dynamic>> related,
  ) async {
    final db = await database;
    await db.transaction((txn) async {
      final existing = await txn.query(_collectionsTable, where: 'id = ?', whereArgs: [record['id']], limit: 1);
      if (existing.isNotEmpty) throw StateError('This Space folder already exists.');
      await txn.insert(_collectionsTable, record);
      for (final link in related) {
        await txn.insert(_collectionItemsTable, link);
      }
    });
  }

  Future<void> moveItemToCollection(int itemId, int? collectionId) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete(_collectionItemsTable, where: 'item_id = ?', whereArgs: [itemId]);
      if (collectionId != null) {
        await txn.insert(_collectionItemsTable, {
          'collection_id': collectionId,
          'item_id': itemId,
          'added_at': DateTime.now().toIso8601String(),
        });
      }
    });
  }

  Future<Map<String, Object>> getStorageInformation() async {
    final row = await (await database).rawQuery(
      "SELECT COUNT(*) AS total_count, "
      "COALESCE(SUM(file_size), 0) AS total_bytes, "
      "SUM(CASE WHEN file_type = 'book' THEN 1 ELSE 0 END) AS book_count "
      "FROM $_tableName",
    );
    final value = row.first;
    return {
      'total_count': (value['total_count'] as int?) ?? 0,
      'total_bytes': (value['total_bytes'] as int?) ?? 0,
      'book_count': (value['book_count'] as int?) ?? 0,
    };
  }

  Future<void> saveReadingPage(int id, int page) async {
    final db = await database;
    await db.update(
      _tableName,
      {'last_page': page < 1 ? 1 : page},
      where: 'id = ?',
      whereArgs: [id],
    );
  }


  Future<void> deleteItem(Map<String, Object?> item) async {
    final db = await database;
    final id = item['id'] as int;
    final record = Map<String, dynamic>.from(item);
    // Keep the original media file in Space storage until the central Recycle Bin expires or the user permanently deletes it.
    await RecycleBinService.archive(
      type: 'Space ${item['file_type'] ?? 'media'}',
      title: (item['title'] ?? item['file_name'] ?? 'Space item').toString(),
      table: 'space_items',
      id: id,
      record: record,
    );
    await db.delete(_tableName, where: 'id = ?', whereArgs: [id]);
  }

  /// Restores a deleted Space item into the independent space.db database.
  /// The archive envelope itself remains in the finance Recycle Bin.
  Future<void> restoreArchivedSpaceItem(Map<String, dynamic> record) async {
    final db = await database;
    final id = (record['id'] as num?)?.toInt();
    if (id == null || id <= 0) {
      throw Exception('The archived Space item has an invalid ID.');
    }
    final existing = await db.query(
      _tableName,
      columns: ['id'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      throw Exception('This Space item already exists.');
    }
    await db.insert(_tableName, record);
  }

  /// Closes the database before a whole-app backup/restore operation.
  Future<void> closeForBackupOrRestore() async {
    final db = _database;
    _database = null;
    _opening = null;
    if (db != null && db.isOpen) await db.close();
  }

  /// Copies the complete module payload into a caller-owned full-app backup.
  /// The caller is responsible for placing this folder inside the single app backup.
  Future<void> copyIntoFullBackup(Directory backupRoot) async {
    await closeForBackupOrRestore();
    final source = await spaceDirectory;
    final destination = Directory(p.join(backupRoot.path, 'my_space'));
    if (await destination.exists()) await destination.delete(recursive: true);
    await destination.create(recursive: true);
    await for (final entity in source.list(recursive: true, followLinks: false)) {
      final relative = p.relative(entity.path, from: source.path);
      final targetPath = p.join(destination.path, relative);
      if (entity is Directory) {
        await Directory(targetPath).create(recursive: true);
      } else if (entity is File) {
        await Directory(p.dirname(targetPath)).create(recursive: true);
        await entity.copy(targetPath);
      }
    }
    // Verify every source file was copied completely before reporting success.
    await for (final entity in source.list(recursive: true, followLinks: false)) {
      if (entity is File) {
        final relative = p.relative(entity.path, from: source.path);
        final copied = File(p.join(destination.path, relative));
        if (!await copied.exists() || await copied.length() != await entity.length()) {
          throw FileSystemException('Space backup verification failed', copied.path);
        }
      }
    }
  }

  /// Restores the module payload supplied by the full-app restore process.
  Future<void> restoreFromFullBackup(Directory backupRoot) async {
    await closeForBackupOrRestore();
    final source = Directory(p.join(backupRoot.path, 'my_space'));
    if (!await source.exists()) return; // Older backups may not contain a Space.
    final destination = await spaceDirectory;
    final staging = Directory('${destination.path}_restore_tmp');
    if (await staging.exists()) await staging.delete(recursive: true);
    await staging.create(recursive: true);
    try {
      await for (final entity in source.list(recursive: true, followLinks: false)) {
        final relative = p.relative(entity.path, from: source.path);
        final targetPath = p.join(staging.path, relative);
        if (entity is Directory) {
          await Directory(targetPath).create(recursive: true);
        } else if (entity is File) {
          await Directory(p.dirname(targetPath)).create(recursive: true);
          await entity.copy(targetPath);
        }
      }
      final previous = Directory('${destination.path}_restore_previous');
      if (await previous.exists()) await previous.delete(recursive: true);
      final hadPrevious = await destination.exists();
      if (hadPrevious) await destination.rename(previous.path);
      try {
        await staging.rename(destination.path);
        if (await previous.exists()) await previous.delete(recursive: true);
      } catch (_) {
        if (await destination.exists()) await destination.delete(recursive: true);
        if (hadPrevious && await previous.exists()) {
          await previous.rename(destination.path);
        }
        rethrow;
      }
    } catch (_) {
      if (await staging.exists()) await staging.delete(recursive: true);
      rethrow;
    }
  }
}
