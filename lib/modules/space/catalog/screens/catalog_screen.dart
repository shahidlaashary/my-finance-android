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
import '../services/industry_partners_data.dart';
import '../services/royalty_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'distribution_management_screen.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import '../services/composition_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';
import 'catalog_screen.dart';
import 'catalog_list.dart';
import 'partners_screen.dart';
import 'catalog_form_actions.dart';
import 'artists_screen.dart';
import 'stores_platforms_screen.dart';
import 'releases_screen.dart';
import 'compositions_screen.dart';
import 'tracks_screen.dart';
import 'contributors_screen.dart';
import 'royalties_screen.dart';
import 'labels_screen.dart';
import 'companies_screen.dart';
import 'publishers_screen.dart';
import 'distributors_screen.dart';
import 'catalog_data_screen.dart';

extension CatalogPages on CatalogDataScreenState {
  Widget? catalogPage(String page) {
    return switch (page) {
      'Artists' => artistsPage(),
      'Stores / Platforms' => storesPlatformsPage(),
      'Releases' => releasesPage(),
      'Tracks' => tracksPage(),
      'Contributors' => contributorsPage(),
      'Compositions' => compositionsPage(),
      'Royalties' => royaltiesPage(),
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

  final CatalogDataScreenState host;
  final String pageName;

  static const pageNames = <String>{
    'Artists', 'Stores / Platforms', 'Releases', 'Tracks',
    'Contributors', 'Compositions', 'Royalties',
  };

  @override
  Widget build(BuildContext context) =>
      host.catalogPage(pageName) ?? const SizedBox.shrink();
}


extension CatalogAddActions on CatalogDataScreenState {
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

extension CatalogOverviewPage on CatalogDataScreenState {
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
    if (PartnersRecordsScreen.pageNames.contains(page)) {
      return PartnersRecordsScreen(host: this, pageName: page);
    }
    return const SizedBox.shrink();
  }
}

extension CatalogSearchActions on CatalogDataScreenState {
  Future<void> editRelease(Map<String,Object?> row) => openForm('Release',existing:row);
  Future<void> editNamedRecord(String kind,Map<String,Object?> row) => openForm(kind,existing:row);

  String filterModeFor(String tab) => tabFilterModes[tab] ?? 'All';

  List<Map<String, Object?>> visibleRows(List<Map<String, Object?>> rows, String tab) {
    final query = (tabSearchQueries[tab] ?? '').trim().toLowerCase();
    final filterMode = filterModeFor(tab);
    return rows.where((row) {
      if (filterMode != 'All') {
        if (tab == 'Releases' &&
            row['release_type']?.toString().toLowerCase() != filterMode.toLowerCase()) return false;
        if (tab == 'Royalties' && filterMode == 'Received' && row['record_type'] != 'received') return false;
        if (tab == 'Royalties' && filterMode == 'Payable' && row['record_type'] != 'payable') return false;
      }
      if (query.isEmpty) return true;
      final fields = switch (tab) {
        'Artists' => [row['display_name'], row['legal_name']],
        'Stores / Platforms' => [row['name'], row['platform_type'], row['website']],
        'Labels' => [row['name']],
        'Releases' => [row['title'], row['release_type'], row['upc'], row['label_name'], row['company_name'], row['distributor_name']],
        'Compositions' => [row['title'], row['iswc'], row['publisher_name'], row['composers'], row['lyricists']],
        'Royalties' => [row['distributor'], row['publisher'], row['rights_holder_name'], row['asset_name'], row['currency_code'], row['status'], row['reference']],
        _ => [row['title'], row['isrc'], row['release_titles']],
      };
      return fields.any((value) => value?.toString().toLowerCase().contains(query) ?? false);
    }).toList();
  }


  void toggleSearch() {
    final tab = activeTabName;
    final opening = !searchOpen;
    setState(() {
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
      case 'Company': await showNamedRecord('Company', row); break;
      case 'Distributor': await showNamedRecord('Distributor', row); break;
      case 'Release': await showRelease(row); break;
      case 'Composition': await openForm('Composition', existing: row); break;
      case 'Royalty': await editRoyalty(row); break;
    }
  }

  Future<void> openAddSheet({int initialIndex = 2}) async => openPlusSheet(initialIndex: initialIndex);


}
