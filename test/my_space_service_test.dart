import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/database/database_schema.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Directory tempDirectory;
  late MySpaceService service;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempDirectory = await Directory.systemTemp.createTemp('my_space_db_test_');
    service = MySpaceService.forTesting(
      documentsDirectoryProvider: () async => tempDirectory,
    );
  });

  tearDown(() async {
    await service.closeForBackupOrRestore();
    if (await tempDirectory.exists()) {
      await tempDirectory.delete(recursive: true);
    }
  });

  test('initializes Workspace, Agreements, Documents, Catalog and Content ID tables in workspace.db', () async {
    final db = await service.database;
    expect(db.path.endsWith('workspace.db'), isTrue);
    await DatabaseSchema.create(db, DatabaseSchema.version);
    final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    );
    final tables = rows.map((row) => row['name']).toSet();

    final agreementColumns = await db.rawQuery('PRAGMA table_info(work_agreements)');
    final agreementColumnNames = agreementColumns
        .map((column) => column['name']?.toString())
        .whereType<String>()
        .toSet();
    expect(agreementColumnNames, containsAll([
      'first_party_role',
      'second_party_role',
      'first_party_sign',
      'second_party_sign',
      'first_party_signed',
      'second_party_signed',
      'template_id',
      'template_body_snapshot',
      'vendor_name',
      'vendor_province',
      'vendor_province_code',
      'vendor_city',
      'vendor_city_code',
      'court_office_shop',
      'vendor_serial',
      'vendor_city_id',
      'language',
    ]));

    final vendorColumns = await db.rawQuery('PRAGMA table_info(estamp_vendors)');
    expect(
      vendorColumns.map((column) => column['name']),
      containsAll(['vendor_code', 'serial']),
    );
    expect(
      vendorColumns.map((column) => column['name']),
      isNot(contains('next_serial')),
    );

    final templateColumns = await db.rawQuery('PRAGMA table_info(agreement_templates)');
    expect(
      templateColumns.map((column) => column['name']),
      contains('language'),
    );

    expect(tables, containsAll([
      'work_agreements',
      'agreement_templates',
      'estamp_vendors',
      'estamp_vendor_code_sequence',
      'estamp_inactive_vendors',
      'documents',
      'creators',
      'releases',
      // The unified creator schema replaces all former split role tables.
      'release_tracks',
      'compositions',
      'royalty_records',
    ]));
    expect(tables, isNot(contains('space_estamp_inactive_vendors')));
    expect(tables, isNot(contains('artists')));
    expect(tables, isNot(contains('artist_roles')));
    expect(tables, isNot(contains('catalog_contributors')));
    expect(tables, isNot(contains('contributor_roles')));
    expect(tables, isNot(contains('space_estamp_identifiers')));
    expect(tables, containsAll(['media_files', 'media_metadata', 'processing_jobs', 'fingerprints', 'fingerprint_segments', 'fingerprint_indexes', 'comparison_histories', 'activity_logs', 'metadata']));
  });

  test('enforces vendor name and city-code uniqueness', () async {
    final firstVendorId = await service.addEStampVendorCity(
      vendorName: 'Test Vendor',
      city: 'Test Town',
      cityCode: 'TST',
      province: 'Punjab',
      provinceCode: 'PB',
    );

    await expectLater(
      service.addEStampVendorCity(
        vendorName: 'test vendor',
        city: 'test town',
        cityCode: 'TST',
        province: 'Punjab',
        provinceCode: 'PB',
      ),
      throwsFormatException,
    );

    await expectLater(
      service.addEStampVendorCity(
        vendorName: 'Another Vendor',
        city: 'Different Town',
        cityCode: 'TST',
        province: 'Punjab',
        provinceCode: 'PB',
      ),
      throwsFormatException,
    );

    final secondVendorId = await service.addEStampVendorCity(
      vendorName: 'Second Vendor',
      city: 'Test Town',
      cityCode: 'IGNORED',
      province: 'Punjab',
      provinceCode: 'PB',
    );
    final vendors = await service.getEStampVendorCities();
    final first = vendors.singleWhere((row) => row['id'] == firstVendorId);
    final second = vendors.singleWhere((row) => row['id'] == secondVendorId);
    expect(first['city_code'], 'TST');
    expect(second['city_code'], 'TST');
    expect(first['serial'], 500);
    expect(second['serial'], 500);
    expect(first['vendor_code'], '31');
    expect(second['vendor_code'], '32');
  });

  test('uses independent vendor serials and stable vendor barcode codes', () async {
    final vendorId = await service.addEStampVendorCity(
      vendorName: 'Serial Test Vendor',
      city: 'Serial Test City',
      cityCode: 'SER',
      province: 'Punjab',
      provinceCode: 'PB',
      startingSerial: 25,
    );

    final secondVendorId = await service.addEStampVendorCity(
      vendorName: 'Second Serial Test Vendor',
      city: 'Serial Test City',
      cityCode: 'SER',
      province: 'Punjab',
      provinceCode: 'PB',
    );

    final vendorsBeforeAllocation = await service.getEStampVendorCities();
    final vendor = vendorsBeforeAllocation
        .singleWhere((row) => row['id'] == vendorId);
    final secondVendor = vendorsBeforeAllocation
        .singleWhere((row) => row['id'] == secondVendorId);
    expect(vendor['serial'], 25);
    expect(secondVendor['serial'], 500);
    expect(vendor['vendor_code'], '31');
    expect(secondVendor['vendor_code'], '32');

    expect(await service.allocateEStampSerial(vendorId), 25);
    expect(await service.allocateEStampSerial(secondVendorId), 500);
    expect(await service.allocateEStampSerial(vendorId), 26);
    expect(await service.allocateEStampSerial(secondVendorId), 501);

    final vendorsAfterAllocation = await service.getEStampVendorCities();
    final updatedVendor = vendorsAfterAllocation
        .singleWhere((row) => row['id'] == vendorId);
    final updatedSecondVendor = vendorsAfterAllocation
        .singleWhere((row) => row['id'] == secondVendorId);
    expect(updatedVendor['serial'], 27);
    expect(updatedSecondVendor['serial'], 502);
  });

  test('prevents deleting a vendor linked to an E-Stamp Agreement', () async {
    final vendorId = await service.addEStampVendorCity(
      vendorName: 'Protected Vendor',
      city: 'Protected Town',
      cityCode: 'PRT',
      province: 'Punjab',
      provinceCode: 'PB',
    );
    final stampId = 'PB-PRT-0123456789ABCDEF';
    final vendor = (await service.getEStampVendorCities())
        .singleWhere((row) => row['id'] == vendorId);
    final barcode = '${vendor['vendor_code']}-PB-PRT-1001';
    final metadata = base64Encode(utf8.encode(jsonEncode({
      'id': stampId,
      'barcode_value': barcode,
      'vendor_city_id': vendorId,
      'vendor_serial': 1001,
    })));
    await service.saveAgreement({
      'title': 'E-Stamp',
      'template_title_snapshot': 'E-Stamp',
      'notes': '[[ESTAMP_DATA:$metadata]]',
      'vendor_city_id': vendorId,
      'vendor_name': 'Protected Vendor',
      'vendor_province': 'Punjab',
      'vendor_province_code': 'PB',
      'vendor_city': 'Protected Town',
      'vendor_city_code': 'PRT',
      'e_stamp_id': stampId,
      'barcode_value': barcode,
    });

    await expectLater(
      service.deleteEStampVendorCity(vendorId),
      throwsStateError,
    );
  });

  test('creates, terminates and reinstates an agreement in workspace.db', () async {
    final id = await service.saveAgreement({
      'title': 'Test Rights Agreement',
      'party_one': 'Rights Holder',
      'party_two': 'Label',
      'agreement_date': '2026-01-01',
      'term_years': '10',
      'status': 'Draft',
    });

    var records = await service.getAgreements();
    expect(records, hasLength(1));
    expect(records.single['id'], id);
    expect(records.single['title'], 'Test Rights Agreement');

    await service.terminateAgreement(
      id,
      terminationDate: '2026-03-01',
      reason: 'Mutual Agreement',
    );
    records = await service.getAgreements();
    expect(records.single['status'], 'Terminated');
    expect(records.single['termination_reason'], 'Mutual Agreement');

    await service.reinstateAgreement(id);
    records = await service.getAgreements();
    expect(records.single['termination_date'], '');
    expect(records.single['termination_reason'], '');
    expect(records.single['status'], 'Active');
  });

  test('persists renamed first and second party fields in the agreement database row', () async {
    final id = await service.saveAgreement({
      'title': 'Agreement Field Persistence Test',
      'template_id': 1,
      'template_title_snapshot': 'General',
      'template_body_snapshot': 'I, {{first_party}}, son of {{father_name}}.',
      'party_one': 'First Person',
      'party_two': 'Second Person',
      'label_name': 'Example Label',
      'address': 'Dera Ghazi Khan',
      'territory': 'Pakistan',
      'term_years': '5',
      'track_details': '[{"track_title":"Track One"}]',
      'agreement_date': '2026-12-12',
      'first_party_role': 'Authorized Representative',
      'second_party_role': 'Exclusive Rights Licensee',
      'first_party_signed': '2026-12-12',
      'second_party_signed': '2026-12-13',
      'witness_name': 'Witness Person',
      'first_party_sign': 'first-signature',
      'second_party_sign': 'second-signature',
      'notes': '[[AGREEMENT_DATA:sample-metadata]]',
      'vendor_name': 'Vendor Snapshot Name',
      'vendor_province': 'Punjab',
      'vendor_province_code': 'PB',
      'vendor_city': 'Multan',
      'vendor_city_code': 'MUL',
      'court_office_shop': 'District Courts',
      'vendor_serial': 3001,
      'vendor_city_id': 7,
    });
    final rows = await service.getAgreements();
    final saved = rows.singleWhere((row) => row['id'] == id);
    expect(saved['template_id'], 1);
    expect(saved['template_title_snapshot'], 'General');
    expect(saved['template_body_snapshot'], 'I, {{first_party}}, son of {{father_name}}.');
    expect(saved['party_one'], 'First Person');
    expect(saved['party_two'], 'Second Person');
    expect(saved['label_name'], 'Example Label');
    expect(saved['address'], 'Dera Ghazi Khan');
    expect(saved['territory'], 'Pakistan');
    expect(saved['term_years'], '5');
    expect(saved['track_details'], '[{"track_title":"Track One"}]');
    expect(saved['agreement_date'], '2026-12-12');
    expect(saved['first_party_role'], 'Authorized Representative');
    expect(saved['second_party_role'], 'Exclusive Rights Licensee');
    expect(saved['first_party_sign'], 'first-signature');
    expect(saved['second_party_sign'], 'second-signature');
    expect(saved['first_party_signed'], '2026-12-12');
    expect(saved['second_party_signed'], '2026-12-13');
    expect(saved['witness_name'], 'Witness Person');
    expect(saved['notes'], '[[AGREEMENT_DATA:sample-metadata]]');
    expect(saved['vendor_name'], 'Vendor Snapshot Name');
    expect(saved['vendor_province'], 'Punjab');
    expect(saved['vendor_province_code'], 'PB');
    expect(saved['vendor_city'], 'Multan');
    expect(saved['vendor_city_code'], 'MUL');
    expect(saved['court_office_shop'], 'District Courts');
    expect(saved['vendor_serial'], 3001);
    expect(saved['vendor_city_id'], 7);
  });

  test('rejects an agreement without a title', () async {
    await expectLater(
      service.saveAgreement({'title': '   '}),
      throwsFormatException,
    );
    expect(await service.getAgreements(), isEmpty);
  });
}
