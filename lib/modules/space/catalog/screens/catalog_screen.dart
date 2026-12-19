import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:my_finance/core/widgets/app_form_sheet.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../widgets/catalog_plus_sheet.dart';
import '../widgets/catalog_forms.dart';
import '../widgets/royalty_forms.dart';
import 'package:my_finance/modules/space/content_id/domain/entities/media_file.dart';
import 'package:my_finance/modules/space/rights/services/rights_management_service.dart';
import '../services/catalog_service.dart';
import '../services/catalog_management_data.dart';

import '../services/royalty_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'distribution_management_screen.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import '../services/composition_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';
import 'package:my_finance/modules/space/screens/catalog_section_state.dart';
import 'package:my_finance/modules/space/screens/catalog_list.dart';
import 'package:my_finance/modules/space/screens/catalog_form_actions.dart';
import 'package:my_finance/modules/space/catalog/screens/artists_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/stores_platforms_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/releases_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/compositions_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/tracks_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/contributors_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/royalties_screen.dart';
import 'package:my_finance/modules/space/industry_partners/screens/companies_screen.dart';
import 'package:my_finance/modules/space/industry_partners/screens/labels_screen.dart';
import 'package:my_finance/modules/space/industry_partners/screens/publishers_screen.dart';
import 'package:my_finance/modules/space/industry_partners/screens/distributors_screen.dart';

extension CatalogPages on CatalogSectionState {
  Widget? catalogPage(String page) {
    return switch (page) {
      'Artists' => artistsPage(),
      'Stores / Platforms' => storesPlatformsPage(),
      'Releases' => releasesPage(),
      'Tracks' => tracksPage(),
      'Contributors' => contributorsPage(),
      'Compositions' => compositionsPage(),
      'Royalties' => royaltiesPage(),
      'Labels' => labelsPage(),
      'Companies' => companiesPage(),
      'Publishers' => publishersPage(),
      'Distributors' => distributorsPage(),
      _ => null,
    };
  }
}


/// Record page owned by the Catalog card.
class CatalogRecordsScreen extends StatelessWidget {
  const CatalogRecordsScreen({
    super.key,
    required this.host,
    required this.pageName,
  });

  final CatalogSectionState host;
  final String pageName;

  static const pageNames = <String>{
    'Artists', 'Stores / Platforms', 'Releases', 'Tracks',
    'Contributors', 'Compositions', 'Royalties',
    'Labels', 'Companies', 'Publishers', 'Distributors',
  };

  @override
  Widget build(BuildContext context) =>
      host.catalogPage(pageName) ?? const SizedBox.shrink();
}


extension CatalogAddActions on CatalogSectionState {
Future<void> openPlusSheet({int initialIndex = 2}) async {
    final actions = <String, IconData>{
      'Artist': Icons.person_outline,
      'Composition': Icons.library_music_outlined,
      'Release': Icons.album_outlined,
      'Royalty': Icons.payments_outlined,
    };
    await showCatalogPlusSheet(
      context: context,
      title: 'Add to Catalog',
      initialIndex: initialIndex,
      actions: actions.entries.map((entry) => CatalogPlusAction(
        label: entry.key,
        title: 'Add ${entry.key}',
        icon: entry.value,
        formBuilder: (formContext) {
          final save = (Map<String, Object?> values) async {
            await saveEntry(entry.key, values);
            if (formContext.mounted) Navigator.pop(formContext);
          };
          return switch (entry.key) {
            'Artist' => ArtistForm(artists: artists, labels: labels, publishers: publishers,
              companies: companies, distributors: distributors, releases: releases, onSave: save),
            'Release' => ReleaseForm(artists: artists, labels: labels, publishers: publishers,
              companies: companies, distributors: distributors, releases: releases,
              platforms: platforms,
              audioFiles: audioFiles, onSave: save),
            'Composition' => CompositionForm(artists: artists, labels: labels, publishers: publishers,
              companies: companies, distributors: distributors, releases: releases, onSave: save),
            'Royalty' => RoyaltyForms(artists: artists, labels: labels, publishers: publishers,
              distributors: distributors, releases: releases, releaseTracks: releaseTracks,
              wallets: wallets, receivedRecords: royalties.where((r) => r['record_type'] == 'received').toList(),
              onSave: save),
            _ => throw StateError('Unsupported catalog form.'),
          };
        },
      )).toList(),
    );
  }

}

extension CatalogOverviewPage on CatalogSectionState {
  Widget catalogPageFor(String page) {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Catalog could not be loaded'),
              const SizedBox(height: 8),
              Text(error!, textAlign: TextAlign.center),
              TextButton.icon(
                onPressed: loadRecords,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }
    if (CatalogRecordsScreen.pageNames.contains(page)) {
      return CatalogRecordsScreen(host: this, pageName: page);
    }
    return const SizedBox.shrink();
  }
}

extension CatalogSearchActions on CatalogSectionState {
  Future<void> editRelease(Map<String,Object?> row) => openForm('Release',existing:row);
  Future<void> editNamedRecord(String kind,Map<String,Object?> row) => openForm(kind,existing:row);

  void toggleSearch() {
    final tab = activeTabName;
    final opening = !searchOpen;
    updateView(() {
      if (tab == 'Catalog') {
        overviewSearchOpen = opening;
        if (!opening) {
          searchQuery = '';
          searchFilter = 'All';
        }
      } else {
        if (opening) {
          openTabSearches.add(tab);
        } else {
          openTabSearches.remove(tab);
          tabSearchQueries.remove(tab);
          tabFilterModes.remove(tab);
        }
      }
      searchController.text = opening
          ? (tab == 'Catalog' ? searchQuery : (tabSearchQueries[tab] ?? ''))
          : '';
    });
  }

  Future<void> openSearchResult(Map<String, Object?> result) async {
    resetPageStack(activeTabName);
    final row = result['row'] as Map<String, Object?>;
    final kind = result['kind']?.toString() ?? '';
    switch (kind) {
      case 'Artist': await showArtist(row); break;
      case 'Label': await showLabel(row); break;
      case 'Company': await showCompany(row); break;
      case 'Distributor': await showDistributor(row); break;
      case 'Publisher': await showPublisher(row); break;
      case 'Release': await showRelease(row); break;
      case 'Composition': await openForm('Composition', existing: row); break;
      case 'Royalty': await editRoyalty(row); break;
    }
  }

  Future<void> openAddSheet({int initialIndex = 2}) async => openPlusSheet(initialIndex: initialIndex);


}
