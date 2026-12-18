import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'package:my_finance/modules/space/catalog/services/catalogue_service.dart';
import 'package:my_finance/modules/space/catalog/services/composition_service.dart';
import 'package:my_finance/modules/space/catalog/services/royalty_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';
import 'package:my_finance/modules/space/content_id/domain/entities/media_file.dart';

class CatalogManagementData {
  const CatalogManagementData({
    required this.catalogue,
    required this.compositions,
    required this.royalties,
    required this.mediaLibrary,
  });

  final CatalogueService catalogue;
  final CompositionService compositions;
  final RoyaltyService royalties;
  final MediaLibraryService mediaLibrary;

  Future<Map<String, Object?>> load() async {
    final values = await Future.wait<dynamic>([
      catalogue.releaseCatalogue(),
      catalogue.releaseTrackHealthSummary(),
      compositions.compositions(),
      catalogue.artists(),
      royalties.allRecords(),
      catalogue.recentCatalogueActivity(),
      WalletService.getWallets(),
    ]);
    final releases = values[0] as List<Map<String, Object?>>;
    final trackHealth = values[1] as Map<String, Object?>;
    final trackGroups = await Future.wait(
      releases.map((release) => catalogue.releaseTracks(release['id'].toString())),
    );
    final releaseTracks = <Map<String, Object?>>[];
    for (var i = 0; i < trackGroups.length; i++) {
      for (final track in trackGroups[i]) {
        releaseTracks.add({...track, 'release_title': releases[i]['title']});
      }
    }
    final contributors = await catalogue.contributors();
    final platforms = await catalogue.platforms();
    final audioFiles = await mediaLibrary.browse(mediaType: MediaType.audio, limit: 1000);
    return {
      'releases': releases,
      'releaseTracks': releaseTracks,
      'releaseTrackCount': (trackHealth['total'] as num?)?.toInt() ?? 0,
      'releaseTracksMissingIsrc': (trackHealth['missing_isrc'] as num?)?.toInt() ?? 0,
      'compositions': values[2] as List<Map<String, Object?>>,
      'artists': values[3] as List<Map<String, Object?>>,
      'royalties': values[4] as List<Map<String, Object?>>,
      'recentActivity': values[5] as List<Map<String, Object?>>,
      'wallets': values[6] as List<Map<String, dynamic>>,
      'contributors': contributors,
      'platforms': platforms,
      'audioFiles': audioFiles.map((file) => file.toMap()).toList(),
    };
  }
}
