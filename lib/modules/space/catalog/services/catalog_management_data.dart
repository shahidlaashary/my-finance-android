import 'package:my_finance/modules/space/services/workspace_data_notifier.dart';
import 'package:flutter/foundation.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'package:my_finance/modules/space/catalog/services/catalog_service.dart';
import 'package:my_finance/modules/space/catalog/services/composition_service.dart';
import 'package:my_finance/modules/space/catalog/services/royalty_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';
import 'package:my_finance/modules/space/content_id/domain/entities/media_file.dart';

class CatalogManagementData {
  static ValueNotifier<int> get creatorRecordsRevision => WorkspaceDataNotifier.revision;

  static void notifyCreatorRecordsChanged() {
    WorkspaceDataNotifier.notifyChanged();
  }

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
    final trackGroups = await Future.wait(
      releases.map((release) => catalog.releaseTracks(release['id'].toString())),
    );
    final releaseTracks = <Map<String, Object?>>[];
    for (var i = 0; i < trackGroups.length; i++) {
      for (final track in trackGroups[i]) {
        releaseTracks.add({...track, 'release_title': releases[i]['title']});
      }
    }
    final contributors = await catalog.contributors();
    final platforms = await catalog.platforms();
    final audioFiles = await mediaLibrary.browse(mediaType: MediaType.audio, limit: 1000);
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
