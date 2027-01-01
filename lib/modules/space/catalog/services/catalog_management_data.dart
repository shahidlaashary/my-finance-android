import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'package:my_finance/modules/space/catalog/services/catalog_service.dart';
import 'package:my_finance/modules/space/catalog/services/composition_service.dart';
import 'package:my_finance/modules/space/catalog/services/royalty_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';
import 'package:my_finance/modules/space/content_id/domain/entities/media_file.dart';

/// Loads the combined datasets needed by Catalog management views.
/// Keeps screen widgets focused on presentation instead of coordinating each service.
class CatalogManagementData {
  const CatalogManagementData({
    required this.catalog,
    required this.compositions,
    required this.royalties,
    required this.mediaLibrary,
  });

  final CatalogService catalog;
  final CompositionService compositions;
  final RoyaltyService royalties;
  final MediaLibraryService mediaLibrary;

  Future<Map<String, Object?>> load() async {
    final values = await Future.wait<dynamic>([
      catalog.releaseCatalog(),
      catalog.releaseTrackHealthSummary(),
      compositions.compositions(),
      catalog.artists(),
      royalties.allRecords(),
      catalog.recentCatalogActivity(),
      royalties.allPayments(),
      WalletService.getWallets(),
    ]);
    final releases = values[0] as List<Map<String, Object?>>;
    final trackHealth = values[1] as Map<String, Object?>;
    final secondary = await Future.wait<dynamic>([
      catalog.releaseTracksForReleases(
        releases.map((release) => release['id'].toString()),
      ),
      catalog.contributors(),
      catalog.platforms(),
      mediaLibrary.browse(mediaType: MediaType.audio, limit: 1000),
    ]);
    final trackGroups =
        secondary[0] as Map<String, List<Map<String, Object?>>>;
    final releaseTracks = <Map<String, Object?>>[];
    for (final release in releases) {
      final releaseId = release['id'].toString();
      for (final track in trackGroups[releaseId] ?? const []) {
        releaseTracks.add({
          ...track,
          'release_title': release['title'],
        });
      }
    }
    final contributors = secondary[1] as List<Map<String, Object?>>;
    final platforms = secondary[2] as List<Map<String, Object?>>;
    final audioFiles = secondary[3] as List<MediaFile>;
    return {
      'releases': releases,
      'releaseTracks': releaseTracks,
      'releaseTrackCount': (trackHealth['total'] as num?)?.toInt() ?? 0,
      'releaseTracksMissingIsrc': (trackHealth['missing_isrc'] as num?)?.toInt() ?? 0,
      'compositions': values[2] as List<Map<String, Object?>>,
      'artists': values[3] as List<Map<String, Object?>>,
      'royalties': [
        ...(values[4] as List<Map<String, Object?>>),
        ...(values[6] as List<Map<String, Object?>>).map((payment) => <String, Object?>{...payment, 'record_type': 'paid', 'received_date': payment['payment_date']}),
      ],
      'recentActivity': values[5] as List<Map<String, Object?>>,
      'royaltyPayments': values[6] as List<Map<String, Object?>>,
      'wallets': values[7] as List<Map<String, dynamic>>,
      'contributors': contributors,
      'platforms': platforms,
      'audioFiles': audioFiles.map((file) => file.toMap()).toList(),
    };
  }
}
