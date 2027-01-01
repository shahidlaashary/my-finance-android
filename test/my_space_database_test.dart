import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import 'package:my_finance/modules/space/documents/services/documents_service.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/database/database_schema.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late MySpaceService space;
  late Database database;
  late DocumentsService documents;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    root = await Directory.systemTemp.createTemp('my_space_database_test_');
    space = MySpaceService.forTesting(
      documentsDirectoryProvider: () async => root,
    );
    database = await space.database;
    documents = DocumentsService.forTesting(
      databaseProvider: () async => database,
    );
  });

  tearDown(() async {
    await space.closeForBackupOrRestore();
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('creates Workspace, Catalog and Content ID tables in workspace.db', () async {
    // The Content ID schema must be safe to ensure on an existing shared DB.
    await DatabaseSchema.create(database, DatabaseSchema.version);
    final rows = await database.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    );
    final tables = rows.map((row) => row['name']).whereType<String>().toSet();

    expect(tables, containsAll([
      'work_agreements',
      'agreement_templates',
      'agreement_template_exclusions',
      'estamp_vendors',
      'vendor_stamps',
      'estamp_inactive_vendors',
      'documents',
      'creators',
      'releases',
      // The unified creator schema replaces all former split role tables.
      'release_tracks',
      'compositions',
      'royalty_records',
    ]));
    final agreementColumns = await database.rawQuery('PRAGMA table_info(work_agreements)');
    final agreementColumnNames = agreementColumns.map((column) => column['name']).whereType<String>().toSet();
    expect(agreementColumnNames, contains('reason'));
    expect(agreementColumnNames, isNot(contains('category')));

    expect(tables, containsAll(['media_files', 'media_metadata', 'processing_jobs', 'fingerprints', 'fingerprint_segments', 'fingerprint_indexes', 'comparison_histories', 'composition_fingerprints', 'composition_match_histories', 'activity_logs', 'metadata']));
    expect(tables, isNot(contains('ai_music_projects')));
    expect(tables, isNot(contains('space_estamp_inactive_vendors')));
    expect(tables, isNot(contains('artists')));
    expect(tables, isNot(contains('artist_roles')));
    expect(tables, isNot(contains('catalog_contributors')));
    expect(tables, isNot(contains('contributor_roles')));
    expect(tables, isNot(contains('agreement_stamps')));

    final vendorStampColumns = await database.rawQuery('PRAGMA table_info(vendor_stamps)');
    final vendorStampColumnNames = vendorStampColumns
        .map((column) => column['name'])
        .whereType<String>()
        .toSet();
    expect(vendorStampColumnNames, contains('vendor_id'));
    expect(vendorStampColumnNames, isNot(contains('vendor_city_id')));
    final vendorStampForeignKeys = await database.rawQuery('PRAGMA foreign_key_list(vendor_stamps)');
    expect(vendorStampForeignKeys, hasLength(1));
    expect(vendorStampForeignKeys.single['table'], 'estamp_vendors');
    expect(vendorStampForeignKeys.single['from'], 'vendor_id');

    final templates = await database.query('agreement_templates');
    expect(templates, hasLength(1));
    expect(templates.single['title'], 'Music Rights Agreement');

    final vendors = await space.getEStampVendorCities();
    expect(vendors, isNotEmpty);
  });

  test('reopens the shared database with Content ID and Catalog schemas intact', () async {
    await space.closeForBackupOrRestore();
    database = await space.database;
    final rows = await database.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    );
    final tables = rows.map((row) => row['name']).whereType<String>().toSet();
    expect(tables, containsAll([
      'media_files',
      'fingerprints',
      'processing_jobs',
      'release_tracks',
      'rights_claims',
    ]));
  });

  test('persists agreements and derives active status from the agreement date', () async {
    final today = DateTime.now();
    final agreementDate = DateTime(today.year, today.month, today.day)
        .subtract(const Duration(days: 1));
    final id = await space.saveAgreement({
      'title': 'Test Rights Agreement',
      'reason': 'Music Rights',
      'party_one': 'Rights Holder',
      'party_two': 'Digital Partner',
      'agreement_date': agreementDate.toIso8601String().split('T').first,
      'term_years': '10',
    });

    final agreements = await space.getAgreements();
    final saved = agreements.singleWhere((row) => row['id'] == id);
    expect(saved['title'], 'Test Rights Agreement');
    expect(saved['reason'], 'Music Rights');
    expect(saved.containsKey('category'), isFalse);
    expect(saved['status'], 'Active');

    await space.terminateAgreement(
      id,
      terminationDate: DateTime.now().toIso8601String().split('T').first,
      reason: 'Mutual Agreement',
    );
    expect((await space.getAgreements()).single['status'], 'Terminated');
  });

  test('Space documents support CRUD, category filters and favorites', () async {
    final now = DateTime.now();
    final future = now.add(const Duration(days: 10));
    final expired = now.subtract(const Duration(days: 2));

    final passportId = await documents.addDocument(SpaceDocumentModel(
      title: 'Passport',
      category: 'Identity',
      documentNumber: 'P-100',
      expiryDate: future,
      reminderDays: 30,
      createdAt: now,
      updatedAt: now,
    ));
    await documents.addDocument(SpaceDocumentModel(
      title: 'Old Permit',
      category: 'Permits',
      expiryDate: expired,
      createdAt: now,
      updatedAt: now,
    ));

    expect(await documents.getDocuments(category: 'Identity'), hasLength(1));
    expect(await documents.getDocuments(filter: 'Expiring Soon'), hasLength(1));
    expect(await documents.getDocuments(filter: 'Expired'), hasLength(1));

    final passport = (await documents.getDocuments()).singleWhere(
      (item) => item.id == passportId,
    );
    await documents.toggleFavorite(passport);
    expect(
      (await documents.getDocuments(filter: 'Favorites')).single.title,
      'Passport',
    );

    await documents.updateDocument(SpaceDocumentModel(
      id: passportId,
      title: 'Updated Passport',
      category: 'Identity',
      documentNumber: 'P-200',
      expiryDate: future,
      reminderDays: 45,
      isFavorite: true,
      createdAt: passport.createdAt,
      updatedAt: DateTime.now(),
    ));
    final updated = (await documents.getDocuments()).singleWhere(
      (item) => item.id == passportId,
    );
    expect(updated.title, 'Updated Passport');
    expect(updated.documentNumber, 'P-200');
    expect(updated.reminderDays, 45);
  });
}
