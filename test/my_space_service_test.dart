import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';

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

  test('initializes Space, Agreements, Documents and Catalog tables in space.db', () async {
    final db = await service.database;
    final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    );
    final tables = rows.map((row) => row['name']).toSet();

    expect(tables, containsAll([
      'space_items',
      'space_agreements',
      'agreement_templates',
      'space_estamp_city_vendors',
      'space_documents',
      'artists',
      'releases',
      'release_tracks',
      'compositions',
      'royalty_records',
    ]));
    expect(tables, isNot(contains('media_files')));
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

  test('rejects an agreement without a title', () async {
    await expectLater(
      service.saveAgreement({'title': '   '}),
      throwsFormatException,
    );
    expect(await service.getAgreements(), isEmpty);
  });
}
