import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/database/database_schema.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Directory tempDirectory;
  late MySpaceService service;

  setUp(() async {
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

  test('initializes Space, Agreements, Documents, Catalog and Content ID tables in space.db', () async {
    final db = await service.database;
    await DatabaseSchema.create(db, DatabaseSchema.version);
    final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    );
    final tables = rows.map((row) => row['name']).toSet();

    final agreementColumns = await db.rawQuery('PRAGMA table_info(space_agreements)');
    final agreementColumnNames = agreementColumns
        .map((column) => column['name']?.toString())
        .whereType<String>()
        .toSet();
    expect(agreementColumnNames, containsAll([
      'first_party_role',
      'second_party_role',
      'template_id',
      'template_body_snapshot',
    ]));

    expect(tables, containsAll([
      'space_items',
      'space_agreements',
      'agreement_templates',
      'estamp_vendors',
      'estamp_inactive_vendors',
      'space_documents',
      'artists',
      'releases',
      'release_tracks',
      'compositions',
      'royalty_records',
    ]));
    expect(tables, isNot(contains('space_estamp_inactive_vendors')));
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
    expect(second['next_serial'], isNot(first['next_serial']));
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
    final barcode = 'PB-PRT-1001';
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
      'e_stamp_id': stampId,
      'barcode_value': barcode,
    });

    await expectLater(
      service.deleteEStampVendorCity(vendorId),
      throwsStateError,
    );
  });

  test('creates, terminates and reinstates an agreement in space.db', () async {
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

  test('persists first and second party roles in the agreement database row', () async {
    final id = await service.saveAgreement({
      'title': 'Role Persistence Test',
      'template_id': 1,
      'first_party_role': 'Authorized Representative',
      'second_party_role': 'Exclusive Rights Licensee',
    });
    final rows = await service.getAgreements();
    final saved = rows.singleWhere((row) => row['id'] == id);
    expect(saved['template_id'], 1);
    expect(saved['first_party_role'], 'Authorized Representative');
    expect(saved['second_party_role'], 'Exclusive Rights Licensee');
  });

  test('rejects an agreement without a title', () async {
    await expectLater(
      service.saveAgreement({'title': '   '}),
      throwsFormatException,
    );
    expect(await service.getAgreements(), isEmpty);
  });
}
