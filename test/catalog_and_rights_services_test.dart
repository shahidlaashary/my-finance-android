import 'package:flutter_test/flutter_test.dart';
import 'package:my_finance/modules/space/catalog/services/catalog_service.dart';
import 'package:my_finance/modules/space/catalog/services/composition_service.dart';
import 'package:my_finance/modules/space/industry_partners/services/industry_partners_service.dart';
import 'package:my_finance/modules/space/catalog/services/catalog_database_schema.dart';
import 'package:my_finance/modules/space/rights/services/rights_management_service.dart';
import 'package:my_finance/modules/space/content_id/infrastructure/database/database_schema.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Database database;
  late Database catalogDatabase;
  late CatalogService catalog;
  late IndustryPartnersService industryPartners;
  late CompositionService compositions;
  late RightsManagementService rights;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    database = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await database.execute('PRAGMA foreign_keys = ON');
    await DatabaseSchema.create(database, DatabaseSchema.version);
    // Capture Studio's schema before opening the Catalog test database. The
    // FFI in-memory factory may reuse the same named in-memory database path.
    final studioTables = await database.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'");
    catalogDatabase = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await catalogDatabase.execute('PRAGMA foreign_keys = ON');
    await CatalogDatabaseSchema.ensure(catalogDatabase);
    final catalogTables = await catalogDatabase.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'");
    const rightsTables = [
      'rights_holders',
      'ownership_records',
      'licenses',
      'rights_claims',
      'claim_evidence',
      'claim_events',
    ];
    for (final table in rightsTables) {
      expect(studioTables.any((row) => row['name'] == table), isFalse,
          reason: '$table must not be owned by Studio');
      expect(catalogTables.any((row) => row['name'] == table), isTrue,
          reason: '$table must be owned by Catalog');
    }
    catalog = CatalogService(databaseProvider: () async => catalogDatabase);
    industryPartners = IndustryPartnersService(databaseProvider: () async => catalogDatabase);
    compositions = CompositionService(databaseProvider: () async => catalogDatabase);
    rights = RightsManagementService(databaseProvider: () async => catalogDatabase);
    await rights.createHolder(name: 'Rights Holder A', type: 'person');
    await rights.createHolder(name: 'Rights Holder B', type: 'person');
  });

  tearDown(() async {
    await catalogDatabase.close();
    await database.close();
  });

  Future<List<Map<String, Object?>>> holders() => rights.holders();

  test('generates unique valid ISRCs from the catalog sequence', () async {
    final first = await catalog.nextReleaseTrackIsrc();
    final second = await catalog.nextReleaseTrackIsrc();
    expect(first, matches(RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}
    final compositionColumns = await catalogDatabase.rawQuery('PRAGMA table_info(compositions)');
    expect(compositionColumns.any((column) => column['name'] == 'composition_number'), isFalse);
    await catalog.saveContributor(displayName: 'Composer One');
    await catalog.saveContributor(displayName: 'Lyricist One');
    final contributors = await catalog.contributors();
    final composerId = contributors.firstWhere((row) => row['display_name'] == 'Composer One')['id']! as String;
    final lyricistId = contributors.firstWhere((row) => row['display_name'] == 'Lyricist One')['id']! as String;
    await catalog.setContributorRoles(composerId, ['Composer']);
    await catalog.setContributorRoles(lyricistId, ['Lyricist']);

    await industryPartners.createPublisher('Publisher One');
    final publisherOneId = (await industryPartners.publishers()).single['id']! as String;
    final id = await compositions.createComposition(
      title: 'Composition One',
      iswc: 'T-034.524.680-1',
      publisherId: publisherOneId,
      credits: {'composer': [composerId], 'lyricist': [lyricistId]},
    );
    final record = (await compositions.compositions()).single;
    expect(record['title'], 'Composition One');
    expect(record['iswc'], 'T-034.524.680-1');
    expect(record['publisher_name'], 'Publisher One');
    expect(record['composers'], 'Composer One');
    expect(record['lyricists'], 'Lyricist One');

    await industryPartners.createPublisher('Publisher Two');
    final publisherTwoId = (await industryPartners.publishers()).last['id']! as String;
    await compositions.updateComposition(id: id, title: 'Composition Updated', publisherId: publisherTwoId);
    expect((await compositions.compositions()).single['title'], 'Composition Updated');
    expect((await compositions.compositions()).single['publisher_name'], 'Publisher Two');
    expect((await compositions.creditsForComposition(id)), hasLength(2));

    await catalog.saveContributor(displayName: 'Composer Two');
    await catalog.saveContributor(displayName: 'Lyricist Two');
    final updatedContributors = await catalog.contributors();
    final composerTwoId = updatedContributors.firstWhere((row) => row['display_name'] == 'Composer Two')['id']! as String;
    final lyricistTwoId = updatedContributors.firstWhere((row) => row['display_name'] == 'Lyricist Two')['id']! as String;
    await catalog.setContributorRoles(composerTwoId, ['Composer']);
    await catalog.setContributorRoles(lyricistTwoId, ['Lyricist']);
    await compositions.replaceCompositionCredits(id, {
      'composer': [composerTwoId],
      'lyricist': [lyricistTwoId],
    });
    final replacedCredits = await compositions.creditsForComposition(id);
    expect(replacedCredits, hasLength(2));
    expect(replacedCredits.map((row) => row['contributor_id']).toSet(), {composerTwoId, lyricistTwoId});
    final updatedComposition = (await compositions.compositions()).single;
    expect(updatedComposition['composers'], 'Composer Two');
    expect(updatedComposition['lyricists'], 'Lyricist Two');
  });

  test('composition updates roll back metadata when contributor credit replacement fails', () async {
    await catalog.saveContributor(displayName: 'Original Composer');
    final contributorId = (await catalog.contributors()).single['id']! as String;
    await catalog.setContributorRoles(contributorId, ['Composer']);
    final id = await compositions.createComposition(
      title: 'Original Composition',
      credits: {'composer': [contributorId]},
    );

    await expectLater(
      compositions.updateComposition(
        id: id,
        title: 'Partially Updated Composition',
        publisherName: 'New Publisher',
        credits: {'composer': ['missing-contributor-id']},
      ),
      throwsA(anything),
    );

    final unchanged = (await compositions.compositions()).single;
    expect(unchanged['title'], 'Original Composition');
    expect(unchanged['publisher_name'], isNull);
    final credits = await compositions.creditsForComposition(id);
    expect(credits, hasLength(1));
    expect(credits.single['contributor_id'], contributorId);
  });

  test('updates Catalog artists, labels, companies and distributors', () async {
    await catalog.createArtist('Artist Old');
    final artist = (await catalog.artists()).single;
    await catalog.updateArtist(artist['id']! as String, 'Artist New', legalName: 'Legal Name', notes: 'Updated note');
    expect((await catalog.artists()).single['display_name'], 'Artist New');

    await industryPartners.createCompany('Company Old');
    final company = (await industryPartners.companies()).single;
    await industryPartners.createLabel('Label Old', companyId: company['id']! as String);
    final label = (await industryPartners.labels()).single;
    await industryPartners.updateLabel(label['id']! as String, 'Label New', companyId: company['id']! as String, notes: 'Label note');
    expect((await industryPartners.labels()).single['name'], 'Label New');
    await industryPartners.updateCompany(company['id']! as String, 'Company New', notes: 'Company note');
    expect((await industryPartners.companies()).single['name'], 'Company New');
    expect((await industryPartners.labels()).single['company_name'], 'Company New');

    await industryPartners.createDistributor('Distributor Old');
    final distributor = (await industryPartners.distributors()).single;
    await industryPartners.updateDistributor(distributor['id']! as String, 'Distributor New', website: 'https://example.com', contact: 'Contact', notes: 'Distributor note');
    expect((await industryPartners.distributors()).single['name'], 'Distributor New');
    expect((await industryPartners.distributors()).single['website'], 'https://example.com');
  });


  test('bulk deletes Industry Partner records through their own service', () async {
    await industryPartners.createCompany('Bulk Company');
    final companyId = (await industryPartners.companies()).single['id']! as String;
    await industryPartners.createLabel('Bulk Label', companyId: companyId);
    final labelId = (await industryPartners.labels()).single['id']! as String;
    await industryPartners.createDistributor('Bulk Distributor');
    final distributorId = (await industryPartners.distributors()).single['id']! as String;
    await industryPartners.createPublisher('Bulk Publisher');
    final publisherId = (await industryPartners.publishers()).single['id']! as String;

    await industryPartners.bulkDeleteRecords({
      'Label': [labelId],
      'Company': [companyId],
      'Distributor': [distributorId],
      'Publisher': [publisherId],
    });

    expect(await industryPartners.labels(), isEmpty);
    expect(await industryPartners.companies(), isEmpty);
    expect(await industryPartners.distributors(), isEmpty);
    expect(await industryPartners.publishers(), isEmpty);
  });

  test('does not create a release artist credits table', () async {
    final rows = await catalogDatabase.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'release_artists'",
    );
    expect(rows, isEmpty);
  });

  test('manages Store Territories and links multiple platforms to a release', () async {
    await rights.saveTerritory(name: 'North America', type: 'region');
    await rights.saveTerritory(name: 'Canada', type: 'country', parentRegion: 'North America');
    final territories = await rights.territories();
    final region = territories.firstWhere((row) => row['name'] == 'North America');
    final canada = territories.firstWhere((row) => row['name'] == 'Canada');

    await catalog.savePlatform(name: 'Spotify', type: 'streaming',
      website: 'https://spotify.com', active: true,
      territoryIds: [region['id'].toString(), canada['id'].toString()]);
    await catalog.savePlatform(name: 'Apple Music', type: 'streaming', active: true);
    final platforms = await catalog.platforms();
    expect(platforms.map((row) => row['name']).toSet(), containsAll({'Spotify', 'Apple Music'}));
    final spotify = platforms.firstWhere((row) => row['name'] == 'Spotify');
    final appleMusic = platforms.firstWhere((row) => row['name'] == 'Apple Music');
    expect(spotify['website'], 'https://spotify.com');
    expect(spotify['is_active'], 1);
    expect((await catalog.platformTerritoryIds(spotify['id'].toString())).toSet(),
      {region['id'].toString(), canada['id'].toString()});

    final releaseId = await catalog.createRelease(
      title: 'Platform-linked Release', releaseType: 'single');
    await catalog.replaceReleasePlatforms(releaseId, [
      spotify['id'].toString(), appleMusic['id'].toString(),
    ], distribution: {
      spotify['id'].toString(): {
        'scope': 'countries',
        'territoryIds': [canada['id'].toString()],
      },
      appleMusic['id'].toString(): {
        'scope': 'worldwide',
        'territoryIds': <String>[],
      },
    });
    expect((await catalog.releasePlatformIds(releaseId)).toSet(),
      {spotify['id'].toString(), appleMusic['id'].toString()});
    final savedDistribution = await catalog.releasePlatformTerritories(releaseId);
    expect(savedDistribution[spotify['id'].toString()], {
      'scope': 'countries',
      'territoryIds': [canada['id'].toString()],
    });
    expect(savedDistribution[appleMusic['id'].toString()]?['scope'], 'worldwide');

    await catalog.savePlatform(id: spotify['id'].toString(),
      name: 'Spotify', type: 'streaming', active: false,
      territoryIds: [canada['id'].toString()]);
    expect((await catalog.platforms()).firstWhere(
      (row) => row['id'] == spotify['id'])['is_active'], 0);
    expect(await catalog.platformTerritoryIds(spotify['id'].toString()),
      [canada['id'].toString()]);

    await rights.deleteTerritory(region['id'].toString());
    expect(await catalog.platformTerritoryIds(spotify['id'].toString()), isEmpty);

    await catalog.deletePlatform(appleMusic['id'].toString());
    expect((await catalog.releasePlatformIds(releaseId)),
      [spotify['id'].toString()]);
  });

  test('updates release and track catalog details', () async {
    await catalog.createRelease(title: 'Release Old', releaseType: 'single');
    final release = (await catalog.releaseCatalog()).single;
    await catalog.updateRelease(id: release['id']! as String, title: 'Release New', releaseType: 'ep', releaseDate: '2026-01-01');
    final updatedRelease = (await catalog.releaseCatalog()).single;
    expect(updatedRelease['title'], 'Release New');
    expect(updatedRelease['release_type'], 'ep');
    expect(updatedRelease['release_date'], '2026-01-01');

    await catalog.createReleaseTrack(
      title: 'Track Old', releaseId: release['id']! as String,
    );
    final track = (await catalog.releaseTracks(release['id']! as String)).single;
    await catalog.updateReleaseTrack(id: track['id']! as String, title: 'Track New', isrc: 'USABC1234567');
    await catalog.replaceReleaseTracks(release['id']! as String, [
      {
        'id': track['id'], 'title': 'Track Updated', 'isrc': 'USABC1234567',
        'mediaFileId': 'release_track_audio_1',
      },
    ]);
    final updatedTrack = (await catalog.releaseTracks(release['id']! as String)).single;
    expect(updatedTrack['id'], track['id']);
    expect(updatedTrack['title'], 'Track Updated');
    expect(updatedTrack['isrc'], 'USABC1234567');
    expect(updatedTrack['media_file_id'], 'release_track_audio_1');

  });

  test('links release composer and lyricist to contributors and feature artist to artist', () async {
    await catalog.saveContributor(displayName: 'Release Composer');
    await catalog.saveContributor(displayName: 'Release Lyricist');
    final contributors = await catalog.contributors();
    final composerId = contributors.firstWhere(
      (row) => row['display_name'] == 'Release Composer')['id']! as String;
    final lyricistId = contributors.firstWhere(
      (row) => row['display_name'] == 'Release Lyricist')['id']! as String;
    await catalog.setContributorRoles(composerId, ['Composer']);
    await catalog.setContributorRoles(lyricistId, ['Lyricist']);
    await catalog.createArtist('Release Feature Artist');
    final featureArtistId = (await catalog.artists()).single['id']! as String;
    final releaseId = await catalog.createRelease(
      title: 'Contributor Linked Release',
      releaseType: 'single',
    );

    await catalog.replaceReleaseTracks(releaseId, [
      {
        'title': 'Contributor Linked Track',
        'composerContributorId': composerId,
        'lyricistContributorId': lyricistId,
        'featureArtistId': featureArtistId,
      },
    ]);

    final track = (await catalog.releaseTracks(releaseId)).single;
    expect(track['composer_contributor_id'], composerId);
    expect(track['lyricist_contributor_id'], lyricistId);
    expect(track['feature_artist_id'], featureArtistId);
  });

  test('records release takedown requests without deleting the release', () async {
    await catalog.savePlatform(
      name: 'Takedown Store',
      type: 'streaming',
      active: true,
    );
    final platform = (await catalog.platforms())
        .firstWhere((row) => row['name'] == 'Takedown Store');
    final releaseId = await catalog.createRelease(
      title: 'Release With Takedown',
      releaseType: 'single',
    );
    await catalog.replaceReleasePlatforms(
      releaseId,
      [platform['id'].toString()],
    );

    final requestId = await catalog.createReleaseTakedownRequest(
      releaseId: releaseId,
      reason: 'Copyright issue',
      reasonDetails: 'Rights owner request',
      selectedPlatforms: [
        {'id': platform['id'], 'name': platform['name']},
      ],
    );
    var history = await catalog.releaseTakedownRequests(releaseId);
    expect(history, hasLength(1));
    expect(history.single['status'], 'requested');
    expect(history.single['reason_details'], 'Rights owner request');
    expect(history.single['selected_platforms'], [
      {'id': platform['id'], 'name': 'Takedown Store'},
    ]);
    expect((await catalog.releaseCatalog()).single['takedown_status'], 'requested');
    expect((await catalog.releaseCatalog()).single['id'], releaseId);

    await catalog.updateReleaseTakedownStatus(
      requestId: requestId,
      status: 'in_progress',
    );
    await expectLater(
      catalog.cancelReleaseTakedownRequest(requestId),
      throwsA(isA<StateError>()),
    );
    await catalog.updateReleaseTakedownStatus(
      requestId: requestId,
      status: 'completed',
    );
    expect((await catalog.releaseTakedownRequests(releaseId)).single['status'],
        'completed');

    final secondRequestId = await catalog.createReleaseTakedownRequest(
      releaseId: releaseId,
      reason: 'Incorrect metadata',
      selectedPlatforms: [
        {'id': platform['id'], 'name': platform['name']},
      ],
    );
    await catalog.cancelReleaseTakedownRequest(secondRequestId);
    history = await catalog.releaseTakedownRequests(releaseId);
    expect(history, hasLength(2));
    expect(history.first['status'], 'cancelled');
    expect(history.last['status'], 'completed');
    expect((await catalog.releaseCatalog()).single['id'], releaseId);
  });

  test('keeps composition contributor credits separate from artists and cleans release tracks', () async {
    await catalog.createArtist('Linked Artist');
    final artistId = (await catalog.artists()).single['id']! as String;
    await catalog.saveContributor(displayName: 'Linked Composer');
    final contributorId = (await catalog.contributors()).single['id']! as String;
    await catalog.setContributorRoles(contributorId, ['Composer']);
    final compositionId = await compositions.createComposition(
      title: 'Linked Composition', credits: {'composer': [contributorId]});
    await catalog.createRelease(title: 'Direct Delete Release', releaseType: 'single');
    await catalog.createRelease(title: 'Bulk Delete Release', releaseType: 'single');
    final releases = await catalog.releaseCatalog();
    final directReleaseId = releases.firstWhere(
      (row) => row['title'] == 'Direct Delete Release')['id']! as String;
    final bulkReleaseId = releases.firstWhere(
      (row) => row['title'] == 'Bulk Delete Release')['id']! as String;
    await catalog.createReleaseTrack(title: 'Direct Track', releaseId: directReleaseId);
    await catalog.createReleaseTrack(title: 'Bulk Track', releaseId: bulkReleaseId);

    await catalog.deleteCatalogRecord('Artist', artistId);
    final compositionCredits = await compositions.creditsForComposition(compositionId);
    expect(compositionCredits, hasLength(1));
    expect(compositionCredits.single['contributor_id'], contributorId);
    await catalog.deleteCatalogRecord('Release', directReleaseId);
    await catalog.bulkDeleteCatalogRecords({'Release': [bulkReleaseId]});
    expect(await catalogDatabase.query('release_tracks'), isEmpty);
    expect(await catalog.releaseCatalog(), isEmpty);
  });

  test('creates royalty records with calculated net amounts', () async {
    await catalog.createRoyalty(
      assetType: 'release_track',
      assetId: 'track-royalty-1',
      payeeName: 'Artist One',
      grossAmount: 1250,
      deductions: 150,
      currencyCode: 'usd',
      periodStart: '2026-01-01',
      periodEnd: '2026-01-31',
      status: 'pending',
      reference: 'STATEMENT-001',
    );
    final rows = await catalog.royalties();
    expect(rows, hasLength(1));
    expect(rows.single['currency_code'], 'USD');
    expect(rows.single['net_amount'], 1100);
    expect(rows.single['status'], 'pending');
  });

  test('rejects invalid royalty deductions and paid records without paid date', () async {
    await expectLater(
      catalog.createRoyalty(
        assetType: 'release_track',
        assetId: 'track-1',
        payeeName: 'Artist One',
        grossAmount: 100,
        deductions: 120,
        currencyCode: 'USD',
      ),
      throwsArgumentError,
    );
    await expectLater(
      catalog.createRoyalty(
        assetType: 'release_track',
        assetId: 'track-1',
        payeeName: 'Artist One',
        grossAmount: 100,
        currencyCode: 'USD',
        status: 'paid',
      ),
      throwsArgumentError,
    );
  });

  test('rejects overlapping ownership shares above 100 percent', () async {
    final ids = await holders();
    await rights.createOwnership(
      holderId: ids[0]['id']! as String,
      assetType: 'release_track',
      assetId: 'track-1',
      share: 60,
      territory: 'Worldwide',
    );

    await expectLater(
      rights.createOwnership(
        holderId: ids[1]['id']! as String,
        assetType: 'release_track',
        assetId: 'track-1',
        share: 50,
        territory: 'Worldwide',
      ),
      throwsA(isA<StateError>()),
    );
    expect((await rights.ownerships()).length, 1);
  });

  test('allows shares in non-overlapping territories and date periods', () async {
    final ids = await holders();
    await rights.createOwnership(
      holderId: ids[0]['id']! as String,
      assetType: 'release_track',
      assetId: 'track-2',
      share: 70,
      territory: 'United States',
      startDate: '2024-01-01',
      endDate: '2024-06-30',
    );
    await rights.createOwnership(
      holderId: ids[1]['id']! as String,
      assetType: 'release_track',
      assetId: 'track-2',
      share: 70,
      territory: 'United States',
      startDate: '2024-07-01',
      endDate: '2024-12-31',
    );
    await rights.createOwnership(
      holderId: ids[1]['id']! as String,
      assetType: 'release_track',
      assetId: 'track-2',
      share: 70,
      territory: 'Canada',
      startDate: '2024-01-01',
      endDate: '2024-12-31',
    );
    expect((await rights.ownerships()).length, 3);
  });

  test('rejects overlapping active exclusive licenses', () async {
    await rights.createLicense(
      assetType: 'release_track',
      assetId: 'track-license-1',
      licensor: 'Owner A',
      licensee: 'Platform A',
      usage: 'streaming',
      territory: 'Worldwide',
      startDate: '2025-01-01',
      endDate: '2025-12-31',
      exclusive: true,
    );

    await expectLater(
      rights.createLicense(
        assetType: 'release_track',
        assetId: 'track-license-1',
        licensor: 'Owner A',
        licensee: 'Platform B',
        usage: 'streaming',
        territory: 'United States',
        startDate: '2025-06-01',
        endDate: '2026-01-01',
        exclusive: true,
      ),
      throwsA(isA<StateError>()),
    );
    expect((await rights.licenses()).length, 1);
  });

  test('allows non-overlapping exclusive license periods', () async {
    await rights.createLicense(
      assetType: 'release_track',
      assetId: 'track-license-2',
      licensor: 'Owner A',
      licensee: 'Platform A',
      usage: 'streaming',
      territory: 'United States',
      startDate: '2025-01-01',
      endDate: '2025-06-30',
      exclusive: true,
    );
    await rights.createLicense(
      assetType: 'release_track',
      assetId: 'track-license-2',
      licensor: 'Owner A',
      licensee: 'Platform B',
      usage: 'streaming',
      territory: 'United States',
      startDate: '2025-07-01',
      endDate: '2025-12-31',
      exclusive: true,
    );
    expect((await rights.licenses()).length, 2);
  });

  test('rejects invalid license date ranges', () async {
    await expectLater(
      rights.createLicense(
        assetType: 'release_track',
        assetId: 'track-license-3',
        licensor: 'Owner A',
        licensee: 'Platform A',
        usage: 'streaming',
        territory: 'Worldwide',
        startDate: '2025-12-31',
        endDate: '2025-01-01',
        exclusive: true,
      ),
      throwsArgumentError,
    );
  });

  test('rejects invalid ownership date ranges', () async {
    final ids = await holders();
    await expectLater(
      rights.createOwnership(
        holderId: ids[0]['id']! as String,
        assetType: 'release_track',
        assetId: 'track-3',
        share: 20,
        territory: 'Worldwide',
        startDate: '2025-12-31',
        endDate: '2025-01-01',
      ),
      throwsArgumentError,
    );
  });

  test('normalizes claim type and priority before saving', () async {
    final id = await rights.createClaim(
      claimType: ' COPYRIGHT ',
      assetType: 'release_track',
      assetId: 'track-normalized',
      claimantName: 'Claimant',
      title: 'Copyright claim',
      description: 'Description',
      priority: ' HIGH ',
    );
    final saved = await rights.claim(id);
    expect(saved!['claim_type'], 'copyright');
    expect(saved['priority'], 'high');
  });

  test('rejects counterclaims against a different asset', () async {
    final parentId = await rights.createClaim(
      claimType: 'copyright',
      assetType: 'release_track',
      assetId: 'track-parent',
      claimantName: 'Claimant A',
      title: 'Original claim',
      description: 'Description',
    );
    await expectLater(
      rights.createClaim(
        claimType: 'ownership',
        assetType: 'release_track',
        assetId: 'track-other',
        claimantName: 'Claimant B',
        title: 'Counterclaim',
        description: 'Description',
        parentClaimId: parentId,
      ),
      throwsArgumentError,
    );
  });

  test('rejects evidence with malformed checksum or checksum without file', () async {
    final claimId = await rights.createClaim(
      claimType: 'copyright',
      assetType: 'release_track',
      assetId: 'track-evidence',
      claimantName: 'Claimant',
      title: 'Evidence claim',
      description: 'Description',
    );
    await expectLater(
      rights.createClaimEvidence(
        claimId: claimId,
        evidenceType: 'document',
        title: 'Bad checksum',
        filePath: '/tmp/evidence.pdf',
        checksumSha256: 'not-a-sha256',
      ),
      throwsArgumentError,
    );
    await expectLater(
      rights.createClaimEvidence(
        claimId: claimId,
        evidenceType: 'document',
        title: 'Checksum without file',
        checksumSha256: List.filled(64, 'a').join(),
      ),
      throwsArgumentError,
    );
    expect(await rights.claimEvidence(claimId), isEmpty);
  });

  test('removes evidence record and records removal event atomically', () async {
    final claimId = await rights.createClaim(
      claimType: 'copyright',
      assetType: 'release_track',
      assetId: 'track-evidence-remove',
      claimantName: 'Claimant',
      title: 'Evidence removal claim',
      description: 'Description',
    );
    await rights.createClaimEvidence(
      claimId: claimId,
      evidenceType: 'document',
      title: 'Signed agreement',
      filePath: '/managed/evidence/agreement.pdf',
    );
    final evidence = await rights.claimEvidence(claimId);
    final evidenceId = evidence.single['id']! as String;

    await rights.removeClaimEvidence(evidenceId);

    expect(await rights.claimEvidence(claimId), isEmpty);
    final events = await rights.claimEvents(claimId);
    expect(events.any((event) => event['event_type'] == 'evidence_removed'), isTrue);
  });

  test('does not create a removal event when evidence record is missing', () async {
    final claimId = await rights.createClaim(
      claimType: 'copyright',
      assetType: 'release_track',
      assetId: 'track-missing-evidence',
      claimantName: 'Claimant',
      title: 'Missing evidence claim',
      description: 'Description',
    );

    await expectLater(
      rights.removeClaimEvidence('missing-evidence-id'),
      throwsArgumentError,
    );

    final events = await rights.claimEvents(claimId);
    expect(events.any((event) => event['event_type'] == 'evidence_removed'), isFalse);
  });

  test('requires a decision note when rejecting a claim', () async {
    final claimId = await rights.createClaim(
      claimType: 'copyright',
      assetType: 'release_track',
      assetId: 'track-reject',
      claimantName: 'Claimant',
      title: 'Claim to reject',
      description: 'Description',
    );
    await rights.transitionClaim(claimId: claimId, status: 'submitted');
    await rights.transitionClaim(claimId: claimId, status: 'under_review');
    await expectLater(
      rights.transitionClaim(claimId: claimId, status: 'rejected'),
      throwsArgumentError,
    );
    final saved = await rights.claim(claimId);
    expect(saved!['status'], 'under_review');
  });


  test('supports full rights holder CRUD and protects linked holders', () async {
    final rows = await rights.holders();
    final holderId = rows.first['id']! as String;
    await rights.updateHolder(id: holderId, name: 'Updated Holder', type: 'business', contact: 'legal@example.com', notes: 'Updated');
    final updated = (await rights.holders()).firstWhere((row) => row['id'] == holderId);
    expect(updated['name'], 'Updated Holder');
    expect(updated['holder_type'], 'business');
    expect(updated['contact'], 'legal@example.com');
    await rights.deleteHolder(rows.last['id']! as String);
    await rights.createOwnership(holderId: holderId, assetType: 'release_track', assetId: 'holder-protection', share: 100, territory: 'Worldwide');
    await expectLater(rights.deleteHolder(holderId), throwsA(isA<StateError>()));
    expect((await rights.holders()).any((row) => row['id'] == holderId), isTrue);
  });

  test('updates and deletes ownership while rechecking share limits', () async {
    final ids = await holders();
    await rights.createOwnership(holderId: ids[0]['id']! as String, assetType: 'release_track', assetId: 'ownership-update', share: 60, territory: 'Worldwide');
    final record = (await rights.ownerships()).single;
    await rights.updateOwnership(id: record['id']! as String, holderId: ids[0]['id']! as String, assetType: 'release_track', assetId: 'ownership-update', share: 75, territory: 'United States', notes: 'Revised');
    final updated = (await rights.ownerships()).single;
    expect(updated['share_percent'], 75);
    expect(updated['territory'], 'United States');
    expect(updated['notes'], 'Revised');
    await rights.createOwnership(holderId: ids[1]['id']! as String, assetType: 'release_track', assetId: 'ownership-update', share: 20, territory: 'United States');
    await expectLater(rights.updateOwnership(id: record['id']! as String, holderId: ids[0]['id']! as String, assetType: 'release_track', assetId: 'ownership-update', share: 85, territory: 'United States'), throwsA(isA<StateError>()));
    await rights.deleteOwnership(record['id']! as String);
    expect(await rights.ownerships(), hasLength(1));
  });

  test('updates and deletes licenses with exclusive overlap validation', () async {
    await rights.createLicense(assetType: 'release_track', assetId: 'license-update', licensor: 'Owner A', licensee: 'Platform A', usage: 'streaming', territory: 'Worldwide', exclusive: true);
    final record = (await rights.licenses()).single;
    await rights.updateLicense(id: record['id']! as String, assetType: 'release_track', assetId: 'license-update', licensor: 'Owner B', licensee: 'Platform B', usage: 'streaming', territory: 'Worldwide', exclusive: true, status: 'active', notes: 'Updated terms');
    var updated = (await rights.licenses()).single;
    expect(updated['licensor'], 'Owner B');
    expect(updated['licensee'], 'Platform B');
    expect(updated['notes'], 'Updated terms');
    await rights.createLicense(assetType: 'release_track', assetId: 'license-update', licensor: 'Owner C', licensee: 'Platform C', usage: 'streaming', territory: 'Worldwide', exclusive: false);
    final second = (await rights.licenses()).firstWhere((row) => row['licensee'] == 'Platform C');
    await expectLater(rights.updateLicense(id: second['id']! as String, assetType: 'release_track', assetId: 'license-update', licensor: 'Owner C', licensee: 'Platform C', usage: 'streaming', territory: 'Worldwide', exclusive: true), throwsA(isA<StateError>()));
    await rights.updateLicense(id: record['id']! as String, assetType: 'release_track', assetId: 'license-update', licensor: 'Owner B', licensee: 'Platform B', usage: 'streaming', territory: 'Worldwide', exclusive: false, status: 'terminated');
    updated = (await rights.licenses()).firstWhere((row) => row['id'] == record['id']);
    expect(updated['status'], 'terminated');
    await rights.deleteLicense(record['id']! as String);
    expect((await rights.licenses()).length, 1);
  });

}
)));
    expect(second, matches(RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}
    final compositionColumns = await catalogDatabase.rawQuery('PRAGMA table_info(compositions)');
    expect(compositionColumns.any((column) => column['name'] == 'composition_number'), isFalse);
    await catalog.saveContributor(displayName: 'Composer One');
    await catalog.saveContributor(displayName: 'Lyricist One');
    final contributors = await catalog.contributors();
    final composerId = contributors.firstWhere((row) => row['display_name'] == 'Composer One')['id']! as String;
    final lyricistId = contributors.firstWhere((row) => row['display_name'] == 'Lyricist One')['id']! as String;
    await catalog.setContributorRoles(composerId, ['Composer']);
    await catalog.setContributorRoles(lyricistId, ['Lyricist']);

    await industryPartners.createPublisher('Publisher One');
    final publisherOneId = (await industryPartners.publishers()).single['id']! as String;
    final id = await compositions.createComposition(
      title: 'Composition One',
      iswc: 'T-034.524.680-1',
      publisherId: publisherOneId,
      credits: {'composer': [composerId], 'lyricist': [lyricistId]},
    );
    final record = (await compositions.compositions()).single;
    expect(record['title'], 'Composition One');
    expect(record['iswc'], 'T-034.524.680-1');
    expect(record['publisher_name'], 'Publisher One');
    expect(record['composers'], 'Composer One');
    expect(record['lyricists'], 'Lyricist One');

    await industryPartners.createPublisher('Publisher Two');
    final publisherTwoId = (await industryPartners.publishers()).last['id']! as String;
    await compositions.updateComposition(id: id, title: 'Composition Updated', publisherId: publisherTwoId);
    expect((await compositions.compositions()).single['title'], 'Composition Updated');
    expect((await compositions.compositions()).single['publisher_name'], 'Publisher Two');
    expect((await compositions.creditsForComposition(id)), hasLength(2));

    await catalog.saveContributor(displayName: 'Composer Two');
    await catalog.saveContributor(displayName: 'Lyricist Two');
    final updatedContributors = await catalog.contributors();
    final composerTwoId = updatedContributors.firstWhere((row) => row['display_name'] == 'Composer Two')['id']! as String;
    final lyricistTwoId = updatedContributors.firstWhere((row) => row['display_name'] == 'Lyricist Two')['id']! as String;
    await catalog.setContributorRoles(composerTwoId, ['Composer']);
    await catalog.setContributorRoles(lyricistTwoId, ['Lyricist']);
    await compositions.replaceCompositionCredits(id, {
      'composer': [composerTwoId],
      'lyricist': [lyricistTwoId],
    });
    final replacedCredits = await compositions.creditsForComposition(id);
    expect(replacedCredits, hasLength(2));
    expect(replacedCredits.map((row) => row['contributor_id']).toSet(), {composerTwoId, lyricistTwoId});
    final updatedComposition = (await compositions.compositions()).single;
    expect(updatedComposition['composers'], 'Composer Two');
    expect(updatedComposition['lyricists'], 'Lyricist Two');
  });

  test('composition updates roll back metadata when contributor credit replacement fails', () async {
    await catalog.saveContributor(displayName: 'Original Composer');
    final contributorId = (await catalog.contributors()).single['id']! as String;
    await catalog.setContributorRoles(contributorId, ['Composer']);
    final id = await compositions.createComposition(
      title: 'Original Composition',
      credits: {'composer': [contributorId]},
    );

    await expectLater(
      compositions.updateComposition(
        id: id,
        title: 'Partially Updated Composition',
        publisherName: 'New Publisher',
        credits: {'composer': ['missing-contributor-id']},
      ),
      throwsA(anything),
    );

    final unchanged = (await compositions.compositions()).single;
    expect(unchanged['title'], 'Original Composition');
    expect(unchanged['publisher_name'], isNull);
    final credits = await compositions.creditsForComposition(id);
    expect(credits, hasLength(1));
    expect(credits.single['contributor_id'], contributorId);
  });

  test('updates Catalog artists, labels, companies and distributors', () async {
    await catalog.createArtist('Artist Old');
    final artist = (await catalog.artists()).single;
    await catalog.updateArtist(artist['id']! as String, 'Artist New', legalName: 'Legal Name', notes: 'Updated note');
    expect((await catalog.artists()).single['display_name'], 'Artist New');

    await industryPartners.createCompany('Company Old');
    final company = (await industryPartners.companies()).single;
    await industryPartners.createLabel('Label Old', companyId: company['id']! as String);
    final label = (await industryPartners.labels()).single;
    await industryPartners.updateLabel(label['id']! as String, 'Label New', companyId: company['id']! as String, notes: 'Label note');
    expect((await industryPartners.labels()).single['name'], 'Label New');
    await industryPartners.updateCompany(company['id']! as String, 'Company New', notes: 'Company note');
    expect((await industryPartners.companies()).single['name'], 'Company New');
    expect((await industryPartners.labels()).single['company_name'], 'Company New');

    await industryPartners.createDistributor('Distributor Old');
    final distributor = (await industryPartners.distributors()).single;
    await industryPartners.updateDistributor(distributor['id']! as String, 'Distributor New', website: 'https://example.com', contact: 'Contact', notes: 'Distributor note');
    expect((await industryPartners.distributors()).single['name'], 'Distributor New');
    expect((await industryPartners.distributors()).single['website'], 'https://example.com');
  });


  test('bulk deletes Industry Partner records through their own service', () async {
    await industryPartners.createCompany('Bulk Company');
    final companyId = (await industryPartners.companies()).single['id']! as String;
    await industryPartners.createLabel('Bulk Label', companyId: companyId);
    final labelId = (await industryPartners.labels()).single['id']! as String;
    await industryPartners.createDistributor('Bulk Distributor');
    final distributorId = (await industryPartners.distributors()).single['id']! as String;
    await industryPartners.createPublisher('Bulk Publisher');
    final publisherId = (await industryPartners.publishers()).single['id']! as String;

    await industryPartners.bulkDeleteRecords({
      'Label': [labelId],
      'Company': [companyId],
      'Distributor': [distributorId],
      'Publisher': [publisherId],
    });

    expect(await industryPartners.labels(), isEmpty);
    expect(await industryPartners.companies(), isEmpty);
    expect(await industryPartners.distributors(), isEmpty);
    expect(await industryPartners.publishers(), isEmpty);
  });

  test('does not create a release artist credits table', () async {
    final rows = await catalogDatabase.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'release_artists'",
    );
    expect(rows, isEmpty);
  });

  test('manages Store Territories and links multiple platforms to a release', () async {
    await rights.saveTerritory(name: 'North America', type: 'region');
    await rights.saveTerritory(name: 'Canada', type: 'country', parentRegion: 'North America');
    final territories = await rights.territories();
    final region = territories.firstWhere((row) => row['name'] == 'North America');
    final canada = territories.firstWhere((row) => row['name'] == 'Canada');

    await catalog.savePlatform(name: 'Spotify', type: 'streaming',
      website: 'https://spotify.com', active: true,
      territoryIds: [region['id'].toString(), canada['id'].toString()]);
    await catalog.savePlatform(name: 'Apple Music', type: 'streaming', active: true);
    final platforms = await catalog.platforms();
    expect(platforms.map((row) => row['name']).toSet(), containsAll({'Spotify', 'Apple Music'}));
    final spotify = platforms.firstWhere((row) => row['name'] == 'Spotify');
    final appleMusic = platforms.firstWhere((row) => row['name'] == 'Apple Music');
    expect(spotify['website'], 'https://spotify.com');
    expect(spotify['is_active'], 1);
    expect((await catalog.platformTerritoryIds(spotify['id'].toString())).toSet(),
      {region['id'].toString(), canada['id'].toString()});

    final releaseId = await catalog.createRelease(
      title: 'Platform-linked Release', releaseType: 'single');
    await catalog.replaceReleasePlatforms(releaseId, [
      spotify['id'].toString(), appleMusic['id'].toString(),
    ], distribution: {
      spotify['id'].toString(): {
        'scope': 'countries',
        'territoryIds': [canada['id'].toString()],
      },
      appleMusic['id'].toString(): {
        'scope': 'worldwide',
        'territoryIds': <String>[],
      },
    });
    expect((await catalog.releasePlatformIds(releaseId)).toSet(),
      {spotify['id'].toString(), appleMusic['id'].toString()});
    final savedDistribution = await catalog.releasePlatformTerritories(releaseId);
    expect(savedDistribution[spotify['id'].toString()], {
      'scope': 'countries',
      'territoryIds': [canada['id'].toString()],
    });
    expect(savedDistribution[appleMusic['id'].toString()]?['scope'], 'worldwide');

    await catalog.savePlatform(id: spotify['id'].toString(),
      name: 'Spotify', type: 'streaming', active: false,
      territoryIds: [canada['id'].toString()]);
    expect((await catalog.platforms()).firstWhere(
      (row) => row['id'] == spotify['id'])['is_active'], 0);
    expect(await catalog.platformTerritoryIds(spotify['id'].toString()),
      [canada['id'].toString()]);

    await rights.deleteTerritory(region['id'].toString());
    expect(await catalog.platformTerritoryIds(spotify['id'].toString()), isEmpty);

    await catalog.deletePlatform(appleMusic['id'].toString());
    expect((await catalog.releasePlatformIds(releaseId)),
      [spotify['id'].toString()]);
  });

  test('updates release and track catalog details', () async {
    await catalog.createRelease(title: 'Release Old', releaseType: 'single');
    final release = (await catalog.releaseCatalog()).single;
    await catalog.updateRelease(id: release['id']! as String, title: 'Release New', releaseType: 'ep', releaseDate: '2026-01-01');
    final updatedRelease = (await catalog.releaseCatalog()).single;
    expect(updatedRelease['title'], 'Release New');
    expect(updatedRelease['release_type'], 'ep');
    expect(updatedRelease['release_date'], '2026-01-01');

    await catalog.createReleaseTrack(
      title: 'Track Old', releaseId: release['id']! as String,
    );
    final track = (await catalog.releaseTracks(release['id']! as String)).single;
    await catalog.updateReleaseTrack(id: track['id']! as String, title: 'Track New', isrc: 'USABC1234567');
    await catalog.replaceReleaseTracks(release['id']! as String, [
      {
        'id': track['id'], 'title': 'Track Updated', 'isrc': 'USABC1234567',
        'mediaFileId': 'release_track_audio_1',
      },
    ]);
    final updatedTrack = (await catalog.releaseTracks(release['id']! as String)).single;
    expect(updatedTrack['id'], track['id']);
    expect(updatedTrack['title'], 'Track Updated');
    expect(updatedTrack['isrc'], 'USABC1234567');
    expect(updatedTrack['media_file_id'], 'release_track_audio_1');

  });

  test('links release composer and lyricist to contributors and feature artist to artist', () async {
    await catalog.saveContributor(displayName: 'Release Composer');
    await catalog.saveContributor(displayName: 'Release Lyricist');
    final contributors = await catalog.contributors();
    final composerId = contributors.firstWhere(
      (row) => row['display_name'] == 'Release Composer')['id']! as String;
    final lyricistId = contributors.firstWhere(
      (row) => row['display_name'] == 'Release Lyricist')['id']! as String;
    await catalog.setContributorRoles(composerId, ['Composer']);
    await catalog.setContributorRoles(lyricistId, ['Lyricist']);
    await catalog.createArtist('Release Feature Artist');
    final featureArtistId = (await catalog.artists()).single['id']! as String;
    final releaseId = await catalog.createRelease(
      title: 'Contributor Linked Release',
      releaseType: 'single',
    );

    await catalog.replaceReleaseTracks(releaseId, [
      {
        'title': 'Contributor Linked Track',
        'composerContributorId': composerId,
        'lyricistContributorId': lyricistId,
        'featureArtistId': featureArtistId,
      },
    ]);

    final track = (await catalog.releaseTracks(releaseId)).single;
    expect(track['composer_contributor_id'], composerId);
    expect(track['lyricist_contributor_id'], lyricistId);
    expect(track['feature_artist_id'], featureArtistId);
  });

  test('records release takedown requests without deleting the release', () async {
    await catalog.savePlatform(
      name: 'Takedown Store',
      type: 'streaming',
      active: true,
    );
    final platform = (await catalog.platforms())
        .firstWhere((row) => row['name'] == 'Takedown Store');
    final releaseId = await catalog.createRelease(
      title: 'Release With Takedown',
      releaseType: 'single',
    );
    await catalog.replaceReleasePlatforms(
      releaseId,
      [platform['id'].toString()],
    );

    final requestId = await catalog.createReleaseTakedownRequest(
      releaseId: releaseId,
      reason: 'Copyright issue',
      reasonDetails: 'Rights owner request',
      selectedPlatforms: [
        {'id': platform['id'], 'name': platform['name']},
      ],
    );
    var history = await catalog.releaseTakedownRequests(releaseId);
    expect(history, hasLength(1));
    expect(history.single['status'], 'requested');
    expect(history.single['reason_details'], 'Rights owner request');
    expect(history.single['selected_platforms'], [
      {'id': platform['id'], 'name': 'Takedown Store'},
    ]);
    expect((await catalog.releaseCatalog()).single['takedown_status'], 'requested');
    expect((await catalog.releaseCatalog()).single['id'], releaseId);

    await catalog.updateReleaseTakedownStatus(
      requestId: requestId,
      status: 'in_progress',
    );
    await expectLater(
      catalog.cancelReleaseTakedownRequest(requestId),
      throwsA(isA<StateError>()),
    );
    await catalog.updateReleaseTakedownStatus(
      requestId: requestId,
      status: 'completed',
    );
    expect((await catalog.releaseTakedownRequests(releaseId)).single['status'],
        'completed');

    final secondRequestId = await catalog.createReleaseTakedownRequest(
      releaseId: releaseId,
      reason: 'Incorrect metadata',
      selectedPlatforms: [
        {'id': platform['id'], 'name': platform['name']},
      ],
    );
    await catalog.cancelReleaseTakedownRequest(secondRequestId);
    history = await catalog.releaseTakedownRequests(releaseId);
    expect(history, hasLength(2));
    expect(history.first['status'], 'cancelled');
    expect(history.last['status'], 'completed');
    expect((await catalog.releaseCatalog()).single['id'], releaseId);
  });

  test('keeps composition contributor credits separate from artists and cleans release tracks', () async {
    await catalog.createArtist('Linked Artist');
    final artistId = (await catalog.artists()).single['id']! as String;
    await catalog.saveContributor(displayName: 'Linked Composer');
    final contributorId = (await catalog.contributors()).single['id']! as String;
    await catalog.setContributorRoles(contributorId, ['Composer']);
    final compositionId = await compositions.createComposition(
      title: 'Linked Composition', credits: {'composer': [contributorId]});
    await catalog.createRelease(title: 'Direct Delete Release', releaseType: 'single');
    await catalog.createRelease(title: 'Bulk Delete Release', releaseType: 'single');
    final releases = await catalog.releaseCatalog();
    final directReleaseId = releases.firstWhere(
      (row) => row['title'] == 'Direct Delete Release')['id']! as String;
    final bulkReleaseId = releases.firstWhere(
      (row) => row['title'] == 'Bulk Delete Release')['id']! as String;
    await catalog.createReleaseTrack(title: 'Direct Track', releaseId: directReleaseId);
    await catalog.createReleaseTrack(title: 'Bulk Track', releaseId: bulkReleaseId);

    await catalog.deleteCatalogRecord('Artist', artistId);
    final compositionCredits = await compositions.creditsForComposition(compositionId);
    expect(compositionCredits, hasLength(1));
    expect(compositionCredits.single['contributor_id'], contributorId);
    await catalog.deleteCatalogRecord('Release', directReleaseId);
    await catalog.bulkDeleteCatalogRecords({'Release': [bulkReleaseId]});
    expect(await catalogDatabase.query('release_tracks'), isEmpty);
    expect(await catalog.releaseCatalog(), isEmpty);
  });

  test('creates royalty records with calculated net amounts', () async {
    await catalog.createRoyalty(
      assetType: 'release_track',
      assetId: 'track-royalty-1',
      payeeName: 'Artist One',
      grossAmount: 1250,
      deductions: 150,
      currencyCode: 'usd',
      periodStart: '2026-01-01',
      periodEnd: '2026-01-31',
      status: 'pending',
      reference: 'STATEMENT-001',
    );
    final rows = await catalog.royalties();
    expect(rows, hasLength(1));
    expect(rows.single['currency_code'], 'USD');
    expect(rows.single['net_amount'], 1100);
    expect(rows.single['status'], 'pending');
  });

  test('rejects invalid royalty deductions and paid records without paid date', () async {
    await expectLater(
      catalog.createRoyalty(
        assetType: 'release_track',
        assetId: 'track-1',
        payeeName: 'Artist One',
        grossAmount: 100,
        deductions: 120,
        currencyCode: 'USD',
      ),
      throwsArgumentError,
    );
    await expectLater(
      catalog.createRoyalty(
        assetType: 'release_track',
        assetId: 'track-1',
        payeeName: 'Artist One',
        grossAmount: 100,
        currencyCode: 'USD',
        status: 'paid',
      ),
      throwsArgumentError,
    );
  });

  test('rejects overlapping ownership shares above 100 percent', () async {
    final ids = await holders();
    await rights.createOwnership(
      holderId: ids[0]['id']! as String,
      assetType: 'release_track',
      assetId: 'track-1',
      share: 60,
      territory: 'Worldwide',
    );

    await expectLater(
      rights.createOwnership(
        holderId: ids[1]['id']! as String,
        assetType: 'release_track',
        assetId: 'track-1',
        share: 50,
        territory: 'Worldwide',
      ),
      throwsA(isA<StateError>()),
    );
    expect((await rights.ownerships()).length, 1);
  });

  test('allows shares in non-overlapping territories and date periods', () async {
    final ids = await holders();
    await rights.createOwnership(
      holderId: ids[0]['id']! as String,
      assetType: 'release_track',
      assetId: 'track-2',
      share: 70,
      territory: 'United States',
      startDate: '2024-01-01',
      endDate: '2024-06-30',
    );
    await rights.createOwnership(
      holderId: ids[1]['id']! as String,
      assetType: 'release_track',
      assetId: 'track-2',
      share: 70,
      territory: 'United States',
      startDate: '2024-07-01',
      endDate: '2024-12-31',
    );
    await rights.createOwnership(
      holderId: ids[1]['id']! as String,
      assetType: 'release_track',
      assetId: 'track-2',
      share: 70,
      territory: 'Canada',
      startDate: '2024-01-01',
      endDate: '2024-12-31',
    );
    expect((await rights.ownerships()).length, 3);
  });

  test('rejects overlapping active exclusive licenses', () async {
    await rights.createLicense(
      assetType: 'release_track',
      assetId: 'track-license-1',
      licensor: 'Owner A',
      licensee: 'Platform A',
      usage: 'streaming',
      territory: 'Worldwide',
      startDate: '2025-01-01',
      endDate: '2025-12-31',
      exclusive: true,
    );

    await expectLater(
      rights.createLicense(
        assetType: 'release_track',
        assetId: 'track-license-1',
        licensor: 'Owner A',
        licensee: 'Platform B',
        usage: 'streaming',
        territory: 'United States',
        startDate: '2025-06-01',
        endDate: '2026-01-01',
        exclusive: true,
      ),
      throwsA(isA<StateError>()),
    );
    expect((await rights.licenses()).length, 1);
  });

  test('allows non-overlapping exclusive license periods', () async {
    await rights.createLicense(
      assetType: 'release_track',
      assetId: 'track-license-2',
      licensor: 'Owner A',
      licensee: 'Platform A',
      usage: 'streaming',
      territory: 'United States',
      startDate: '2025-01-01',
      endDate: '2025-06-30',
      exclusive: true,
    );
    await rights.createLicense(
      assetType: 'release_track',
      assetId: 'track-license-2',
      licensor: 'Owner A',
      licensee: 'Platform B',
      usage: 'streaming',
      territory: 'United States',
      startDate: '2025-07-01',
      endDate: '2025-12-31',
      exclusive: true,
    );
    expect((await rights.licenses()).length, 2);
  });

  test('rejects invalid license date ranges', () async {
    await expectLater(
      rights.createLicense(
        assetType: 'release_track',
        assetId: 'track-license-3',
        licensor: 'Owner A',
        licensee: 'Platform A',
        usage: 'streaming',
        territory: 'Worldwide',
        startDate: '2025-12-31',
        endDate: '2025-01-01',
        exclusive: true,
      ),
      throwsArgumentError,
    );
  });

  test('rejects invalid ownership date ranges', () async {
    final ids = await holders();
    await expectLater(
      rights.createOwnership(
        holderId: ids[0]['id']! as String,
        assetType: 'release_track',
        assetId: 'track-3',
        share: 20,
        territory: 'Worldwide',
        startDate: '2025-12-31',
        endDate: '2025-01-01',
      ),
      throwsArgumentError,
    );
  });

  test('normalizes claim type and priority before saving', () async {
    final id = await rights.createClaim(
      claimType: ' COPYRIGHT ',
      assetType: 'release_track',
      assetId: 'track-normalized',
      claimantName: 'Claimant',
      title: 'Copyright claim',
      description: 'Description',
      priority: ' HIGH ',
    );
    final saved = await rights.claim(id);
    expect(saved!['claim_type'], 'copyright');
    expect(saved['priority'], 'high');
  });

  test('rejects counterclaims against a different asset', () async {
    final parentId = await rights.createClaim(
      claimType: 'copyright',
      assetType: 'release_track',
      assetId: 'track-parent',
      claimantName: 'Claimant A',
      title: 'Original claim',
      description: 'Description',
    );
    await expectLater(
      rights.createClaim(
        claimType: 'ownership',
        assetType: 'release_track',
        assetId: 'track-other',
        claimantName: 'Claimant B',
        title: 'Counterclaim',
        description: 'Description',
        parentClaimId: parentId,
      ),
      throwsArgumentError,
    );
  });

  test('rejects evidence with malformed checksum or checksum without file', () async {
    final claimId = await rights.createClaim(
      claimType: 'copyright',
      assetType: 'release_track',
      assetId: 'track-evidence',
      claimantName: 'Claimant',
      title: 'Evidence claim',
      description: 'Description',
    );
    await expectLater(
      rights.createClaimEvidence(
        claimId: claimId,
        evidenceType: 'document',
        title: 'Bad checksum',
        filePath: '/tmp/evidence.pdf',
        checksumSha256: 'not-a-sha256',
      ),
      throwsArgumentError,
    );
    await expectLater(
      rights.createClaimEvidence(
        claimId: claimId,
        evidenceType: 'document',
        title: 'Checksum without file',
        checksumSha256: List.filled(64, 'a').join(),
      ),
      throwsArgumentError,
    );
    expect(await rights.claimEvidence(claimId), isEmpty);
  });

  test('removes evidence record and records removal event atomically', () async {
    final claimId = await rights.createClaim(
      claimType: 'copyright',
      assetType: 'release_track',
      assetId: 'track-evidence-remove',
      claimantName: 'Claimant',
      title: 'Evidence removal claim',
      description: 'Description',
    );
    await rights.createClaimEvidence(
      claimId: claimId,
      evidenceType: 'document',
      title: 'Signed agreement',
      filePath: '/managed/evidence/agreement.pdf',
    );
    final evidence = await rights.claimEvidence(claimId);
    final evidenceId = evidence.single['id']! as String;

    await rights.removeClaimEvidence(evidenceId);

    expect(await rights.claimEvidence(claimId), isEmpty);
    final events = await rights.claimEvents(claimId);
    expect(events.any((event) => event['event_type'] == 'evidence_removed'), isTrue);
  });

  test('does not create a removal event when evidence record is missing', () async {
    final claimId = await rights.createClaim(
      claimType: 'copyright',
      assetType: 'release_track',
      assetId: 'track-missing-evidence',
      claimantName: 'Claimant',
      title: 'Missing evidence claim',
      description: 'Description',
    );

    await expectLater(
      rights.removeClaimEvidence('missing-evidence-id'),
      throwsArgumentError,
    );

    final events = await rights.claimEvents(claimId);
    expect(events.any((event) => event['event_type'] == 'evidence_removed'), isFalse);
  });

  test('requires a decision note when rejecting a claim', () async {
    final claimId = await rights.createClaim(
      claimType: 'copyright',
      assetType: 'release_track',
      assetId: 'track-reject',
      claimantName: 'Claimant',
      title: 'Claim to reject',
      description: 'Description',
    );
    await rights.transitionClaim(claimId: claimId, status: 'submitted');
    await rights.transitionClaim(claimId: claimId, status: 'under_review');
    await expectLater(
      rights.transitionClaim(claimId: claimId, status: 'rejected'),
      throwsArgumentError,
    );
    final saved = await rights.claim(claimId);
    expect(saved!['status'], 'under_review');
  });


  test('supports full rights holder CRUD and protects linked holders', () async {
    final rows = await rights.holders();
    final holderId = rows.first['id']! as String;
    await rights.updateHolder(id: holderId, name: 'Updated Holder', type: 'business', contact: 'legal@example.com', notes: 'Updated');
    final updated = (await rights.holders()).firstWhere((row) => row['id'] == holderId);
    expect(updated['name'], 'Updated Holder');
    expect(updated['holder_type'], 'business');
    expect(updated['contact'], 'legal@example.com');
    await rights.deleteHolder(rows.last['id']! as String);
    await rights.createOwnership(holderId: holderId, assetType: 'release_track', assetId: 'holder-protection', share: 100, territory: 'Worldwide');
    await expectLater(rights.deleteHolder(holderId), throwsA(isA<StateError>()));
    expect((await rights.holders()).any((row) => row['id'] == holderId), isTrue);
  });

  test('updates and deletes ownership while rechecking share limits', () async {
    final ids = await holders();
    await rights.createOwnership(holderId: ids[0]['id']! as String, assetType: 'release_track', assetId: 'ownership-update', share: 60, territory: 'Worldwide');
    final record = (await rights.ownerships()).single;
    await rights.updateOwnership(id: record['id']! as String, holderId: ids[0]['id']! as String, assetType: 'release_track', assetId: 'ownership-update', share: 75, territory: 'United States', notes: 'Revised');
    final updated = (await rights.ownerships()).single;
    expect(updated['share_percent'], 75);
    expect(updated['territory'], 'United States');
    expect(updated['notes'], 'Revised');
    await rights.createOwnership(holderId: ids[1]['id']! as String, assetType: 'release_track', assetId: 'ownership-update', share: 20, territory: 'United States');
    await expectLater(rights.updateOwnership(id: record['id']! as String, holderId: ids[0]['id']! as String, assetType: 'release_track', assetId: 'ownership-update', share: 85, territory: 'United States'), throwsA(isA<StateError>()));
    await rights.deleteOwnership(record['id']! as String);
    expect(await rights.ownerships(), hasLength(1));
  });

  test('updates and deletes licenses with exclusive overlap validation', () async {
    await rights.createLicense(assetType: 'release_track', assetId: 'license-update', licensor: 'Owner A', licensee: 'Platform A', usage: 'streaming', territory: 'Worldwide', exclusive: true);
    final record = (await rights.licenses()).single;
    await rights.updateLicense(id: record['id']! as String, assetType: 'release_track', assetId: 'license-update', licensor: 'Owner B', licensee: 'Platform B', usage: 'streaming', territory: 'Worldwide', exclusive: true, status: 'active', notes: 'Updated terms');
    var updated = (await rights.licenses()).single;
    expect(updated['licensor'], 'Owner B');
    expect(updated['licensee'], 'Platform B');
    expect(updated['notes'], 'Updated terms');
    await rights.createLicense(assetType: 'release_track', assetId: 'license-update', licensor: 'Owner C', licensee: 'Platform C', usage: 'streaming', territory: 'Worldwide', exclusive: false);
    final second = (await rights.licenses()).firstWhere((row) => row['licensee'] == 'Platform C');
    await expectLater(rights.updateLicense(id: second['id']! as String, assetType: 'release_track', assetId: 'license-update', licensor: 'Owner C', licensee: 'Platform C', usage: 'streaming', territory: 'Worldwide', exclusive: true), throwsA(isA<StateError>()));
    await rights.updateLicense(id: record['id']! as String, assetType: 'release_track', assetId: 'license-update', licensor: 'Owner B', licensee: 'Platform B', usage: 'streaming', territory: 'Worldwide', exclusive: false, status: 'terminated');
    updated = (await rights.licenses()).firstWhere((row) => row['id'] == record['id']);
    expect(updated['status'], 'terminated');
    await rights.deleteLicense(record['id']! as String);
    expect((await rights.licenses()).length, 1);
  });

}
)));
    expect(second, isNot(first));
  });
  test('stores compositions independently with ISWC and contributor composer/lyricist credits', () async {
    final compositionColumns = await catalogDatabase.rawQuery('PRAGMA table_info(compositions)');
    expect(compositionColumns.any((column) => column['name'] == 'composition_number'), isFalse);
    await catalog.saveContributor(displayName: 'Composer One');
    await catalog.saveContributor(displayName: 'Lyricist One');
    final contributors = await catalog.contributors();
    final composerId = contributors.firstWhere((row) => row['display_name'] == 'Composer One')['id']! as String;
    final lyricistId = contributors.firstWhere((row) => row['display_name'] == 'Lyricist One')['id']! as String;
    await catalog.setContributorRoles(composerId, ['Composer']);
    await catalog.setContributorRoles(lyricistId, ['Lyricist']);

    await industryPartners.createPublisher('Publisher One');
    final publisherOneId = (await industryPartners.publishers()).single['id']! as String;
    final id = await compositions.createComposition(
      title: 'Composition One',
      iswc: 'T-034.524.680-1',
      publisherId: publisherOneId,
      credits: {'composer': [composerId], 'lyricist': [lyricistId]},
    );
    final record = (await compositions.compositions()).single;
    expect(record['title'], 'Composition One');
    expect(record['iswc'], 'T-034.524.680-1');
    expect(record['publisher_name'], 'Publisher One');
    expect(record['composers'], 'Composer One');
    expect(record['lyricists'], 'Lyricist One');

    await industryPartners.createPublisher('Publisher Two');
    final publisherTwoId = (await industryPartners.publishers()).last['id']! as String;
    await compositions.updateComposition(id: id, title: 'Composition Updated', publisherId: publisherTwoId);
    expect((await compositions.compositions()).single['title'], 'Composition Updated');
    expect((await compositions.compositions()).single['publisher_name'], 'Publisher Two');
    expect((await compositions.creditsForComposition(id)), hasLength(2));

    await catalog.saveContributor(displayName: 'Composer Two');
    await catalog.saveContributor(displayName: 'Lyricist Two');
    final updatedContributors = await catalog.contributors();
    final composerTwoId = updatedContributors.firstWhere((row) => row['display_name'] == 'Composer Two')['id']! as String;
    final lyricistTwoId = updatedContributors.firstWhere((row) => row['display_name'] == 'Lyricist Two')['id']! as String;
    await catalog.setContributorRoles(composerTwoId, ['Composer']);
    await catalog.setContributorRoles(lyricistTwoId, ['Lyricist']);
    await compositions.replaceCompositionCredits(id, {
      'composer': [composerTwoId],
      'lyricist': [lyricistTwoId],
    });
    final replacedCredits = await compositions.creditsForComposition(id);
    expect(replacedCredits, hasLength(2));
    expect(replacedCredits.map((row) => row['contributor_id']).toSet(), {composerTwoId, lyricistTwoId});
    final updatedComposition = (await compositions.compositions()).single;
    expect(updatedComposition['composers'], 'Composer Two');
    expect(updatedComposition['lyricists'], 'Lyricist Two');
  });

  test('composition updates roll back metadata when contributor credit replacement fails', () async {
    await catalog.saveContributor(displayName: 'Original Composer');
    final contributorId = (await catalog.contributors()).single['id']! as String;
    await catalog.setContributorRoles(contributorId, ['Composer']);
    final id = await compositions.createComposition(
      title: 'Original Composition',
      credits: {'composer': [contributorId]},
    );

    await expectLater(
      compositions.updateComposition(
        id: id,
        title: 'Partially Updated Composition',
        publisherName: 'New Publisher',
        credits: {'composer': ['missing-contributor-id']},
      ),
      throwsA(anything),
    );

    final unchanged = (await compositions.compositions()).single;
    expect(unchanged['title'], 'Original Composition');
    expect(unchanged['publisher_name'], isNull);
    final credits = await compositions.creditsForComposition(id);
    expect(credits, hasLength(1));
    expect(credits.single['contributor_id'], contributorId);
  });

  test('updates Catalog artists, labels, companies and distributors', () async {
    await catalog.createArtist('Artist Old');
    final artist = (await catalog.artists()).single;
    await catalog.updateArtist(artist['id']! as String, 'Artist New', legalName: 'Legal Name', notes: 'Updated note');
    expect((await catalog.artists()).single['display_name'], 'Artist New');

    await industryPartners.createCompany('Company Old');
    final company = (await industryPartners.companies()).single;
    await industryPartners.createLabel('Label Old', companyId: company['id']! as String);
    final label = (await industryPartners.labels()).single;
    await industryPartners.updateLabel(label['id']! as String, 'Label New', companyId: company['id']! as String, notes: 'Label note');
    expect((await industryPartners.labels()).single['name'], 'Label New');
    await industryPartners.updateCompany(company['id']! as String, 'Company New', notes: 'Company note');
    expect((await industryPartners.companies()).single['name'], 'Company New');
    expect((await industryPartners.labels()).single['company_name'], 'Company New');

    await industryPartners.createDistributor('Distributor Old');
    final distributor = (await industryPartners.distributors()).single;
    await industryPartners.updateDistributor(distributor['id']! as String, 'Distributor New', website: 'https://example.com', contact: 'Contact', notes: 'Distributor note');
    expect((await industryPartners.distributors()).single['name'], 'Distributor New');
    expect((await industryPartners.distributors()).single['website'], 'https://example.com');
  });


  test('bulk deletes Industry Partner records through their own service', () async {
    await industryPartners.createCompany('Bulk Company');
    final companyId = (await industryPartners.companies()).single['id']! as String;
    await industryPartners.createLabel('Bulk Label', companyId: companyId);
    final labelId = (await industryPartners.labels()).single['id']! as String;
    await industryPartners.createDistributor('Bulk Distributor');
    final distributorId = (await industryPartners.distributors()).single['id']! as String;
    await industryPartners.createPublisher('Bulk Publisher');
    final publisherId = (await industryPartners.publishers()).single['id']! as String;

    await industryPartners.bulkDeleteRecords({
      'Label': [labelId],
      'Company': [companyId],
      'Distributor': [distributorId],
      'Publisher': [publisherId],
    });

    expect(await industryPartners.labels(), isEmpty);
    expect(await industryPartners.companies(), isEmpty);
    expect(await industryPartners.distributors(), isEmpty);
    expect(await industryPartners.publishers(), isEmpty);
  });

  test('does not create a release artist credits table', () async {
    final rows = await catalogDatabase.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'release_artists'",
    );
    expect(rows, isEmpty);
  });

  test('manages Store Territories and links multiple platforms to a release', () async {
    await rights.saveTerritory(name: 'North America', type: 'region');
    await rights.saveTerritory(name: 'Canada', type: 'country', parentRegion: 'North America');
    final territories = await rights.territories();
    final region = territories.firstWhere((row) => row['name'] == 'North America');
    final canada = territories.firstWhere((row) => row['name'] == 'Canada');

    await catalog.savePlatform(name: 'Spotify', type: 'streaming',
      website: 'https://spotify.com', active: true,
      territoryIds: [region['id'].toString(), canada['id'].toString()]);
    await catalog.savePlatform(name: 'Apple Music', type: 'streaming', active: true);
    final platforms = await catalog.platforms();
    expect(platforms.map((row) => row['name']).toSet(), containsAll({'Spotify', 'Apple Music'}));
    final spotify = platforms.firstWhere((row) => row['name'] == 'Spotify');
    final appleMusic = platforms.firstWhere((row) => row['name'] == 'Apple Music');
    expect(spotify['website'], 'https://spotify.com');
    expect(spotify['is_active'], 1);
    expect((await catalog.platformTerritoryIds(spotify['id'].toString())).toSet(),
      {region['id'].toString(), canada['id'].toString()});

    final releaseId = await catalog.createRelease(
      title: 'Platform-linked Release', releaseType: 'single');
    await catalog.replaceReleasePlatforms(releaseId, [
      spotify['id'].toString(), appleMusic['id'].toString(),
    ], distribution: {
      spotify['id'].toString(): {
        'scope': 'countries',
        'territoryIds': [canada['id'].toString()],
      },
      appleMusic['id'].toString(): {
        'scope': 'worldwide',
        'territoryIds': <String>[],
      },
    });
    expect((await catalog.releasePlatformIds(releaseId)).toSet(),
      {spotify['id'].toString(), appleMusic['id'].toString()});
    final savedDistribution = await catalog.releasePlatformTerritories(releaseId);
    expect(savedDistribution[spotify['id'].toString()], {
      'scope': 'countries',
      'territoryIds': [canada['id'].toString()],
    });
    expect(savedDistribution[appleMusic['id'].toString()]?['scope'], 'worldwide');

    await catalog.savePlatform(id: spotify['id'].toString(),
      name: 'Spotify', type: 'streaming', active: false,
      territoryIds: [canada['id'].toString()]);
    expect((await catalog.platforms()).firstWhere(
      (row) => row['id'] == spotify['id'])['is_active'], 0);
    expect(await catalog.platformTerritoryIds(spotify['id'].toString()),
      [canada['id'].toString()]);

    await rights.deleteTerritory(region['id'].toString());
    expect(await catalog.platformTerritoryIds(spotify['id'].toString()), isEmpty);

    await catalog.deletePlatform(appleMusic['id'].toString());
    expect((await catalog.releasePlatformIds(releaseId)),
      [spotify['id'].toString()]);
  });

  test('updates release and track catalog details', () async {
    await catalog.createRelease(title: 'Release Old', releaseType: 'single');
    final release = (await catalog.releaseCatalog()).single;
    await catalog.updateRelease(id: release['id']! as String, title: 'Release New', releaseType: 'ep', releaseDate: '2026-01-01');
    final updatedRelease = (await catalog.releaseCatalog()).single;
    expect(updatedRelease['title'], 'Release New');
    expect(updatedRelease['release_type'], 'ep');
    expect(updatedRelease['release_date'], '2026-01-01');

    await catalog.createReleaseTrack(
      title: 'Track Old', releaseId: release['id']! as String,
    );
    final track = (await catalog.releaseTracks(release['id']! as String)).single;
    await catalog.updateReleaseTrack(id: track['id']! as String, title: 'Track New', isrc: 'USABC1234567');
    await catalog.replaceReleaseTracks(release['id']! as String, [
      {
        'id': track['id'], 'title': 'Track Updated', 'isrc': 'USABC1234567',
        'mediaFileId': 'release_track_audio_1',
      },
    ]);
    final updatedTrack = (await catalog.releaseTracks(release['id']! as String)).single;
    expect(updatedTrack['id'], track['id']);
    expect(updatedTrack['title'], 'Track Updated');
    expect(updatedTrack['isrc'], 'USABC1234567');
    expect(updatedTrack['media_file_id'], 'release_track_audio_1');

  });

  test('links release composer and lyricist to contributors and feature artist to artist', () async {
    await catalog.saveContributor(displayName: 'Release Composer');
    await catalog.saveContributor(displayName: 'Release Lyricist');
    final contributors = await catalog.contributors();
    final composerId = contributors.firstWhere(
      (row) => row['display_name'] == 'Release Composer')['id']! as String;
    final lyricistId = contributors.firstWhere(
      (row) => row['display_name'] == 'Release Lyricist')['id']! as String;
    await catalog.setContributorRoles(composerId, ['Composer']);
    await catalog.setContributorRoles(lyricistId, ['Lyricist']);
    await catalog.createArtist('Release Feature Artist');
    final featureArtistId = (await catalog.artists()).single['id']! as String;
    final releaseId = await catalog.createRelease(
      title: 'Contributor Linked Release',
      releaseType: 'single',
    );

    await catalog.replaceReleaseTracks(releaseId, [
      {
        'title': 'Contributor Linked Track',
        'composerContributorId': composerId,
        'lyricistContributorId': lyricistId,
        'featureArtistId': featureArtistId,
      },
    ]);

    final track = (await catalog.releaseTracks(releaseId)).single;
    expect(track['composer_contributor_id'], composerId);
    expect(track['lyricist_contributor_id'], lyricistId);
    expect(track['feature_artist_id'], featureArtistId);
  });

  test('records release takedown requests without deleting the release', () async {
    await catalog.savePlatform(
      name: 'Takedown Store',
      type: 'streaming',
      active: true,
    );
    final platform = (await catalog.platforms())
        .firstWhere((row) => row['name'] == 'Takedown Store');
    final releaseId = await catalog.createRelease(
      title: 'Release With Takedown',
      releaseType: 'single',
    );
    await catalog.replaceReleasePlatforms(
      releaseId,
      [platform['id'].toString()],
    );

    final requestId = await catalog.createReleaseTakedownRequest(
      releaseId: releaseId,
      reason: 'Copyright issue',
      reasonDetails: 'Rights owner request',
      selectedPlatforms: [
        {'id': platform['id'], 'name': platform['name']},
      ],
    );
    var history = await catalog.releaseTakedownRequests(releaseId);
    expect(history, hasLength(1));
    expect(history.single['status'], 'requested');
    expect(history.single['reason_details'], 'Rights owner request');
    expect(history.single['selected_platforms'], [
      {'id': platform['id'], 'name': 'Takedown Store'},
    ]);
    expect((await catalog.releaseCatalog()).single['takedown_status'], 'requested');
    expect((await catalog.releaseCatalog()).single['id'], releaseId);

    await catalog.updateReleaseTakedownStatus(
      requestId: requestId,
      status: 'in_progress',
    );
    await expectLater(
      catalog.cancelReleaseTakedownRequest(requestId),
      throwsA(isA<StateError>()),
    );
    await catalog.updateReleaseTakedownStatus(
      requestId: requestId,
      status: 'completed',
    );
    expect((await catalog.releaseTakedownRequests(releaseId)).single['status'],
        'completed');

    final secondRequestId = await catalog.createReleaseTakedownRequest(
      releaseId: releaseId,
      reason: 'Incorrect metadata',
      selectedPlatforms: [
        {'id': platform['id'], 'name': platform['name']},
      ],
    );
    await catalog.cancelReleaseTakedownRequest(secondRequestId);
    history = await catalog.releaseTakedownRequests(releaseId);
    expect(history, hasLength(2));
    expect(history.first['status'], 'cancelled');
    expect(history.last['status'], 'completed');
    expect((await catalog.releaseCatalog()).single['id'], releaseId);
  });

  test('keeps composition contributor credits separate from artists and cleans release tracks', () async {
    await catalog.createArtist('Linked Artist');
    final artistId = (await catalog.artists()).single['id']! as String;
    await catalog.saveContributor(displayName: 'Linked Composer');
    final contributorId = (await catalog.contributors()).single['id']! as String;
    await catalog.setContributorRoles(contributorId, ['Composer']);
    final compositionId = await compositions.createComposition(
      title: 'Linked Composition', credits: {'composer': [contributorId]});
    await catalog.createRelease(title: 'Direct Delete Release', releaseType: 'single');
    await catalog.createRelease(title: 'Bulk Delete Release', releaseType: 'single');
    final releases = await catalog.releaseCatalog();
    final directReleaseId = releases.firstWhere(
      (row) => row['title'] == 'Direct Delete Release')['id']! as String;
    final bulkReleaseId = releases.firstWhere(
      (row) => row['title'] == 'Bulk Delete Release')['id']! as String;
    await catalog.createReleaseTrack(title: 'Direct Track', releaseId: directReleaseId);
    await catalog.createReleaseTrack(title: 'Bulk Track', releaseId: bulkReleaseId);

    await catalog.deleteCatalogRecord('Artist', artistId);
    final compositionCredits = await compositions.creditsForComposition(compositionId);
    expect(compositionCredits, hasLength(1));
    expect(compositionCredits.single['contributor_id'], contributorId);
    await catalog.deleteCatalogRecord('Release', directReleaseId);
    await catalog.bulkDeleteCatalogRecords({'Release': [bulkReleaseId]});
    expect(await catalogDatabase.query('release_tracks'), isEmpty);
    expect(await catalog.releaseCatalog(), isEmpty);
  });

  test('creates royalty records with calculated net amounts', () async {
    await catalog.createRoyalty(
      assetType: 'release_track',
      assetId: 'track-royalty-1',
      payeeName: 'Artist One',
      grossAmount: 1250,
      deductions: 150,
      currencyCode: 'usd',
      periodStart: '2026-01-01',
      periodEnd: '2026-01-31',
      status: 'pending',
      reference: 'STATEMENT-001',
    );
    final rows = await catalog.royalties();
    expect(rows, hasLength(1));
    expect(rows.single['currency_code'], 'USD');
    expect(rows.single['net_amount'], 1100);
    expect(rows.single['status'], 'pending');
  });

  test('rejects invalid royalty deductions and paid records without paid date', () async {
    await expectLater(
      catalog.createRoyalty(
        assetType: 'release_track',
        assetId: 'track-1',
        payeeName: 'Artist One',
        grossAmount: 100,
        deductions: 120,
        currencyCode: 'USD',
      ),
      throwsArgumentError,
    );
    await expectLater(
      catalog.createRoyalty(
        assetType: 'release_track',
        assetId: 'track-1',
        payeeName: 'Artist One',
        grossAmount: 100,
        currencyCode: 'USD',
        status: 'paid',
      ),
      throwsArgumentError,
    );
  });

  test('rejects overlapping ownership shares above 100 percent', () async {
    final ids = await holders();
    await rights.createOwnership(
      holderId: ids[0]['id']! as String,
      assetType: 'release_track',
      assetId: 'track-1',
      share: 60,
      territory: 'Worldwide',
    );

    await expectLater(
      rights.createOwnership(
        holderId: ids[1]['id']! as String,
        assetType: 'release_track',
        assetId: 'track-1',
        share: 50,
        territory: 'Worldwide',
      ),
      throwsA(isA<StateError>()),
    );
    expect((await rights.ownerships()).length, 1);
  });

  test('allows shares in non-overlapping territories and date periods', () async {
    final ids = await holders();
    await rights.createOwnership(
      holderId: ids[0]['id']! as String,
      assetType: 'release_track',
      assetId: 'track-2',
      share: 70,
      territory: 'United States',
      startDate: '2024-01-01',
      endDate: '2024-06-30',
    );
    await rights.createOwnership(
      holderId: ids[1]['id']! as String,
      assetType: 'release_track',
      assetId: 'track-2',
      share: 70,
      territory: 'United States',
      startDate: '2024-07-01',
      endDate: '2024-12-31',
    );
    await rights.createOwnership(
      holderId: ids[1]['id']! as String,
      assetType: 'release_track',
      assetId: 'track-2',
      share: 70,
      territory: 'Canada',
      startDate: '2024-01-01',
      endDate: '2024-12-31',
    );
    expect((await rights.ownerships()).length, 3);
  });

  test('rejects overlapping active exclusive licenses', () async {
    await rights.createLicense(
      assetType: 'release_track',
      assetId: 'track-license-1',
      licensor: 'Owner A',
      licensee: 'Platform A',
      usage: 'streaming',
      territory: 'Worldwide',
      startDate: '2025-01-01',
      endDate: '2025-12-31',
      exclusive: true,
    );

    await expectLater(
      rights.createLicense(
        assetType: 'release_track',
        assetId: 'track-license-1',
        licensor: 'Owner A',
        licensee: 'Platform B',
        usage: 'streaming',
        territory: 'United States',
        startDate: '2025-06-01',
        endDate: '2026-01-01',
        exclusive: true,
      ),
      throwsA(isA<StateError>()),
    );
    expect((await rights.licenses()).length, 1);
  });

  test('allows non-overlapping exclusive license periods', () async {
    await rights.createLicense(
      assetType: 'release_track',
      assetId: 'track-license-2',
      licensor: 'Owner A',
      licensee: 'Platform A',
      usage: 'streaming',
      territory: 'United States',
      startDate: '2025-01-01',
      endDate: '2025-06-30',
      exclusive: true,
    );
    await rights.createLicense(
      assetType: 'release_track',
      assetId: 'track-license-2',
      licensor: 'Owner A',
      licensee: 'Platform B',
      usage: 'streaming',
      territory: 'United States',
      startDate: '2025-07-01',
      endDate: '2025-12-31',
      exclusive: true,
    );
    expect((await rights.licenses()).length, 2);
  });

  test('rejects invalid license date ranges', () async {
    await expectLater(
      rights.createLicense(
        assetType: 'release_track',
        assetId: 'track-license-3',
        licensor: 'Owner A',
        licensee: 'Platform A',
        usage: 'streaming',
        territory: 'Worldwide',
        startDate: '2025-12-31',
        endDate: '2025-01-01',
        exclusive: true,
      ),
      throwsArgumentError,
    );
  });

  test('rejects invalid ownership date ranges', () async {
    final ids = await holders();
    await expectLater(
      rights.createOwnership(
        holderId: ids[0]['id']! as String,
        assetType: 'release_track',
        assetId: 'track-3',
        share: 20,
        territory: 'Worldwide',
        startDate: '2025-12-31',
        endDate: '2025-01-01',
      ),
      throwsArgumentError,
    );
  });

  test('normalizes claim type and priority before saving', () async {
    final id = await rights.createClaim(
      claimType: ' COPYRIGHT ',
      assetType: 'release_track',
      assetId: 'track-normalized',
      claimantName: 'Claimant',
      title: 'Copyright claim',
      description: 'Description',
      priority: ' HIGH ',
    );
    final saved = await rights.claim(id);
    expect(saved!['claim_type'], 'copyright');
    expect(saved['priority'], 'high');
  });

  test('rejects counterclaims against a different asset', () async {
    final parentId = await rights.createClaim(
      claimType: 'copyright',
      assetType: 'release_track',
      assetId: 'track-parent',
      claimantName: 'Claimant A',
      title: 'Original claim',
      description: 'Description',
    );
    await expectLater(
      rights.createClaim(
        claimType: 'ownership',
        assetType: 'release_track',
        assetId: 'track-other',
        claimantName: 'Claimant B',
        title: 'Counterclaim',
        description: 'Description',
        parentClaimId: parentId,
      ),
      throwsArgumentError,
    );
  });

  test('rejects evidence with malformed checksum or checksum without file', () async {
    final claimId = await rights.createClaim(
      claimType: 'copyright',
      assetType: 'release_track',
      assetId: 'track-evidence',
      claimantName: 'Claimant',
      title: 'Evidence claim',
      description: 'Description',
    );
    await expectLater(
      rights.createClaimEvidence(
        claimId: claimId,
        evidenceType: 'document',
        title: 'Bad checksum',
        filePath: '/tmp/evidence.pdf',
        checksumSha256: 'not-a-sha256',
      ),
      throwsArgumentError,
    );
    await expectLater(
      rights.createClaimEvidence(
        claimId: claimId,
        evidenceType: 'document',
        title: 'Checksum without file',
        checksumSha256: List.filled(64, 'a').join(),
      ),
      throwsArgumentError,
    );
    expect(await rights.claimEvidence(claimId), isEmpty);
  });

  test('removes evidence record and records removal event atomically', () async {
    final claimId = await rights.createClaim(
      claimType: 'copyright',
      assetType: 'release_track',
      assetId: 'track-evidence-remove',
      claimantName: 'Claimant',
      title: 'Evidence removal claim',
      description: 'Description',
    );
    await rights.createClaimEvidence(
      claimId: claimId,
      evidenceType: 'document',
      title: 'Signed agreement',
      filePath: '/managed/evidence/agreement.pdf',
    );
    final evidence = await rights.claimEvidence(claimId);
    final evidenceId = evidence.single['id']! as String;

    await rights.removeClaimEvidence(evidenceId);

    expect(await rights.claimEvidence(claimId), isEmpty);
    final events = await rights.claimEvents(claimId);
    expect(events.any((event) => event['event_type'] == 'evidence_removed'), isTrue);
  });

  test('does not create a removal event when evidence record is missing', () async {
    final claimId = await rights.createClaim(
      claimType: 'copyright',
      assetType: 'release_track',
      assetId: 'track-missing-evidence',
      claimantName: 'Claimant',
      title: 'Missing evidence claim',
      description: 'Description',
    );

    await expectLater(
      rights.removeClaimEvidence('missing-evidence-id'),
      throwsArgumentError,
    );

    final events = await rights.claimEvents(claimId);
    expect(events.any((event) => event['event_type'] == 'evidence_removed'), isFalse);
  });

  test('requires a decision note when rejecting a claim', () async {
    final claimId = await rights.createClaim(
      claimType: 'copyright',
      assetType: 'release_track',
      assetId: 'track-reject',
      claimantName: 'Claimant',
      title: 'Claim to reject',
      description: 'Description',
    );
    await rights.transitionClaim(claimId: claimId, status: 'submitted');
    await rights.transitionClaim(claimId: claimId, status: 'under_review');
    await expectLater(
      rights.transitionClaim(claimId: claimId, status: 'rejected'),
      throwsArgumentError,
    );
    final saved = await rights.claim(claimId);
    expect(saved!['status'], 'under_review');
  });


  test('supports full rights holder CRUD and protects linked holders', () async {
    final rows = await rights.holders();
    final holderId = rows.first['id']! as String;
    await rights.updateHolder(id: holderId, name: 'Updated Holder', type: 'business', contact: 'legal@example.com', notes: 'Updated');
    final updated = (await rights.holders()).firstWhere((row) => row['id'] == holderId);
    expect(updated['name'], 'Updated Holder');
    expect(updated['holder_type'], 'business');
    expect(updated['contact'], 'legal@example.com');
    await rights.deleteHolder(rows.last['id']! as String);
    await rights.createOwnership(holderId: holderId, assetType: 'release_track', assetId: 'holder-protection', share: 100, territory: 'Worldwide');
    await expectLater(rights.deleteHolder(holderId), throwsA(isA<StateError>()));
    expect((await rights.holders()).any((row) => row['id'] == holderId), isTrue);
  });

  test('updates and deletes ownership while rechecking share limits', () async {
    final ids = await holders();
    await rights.createOwnership(holderId: ids[0]['id']! as String, assetType: 'release_track', assetId: 'ownership-update', share: 60, territory: 'Worldwide');
    final record = (await rights.ownerships()).single;
    await rights.updateOwnership(id: record['id']! as String, holderId: ids[0]['id']! as String, assetType: 'release_track', assetId: 'ownership-update', share: 75, territory: 'United States', notes: 'Revised');
    final updated = (await rights.ownerships()).single;
    expect(updated['share_percent'], 75);
    expect(updated['territory'], 'United States');
    expect(updated['notes'], 'Revised');
    await rights.createOwnership(holderId: ids[1]['id']! as String, assetType: 'release_track', assetId: 'ownership-update', share: 20, territory: 'United States');
    await expectLater(rights.updateOwnership(id: record['id']! as String, holderId: ids[0]['id']! as String, assetType: 'release_track', assetId: 'ownership-update', share: 85, territory: 'United States'), throwsA(isA<StateError>()));
    await rights.deleteOwnership(record['id']! as String);
    expect(await rights.ownerships(), hasLength(1));
  });

  test('updates and deletes licenses with exclusive overlap validation', () async {
    await rights.createLicense(assetType: 'release_track', assetId: 'license-update', licensor: 'Owner A', licensee: 'Platform A', usage: 'streaming', territory: 'Worldwide', exclusive: true);
    final record = (await rights.licenses()).single;
    await rights.updateLicense(id: record['id']! as String, assetType: 'release_track', assetId: 'license-update', licensor: 'Owner B', licensee: 'Platform B', usage: 'streaming', territory: 'Worldwide', exclusive: true, status: 'active', notes: 'Updated terms');
    var updated = (await rights.licenses()).single;
    expect(updated['licensor'], 'Owner B');
    expect(updated['licensee'], 'Platform B');
    expect(updated['notes'], 'Updated terms');
    await rights.createLicense(assetType: 'release_track', assetId: 'license-update', licensor: 'Owner C', licensee: 'Platform C', usage: 'streaming', territory: 'Worldwide', exclusive: false);
    final second = (await rights.licenses()).firstWhere((row) => row['licensee'] == 'Platform C');
    await expectLater(rights.updateLicense(id: second['id']! as String, assetType: 'release_track', assetId: 'license-update', licensor: 'Owner C', licensee: 'Platform C', usage: 'streaming', territory: 'Worldwide', exclusive: true), throwsA(isA<StateError>()));
    await rights.updateLicense(id: record['id']! as String, assetType: 'release_track', assetId: 'license-update', licensor: 'Owner B', licensee: 'Platform B', usage: 'streaming', territory: 'Worldwide', exclusive: false, status: 'terminated');
    updated = (await rights.licenses()).firstWhere((row) => row['id'] == record['id']);
    expect(updated['status'], 'terminated');
    await rights.deleteLicense(record['id']! as String);
    expect((await rights.licenses()).length, 1);
  });

}
