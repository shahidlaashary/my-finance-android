import 'dart:io';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'widgets/catalogue_nav.dart';
import 'widgets/catalogue_plus_sheet.dart';
import 'widgets/catalogue_forms.dart';
import 'widgets/royalty_report.dart';

import '../application/services/catalogue_service.dart';
import '../application/services/art_track_service.dart';
import '../application/services/media_library_service.dart';
import '../domain/entities/media_file.dart';
import 'package:video_player/video_player.dart';

/// The new Studio music catalogue. Independent from Content ID and Media Library.
class CatalogueScreen extends StatefulWidget {
  const CatalogueScreen({super.key});

  @override
  State<CatalogueScreen> createState() => _CatalogueScreenState();
}

class _CatalogueScreenState extends State<CatalogueScreen>
    with SingleTickerProviderStateMixin {
  final _service = CatalogueService();
  final _mediaLibrary = MediaLibraryService();
  final _artTracks = ArtTrackService();
  late final TabController _tabs;
  bool _loading = true;
  bool _overviewSearchOpen = false;
  final Set<String> _openTabSearches = {};
  bool get _searchOpen => _activeTabName == 'Overview'
      ? _overviewSearchOpen
      : _openTabSearches.contains(_activeTabName);
  String _searchQuery = '';
  String _searchFilter = 'All';
  final Map<String, String> _tabSearchQueries = {};
  final Map<String, String> _tabFilterModes = {};
  final _searchController = TextEditingController();
  String? _error;
  List<Map<String, Object?>> _releases = [];
  List<Map<String, Object?>> _tracks = [];
  List<Map<String, Object?>> _audioFiles = [];
  final Set<String> _artTrackBusy = {};
  List<Map<String, Object?>> _artists = [];
  List<Map<String, Object?>> _labels = [];
  List<Map<String, Object?>> _companies = [];
  List<Map<String, Object?>> _distributors = [];
  List<Map<String, Object?>> _royalties = [];
  List<Map<String, Object?>> _recentActivity = [];
  bool _selectionMode = false;
  final Map<String, Set<String>> _selectedRecords = {};
  int get _selectedCount => _selectedRecords.values.fold(0, (sum, ids) => sum + ids.length);

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 7, vsync: this);
    _tabs.addListener(_onTabChanged);
    _loadRecords();
  }

  static const _catalogueTabNames = [
    'Overview', 'Artists', 'Labels', 'Partners', 'Releases', 'Royalties', 'Tracks',
  ];

  String get _activeTabName => _catalogueTabNames[_tabs.index];

  void _onTabChanged() {
    if (!mounted) return;
    final tab = _activeTabName;
    _searchController.text = tab == 'Overview'
        ? _searchQuery
        : (_tabSearchQueries[tab] ?? '');
    setState(() {});
  }

  @override
  void dispose() {
    _tabs.removeListener(_onTabChanged);
    _tabs.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadRecords() async {
    setState(() { _loading = true; _error = null; });
    try {
      final values = await Future.wait([
        _service.releaseCatalogue(),
        _service.tracks(),
        _service.artists(),
        _service.labels(),
        _service.companies(),
        _service.distributors(),
        _service.royalties(),
        _service.recentCatalogueActivity(),
      ]);
      final audioFiles = await _mediaLibrary.browse(mediaType: MediaType.audio, limit: 1000);
      if (!mounted) return;
      setState(() {
        _releases = values[0];
        _tracks = values[1];
        _audioFiles = audioFiles.map((file) => file.toMap()).toList();
        _artists = values[2];
        _labels = values[3];
        _companies = values[4];
        _distributors = values[5];
        _royalties = values[6];
        _recentActivity = values[7];
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() { _error = error.toString(); _loading = false; });
    }
  }

  void _showMessage(String value) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<String?> _ask(String title, String label, {String initial = '', bool optional = false}) async {
    final controller = TextEditingController(text: initial);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: label),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(dialogContext, optional ? '' : controller.text.trim()), child: Text(optional ? 'Skip' : 'Save')),
          if (optional)
            FilledButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Future<String?> _chooseOne(
    String title,
    List<Map<String, Object?>> rows,
    String idKey,
    String nameKey,
  ) async {
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 360,
          child: ListView(
            shrinkWrap: true,
            children: [
              ListTile(title: const Text('None'), onTap: () => Navigator.pop(dialogContext, '')),
              if (rows.isEmpty)
                const ListTile(title: Text('No records added yet.'))
              else
                ...rows.map((row) => ListTile(
                  title: Text(row[nameKey]?.toString() ?? ''),
                  onTap: () => Navigator.pop(dialogContext, row[idKey].toString()),
                )),
            ],
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel'))],
      ),
    );
  }

  Future<void> _openForm(String kind, {Map<String,Object?>? existing}) async {
    final editing = existing != null;
    final formKind = (kind == 'Company' || kind == 'Distributor') ? 'Partner' : kind;
    final initialValues = <String, Object?>{
      'name': existing?[kind == 'Artist' ? 'display_name' : 'title'] ?? existing?['name'],
      'legal': existing?['legal_name'], 'notes': existing?['notes'],
      'website': existing?['website'], 'contact': existing?['contact'],
      'partnerType': kind == 'Distributor' ? 'distributor' : 'company',
      'releaseType': existing?['release_type'] ?? 'single',
      'date': existing?['release_date'], 'upc': existing?['upc'],
      'labelId': existing?['label_id'], 'companyId': existing?['company_id'],
      'distributorId': existing?['distributor_id'], 'artworkPath': existing?['artwork_path'],
      'releaseId': existing?['release_id'], 'mediaFileId': existing?['media_file_id'],
      'isrc': existing?['isrc'],
      'credits': <String, List<String>>{},
      'assetType': existing?['asset_type'], 'assetId': existing?['asset_id'],
      'payee': existing?['payee_name'], 'periodStart': existing?['period_start'],
      'periodEnd': existing?['period_end'], 'gross': existing?['gross_amount']?.toString(),
      'deductions': existing?['deductions']?.toString() ?? '0',
      'currency': existing?['currency_code'], 'status': existing?['status'] ?? 'pending',
      'paidAt': existing?['paid_at'], 'reference': existing?['reference'],
    };
    if (editing && (kind == 'Release' || kind == 'Track')) {
      final creditRows = kind == 'Release'
          ? await _service.creditsForRelease(existing['id'].toString())
          : await _service.creditsForTrack(existing['id'].toString());
      final grouped = <String, List<String>>{};
      for (final row in creditRows) {
        grouped.putIfAbsent(row['credit_role'].toString(), () => <String>[])
          .add(row['artist_id'].toString());
      }
      initialValues['credits'] = grouped;
    }
    await showModalBottomSheet<void>(
      context: context, isScrollControlled: true, useSafeArea: true,
      showDragHandle: true, backgroundColor: Colors.transparent,
      builder: (sheet) {
        final keyboard = MediaQuery.viewInsetsOf(sheet).bottom;
        final height = MediaQuery.sizeOf(sheet).height;
        return AnimatedPadding(
          duration: const Duration(milliseconds: 180), padding: EdgeInsets.only(bottom: keyboard),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: keyboard > 0
                ? (height - keyboard).clamp(220.0, height).toDouble() : height * .7),
            child: Container(
              decoration: BoxDecoration(color: Theme.of(sheet).colorScheme.surface,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24))),
              child: Column(children: [
                Padding(padding: const EdgeInsets.fromLTRB(20, 8, 12, 12), child: Row(children: [
                  Expanded(child: Text('${editing ? 'Edit' : 'Add'} $kind',
                    style: Theme.of(sheet).textTheme.titleLarge)),
                  IconButton(onPressed: () => Navigator.pop(sheet), icon: const Icon(Icons.close)),
                ])),
                const Divider(height: 1),
                Expanded(child: CatalogueForms(
                  kind: formKind, artists: _artists, labels: _labels, companies: _companies,
                  distributors: _distributors, releases: _releases, audioFiles: _audioFiles,
                  initialValues: initialValues, isEditing: editing,
                  onCreateArtist: (name) async {
                    await _service.createArtist(name);
                    final updated = await _service.artists();
                    if (mounted) setState(() => _artists = updated);
                    return updated;
                  },
                  onSave: (values) async {
                    await _saveEntry(kind, values, existing: existing);
                    if (mounted) Navigator.pop(sheet);
                  },
                )),
              ]),
            ),
          ),
        );
      },
    );
  }

  Future<void> _openEmptyEntry(String kind) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Colors.transparent,
      builder: (sheet) {
        final keyboard = MediaQuery.viewInsetsOf(sheet).bottom;
        final height = MediaQuery.sizeOf(sheet).height;
        return AnimatedPadding(
          duration: const Duration(milliseconds: 180),
          padding: EdgeInsets.only(bottom: keyboard),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: keyboard > 0
                  ? (height - keyboard).clamp(220.0, height).toDouble()
                  : height * .7,
            ),
            child: Container(
              decoration: BoxDecoration(
                color: Theme.of(sheet).colorScheme.surface,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 12, 12),
                    child: Row(
                      children: [
                        Expanded(child: Text('Add $kind',
                          style: Theme.of(sheet).textTheme.titleLarge)),
                        IconButton(
                          onPressed: () => Navigator.pop(sheet),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: CatalogueForms(
                      kind: kind,
                      artists: _artists,
                      labels: _labels,
                      companies: _companies,
                      distributors: _distributors,
                      releases: _releases,
                      audioFiles: _audioFiles,
                      onCreateArtist: (name) async {
                    await _service.createArtist(name);
                    final updated = await _service.artists();
                    if (mounted) setState(() => _artists = updated);
                    return updated;
                  },
                      onSave: (values) async {
                        await _saveEntry(kind, values);
                        if (mounted && sheet.mounted) Navigator.pop(sheet);
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _showLinkedReleases(String name, List<Map<String,Object?>> releases, VoidCallback onEdit) async {
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context, isScrollControlled: true, showDragHandle: true,
      builder: (sheet) => SafeArea(child: SizedBox(
        height: MediaQuery.sizeOf(sheet).height * .72,
        child: Column(children: [
          ListTile(title: Text(name, style: Theme.of(sheet).textTheme.titleLarge),
            trailing: IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () { Navigator.pop(sheet); onEdit(); })),
          const Divider(height: 1),
          Expanded(child: releases.isEmpty
            ? const Center(child: Text('No linked releases yet'))
            : ListView.builder(itemCount: releases.length, itemBuilder: (_, i) {
                final release = releases[i];
                return ListTile(
                  leading: CircleAvatar(child: Text(release['release_number'].toString())),
                  title: Text(release['title'].toString()),
                  subtitle: Text('${release['release_type']} • ${release['track_count']} tracks'),
                  onTap: () { Navigator.pop(sheet); _showRelease(release); },
                );
              })),
        ]),
      )),
    );
  }

  Future<void> _showArtist(Map<String,Object?> artist) async {
    final releases = await _service.releasesForArtist(artist['id'].toString());
    if (!mounted) return;
    final trackTotal = releases.fold<int>(0, (sum, row) => sum + ((row['track_count'] as num?)?.toInt() ?? 0));
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context, isScrollControlled: true, showDragHandle: true,
      builder: (sheet) => SafeArea(child: SizedBox(
        height: MediaQuery.sizeOf(sheet).height * .76,
        child: Column(children: [
          ListTile(
            title: Text(artist['display_name'].toString(), style: Theme.of(sheet).textTheme.titleLarge),
            subtitle: Text('${releases.length} releases • $trackTotal tracks'),
            trailing: IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () { Navigator.pop(sheet); _editNamedRecord('Artist', artist); }),
          ),
          const Divider(height: 1),
          Expanded(child: releases.isEmpty
            ? const Center(child: Text('No discography yet'))
            : ListView.builder(itemCount: releases.length, itemBuilder: (_, i) {
                final release = releases[i];
                return ListTile(
                  leading: CircleAvatar(child: Text(release['release_number'].toString())),
                  title: Text(release['title'].toString()),
                  subtitle: Text('${release['release_type']} • ${release['track_count']} tracks • ${release['release_date'] ?? 'Date not set'}'),
                  onTap: () { Navigator.pop(sheet); _showRelease(release); },
                );
              })),
        ]),
      )),
    );
  }

  Future<void> _showLabel(Map<String,Object?> label) async {
    final releases = await _service.releasesForLabel(label['id'].toString());
    if (!mounted) return;
    _showLinkedReleases(label['name'].toString(), releases,
      () { _editNamedRecord('Label', label); });
  }

  Future<void> _showPartner(Map<String,Object?> partner, String kind) async {
    final releases = kind == 'Distributor'
      ? await _service.releasesForDistributor(partner['id'].toString())
      : await _service.releasesForCompany(partner['id'].toString());
    if (!mounted) return;
    _showLinkedReleases(partner['name'].toString(), releases,
      () { _editNamedRecord(kind, partner); });
  }

  Future<void> _editRelease(Map<String,Object?> row) => _openForm('Release',existing:row);
  Future<void> _editTrack(Map<String,Object?> row) => _openForm('Track',existing:row);
  Future<void> _editNamedRecord(String kind,Map<String,Object?> row) => _openForm(kind,existing:row);

  Future<void> _showRelease(Map<String, Object?> release) async {
    final id = release['id'].toString();
    final results = await Future.wait([
      _service.releaseTracks(id),
      _service.creditsForRelease(id),
    ]);
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(sheetContext).size.height * .78,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              if ((release['artwork_path']?.toString() ?? '').isNotEmpty)
                ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.file(File(release['artwork_path'].toString()), height: 220, width: double.infinity, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const SizedBox.shrink())),
              const SizedBox(height: 10),
              Text(release['title'].toString(), style: Theme.of(sheetContext).textTheme.titleLarge),
              Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: () => _editRelease(release), icon: const Icon(Icons.edit_outlined), label: const Text('Edit release'))),
              const SizedBox(height: 6),
              Text('${release['release_type']} • Release No. ${release['release_number']}'),
              if ((release['upc']?.toString() ?? '').isNotEmpty) Text('UPC/EAN: ${release['upc']}'),
              Text('Label: ${release['label_name'] ?? '—'}'),
              Text('Company: ${release['company_name'] ?? '—'}'),
              Text('Distributor: ${release['distributor_name'] ?? '—'}'),
              const SizedBox(height: 18),
              Text('Release credits', style: Theme.of(sheetContext).textTheme.titleMedium),
              ...results[1].map((credit) => ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(credit['display_name'].toString()),
                subtitle: Text(credit['credit_role'].toString()),
              )),
              const SizedBox(height: 12),
              Text('Tracks', style: Theme.of(sheetContext).textTheme.titleMedium),
              ...results[0].map((track) => ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Text('${track['disc_number']}.${track['release_track_number']}'),
                title: Text(track['title'].toString()),
                subtitle: Text('Track No. ${track['track_number']} • ISRC: ${track['isrc'] ?? 'Not assigned'}'),
                onTap: () { Navigator.pop(sheetContext); _showTrack(track); },
              )),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: () { Navigator.pop(sheetContext); _tabs.animateTo(1); _openPlusSheet(initialIndex: 5); },
                icon: const Icon(Icons.add),
                label: const Text('Add track'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showTrack(Map<String, Object?> track) async {
    final results = await Future.wait([
      _service.creditsForTrack(track['id'].toString()),
      _service.releasesForTrack(track['id'].toString()),
    ]);
    final credits = results[0];
    final linkedReleases = results[1];
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(track['title'].toString(), style: Theme.of(sheetContext).textTheme.titleLarge),
              Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: () => _editTrack(track), icon: const Icon(Icons.edit_outlined), label: const Text('Edit track'))),
              const SizedBox(height: 8),
              Text('Internal Track No. ${track['track_number']}'),
              Text('Release: ${track['release_titles'] ?? 'Not assigned'}'),
              Text('Official ISRC: ${track['isrc'] ?? 'Not assigned'}'),
              const SizedBox(height: 12),
              Text('Linked release', style: Theme.of(sheetContext).textTheme.titleMedium),
              if (linkedReleases.isEmpty) const ListTile(title: Text('No release linked')),
              ...linkedReleases.map((release) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(child: Text(release['release_number'].toString())),
                title: Text(release['title'].toString()),
                subtitle: Text('${release['release_type']} • ${release['label_name'] ?? 'No label'}'),
                onTap: () { Navigator.pop(sheetContext); _showRelease(release); },
              )),
              const SizedBox(height: 14),
              Text('Track credits', style: Theme.of(sheetContext).textTheme.titleMedium),
              if (credits.isEmpty) const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('No track-level credits have been assigned.'),
              ),
              ...credits.map((credit) => ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(credit['display_name'].toString()),
                subtitle: Text(credit['credit_role'].toString()),
              )),
            ],
          ),
        ),
      ),
    );
  }


  String _filterModeFor(String tab) => _tabFilterModes[tab] ?? 'All';

  List<Map<String, Object?>> _visibleRows(List<Map<String, Object?>> rows, String tab) {
    final query = (_tabSearchQueries[tab] ?? '').trim().toLowerCase();
    final filterMode = _filterModeFor(tab);
    return rows.where((row) {
      if (filterMode != 'All') {
        if (tab == 'Partners' && filterMode == 'Companies' &&
            _distributors.any((d) => d['id'] == row['id'])) return false;
        if (tab == 'Partners' && filterMode == 'Distributors' &&
            !_distributors.any((d) => d['id'] == row['id'])) return false;
        if (tab == 'Releases' &&
            row['release_type']?.toString().toLowerCase() != filterMode.toLowerCase()) return false;
        if (tab == 'Royalties' &&
            row['status']?.toString().toLowerCase() != filterMode.toLowerCase()) return false;
      }
      if (query.isEmpty) return true;
      final fields = switch (tab) {
        'Artists' => [row['display_name'], row['legal_name']],
        'Labels' => [row['name']],
        'Partners' => [row['name'], row['website'], row['contact']],
        'Releases' => [row['title'], row['release_type'], row['upc'], row['label_name'], row['company_name'], row['distributor_name']],
        'Royalties' => [row['payee_name'], row['asset_type'], row['asset_id'], row['currency_code'], row['status'], row['reference']],
        _ => [row['title'], row['isrc'], row['release_titles']],
      };
      return fields.any((value) => value?.toString().toLowerCase().contains(query) ?? false);
    }).toList();
  }

  void _openReports() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RoyaltyReport(records: _royalties),
      ),
    );
  }

  void _toggleSearch() {
    final tab = _activeTabName;
    final opening = !_searchOpen;
    setState(() {
      if (tab == 'Overview') {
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
          ? (tab == 'Overview' ? _searchQuery : (_tabSearchQueries[tab] ?? ''))
          : '';
    });
  }

  Widget _empty(
    String title,
    String description,
    IconData icon, {
    required String addLabel,
    required VoidCallback onAdd,
  }) => LayoutBuilder(
    builder: (context, constraints) => ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        SizedBox(
          height: constraints.maxHeight,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 42, color: Theme.of(context).colorScheme.primary),
                  const SizedBox(height: 12),
                  Text(title, textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 6),
                  Text(description, textAlign: TextAlign.center,
                    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: onAdd,
                    icon: const Icon(Icons.add),
                    label: Text(addLabel),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _noSearchMatches() => Center(
    child: Padding(padding: const EdgeInsets.all(28), child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.search_off, size: 42, color: Theme.of(context).colorScheme.onSurfaceVariant),
        const SizedBox(height: 12),
        Text('No matching records', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        Text('Try a different search or filter.', textAlign: TextAlign.center,
          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ],
    )),
  );

  List<String> _tabFilterOptions(String tab) => switch (tab) {
    'Partners' => ['All', 'Companies', 'Distributors'],
    'Releases' => ['All', 'Single', 'EP', 'Album', 'Compilation', 'Other'],
    'Royalties' => ['All', 'Pending', 'Approved', 'Paid', 'Disputed'],
    _ => [],
  };

  Widget _tabSearchControls(String tab) {
    final options = _tabFilterOptions(tab);
    final query = _tabSearchQueries[tab] ?? '';
    final filterMode = _filterModeFor(tab);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _searchController,
            autofocus: true,
            decoration: InputDecoration(
              hintText: 'Search $tab',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: query.isEmpty ? null : IconButton(
                tooltip: 'Clear search',
                onPressed: () {
                  _searchController.clear();
                  setState(() => _tabSearchQueries.remove(tab));
                },
                icon: const Icon(Icons.clear),
              ),
              border: const OutlineInputBorder(),
            ),
            onChanged: (value) => setState(() => _tabSearchQueries[tab] = value),
          ),
          if (options.isNotEmpty) ...[
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: options.map((option) => Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(option),
                    selected: filterMode == option,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() => _tabFilterModes[tab] = option),
                  ),
                )).toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _catalogueList(
    List<Map<String, Object?>> rows,
    Widget Function(Map<String, Object?>) itemBuilder,
    String emptyTitle,
    String emptyText,
    IconData icon, {
    required String tabName,
    required String addLabel,
    required VoidCallback onAdd,
  }) {
    final controls = _openTabSearches.contains(tabName) ? _tabSearchControls(tabName) : null;
    if (rows.isEmpty) {
      final empty = ((_tabSearchQueries[tabName] ?? '').trim().isNotEmpty || _filterModeFor(tabName) != 'All')
          ? _noSearchMatches()
          : _empty(emptyTitle, emptyText, icon, addLabel: addLabel, onAdd: onAdd);
      if (controls == null) return empty;
      return Column(children: [controls, Expanded(child: empty)]);
    }
    return RefreshIndicator(
      onRefresh: _loadRecords,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          if (controls != null) controls,
          for (var index = 0; index < rows.length; index++) ...[
            itemBuilder(rows[index]),
            if (index < rows.length - 1)
              const Divider(height: 1, indent: 72),
          ],
        ],
      ),
    );
  }

  Future<void> _editRoyalty(Map<String, Object?> row) =>
      _openForm('Royalty', existing: row);

  Future<void> _deleteCatalogueRecord(String kind, Map<String, Object?> row) async {
    final name = (row['display_name'] ?? row['title'] ?? row['name'] ?? row['payee_name'] ?? kind).toString();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Delete $kind?'),
        content: Text('Delete "$name"? This action cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _service.deleteCatalogueRecord(kind, row['id'].toString());
      await _loadRecords();
      if (mounted) _showMessage('$kind deleted successfully.');
    } catch (error) {
      if (mounted) _showMessage('Could not delete $kind. It may be linked to other catalogue records. $error');
    }
  }

  void _toggleRecordSelection(String kind, Map<String, Object?> row) {
    final id = row['id'].toString();
    setState(() {
      final ids = _selectedRecords.putIfAbsent(kind, () => <String>{});
      if (!ids.add(id)) ids.remove(id);
      if (ids.isEmpty) _selectedRecords.remove(kind);
    });
  }

  String _csvCell(Object? value) {
    final text = value?.toString() ?? '';
    return '"${text.replaceAll('"', '""')}"';
  }

  Future<void> _exportCatalogueCsv() async {
    try {
      final rows = <List<String>>[
        ['type','name','legal_name','notes','release_type','release_date','upc','isrc','label','company','distributor','release_title'],
      ];
      void add(String type, List<Map<String,Object?>> items, String nameKey) {
        for (final item in items) {
          rows.add([type, item[nameKey]?.toString() ?? '', item['legal_name']?.toString() ?? '',
            item['notes']?.toString() ?? '', item['release_type']?.toString() ?? '',
            item['release_date']?.toString() ?? '', item['upc']?.toString() ?? '',
            item['isrc']?.toString() ?? '', item['label_name']?.toString() ?? '',
            item['company_name']?.toString() ?? '', item['distributor_name']?.toString() ?? '',
            item['release_titles']?.toString() ?? ''].map(_csvCell).toList());
        }
      }
      add('Artist', _artists, 'display_name');
      add('Label', _labels, 'name');
      add('Company', _companies, 'name');
      add('Distributor', _distributors, 'name');
      add('Release', _releases, 'title');
      add('Track', _tracks, 'title');
      final csv = rows.map((row) => row.join(',')).join('\r\n');
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'Export Catalogue CSV', fileName: 'studio_catalogue.csv',
        type: FileType.custom, allowedExtensions: ['csv'],
      );
      if (path == null) return;
      await File(path).writeAsString(csv, flush: true);
      _showMessage('Catalogue exported as Excel-compatible CSV.');
    } catch (error) { _showMessage('CSV export failed: $error'); }
  }

  List<List<String>> _parseCsv(String source) {
    final rows = <List<String>>[];
    var row = <String>[], cell = StringBuffer(), quoted = false;
    for (var i = 0; i < source.length; i++) {
      final char = source[i];
      if (char == '"') {
        if (quoted && i + 1 < source.length && source[i + 1] == '"') { cell.write('"'); i++; }
        else { quoted = !quoted; }
      } else if (char == ',' && !quoted) {
        row.add(cell.toString()); cell = StringBuffer();
      } else if ((char == '\n' || char == '\r') && !quoted) {
        if (char == '\r' && i + 1 < source.length && source[i + 1] == '\n') i++;
        row.add(cell.toString()); cell = StringBuffer();
        if (row.any((value) => value.isNotEmpty)) rows.add(row);
        row = <String>[];
      } else { cell.write(char); }
    }
    if (cell.isNotEmpty || row.isNotEmpty) { row.add(cell.toString()); rows.add(row); }
    return rows;
  }

  Future<void> _importCatalogueCsv() async {
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom, allowedExtensions: ['csv'], withData: true,
      );
      if (picked == null || picked.files.isEmpty) return;
      final bytes = picked.files.single.bytes;
      final path = picked.files.single.path;
      final content = bytes != null ? utf8.decode(bytes) : (path == null ? '' : await File(path).readAsString());
      final rows = _parseCsv(content);
      if (rows.length < 2) { _showMessage('CSV has no catalogue rows.'); return; }
      final headers = rows.first.map((v) => v.trim().toLowerCase()).toList();
      String value(List<String> row, String key) {
        final index = headers.indexOf(key);
        return index < 0 || index >= row.length ? '' : row[index].trim();
      }
      var imported = 0, skipped = 0;
      for (final row in rows.skip(1)) {
        try {
          final type = value(row, 'type').toLowerCase();
          final name = value(row, 'name');
          if (name.isEmpty) { skipped++; continue; }
          switch (type) {
            case 'artist':
              if (!_artists.any((a) => a['display_name'].toString().toLowerCase() == name.toLowerCase()))
                await _service.createArtist(name, legalName: value(row, 'legal_name').isEmpty ? null : value(row, 'legal_name'), notes: value(row, 'notes'));
              break;
            case 'label':
              if (!_labels.any((a) => a['name'].toString().toLowerCase() == name.toLowerCase()))
                await _service.createLabel(name, notes: value(row, 'notes'));
              break;
            case 'company':
              if (!_companies.any((a) => a['name'].toString().toLowerCase() == name.toLowerCase()))
                await _service.createCompany(name, notes: value(row, 'notes'));
              break;
            case 'distributor':
              if (!_distributors.any((a) => a['name'].toString().toLowerCase() == name.toLowerCase()))
                await _service.createDistributor(name, notes: value(row, 'notes'));
              break;
            case 'release':
              if (!_releases.any((a) => (a['upc'] ?? '').toString().isNotEmpty && a['upc'].toString() == value(row, 'upc') || a['title'].toString().toLowerCase() == name.toLowerCase())) skipped++;
              else await _service.createRelease(title: name,
                releaseType: value(row, 'release_type').isEmpty ? 'single' : value(row, 'release_type'),
                releaseDate: value(row, 'release_date').isEmpty ? null : value(row, 'release_date'),
                upc: value(row, 'upc').isEmpty ? null : value(row, 'upc'),
                notes: value(row, 'notes'));
              break;
            case 'track':
              final releaseTitle = value(row, 'release_title').split(',').first.trim();
              final matchingReleases = _releases.where((r) => r['title'].toString().toLowerCase() == releaseTitle.toLowerCase()).toList();
              final release = matchingReleases.isEmpty ? null : matchingReleases.first;
              if (release == null || _tracks.any((t) => value(row, 'isrc').isNotEmpty && t['isrc'] == value(row, 'isrc'))) { skipped++; continue; }
              await _service.createTrack(title: name, releaseId: release['id'].toString(),
                isrc: value(row, 'isrc').isEmpty ? null : value(row, 'isrc'), notes: value(row, 'notes'));
              break;
            default: skipped++; continue;
          }
          imported++;
        } catch (_) { skipped++; }
      }
      await _loadRecords();
      _showMessage('CSV import complete: $imported added, $skipped skipped. Import releases before tracks.');
    } catch (error) { _showMessage('CSV import failed: $error'); }
  }

  Widget _artTrackAction(String targetType, Map<String, Object?> row) {
    final id = row['id'].toString();
    final key = '$targetType:$id';
    final isRelease = targetType == 'release';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: SizedBox(
        width: double.infinity,
        child: FutureBuilder<MediaFile?>(
          future: _artTracks.existingMedia(targetType: targetType, targetId: id),
          builder: (context, snapshot) {
            final existing = snapshot.data;
            final busy = _artTrackBusy.contains(key);
            return OutlinedButton.icon(
              onPressed: busy || snapshot.connectionState == ConnectionState.waiting
                  ? null
                  : () => _createOrViewArtTrack(targetType, row, existing),
              icon: busy
                  ? const SizedBox(width: 17, height: 17,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : Icon(existing == null ? Icons.auto_awesome_outlined : Icons.play_circle_outline),
              label: Text(busy
                  ? 'Generating Art Track…'
                  : existing == null
                      ? (isRelease ? 'Create Full Release Art Track' : 'Create Art Track')
                      : (isRelease ? 'View Full Release Art Track' : 'View Art Track')),
            );
          },
        ),
      ),
    );
  }

  Future<void> _createOrViewArtTrack(
    String targetType,
    Map<String, Object?> row,
    MediaFile? existing,
  ) async {
    final id = row['id'].toString();
    final key = '$targetType:$id';
    if (existing != null) {
      await _viewArtTrack(existing);
      return;
    }
    setState(() => _artTrackBusy.add(key));
    try {
      final generated = targetType == 'release'
          ? await _artTracks.createReleaseArt(releaseId: id)
          : await _artTracks.createTrackArt(trackId: id);
      if (!mounted) return;
      _showMessage('Art Track successfully generated and saved to Media Library.');
      await _loadRecords();
      if (mounted) await _viewArtTrack(generated);
    } catch (error) {
      _showMessage('Art Track could not be generated: $error');
    } finally {
      if (mounted) setState(() => _artTrackBusy.remove(key));
    }
  }

  Future<void> _viewArtTrack(MediaFile media) async {
    final controller = VideoPlayerController.file(File(media.storagePath));
    try {
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => _ArtTrackPlaybackScreen(
          title: media.originalName,
          controller: controller,
        ),
      ));
    } catch (error) {
      await controller.dispose();
      if (mounted) _showMessage('Could not open Art Track video: $error');
    }
  }

  Widget _recordCard({
    required Map<String, Object?> row, required String kind,
    required Widget leading, required String title, String? subtitle,
    required VoidCallback onTap,
  }) => Card(
    margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
    clipBehavior: Clip.antiAlias,
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
      leading: leading,
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: subtitle == null || subtitle.isEmpty ? null : Text(subtitle,
        maxLines: 2, overflow: TextOverflow.ellipsis),
      onTap: _selectionMode
          ? () => _toggleRecordSelection(kind, row)
          : onTap,
      onLongPress: () {
        if (!_selectionMode) setState(() { _selectionMode = true; _selectedRecords.clear(); });
        _toggleRecordSelection(kind, row);
      },
      trailing: _selectionMode
          ? Checkbox(
              value: _selectedRecords[kind]?.contains(row['id'].toString()) ?? false,
              onChanged: (_) => _toggleRecordSelection(kind, row),
            )
          : PopupMenuButton<String>(
        tooltip: 'Record actions',
        onSelected: (action) {
          if (action == 'edit') {
            switch (kind) {
              case 'Artist': _editNamedRecord('Artist', row); break;
              case 'Label': _editNamedRecord('Label', row); break;
              case 'Company': _editNamedRecord('Company', row); break;
              case 'Distributor': _editNamedRecord('Distributor', row); break;
              case 'Release': _editRelease(row); break;
              case 'Track': _editTrack(row); break;
              case 'Royalty': _editRoyalty(row); break;
            }
          } else if (action == 'delete') {
            _deleteCatalogueRecord(kind, row);
          }
        },
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'edit', child: ListTile(
            dense: true, leading: Icon(Icons.edit_outlined), title: Text('Edit'))),
          PopupMenuItem(value: 'delete', child: ListTile(
            dense: true, leading: Icon(Icons.delete_outline), title: Text('Delete'))),
        ],
      ),
    ),
  );

  // TabBarView order: Artists, Labels, Partners, Releases, Royalties, Tracks.
  // Keep the bottom navigation in A-Z order and map it directly to those pages.
  static const _catalogueTabIndexes = [0, 1, 2, 3, 4, 5, 6];

  Future<void> _saveEntry(
    String kind, Map<String, Object?> data, {Map<String, Object?>? existing}
  ) async {
    final name = data['name'] as String? ?? '';
    final rawNotes = (data['notes'] as String? ?? '').trim();
    final notes = rawNotes.isEmpty ? null : rawNotes;
    final editing = existing != null;
    if (kind == 'Artist') {
      if (editing) {
        await _service.updateArtist(existing['id'].toString(), name,
          legalName: (data['legal'] as String).isEmpty ? null : data['legal'] as String, notes: notes);
      } else {
        await _service.createArtist(name,
          legalName: (data['legal'] as String).isEmpty ? null : data['legal'] as String, notes: notes);
      }
    } else if (kind == 'Label') {
      if (editing) await _service.updateLabel(existing['id'].toString(), name, notes: notes);
      else await _service.createLabel(name, notes: notes);
    } else if (kind == 'Partner' || kind == 'Company' || kind == 'Distributor') {
      final partnerType = data['partnerType'] as String? ?? (kind == 'Distributor' ? 'distributor' : 'company');
      if (partnerType == 'distributor') {
        final website = (data['website'] as String).isEmpty ? null : data['website'] as String;
        final contact = (data['contact'] as String).isEmpty ? null : data['contact'] as String;
        if (editing) await _service.updateDistributor(existing['id'].toString(), name,
          website: website, contact: contact, notes: notes);
        else await _service.createDistributor(name, website: website, contact: contact, notes: notes);
      } else {
        if (editing) await _service.updateCompany(existing['id'].toString(), name, notes: notes);
        else await _service.createCompany(name, notes: notes);
      }
    } else if (kind == 'Release') {
      String? artworkPath;
      final selectedArtwork = data['artworkPath'] as String?;
      final oldArtwork = existing?['artwork_path']?.toString();
      final artworkChanged = selectedArtwork != null && selectedArtwork != oldArtwork;
      if (artworkChanged) {
        final directory = await getApplicationDocumentsDirectory();
        final artworkDirectory = Directory(p.join(directory.path, 'studio', 'release_artwork'));
        await artworkDirectory.create(recursive: true);
        final extension = p.extension(selectedArtwork).toLowerCase();
        final target = p.join(artworkDirectory.path,
          'release_${DateTime.now().microsecondsSinceEpoch}${extension.isEmpty ? '.jpg' : extension}');
        artworkPath = (await File(selectedArtwork).copy(target)).path;
      }
      final date = data['date'] as String;
      final upc = data['upc'] as String;
      final releaseType = data['releaseType'] as String;
      final labelId = data['labelId'] as String?;
      final companyId = data['companyId'] as String?;
      final distributorId = data['distributorId'] as String?;
      if (editing) {
        await _service.updateRelease(id: existing['id'].toString(), title: name,
          releaseType: releaseType, releaseDate: date.isEmpty ? null : date,
          upc: upc.isEmpty ? null : upc, labelId: labelId, companyId: companyId,
          distributorId: distributorId, notes: notes, artworkPath: artworkPath,
          clearArtwork: data['clearArtwork'] == true);
        await _service.replaceReleaseCredits(existing['id'].toString(),
          data['credits'] as Map<String, List<String>>? ?? <String, List<String>>{});
      } else {
        final releaseId = await _service.createRelease(title: name, releaseType: releaseType,
          releaseDate: date.isEmpty ? null : date, upc: upc.isEmpty ? null : upc,
          labelId: labelId, companyId: companyId, distributorId: distributorId, notes: notes,
          credits: data['credits'] as Map<String, List<String>>? ?? <String, List<String>>{},
          artworkPath: artworkPath);
        final trackTitles = data['trackTitles'] as List<String>? ?? const <String>[];
        for (final trackTitle in trackTitles) {
          await _service.createTrack(title: trackTitle, releaseId: releaseId);
        }
      }
    } else if (kind == 'Track') {
      final isrc = data['isrc'] as String;
      if (editing) {
        await _service.updateTrack(id: existing['id'].toString(), title: name,
          isrc: isrc.isEmpty ? null : isrc, durationMs: existing['duration_ms'] as int?, notes: notes,
          mediaFileId: data['mediaFileId'] as String?, artworkPath: data['artworkPath'] as String?,
          clearArtwork: data['clearArtwork'] as bool? ?? false);
        await _service.replaceTrackCredits(existing['id'].toString(),
          data['credits'] as Map<String, List<String>>? ?? <String, List<String>>{});
      } else {
        await _service.createTrack(title: name, releaseId: data['releaseId'] as String?,
          isrc: isrc.isEmpty ? null : isrc, notes: notes,
          mediaFileId: data['mediaFileId'] as String?, artworkPath: data['artworkPath'] as String?,
          credits: data['credits'] as Map<String, List<String>>? ?? <String, List<String>>{});
      }
    } else if (kind == 'Royalty') {
      final start = data['periodStart'] as String;
      final end = data['periodEnd'] as String;
      final paidAt = data['paidAt'] as String;
      final reference = data['reference'] as String;
      final royaltyValues = {
        'assetType': data['assetType'] as String, 'assetId': data['assetId'] as String,
        'payeeName': data['payee'] as String, 'grossAmount': double.parse(data['gross'] as String),
        'deductions': double.parse(data['deductions'] as String), 'currencyCode': data['currency'] as String,
        'periodStart': start.isEmpty ? null : start, 'periodEnd': end.isEmpty ? null : end,
        'status': data['status'] as String, 'paidAt': paidAt.isEmpty ? null : paidAt,
        'reference': reference.isEmpty ? null : reference, 'notes': notes,
      };
      if (editing) {
        await _service.updateRoyalty(id: existing['id'].toString(),
          assetType: royaltyValues['assetType'] as String, assetId: royaltyValues['assetId'] as String,
          payeeName: royaltyValues['payeeName'] as String, grossAmount: royaltyValues['grossAmount'] as double,
          deductions: royaltyValues['deductions'] as double, currencyCode: royaltyValues['currencyCode'] as String,
          periodStart: royaltyValues['periodStart'] as String?, periodEnd: royaltyValues['periodEnd'] as String?,
          status: royaltyValues['status'] as String, paidAt: royaltyValues['paidAt'] as String?,
          reference: royaltyValues['reference'] as String?, notes: royaltyValues['notes'] as String?);
      } else {
        await _service.createRoyalty(
          assetType: royaltyValues['assetType'] as String, assetId: royaltyValues['assetId'] as String,
          payeeName: royaltyValues['payeeName'] as String, grossAmount: royaltyValues['grossAmount'] as double,
          deductions: royaltyValues['deductions'] as double, currencyCode: royaltyValues['currencyCode'] as String,
          periodStart: royaltyValues['periodStart'] as String?, periodEnd: royaltyValues['periodEnd'] as String?,
          status: royaltyValues['status'] as String, paidAt: royaltyValues['paidAt'] as String?,
          reference: royaltyValues['reference'] as String?, notes: royaltyValues['notes'] as String?);
      }
    }
    await _loadRecords();
    if (mounted) _showMessage('$kind ${editing ? 'updated' : 'added'} successfully.');
  }

  Future<void> _openPlusSheet({int initialIndex = 0}) async {
    final actions = <String, IconData>{
      'Artist': Icons.person_outline, 'Label': Icons.label_outline,
      'Partner': Icons.business_outlined, 'Release': Icons.album_outlined,
      'Royalty': Icons.payments_outlined, 'Track': Icons.music_note_outlined,
    };
    await showCataloguePlusSheet(
      context: context,
      title: 'Add to Catalogue',
      initialIndex: initialIndex,
      actions: actions.entries.map((entry) => CataloguePlusAction(
        label: entry.key,
        title: 'Add ${entry.key}',
        icon: entry.value,
        formBuilder: (formContext) {
          final save = (Map<String, Object?> values) async {
            await _saveEntry(entry.key, values);
            if (formContext.mounted) Navigator.pop(formContext);
          };
          return switch (entry.key) {
            'Artist' => ArtistForm(artists: _artists, labels: _labels,
              companies: _companies, distributors: _distributors, releases: _releases, onSave: save),
            'Label' => LabelForm(artists: _artists, labels: _labels,
              companies: _companies, distributors: _distributors, releases: _releases, onSave: save),
            'Partner' => PartnerForm(artists: _artists, labels: _labels,
              companies: _companies, distributors: _distributors, releases: _releases, onSave: save),
            'Release' => ReleaseForm(artists: _artists, labels: _labels,
              companies: _companies, distributors: _distributors, releases: _releases, onSave: save),
            'Royalty' => RoyaltyForm(artists: _artists, labels: _labels,
              companies: _companies, distributors: _distributors, releases: _releases, onSave: save),
            _ => TrackForm(artists: _artists, labels: _labels,
              companies: _companies, distributors: _distributors, releases: _releases, onSave: save),
          };
        },
      )).toList(),
    );
  }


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
    addRows([..._companies, ..._distributors], 'Partner', (r) => r['name']?.toString() ?? '', (r) => [r['name']?.toString(), r['website']?.toString(), r['contact']?.toString()]);
    addRows(_releases, 'Release', (r) => r['title']?.toString() ?? '', (r) => [r['title']?.toString(), r['release_type']?.toString(), r['upc']?.toString(), r['label_name']?.toString(), r['company_name']?.toString(), r['distributor_name']?.toString()]);
    addRows(_tracks, 'Track', (r) => r['title']?.toString() ?? '', (r) => [r['title']?.toString(), r['isrc']?.toString(), r['release_titles']?.toString()]);
    return results;
  }

  List<Map<String, Object?>> _filteredOverviewSearchResults() {
    final results = _overviewSearchResults();
    if (_searchFilter == 'All') return results;
    final kind = _searchFilter == 'Partners' ? 'Partner' : _searchFilter.substring(0, _searchFilter.length - 1);
    return results.where((result) => result['kind'] == kind).toList();
  }

  Widget _overviewPage() {
    final scheme = Theme.of(context).colorScheme;
    final royaltyTotals = <String, double>{};
    final royaltyCounts = <String, int>{};
    for (final row in _royalties) {
      final currency = row['currency_code']?.toString().toUpperCase() ?? '???';
      royaltyTotals[currency] = (royaltyTotals[currency] ?? 0) +
          ((row['net_amount'] as num?)?.toDouble() ?? 0);
      final status = row['status']?.toString().toLowerCase() ?? 'unknown';
      royaltyCounts[status] = (royaltyCounts[status] ?? 0) + 1;
    }

    final releaseTypes = <String, int>{};
    for (final row in _releases) {
      final type = row['release_type']?.toString() ?? 'Other';
      releaseTypes[type] = (releaseTypes[type] ?? 0) + 1;
    }

    final missingUpc = _releases.where((r) => (r['upc']?.toString() ?? '').isEmpty).length;
    final missingArtwork = _releases.where((r) => (r['artwork_path']?.toString() ?? '').isEmpty).length;
    final missingIsrc = _tracks.where((t) => (t['isrc']?.toString() ?? '').isEmpty).length;
    final withoutTracks = _releases.where((r) => ((r['track_count'] as num?)?.toInt() ?? 0) == 0).length;
    final metadataIssues = missingUpc + missingArtwork + missingIsrc + withoutTracks;

    Widget sectionHeading(String title, {String? subtitle, Widget? trailing}) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                    if (subtitle != null) ...[
                      const SizedBox(height: 3),
                      Text(subtitle, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                    ],
                  ],
                ),
              ),
              if (trailing != null) trailing,
            ],
          ),
        );

    Widget metricCard(String title, int value, IconData icon, int tabIndex) =>
        Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _tabs.animateTo(tabIndex),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(icon, color: scheme.onPrimaryContainer, size: 21),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(value.toString(), style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800, height: 1.1)),
                        const SizedBox(height: 3),
                        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                      ],
                    ),
                  ),
                  Icon(Icons.arrow_forward_ios_rounded, size: 13, color: scheme.onSurfaceVariant),
                ],
              ),
            ),
          ),
        );

    Widget panel({required Widget child}) => Card(
      margin: EdgeInsets.zero,
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    );

    Widget metadataRow(String label, int count, int total, IconData icon) {
      final ratio = total == 0 ? 0.0 : (count / total).clamp(0.0, 1.0);
      return Padding(
        padding: const EdgeInsets.only(bottom: 15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: scheme.onSurfaceVariant),
                const SizedBox(width: 9),
                Expanded(child: Text(label, style: Theme.of(context).textTheme.bodyMedium)),
                Text(count.toString(), style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: count == 0 ? scheme.tertiary : scheme.error,
                )),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 6,
                backgroundColor: scheme.surfaceContainerHighest,
                color: count == 0 ? scheme.tertiary : scheme.error,
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadRecords,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          if (_searchOpen) ...[
            TextField(
              controller: _searchController,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'Search artists, labels, partners, releases, tracks, UPC or ISRC',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchQuery.isEmpty ? null : IconButton(
                  tooltip: 'Clear search',
                  onPressed: () { _searchController.clear(); setState(() => _searchQuery = ''); },
                  icon: const Icon(Icons.clear),
                ),
                border: const OutlineInputBorder(),
              ),
              onChanged: (value) => setState(() => _searchQuery = value),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: ['All', 'Artists', 'Labels', 'Partners', 'Releases', 'Tracks'].map((filter) =>
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(filter),
                      selected: _searchFilter == filter,
                      onSelected: (_) => setState(() => _searchFilter = filter),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ).toList(),
              ),
            ),
            if (_searchQuery.trim().isNotEmpty) ...[
              const SizedBox(height: 16),
              sectionHeading('Search results', subtitle: 'Matching catalogue records'),
              for (final kind in ['Artist', 'Label', 'Partner', 'Release', 'Track'])
                if (_filteredOverviewSearchResults().where((r) => r['kind'] == kind).isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 4),
                    child: Row(children: [
                      Expanded(child: Text(kind == 'Partner' ? 'Partners' : '${kind}s',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700))),
                      Text(_filteredOverviewSearchResults().where((r) => r['kind'] == kind).length.toString(),
                        style: Theme.of(context).textTheme.labelLarge),
                    ]),
                  ),
                  ..._filteredOverviewSearchResults().where((r) => r['kind'] == kind).map((result) {
                    final row = result['row'] as Map<String, Object?>;
                    final resultKind = result['kind'] as String;
                    return Card(
                      margin: const EdgeInsets.only(bottom: 5),
                      child: ListTile(
                        leading: Icon(switch (resultKind) {
                          'Artist' => Icons.person_outline,
                          'Label' => Icons.label_outline,
                          'Partner' => Icons.business_outlined,
                          'Release' => Icons.album_outlined,
                          _ => Icons.music_note_outlined,
                        }),
                        title: Text(result['name'] as String),
                        subtitle: Text(resultKind),
                        onTap: () {
                          switch (resultKind) {
                            case 'Artist': _showArtist(row); break;
                            case 'Label': _showLabel(row); break;
                            case 'Partner':
                              final isDistributor = _distributors.any((item) => item['id'] == row['id']);
                              _showPartner(row, isDistributor ? 'Distributor' : 'Company');
                              break;
                            case 'Release': _showRelease(row); break;
                            case 'Track': _showTrack(row); break;
                          }
                        },
                      ),
                    );
                  }),
                ],
              if (_filteredOverviewSearchResults().isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(child: Text('No matching records')),
                ),
            ],
          ] else ...[
            Container(
              padding: const EdgeInsets.fromLTRB(18, 15, 18, 16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF10283C), Color(0xFF1F5667), Color(0xFF267B7A)],
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF174A5A).withValues(alpha: .18),
                    blurRadius: 24,
                    offset: const Offset(0, 9),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: .12),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: const Icon(Icons.graphic_eq_rounded, color: Color(0xFF8FE1D1), size: 20),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Catalogue',
                        style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -0.8,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Manage artists, releases, tracks, partners and royalty records.',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Colors.white.withValues(alpha: .82),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 7,
                    children: [
                      _catalogueMetricPill(Icons.person_outline, 'ARTISTS', _artists.length),
                      _catalogueMetricPill(Icons.album_outlined, 'RELEASES', _releases.length),
                      _catalogueMetricPill(Icons.music_note_outlined, 'TRACKS', _tracks.length),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 9,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () => _openEmptyEntry('Release'),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add Release'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _openEmptyEntry('Track'),
                  icon: const Icon(Icons.music_note_outlined, size: 18),
                  label: const Text('Add Track'),
                ),
              ],
            ),
            const SizedBox(height: 22),
            sectionHeading('Catalogue at a glance', subtitle: 'Your registered catalogue records'),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 1.95,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              children: [
                metricCard('Artists', _artists.length, Icons.person_outline, 1),
                metricCard('Labels', _labels.length, Icons.label_outline, 2),
                metricCard('Partners', _companies.length + _distributors.length, Icons.business_outlined, 3),
                metricCard('Releases', _releases.length, Icons.album_outlined, 4),
                metricCard('Tracks', _tracks.length, Icons.music_note_outlined, 6),
                metricCard('Royalty records', _royalties.length, Icons.payments_outlined, 5),
              ],
            ),
            const SizedBox(height: 22),
            sectionHeading('Catalogue health',
              subtitle: metadataIssues == 0 ? 'All tracked metadata checks are clear' : '$metadataIssues metadata checks need attention',
              trailing: Icon(metadataIssues == 0 ? Icons.check_circle_outline : Icons.info_outline,
                color: metadataIssues == 0 ? scheme.tertiary : scheme.error)),
            panel(
              child: Column(
                children: [
                  metadataRow('Releases missing UPC', missingUpc, _releases.length, Icons.qr_code_2),
                  metadataRow('Releases missing artwork', missingArtwork, _releases.length, Icons.image_outlined),
                  metadataRow('Tracks missing ISRC', missingIsrc, _tracks.length, Icons.fingerprint),
                  metadataRow('Releases without tracks', withoutTracks, _releases.length, Icons.queue_music_outlined),
                ],
              ),
            ),
            const SizedBox(height: 22),
            sectionHeading('Recent activity',
              subtitle: 'Latest catalogue additions and updates',
              trailing: TextButton(
                onPressed: () => _loadRecords(),
                child: const Text('Refresh'),
              )),
            panel(
              child: _recentActivity.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      child: Center(
                        child: Column(
                          children: [
                            Icon(Icons.history_rounded, size: 32, color: scheme.onSurfaceVariant),
                            const SizedBox(height: 8),
                            const Text('Your latest catalogue activity will appear here.'),
                          ],
                        ),
                      ),
                    )
                  : Column(
                      children: _recentActivity.take(6).toList().asMap().entries.map((entry) {
                        final index = entry.key;
                        final item = entry.value;
                        final isLast = index == _recentActivity.take(6).length - 1;
                        final kind = item['kind']?.toString() ?? 'Record';
                        return Padding(
                          padding: EdgeInsets.only(bottom: isLast ? 0 : 14),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: scheme.secondaryContainer,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(switch (kind) {
                                  'Artist' => Icons.person_outline,
                                  'Label' => Icons.label_outline,
                                  'Release' => Icons.album_outlined,
                                  'Track' => Icons.music_note_outlined,
                                  _ => Icons.business_outlined,
                                }, color: scheme.onSecondaryContainer, size: 19),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(item['title']?.toString() ?? '', style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                                    const SizedBox(height: 3),
                                    Text('$kind • ${item['created_at'] == item['updated_at'] ? 'Added' : 'Updated'} • ${item['updated_at'] ?? item['created_at'] ?? ''}',
                                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
            ),
            if (royaltyTotals.isNotEmpty || royaltyCounts.isNotEmpty || releaseTypes.isNotEmpty) ...[
              const SizedBox(height: 22),
              sectionHeading('Performance snapshot', subtitle: 'Royalty and release distribution'),
              if (royaltyTotals.isNotEmpty)
                panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Royalty net totals', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 12),
                      ...royaltyTotals.entries.map((entry) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          children: [
                            Expanded(child: Text(entry.key, style: Theme.of(context).textTheme.bodyMedium)),
                            Text(entry.value.toStringAsFixed(2), style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                          ],
                        ),
                      )),
                    ],
                  ),
                ),
              if (royaltyCounts.isNotEmpty) ...[
                if (royaltyTotals.isNotEmpty) const SizedBox(height: 10),
                panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Royalty status', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: royaltyCounts.entries.map((entry) => Chip(
                          avatar: const Icon(Icons.circle, size: 9),
                          label: Text('${entry.key[0].toUpperCase()}${entry.key.substring(1)} · ${entry.value}'),
                        )).toList(),
                      ),
                    ],
                  ),
                ),
              ],
              if (releaseTypes.isNotEmpty) ...[
                if (royaltyTotals.isNotEmpty || royaltyCounts.isNotEmpty) const SizedBox(height: 10),
                panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Release formats', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 12),
                      ...releaseTypes.entries.map((entry) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          children: [
                            Expanded(child: Text(entry.key[0].toUpperCase() + entry.key.substring(1))),
                            Text(entry.value.toString(), style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                          ],
                        ),
                      )),
                    ],
                  ),
                ),
              ],
            ],
          ],
        ],
      ),
    );
  }

  Widget _catalogueMetricPill(IconData icon, String label, int value) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .11),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: Colors.white.withValues(alpha: .13)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: Colors.white70, size: 15),
        const SizedBox(width: 7),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value.toString(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
            Text(label, style: const TextStyle(color: Colors.white60, fontSize: 9, letterSpacing: .6)),
          ],
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final canAdd = !_loading && _error == null;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Catalogue'),
        actions: [
          IconButton(tooltip: _searchOpen ? 'Close search' : 'Search', onPressed: _toggleSearch, icon: Icon(_searchOpen ? Icons.close : Icons.search)),
          if (_selectionMode && _selectedCount > 0)
            PopupMenuButton<String>(
              tooltip: 'Bulk actions',
              onSelected: (action) async {
                final entries = _selectedRecords.entries.where((e) => e.value.isNotEmpty).toList();
                if (action == 'delete') {
                  final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
                    title: const Text('Delete selected records?'),
                    content: Text('Permanently delete $_selectedCount selected records? Linked catalogue associations will also be removed.'),
                    actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete'))],
                  ));
                  if (confirmed == true) {
                    await _service.bulkDeleteCatalogueRecords({for (final e in entries) e.key: e.value.toList()});
                    setState(() { _selectedRecords.clear(); _selectionMode = false; });
                    await _loadRecords();
                    _showMessage('Selected catalogue records deleted.');
                  }
                } else if (action == 'notes') {
                  if (entries.length != 1) { _showMessage('Bulk edit notes works on one record category at a time.'); return; }
                  final notes = await _ask('Bulk edit notes', 'Set notes for all selected records', optional: true);
                  if (notes != null) {
                    await _service.bulkUpdateNotes(entries.first.key, entries.first.value.toList(), notes);
                    setState(() { _selectedRecords.clear(); _selectionMode = false; });
                    await _loadRecords();
                    _showMessage('Selected records updated.');
                  }
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'notes', child: Text('Bulk edit notes')),
                PopupMenuItem(value: 'delete', child: Text('Bulk delete')),
              ],
              icon: const Icon(Icons.more_vert),
            ),
          PopupMenuButton<String>(
            tooltip: 'Import / Export catalogue',
            onSelected: (action) {
              if (action == 'import') _importCatalogueCsv();
              if (action == 'export') _exportCatalogueCsv();
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'import',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.file_upload_outlined),
                  title: Text('Import CSV'),
                ),
              ),
              PopupMenuItem(
                value: 'export',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.file_download_outlined),
                  title: Text('Export CSV'),
                ),
              ),
            ],
            icon: const Icon(Icons.import_export),
          ),
          IconButton(tooltip: 'Royalty reports & analytics', onPressed: _openReports, icon: const Icon(Icons.insights_outlined)),
        ],
      ),
      bottomNavigationBar: CatalogueNav(
        items: const [
          CatalogueNavItem(label: 'Overview', icon: Icons.dashboard_outlined),
          CatalogueNavItem(label: 'Artists', icon: Icons.person_outline),
          CatalogueNavItem(label: 'Labels', icon: Icons.label_outline),
          CatalogueNavItem(label: 'Partners', icon: Icons.business_outlined),
          CatalogueNavItem(label: 'Releases', icon: Icons.album_outlined),
          CatalogueNavItem(label: 'Royalties', icon: Icons.payments_outlined),
          CatalogueNavItem(label: 'Tracks', icon: Icons.music_note_outlined),
        ],
        selectedIndex: _catalogueTabIndexes.indexOf(_tabs.index),
        onSelected: (index) => _tabs.animateTo(_catalogueTabIndexes[index]),
        onPlus: canAdd ? _openPlusSheet : () {},
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text('Catalogue could not be loaded'),
                    const SizedBox(height: 8),
                    Text(_error!, textAlign: TextAlign.center),
                    TextButton.icon(onPressed: _loadRecords, icon: const Icon(Icons.refresh), label: const Text('Retry')),
                  ]),
                ))
              : TabBarView(
                  controller: _tabs,
                  children: [
                    _overviewPage(),
                    _catalogueList(_visibleRows(_artists, 'Artists'), (artist) => _recordCard(
                      row: artist, kind: 'Artist',
                      leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                      title: artist['display_name'].toString(),
                      subtitle: (artist['legal_name']?.toString() ?? '').isEmpty ? 'Artist' : 'Legal name: ${artist['legal_name']}',
                      onTap: () => _showArtist(artist),
                    ), 'No artists yet', 'Add artists once and reuse them in release and track credits.', Icons.people_outline,
                      tabName: 'Artists', addLabel: 'Add Artist', onAdd: () => _openEmptyEntry('Artist')),
                    _catalogueList(_visibleRows(_labels, 'Labels'), (row) => _recordCard(
                      row: row, kind: 'Label',
                      leading: const CircleAvatar(child: Icon(Icons.label_outline)),
                      title: row['name'].toString(), subtitle: 'Record label',
                      onTap: () => _showLabel(row),
                    ), 'No labels yet', 'Add record labels for your releases.', Icons.label_outline,
                      tabName: 'Labels', addLabel: 'Add Label', onAdd: () => _openEmptyEntry('Label')),
                    _catalogueList(_visibleRows([..._companies, ..._distributors], 'Partners'), (row) {
                      final isDistributor = _distributors.any((item) => item['id'] == row['id']);
                      final kind = isDistributor ? 'Distributor' : 'Company';
                      return _recordCard(row: row, kind: kind,
                        leading: CircleAvatar(child: Icon(isDistributor ? Icons.local_shipping_outlined : Icons.business_outlined)),
                        title: row['name'].toString(), subtitle: kind,
                        onTap: () => _showPartner(row, kind));
                    }, 'No partners yet', 'Add companies and distributors for release records.', Icons.business_outlined,
                      tabName: 'Partners', addLabel: 'Add Partner', onAdd: () => _openEmptyEntry('Partner')),
                    _catalogueList(_visibleRows(_releases, 'Releases'), (release) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _recordCard(
                          row: release, kind: 'Release',
                          leading: CircleAvatar(child: Text(release['release_number'].toString())),
                          title: release['title'].toString(),
                          subtitle: '${release['release_type']} • ${release['track_count']} tracks • UPC: ${release['upc']?.toString() ?? 'Not assigned'}',
                          onTap: () => _showRelease(release),
                        ),
                        _artTrackAction('release', release),
                      ],
                    ), 'No releases yet', 'Add a Single, EP or Album to start your music catalogue.', Icons.album_outlined,
                      tabName: 'Releases', addLabel: 'Add Release', onAdd: () => _openEmptyEntry('Release')),
                    _catalogueList(_visibleRows(_royalties, 'Royalties'), (royalty) => _recordCard(
                      row: royalty, kind: 'Royalty',
                      leading: const CircleAvatar(child: Icon(Icons.payments_outlined)),
                      title: royalty['payee_name'].toString(),
                      subtitle: '${royalty['asset_type']} • ${royalty['asset_id']} • ${royalty['currency_code']} ${royalty['net_amount']} • ${royalty['status']}',
                      onTap: () => _editRoyalty(royalty),
                    ), 'No royalty records yet', 'Record royalty periods, gross earnings, deductions and payments.', Icons.payments_outlined,
                      tabName: 'Royalties', addLabel: 'Add Royalty', onAdd: () => _openEmptyEntry('Royalty')),
                    _catalogueList(_visibleRows(_tracks, 'Tracks'), (track) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _recordCard(
                          row: track, kind: 'Track',
                          leading: CircleAvatar(child: Text(track['track_number'].toString())),
                          title: track['title'].toString(),
                          subtitle: '${track['release_titles']?.toString() ?? 'No release'} • ISRC: ${track['isrc']?.toString() ?? 'Not assigned'}',
                          onTap: () => _showTrack(track),
                        ),
                        _artTrackAction('track', track),
                      ],
                    ), 'No tracks yet', 'Tracks can be added and linked to a release.', Icons.music_note_outlined,
                      tabName: 'Tracks', addLabel: 'Add Track', onAdd: () => _openEmptyEntry('Track'))                  ],
                ),
    );
  }

}

class _ArtTrackPlaybackScreen extends StatefulWidget {
  const _ArtTrackPlaybackScreen({
    required this.title,
    required this.controller,
  });

  final String title;
  final VideoPlayerController controller;

  @override
  State<_ArtTrackPlaybackScreen> createState() => _ArtTrackPlaybackScreenState();
}

class _ArtTrackPlaybackScreenState extends State<_ArtTrackPlaybackScreen> {
  @override
  void initState() {
    super.initState();
    widget.controller.play();
  }

  @override
  void dispose() {
    widget.controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
    body: Center(
      child: AspectRatio(
        aspectRatio: widget.controller.value.aspectRatio,
        child: Stack(
          alignment: Alignment.center,
          children: [
            VideoPlayer(widget.controller),
            IconButton.filledTonal(
              onPressed: () => setState(() {
                widget.controller.value.isPlaying
                    ? widget.controller.pause()
                    : widget.controller.play();
              }),
              icon: Icon(widget.controller.value.isPlaying ? Icons.pause : Icons.play_arrow),
            ),
          ],
        ),
      ),
    ),
  );
}
