part of 'catalog_data_screen.dart';

extension _CatalogPages on CatalogDataScreenState {
  Widget? _catalogPage(String page) {
    return switch (page) {
      'Artists' => _artistsPage(),
      'Stores / Platforms' => _storesPlatformsPage(),
      'Releases' => _releasesPage(),
      'Tracks' => _tracksPage(),
      'Contributors' => _contributorsPage(),
      'Compositions' => _compositionsPage(),
      'Royalties' => _royaltiesPage(),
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
      host._catalogPage(pageName) ?? const SizedBox.shrink();
}


extension _CatalogAddActions on CatalogDataScreenState {
Future<void> _openPlusSheet({int initialIndex = 2}) async {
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
            await _saveEntry(entry.key, values);
            if (formContext.mounted) Navigator.pop(formContext);
          };
          return switch (entry.key) {
            'Artist' => ArtistForm(artists: _artists, labels: _labels, publishers: _publishers,
              companies: _companies, distributors: _distributors, releases: _releases, onSave: save),
            'Release' => ReleaseForm(artists: _artists, labels: _labels, publishers: _publishers,
              companies: _companies, distributors: _distributors, releases: _releases,
              platforms: _platforms,
              audioFiles: _audioFiles, onSave: save),
            'Composition' => CompositionForm(artists: _artists, labels: _labels, publishers: _publishers,
              companies: _companies, distributors: _distributors, releases: _releases, onSave: save),
            'Royalty' => RoyaltyForms(artists: _artists, labels: _labels, publishers: _publishers,
              distributors: _distributors, releases: _releases, releaseTracks: _releaseTracks,
              wallets: _wallets, receivedRecords: _royalties.where((r) => r['record_type'] == 'received').toList(),
              onSave: save),
            _ => throw StateError('Unsupported catalog form.'),
          };
        },
      )).toList(),
    );
  }

}

extension _CatalogOverviewPage on CatalogDataScreenState {
  void openCatalogManagement(String entity, {bool addToHistory = false}) {
    final page = switch (entity) {
      'Company' => 'Companies', 'Publisher' => 'Publishers', 'Label' => 'Labels',
      'Distributor' => 'Distributors', _ => 'Catalog',
    };
    _showCatalogPage(page, addToHistory: addToHistory);
  }

  void showCatalogOverview() {
    _resetPageStack('Catalog');
  }

  String _formatActivityTimestamp(Object? rawValue) {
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

  Widget _overviewPage() {
    final scheme = Theme.of(context).colorScheme;
    final missingUpc = _releases.where((row) => (row['upc']?.toString() ?? '').isEmpty).length;
    final missingArtwork = _releases.where((row) => (row['artwork_path']?.toString() ?? '').isEmpty).length;
    final missingIsrc = _releaseTracksMissingIsrc;
    final withoutTracks = _releases.where((row) => ((row['track_count'] as num?)?.toInt() ?? 0) == 0).length;
    final healthIssues = missingUpc + missingArtwork + missingIsrc + withoutTracks;

    final pages = <({String title, int count, IconData icon, String pageKey})>[
      (title: 'Artists', count: _artists.length, icon: Icons.person_outline, pageKey: 'artists'),
      (title: 'Releases', count: _releases.length, icon: Icons.album_outlined, pageKey: 'releases'),
      (title: 'Compositions', count: _compositions.length, icon: Icons.library_music_outlined, pageKey: 'compositions'),
      (title: 'Royalties', count: _royalties.length, icon: Icons.payments_outlined, pageKey: 'royalties'),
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
        onTap: () => _openCatalogPage(item.pageKey),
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
      onRefresh: _loadRecords,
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
                healthRow('Releases missing UPC', missingUpc, _releases.length, Icons.qr_code_2),
                healthRow('Releases missing artwork', missingArtwork, _releases.length, Icons.image_outlined),
                healthRow('Tracks missing ISRC', missingIsrc, _releaseTrackCount, Icons.fingerprint),
                healthRow('Releases without tracks', withoutTracks, _releases.length, Icons.queue_music_outlined),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          heading('Recent Activity',
            bottomGap: 6,
            trailing: TextButton(onPressed: _loadRecords, child: const Text('Refresh'))),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: _recentActivity.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Column(children: [
                      Icon(Icons.history_rounded, size: 30, color: Theme.of(context).colorScheme.primary),
                      const SizedBox(height: 7),
                      Text('Your latest catalog activity will appear here.', textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                    ]),
                  )
                : Column(children: _recentActivity.take(6).toList().asMap().entries.map((entry) {
                    final index = entry.key;
                    final item = entry.value;
                    final isLast = index == _recentActivity.take(6).length - 1;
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
                        ' • ' + _formatActivityTimestamp(timestamp);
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
  Widget _catalogPageFor(String page) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Catalog could not be loaded'),
          const SizedBox(height: 8),
          Text(_error!, textAlign: TextAlign.center),
          TextButton.icon(onPressed: _loadRecords, icon: const Icon(Icons.refresh), label: const Text('Retry')),
        ]),
      ));
    }
    if (CatalogRecordsScreen.pageNames.contains(page)) {
      return CatalogRecordsScreen(host: this, pageName: page);
    }
    if (PartnersRecordsScreen.pageNames.contains(page)) {
      return PartnersRecordsScreen(host: this, pageName: page);
    }
    return _overviewPage();
  }

}

extension _CatalogSearchActions on CatalogDataScreenState {
  Future<void> _editRelease(Map<String,Object?> row) => _openForm('Release',existing:row);
  Future<void> _editNamedRecord(String kind,Map<String,Object?> row) => _openForm(kind,existing:row);

  String _filterModeFor(String tab) => _tabFilterModes[tab] ?? 'All';

  List<Map<String, Object?>> _visibleRows(List<Map<String, Object?>> rows, String tab) {
    final query = (_tabSearchQueries[tab] ?? '').trim().toLowerCase();
    final filterMode = _filterModeFor(tab);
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


  void _toggleSearch() {
    final tab = _activeTabName;
    final opening = !_searchOpen;
    _setState(() {
      if (tab == 'Catalog') {
        _overviewSearchOpen = opening;
        if (!opening) {
          _searchQuery = '';
          _searchFilter = 'All';
        }
      } else {
        if (opening) {
          _openTabSearches.add(tab);
        } else {
          _openTabSearches.remove(tab);
          _tabSearchQueries.remove(tab);
          _tabFilterModes.remove(tab);
        }
      }
      _searchController.text = opening
          ? (tab == 'Catalog' ? _searchQuery : (_tabSearchQueries[tab] ?? ''))
          : '';
    });
  }

  Future<List<Map<String, Object?>>> searchCatalogRecords(String query) async {
    if (_loading || _error != null) await _loadRecords();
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
    addRows(_artists, 'Artist', (r) => r['display_name']?.toString() ?? '',
      (r) => [r['display_name']?.toString(), r['legal_name']?.toString(), r['notes']?.toString()],
      (r) => r['legal_name']?.toString() ?? 'Artist');
    addRows(_labels, 'Label', (r) => r['name']?.toString() ?? '',
      (r) => [r['name']?.toString(), r['notes']?.toString()], (_) => 'Record label');
    addRows(_companies, 'Company', (r) => r['name']?.toString() ?? '',
      (r) => [r['name']?.toString(), r['website']?.toString(), r['contact_person']?.toString(), r['notes']?.toString()],
      (_) => 'Company');
    addRows(_distributors, 'Distributor', (r) => r['name']?.toString() ?? '',
      (r) => [r['name']?.toString(), r['website']?.toString(), r['contact_person']?.toString(), r['notes']?.toString()],
      (_) => 'Distributor');
    addRows(_releases, 'Release', (r) => r['title']?.toString() ?? '',
      (r) => [r['title']?.toString(), r['release_type']?.toString(), r['upc']?.toString(),
        r['label_name']?.toString(), r['company_name']?.toString(), r['distributor_name']?.toString(), r['notes']?.toString()],
      (r) => [r['release_type']?.toString(), r['upc']?.toString()].where((v) => (v ?? '').isNotEmpty).join(' • '));
    addRows(_compositions, 'Composition', (r) => r['title']?.toString() ?? '',
      (r) => [r['title']?.toString(), r['iswc']?.toString(), r['publisher_name']?.toString(),
        r['composers']?.toString(), r['lyricists']?.toString(), r['notes']?.toString()],
      (r) => ['ISWC: ${r['iswc'] ?? 'Not assigned'}', r['publisher_name']?.toString()].where((v) => (v ?? '').isNotEmpty).join(' • '));
    addRows(_royalties, 'Royalty', (r) => ((r['type'] == 'publisher' ? r['publisher'] : r['distributor']) ?? r['rights_holder_name'] ?? r['payee_name'] ?? '').toString(),
      (r) => [((r['type'] == 'publisher' ? r['publisher'] : r['distributor']) ?? r['rights_holder_name'] ?? r['payee_name'])?.toString(), r['asset_type']?.toString(), r['asset_id']?.toString(),
        r['currency_code']?.toString(), r['net_amount']?.toString(), r['payable_amount']?.toString(), r['status']?.toString(),
        r['reference']?.toString(), r['period_start']?.toString(), r['period_end']?.toString(), r['notes']?.toString()],      (r) => [r['asset_type']?.toString(), r['currency_code']?.toString(), r['net_amount']?.toString(), r['status']?.toString()]
          .where((v) => (v ?? '').isNotEmpty).join(' • '));
    return results;
  }

  Future<void> openSearchResult(Map<String, Object?> result) async {
    _resetPageStack(_activeTabName);
    final row = result['row'] as Map<String, Object?>;
    final kind = result['kind']?.toString() ?? '';
    switch (kind) {
      case 'Artist': await _showArtist(row); break;
      case 'Label': await _showLabel(row); break;
      case 'Company': await _showNamedRecord('Company', row); break;
      case 'Distributor': await _showNamedRecord('Distributor', row); break;
      case 'Release': await _showRelease(row); break;
      case 'Composition': await _openForm('Composition', existing: row); break;
      case 'Royalty': await _editRoyalty(row); break;
    }
  }

  Future<void> openAddSheet({int initialIndex = 2}) async => _openPlusSheet(initialIndex: initialIndex);

  List<Map<String, Object?>> _overviewSearchResults() {
    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) return [];
    final results = <Map<String, Object?>>[];
    void addRows(List<Map<String, Object?>> rows, String kind, String Function(Map<String, Object?>) name, List<String?> Function(Map<String, Object?>) fields) {
      for (final row in rows) {
        if (fields(row).any((value) => value?.toLowerCase().contains(query) ?? false)) {
          results.add({'kind': kind, 'name': name(row), 'row': row});
        }
      }
    }
    addRows(_artists, 'Artist', (r) => r['display_name']?.toString() ?? '', (r) => [r['display_name']?.toString(), r['legal_name']?.toString()]);
    addRows(_labels, 'Label', (r) => r['name']?.toString() ?? '', (r) => [r['name']?.toString()]);
    addRows(_companies, 'Company', (r) => r['name']?.toString() ?? '', (r) => [r['name']?.toString(), r['website']?.toString(), r['contact_person']?.toString()]);
    addRows(_distributors, 'Distributor', (r) => r['name']?.toString() ?? '', (r) => [r['name']?.toString(), r['website']?.toString(), r['contact_person']?.toString()]);
    addRows(_releases, 'Release', (r) => r['title']?.toString() ?? '', (r) => [r['title']?.toString(), r['release_type']?.toString(), r['upc']?.toString(), r['label_name']?.toString(), r['company_name']?.toString(), r['distributor_name']?.toString()]);
    addRows(_compositions, 'Composition', (r) => r['title']?.toString() ?? '', (r) => [r['title']?.toString(), r['iswc']?.toString(), r['publisher_name']?.toString(), r['composers']?.toString(), r['lyricists']?.toString()]);
    return results;
  }

  List<Map<String, Object?>> _filteredOverviewSearchResults() {
    final results = _overviewSearchResults();
    if (_searchFilter == 'All') return results;
    final kind = _searchFilter == 'Companies' ? 'Company' : _searchFilter == 'Distributors' ? 'Distributor' : _searchFilter.substring(0, _searchFilter.length - 1);
    return results.where((result) => result['kind'] == kind).toList();
  }


  void _openCatalogPage(String pageKey) {
    final page = CatalogDataScreen._pageNamesByKey[pageKey];
    if (page == null || !CatalogDataScreenState._catalogTabNames.contains(page)) return;
    _showCatalogPage(page);
  }



}
