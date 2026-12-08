import 'package:flutter_test/flutter_test.dart';
import 'package:my_finance/modules/space/catalog/services/catalog_database_schema.dart';
import 'package:my_finance/modules/space/catalog/services/rights_management_service.dart';
import 'package:my_finance/modules/space/catalog/services/rights_reports_service.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database database;
  late RightsManagementService rights;
  late RightsReportsService reports;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    database = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await database.execute('PRAGMA foreign_keys = ON');
    await CatalogDatabaseSchema.ensure(database);
    rights = RightsManagementService(databaseProvider: () async => database);
    reports = RightsReportsService(databaseProvider: () async => database);
  });

  tearDown(() async => database.close());

  test('Rights reports read holders, claims and evidence from Catalog database', () async {
    await rights.createHolder(name: 'Catalog Holder', type: 'person');
    final claimId = await rights.createClaim(
      claimType: 'copyright',
      assetType: 'release_track',
      assetId: 'track-report',
      claimantName: 'Catalog Holder',
      title: 'Catalog claim',
      description: 'Rights report test',
    );
    await rights.createClaimEvidence(
      claimId: claimId,
      evidenceType: 'document',
      title: 'Signed authorization',
      filePath: '/catalog/authorization.pdf',
    );

    final summary = await reports.load();
    expect(summary.holders, 1);
    expect(summary.totalClaims, 1);
    expect(summary.openClaims, 0);
    expect(summary.evidenceItems, 1);
    expect(summary.recentEvidence.single['title'], 'Signed authorization');
    expect(summary.recentEvidence.single['claim_title'], 'Catalog claim');
  });
}
