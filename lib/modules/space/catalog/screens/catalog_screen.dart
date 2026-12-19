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
  void openCatalogManagement(String entity, {bool addToHistory = false}) {
    final page = switch (entity) {
      'Company' => 'Companies', 'Publisher' => 'Publishers', 'Label' => 'Labels',
      'Distributor' => 'Distributors', _ => 'Catalog',
    };
    showCatalogPage(page, addToHistory: addToHistory);
  }

  void showCatalogOverview() {
    resetPageStack('Catalog');
  }

  String formatActivityTimestamp(Object? rawValue) {
    final raw = rawValue?.toString() ?? '';
    if (raw.isEmpty) return '';
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return raw;
    final date = parsed.toLocal();
    const weekdays = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];
    const months = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
    final weekday = weekdays[date.weekday - 1];
    final month = months[date.month - 1];
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');
    final second = date.second.toString().padLeft(2, '0');
    return weekday + ', ' + date.day.toString() + ' ' + month + ' ' + date.year.toString() + ' ' + hour + ':' + minute + ':' + second;
  }

  Widget overviewPage() {
    final scheme = Theme.of(context).colorScheme;
    final missingUpc = releases.where((row) => (row['upc']?.toString() ?? '').isEmpty).length;
    final missingArtwork = releases.where((row) => (row['artwork_path']?.toString() ?? '').isEmpty).length;
    final missingIsrc = releaseTracksMissingIsrc;
    final withoutTracks = releases.where((row) => ((row['track_count'] as num?)?.toInt() ?? 0) == 0).length;
    final healthIssues = missingUpc + missingArtwork + missingIsrc + withoutTracks;

    final pages = <({String title, int count, IconData icon, String pageKey})>[
      (title: 'Artists', count: artists.length, icon: Icons.person_outline, pageKey: 'artists'),
      (title: 'Releases', count: releases.length, icon: Icons.album_outlined, pageKey: 'releases'),
      (title: 'Compositions', count: compositions.length, icon: Icons.library_music_outlined, pageKey: 'compositions'),
      (title: 'Royalties', count: royalties.length, icon: Icons.payments_outlined, pageKey: 'royalties'),
    ];

    Widget heading(String title, {String? subtitle, String? inlineSubtitle, Widget? trailing, double bottomGap = 10}) => Padding(
      padding: EdgeInsets.only(bottom: bottomGap),
      child: Row(children: [
        Expanded(
          child: inlineSubtitle == null
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(subtitle, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                  ],
                ])
              : Text.rich(
                  TextSpan(children: [
                    TextSpan(
                      text: title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    TextSpan(
                      text: ' $inlineSubtitle',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
        ),
        if (trailing != null) trailing,
      ]),
    );

    Widget metricCard(({String title, int count, IconData icon, String pageKey}) item) => Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openCatalogPage(item.pageKey),
        borderRadius: BorderRadius.circular(13),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(children: [
            Container(
              width: 24, height: 24,
              decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainer, borderRadius: BorderRadius.circular(11)),
              child: Icon(item.icon, size: 14, color: Theme.of(context).colorScheme.primary),
            ),
            const SizedBox(width: 6),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(item.count.toString(), style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800, height: 1.0)),
              const SizedBox(height: 2),
              Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
            ])),
            Icon(Icons.chevron_right_rounded, size: 15, color: Theme.of(context).colorScheme.primary),
          ]),
        ),
      ),
    );

    Widget healthRow(String label, int count, int total, IconData icon) {
      final ratio = total == 0 ? 0.0 : (count / total).clamp(0.0, 1.0).toDouble();
      final healthy = count == 0;
      final statusColor = healthy ? scheme.tertiary : scheme.error;
      return Padding(
        padding: const EdgeInsets.only(bottom: 13),
        child: Column(children: [
          Row(children: [
            Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 9),
            Expanded(child: Text(label, style: Theme.of(context).textTheme.bodyMedium)),
            Text(count.toString(), style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800, color: statusColor)),
          ]),
          const SizedBox(height: 7),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: LinearProgressIndicator(value: ratio, minHeight: 5, backgroundColor: scheme.surfaceContainerHighest, color: statusColor),
          ),
        ]),
      );
    }

    return RefreshIndicator(
      onRefresh: loadRecords,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          heading('Catalog at a Glance'),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: pages.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 9,
              mainAxisSpacing: 9,
              mainAxisExtent: 58,
            ),
            itemBuilder: (context, index) => metricCard(pages[index]),
          ),
          const SizedBox(height: 12),
          heading(
            healthIssues == 0
                ? 'No metadata issues detected'
                : '$healthIssues metadata checks need attention',
            bottomGap: 8,
            trailing: Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: (healthIssues == 0 ? scheme.tertiary : scheme.error).withValues(alpha: .10),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                healthIssues == 0 ? Icons.check_circle_outline : Icons.health_and_safety_outlined,
                size: 20,
                color: healthIssues == 0 ? scheme.tertiary : scheme.error,
              ),
            ),
          ),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 1),
              child: Column(children: [
                healthRow('Releases missing UPC', missingUpc, releases.length, Icons.qr_code_2),
                healthRow('Releases missing artwork', missingArtwork, releases.length, Icons.image_outlined),
                healthRow('Tracks missing ISRC', missingIsrc, releaseTrackCount, Icons.fingerprint),
                healthRow('Releases without tracks', withoutTracks, releases.length, Icons.queue_music_outlined),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          heading('Recent Activity',
            bottomGap: 6,
            trailing: TextButton(onPressed: loadRecords, child: const Text('Refresh'))),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: recentActivity.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Column(children: [
                      Icon(Icons.history_rounded, size: 30, color: Theme.of(context).colorScheme.primary),
                      const SizedBox(height: 7),
                      Text('Your latest catalog activity will appear here.', textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                    ]),
                  )
                : Column(children: recentActivity.take(6).toList().asMap().entries.map((entry) {
                    final index = entry.key;
                    final item = entry.value;
                    final isLast = index == recentActivity.take(6).length - 1;
                    final kind = item['kind']?.toString() ?? 'Record';
                    final icon = switch (kind) {
                      'Artist' => Icons.person_outline,
                      'Label' => Icons.label_outline,
                      'Release' => Icons.album_outlined,
                      'Composition' => Icons.library_music_outlined,
                      _ => Icons.business_outlined,
                    };
                    final timestamp = item['updated_at'] == item['created_at']
                        ? item['created_at']
                        : (item['updated_at'] ?? item['created_at']);
                    final activityText = kind + ' • ' +
                        (item['created_at'] == item['updated_at'] ? 'Added' : 'Updated') +
                        ' • ' + formatActivityTimestamp(timestamp);
                    return Padding(
                      padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Container(
                          width: 34, height: 34,
                          decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary.withValues(alpha: .16), borderRadius: BorderRadius.circular(11)),
                          child: Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
                        ),
                        const SizedBox(width: 10),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(item['title']?.toString() ?? '', style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 3),
                          Text(activityText, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                        ])),
                      ]),
                    );
                  }).toList(),
            ),
          ),
          ),
        ],
      ),
    );
  }
  Widget catalogPageFor(String page) {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (error != null) {
      return Center(child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Catalog could not be loaded'),
          const SizedBox(height: 8),
          Text(error!, textAlign: TextAlign.center),
          TextButton.icon(onPressed: loadRecords, icon: const Icon(Icons.refresh), label: const Text('Retry')),
        ]),
      ));
    }
    if (CatalogRecordsScreen.pageNames.contains(page)) {
      return CatalogRecordsScreen(host: this, pageName: page);
    }
    if (PartnersRecordsScreen.pageNames.contains(page)) {
      return PartnersRecordsScreen(host: this, pageName: page);
    }
    return overviewPage();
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

  Future<List<Map<String, Object?>>> searchCatalogRecords(String query) async {
    if (loading || error != null) await loadRecords();
    final terms = query.toLowerCase().split(RegExp(r'\\s+')).where((term) => term.isNotEmpty).toList();
    final results = <Map<String, Object?>>[];
    void addRows(List<Map<String, Object?>> rows, String kind, String Function(Map<String, Object?>) title,
        List<String?> Function(Map<String, Object?>) fields, String Function(Map<String, Object?>) subtitle) {
      for (final row in rows) {
        final searchable = fields(row).whereType<String>().join(' ').toLowerCase();
        if (terms.every(searchable.contains)) {
          results.add({'kind': kind, 'title': title(row), 'subtitle': subtitle(row), 'row': row});
        }
      }
    }
    addRows(artists, 'Artist', (r) => r['display_name']?.toString() ?? '',
      (r) => [r['display_name']?.toString(), r['legal_name']?.toString(), r['notes']?.toString()],
      (r) => r['legal_name']?.toString() ?? 'Artist');
    addRows(labels, 'Label', (r) => r['name']?.toString() ?? '',
      (r) => [r['name']?.toString(), r['notes']?.toString()], (_) => 'Record label');
    addRows(companies, 'Company', (r) => r['name']?.toString() ?? '',
      (r) => [r['name']?.toString(), r['website']?.toString(), r['contact_person']?.toString(), r['notes']?.toString()],
      (_) => 'Company');
    addRows(distributors, 'Distributor', (r) => r['name']?.toString() ?? '',
      (r) => [r['name']?.toString(), r['website']?.toString(), r['contact_person']?.toString(), r['notes']?.toString()],
      (_) => 'Distributor');
    addRows(releases, 'Release', (r) => r['title']?.toString() ?? '',
      (r) => [r['title']?.toString(), r['release_type']?.toString(), r['upc']?.toString(),
        r['label_name']?.toString(), r['company_name']?.toString(), r['distributor_name']?.toString(), r['notes']?.toString()],
      (r) => [r['release_type']?.toString(), r['upc']?.toString()].where((v) => (v ?? '').isNotEmpty).join(' • '));
    addRows(compositions, 'Composition', (r) => r['title']?.toString() ?? '',
      (r) => [r['title']?.toString(), r['iswc']?.toString(), r['publisher_name']?.toString(),
        r['composers']?.toString(), r['lyricists']?.toString(), r['notes']?.toString()],
      (r) => ['ISWC: ${r['iswc'] ?? 'Not assigned'}', r['publisher_name']?.toString()].where((v) => (v ?? '').isNotEmpty).join(' • '));
    addRows(royalties, 'Royalty', (r) => ((r['type'] == 'publisher' ? r['publisher'] : r['distributor']) ?? r['rights_holder_name'] ?? r['payee_name'] ?? '').toString(),
      (r) => [((r['type'] == 'publisher' ? r['publisher'] : r['distributor']) ?? r['rights_holder_name'] ?? r['payee_name'])?.toString(), r['asset_type']?.toString(), r['asset_id']?.toString(),
        r['currency_code']?.toString(), r['net_amount']?.toString(), r['payable_amount']?.toString(), r['status']?.toString(),
        r['reference']?.toString(), r['period_start']?.toString(), r['period_end']?.toString(), r['notes']?.toString()],      (r) => [r['asset_type']?.toString(), r['currency_code']?.toString(), r['net_amount']?.toString(), r['status']?.toString()]
          .where((v) => (v ?? '').isNotEmpty).join(' • '));
    return results;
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

  List<Map<String, Object?>> overviewSearchResults() {
    final query = searchQuery.trim().toLowerCase();
    if (query.isEmpty) return [];
    final results = <Map<String, Object?>>[];
    void addRows(List<Map<String, Object?>> rows, String kind, String Function(Map<String, Object?>) name, List<String?> Function(Map<String, Object?>) fields) {
      for (final row in rows) {
        if (fields(row).any((value) => value?.toLowerCase().contains(query) ?? false)) {
          results.add({'kind': kind, 'name': name(row), 'row': row});
        }
      }
    }
    addRows(artists, 'Artist', (r) => r['display_name']?.toString() ?? '', (r) => [r['display_name']?.toString(), r['legal_name']?.toString()]);
    addRows(labels, 'Label', (r) => r['name']?.toString() ?? '', (r) => [r['name']?.toString()]);
    addRows(companies, 'Company', (r) => r['name']?.toString() ?? '', (r) => [r['name']?.toString(), r['website']?.toString(), r['contact_person']?.toString()]);
    addRows(distributors, 'Distributor', (r) => r['name']?.toString() ?? '', (r) => [r['name']?.toString(), r['website']?.toString(), r['contact_person']?.toString()]);
    addRows(releases, 'Release', (r) => r['title']?.toString() ?? '', (r) => [r['title']?.toString(), r['release_type']?.toString(), r['upc']?.toString(), r['label_name']?.toString(), r['company_name']?.toString(), r['distributor_name']?.toString()]);
    addRows(compositions, 'Composition', (r) => r['title']?.toString() ?? '', (r) => [r['title']?.toString(), r['iswc']?.toString(), r['publisher_name']?.toString(), r['composers']?.toString(), r['lyricists']?.toString()]);
    return results;
  }

  List<Map<String, Object?>> filteredOverviewSearchResults() {
    final results = overviewSearchResults();
    if (searchFilter == 'All') return results;
    final kind = searchFilter == 'Companies' ? 'Company' : searchFilter == 'Distributors' ? 'Distributor' : searchFilter.substring(0, searchFilter.length - 1);
    return results.where((result) => result['kind'] == kind).toList();
  }


  void openCatalogPage(String pageKey) {
    final page = CatalogDataScreen.pageNamesByKey[pageKey];
    if (page == null || !CatalogDataScreenState.catalogTabNames.contains(page)) return;
    showCatalogPage(page);
  }



}
