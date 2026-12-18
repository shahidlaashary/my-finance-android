import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';

import 'package:flutter/material.dart';
import 'package:my_finance/core/widgets/app_form_sheet.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../widgets/catalogue_plus_sheet.dart';
import '../widgets/catalogue_forms.dart';
import '../widgets/royalty_report.dart';
import '../widgets/royalty_forms.dart';
import '../widgets/catalogue_rights_form.dart';
import 'rights_management_screen.dart';
import '../services/royalty_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'package:my_finance/modules/space/catalog/services/rights_management_service.dart';

import 'package:my_finance/modules/space/content_id/domain/entities/media_file.dart';
import '../services/catalogue_service.dart';
import 'distribution_management_screen.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import '../services/composition_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';

/// Shared Catalog section host. Each section is opened through a stable key.
class CatalogSectionScreen extends StatefulWidget {
  const CatalogSectionScreen({
    super.key,
    this.onSectionChanged,
    this.initialSection = 'Artists',
    this.openRoyaltyReportsOnStart = false,
    this.showAppBar = true,
    this.initialAction,
    this.initialSearchResult,
  });

  final ValueChanged<String>? onSectionChanged;
  final String initialSection;
  final bool openRoyaltyReportsOnStart;
  final bool showAppBar;
  final String? initialAction;
  final Map<String, Object?>? initialSearchResult;

  static const Map<String, String> _sectionNamesByKey = {
    'artists': 'Artists', 'labels': 'Labels', 'companies': 'Companies',
    'publishers': 'Publishers', 'distributors': 'Distributors',
    'releases': 'Releases', 'tracks': 'Tracks', 'compositions': 'Compositions',
    'contributors': 'Contributors', 'territories': 'Territories',
    'royalties': 'Royalties', 'stores_platforms': 'Stores / Platforms',
  };

  static Widget? sectionPageForKey(String sectionKey) {
    final section = _sectionNamesByKey[sectionKey];
    if (section == null) return null;
    return CatalogSectionScreen(initialSection: section, showAppBar: true);
  }

  @override
  State<CatalogSectionScreen> createState() => CatalogSectionScreenState();
}

class CatalogSectionScreenState extends State<CatalogSectionScreen> {
  final _service = CatalogueService();
  final _compositionService = CompositionService();
  final _royaltyService = RoyaltyService();
  final _rightsService = RightsManagementService();
  final _mediaLibrary = MediaLibraryService();
  late String _activeTabName;
  final GlobalKey<NavigatorState> _sectionNavigatorKey =
      GlobalKey<NavigatorState>();
  final ValueNotifier<int> _viewRevision = ValueNotifier<int>(0);
  late final _CatalogSectionNavigatorObserver _sectionNavigatorObserver =
      _CatalogSectionNavigatorObserver(_onSectionRouteChanged);

  void _setState(VoidCallback callback) {
    if (!mounted) return;
    setState(callback);
    _viewRevision.value++;
  }

  Widget _sectionPage(String section) => ValueListenableBuilder<int>(
        valueListenable: _viewRevision,
        builder: (_, __, ___) => _catalogueSectionPageFor(section),
      );

  bool get canGoBack =>
      _sectionNavigatorKey.currentState?.canPop() ?? false;

  void goBack() {
    if (!mounted || !canGoBack) return;
    _sectionNavigatorKey.currentState?.pop();
  }

  void _onSectionRouteChanged(String? routeName) {
    const prefix = 'catalogue:';
    if (routeName == null || !routeName.startsWith(prefix)) return;
    final section = routeName.substring(prefix.length);
    if (!_catalogueTabNames.contains(section)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || section == _activeTabName) return;
      _setState(() => _activeTabName = section);
      widget.onSectionChanged?.call(section);
    });
  }

  void _resetSectionStack(String section) {
    void reset() {
      if (!mounted) return;
      final navigator = _sectionNavigatorKey.currentState;
      if (navigator == null) return;
      navigator.pushAndRemoveUntil<void>(
        MaterialPageRoute<void>(
          settings: RouteSettings(name: 'catalogue:$section'),
          builder: (_) => _sectionPage(section),
        ),
        (route) => false,
      );
    }

    if (_sectionNavigatorKey.currentState == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => reset());
    } else {
      reset();
    }
  }
  bool _loading = true;
  bool _overviewSearchOpen = false;
  final Set<String> _openTabSearches = {};
  bool get _searchOpen => _activeTabName == 'Catalog'
      ? _overviewSearchOpen
      : _openTabSearches.contains(_activeTabName);
  String _searchQuery = '';
  String _searchFilter = 'All';
  final Map<String, String> _tabSearchQueries = {};
  final Map<String, String> _tabFilterModes = {};
  final _searchController = TextEditingController();
  String? _error;
  List<Map<String, Object?>> _releases = [];
  List<Map<String, Object?>> _releaseTracks = [];
  int _releaseTrackCount = 0;
  int _releaseTracksMissingIsrc = 0;
  List<Map<String, Object?>> _compositions = [];
  List<Map<String, Object?>> _audioFiles = [];
  List<Map<String, Object?>> _artists = [];
  List<Map<String, Object?>> _contributors = [];
  List<Map<String, Object?>> _territories = [];
  List<Map<String, Object?>> _labels = [];
  List<Map<String, Object?>> _companies = [];
  List<Map<String, Object?>> _publishers = [];
  List<Map<String, Object?>> _distributors = [];
  List<Map<String, Object?>> _platforms = [];
  List<Map<String, Object?>> _royalties = [];
  List<Map<String, dynamic>> _wallets = [];
  List<Map<String, Object?>> _rightsHolders = [];
  List<Map<String, Object?>> _ownerships = [];
  List<Map<String, Object?>> _rightsLicenses = [];
  List<Map<String, Object?>> _rightsClaims = [];
  List<Map<String, Object?>> _recentActivity = [];
  bool _selectionMode = false;
  final Map<String, Set<String>> _selectedRecords = {};
  int get _selectedCount => _selectedRecords.values.fold(0, (sum, ids) => sum + ids.length);

  Future<void>? _loadInProgress;

  @override
  void initState() {
    super.initState();
    _activeTabName = widget.initialSection;
    _loadRecords().then((_) async {
      if (!mounted || _loading || _error != null) return;
      if (widget.openRoyaltyReportsOnStart) {
        await _openReports(replaceSectionStack: true);
      } else if (widget.initialAction == 'add') {
        await openAddSheet();
      } else if (widget.initialSearchResult != null) {
        await openSearchResult(widget.initialSearchResult!);
      }
    });
  }

  static const _catalogueTabNames = [
    'Catalog', 'Artists', 'Labels', 'Companies', 'Publishers', 'Distributors', 'Releases', 'Tracks', 'Compositions', 'Contributors', 'Territories', 'Royalties',
    'Rights Holders', 'Ownerships', 'Licenses', 'Claims', 'Stores / Platforms', 'Royalty Reports',
  ];

  @override
  void dispose() {
    _searchController.dispose();
    _viewRevision.dispose();
    super.dispose();
  }

  void openCatalogManagement(String entity, {bool addToHistory = false}) {
    final section = switch (entity) {
      'Company' => 'Companies', 'Publisher' => 'Publishers', 'Label' => 'Labels',
      'Distributor' => 'Distributors', _ => 'Catalog',
    };
    _showCatalogueSection(section, addToHistory: addToHistory);
  }

  void showCatalogueOverview() {
    _resetSectionStack('Catalog');
  }

  void openRightsSection(String kind, {bool addToHistory = true}) {
    final section = switch (kind) {
      'Rights Holder' => 'Rights Holders',
      'Ownership' => 'Ownerships',
      'License' => 'Licenses',
      'Claim' => 'Claims',
      _ => null,
    };
    if (section != null) {
      _showCatalogueSection(section, addToHistory: addToHistory);
    }
  }

  void _showCatalogueSection(String section, {bool addToHistory = true}) {
    if (!_catalogueTabNames.contains(section)) return;
    if (addToHistory && section == _activeTabName) return;
    _searchController.text = section == 'Catalog'
        ? _searchQuery
        : (_tabSearchQueries[section] ?? '');

    void navigate() {
      if (!mounted) return;
      final navigator = _sectionNavigatorKey.currentState;
      if (navigator == null) return;
      final route = MaterialPageRoute<void>(
        settings: RouteSettings(name: 'catalogue:$section'),
        builder: (_) => _sectionPage(section),
      );
      if (addToHistory) {
        navigator.push<void>(route);
      } else {
        navigator.pushAndRemoveUntil<void>(route, (route) => false);
      }
    }

    if (_sectionNavigatorKey.currentState == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => navigate());
    } else {
      navigate();
    }
  }

  Future<void> _loadRecords() {
    final activeLoad = _loadInProgress;
    if (activeLoad != null) return activeLoad;
    late final Future<void> nextLoad;
    nextLoad = _performLoadRecords().whenComplete(() {
      if (identical(_loadInProgress, nextLoad)) _loadInProgress = null;
    });
    _loadInProgress = nextLoad;
    return nextLoad;
  }

  Future<void> _refreshRecords() async {
    // If the initial/another load is still running, wait for it first.
    // Then always start a fresh read so a newly saved record cannot be
    // hidden behind an older in-flight catalogue request.
    final activeLoad = _loadInProgress;
    if (activeLoad != null) {
      await activeLoad;
    }
    if (!mounted) return;
    await _loadRecords();
  }

  Future<void> _performLoadRecords() async {
    _setState(() { _loading = true; _error = null; });
    try {
      final values = await Future.wait<dynamic>([
        _service.releaseCatalogue(),
        _service.releaseTrackHealthSummary(),
        _compositionService.compositions(),
        _service.artists(),
        _service.labels(),
        _service.companies(),
        _service.publishers(),
        _service.distributors(),
        _royaltyService.allRecords(),
        _service.recentCatalogueActivity(),
        WalletService.getWallets(),
        _rightsService.holders(),
        _rightsService.ownerships(),
        _rightsService.licenses(),
        _rightsService.claims(),
      ]);
      final releaseRows = values[0] as List<Map<String, Object?>>;
      final trackGroups = await Future.wait(releaseRows.map((release) =>
        _service.releaseTracks(release['id'].toString())));
      final allTracks = <Map<String, Object?>>[];
      for (var i = 0; i < trackGroups.length; i++) {
        for (final track in trackGroups[i]) {
          allTracks.add({...track, 'release_title': releaseRows[i]['title']});
        }
      }
      await _service.ensureDefaultTerritories();
      final contributorRows = await _service.contributors();
      final territoryRows = await _service.territories();
      final platformRows = await _service.platforms();
      final audioFiles = await _mediaLibrary.browse(mediaType: MediaType.audio, limit: 1000);
      if (!mounted) return;
      _setState(() {
        _releases = releaseRows;
        _releaseTracks = allTracks;
        final trackHealth = values[1] as Map<String, Object?>;
        _releaseTrackCount = (trackHealth['total'] as num?)?.toInt() ?? 0;
        _releaseTracksMissingIsrc = (trackHealth['missing_isrc'] as num?)?.toInt() ?? 0;
        _compositions = values[2] as List<Map<String, Object?>>;
        _audioFiles = audioFiles.map((file) => file.toMap()).toList();
        _artists = values[3] as List<Map<String, Object?>>;
        _contributors = contributorRows;
        _territories = territoryRows;
        _labels = values[4] as List<Map<String, Object?>>;
        _companies = values[5] as List<Map<String, Object?>>;
        _publishers = values[6] as List<Map<String, Object?>>;
        _distributors = values[7] as List<Map<String, Object?>>;
        _platforms = platformRows;
        _royalties = values[8] as List<Map<String, Object?>>;
        _recentActivity = values[9] as List<Map<String, Object?>>;
        _wallets = values[10] as List<Map<String, dynamic>>;
        _rightsHolders = values[11] as List<Map<String, Object?>>;
        _ownerships = values[12] as List<Map<String, Object?>>;
        _rightsLicenses = values[13] as List<Map<String, Object?>>;
        _rightsClaims = values[14] as List<Map<String, Object?>>;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      _setState(() { _error = error.toString(); _loading = false; });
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
    if (kind == 'Royalty') {
      await _openRoyaltyForm(existing: existing);
      return;
    }
    final editing = existing != null;
    final formKind = kind;
    final initialValues = <String, Object?>{
      'name': existing?[kind == 'Artist' ? 'display_name' : 'title'] ?? existing?['name'],
    'platformType': existing?['platform_type'] ?? 'streaming',
    'platformActive': existing?['is_active'] != 0,
      'legal': existing?['legal_name'], 'notes': existing?['notes'],
      'artistPhotoPath': existing?['photo_path'], 'city': existing?['city'],
      'spotifyProfile': existing?['spotify_profile'], 'youtubeChannel': existing?['youtube_channel'],
      'appleMusicProfile': existing?['apple_music_profile'], 'socialMediaLinks': existing?['social_media_links'],
      'website': existing?['website'], 'contact': existing?['contact'],
      'contactPerson': existing?['contact_person'], 'email': existing?['email'],
      'phone': existing?['phone'], 'address': existing?['address'],
      'country': existing?['country'], 'portalUrl': existing?['portal_url'],
      'releaseType': existing?['release_type'] ?? 'single',
      'date': existing?['release_date'], 'upc': existing?['upc'],
      'labelId': existing?['label_id'], 'companyId': existing?['company_id'],
       'distributorId': existing?['distributor_id'], 'artworkPath': existing?['artwork_path'],
      'releaseId': existing?['release_id'], 'mediaFileId': existing?['media_file_id'],
      'mainArtistId': existing?['main_artist_id'],
      'isrc': existing?['isrc'],
      'iswc': existing?['iswc'], 'publisher': existing?['publisher_name'],
      'compositionType': existing?['composition_type'] ?? 'original',
      'originalWorkTitle': existing?['original_work_title'],
      'originalComposer': existing?['original_composer'],
      'adaptationDetails': existing?['adaptation_details'],
      'arrangementDetails': existing?['arrangement_details'],
      'includedCompositions': existing?['included_compositions_json'] ?? '[]',
      'publisherId': existing?['publisher_id'],
      'labelCompanyId': existing?['company_id'],
      'assetType': existing?['asset_type'], 'assetId': existing?['asset_id'],
      'payee': existing?['payee_name'], 'periodStart': existing?['period_start'],
      'periodEnd': existing?['period_end'], 'gross': existing?['gross_amount']?.toString(),
      'deductions': existing?['deductions']?.toString() ?? '0',
      'currency': existing?['currency_code'], 'status': existing?['status'] ?? 'pending',
      'paidAt': existing?['paid_at'], 'reference': existing?['reference'],
    };
    if (editing && kind == 'Platform') {
      initialValues['platformTerritoryIds'] =
          await _service.platformTerritoryIds(existing['id'].toString());
    } else if (editing && kind == 'Release') {
      initialValues['tracks'] = await _service.releaseTracks(existing['id'].toString());
      initialValues['platformIds'] = await _service.releasePlatformIds(existing['id'].toString());
      initialValues['releasePlatformTerritories'] =
          await _service.releasePlatformTerritories(existing['id'].toString());
    } else if (editing && kind == 'Composition') {
      final creditRows = await _compositionService.creditsForComposition(existing['id'].toString());
      final grouped = <String, List<String>>{};
      for (final row in creditRows) {
        grouped.putIfAbsent(row['credit_role'].toString(), () => <String>[])
          .add(row['artist_id'].toString());
      }
      initialValues['credits'] = grouped;
    }
    await AppFormSheet.show<void>(
      context: context,
      useRootNavigator: true, isScrollControlled: true, useSafeArea: true,
      showDragHandle: true, backgroundColor: Colors.transparent,
      manageKeyboardInsets: true,
      builder: (sheet) {
        final keyboard = MediaQuery.viewInsetsOf(sheet).bottom;
        final height = MediaQuery.sizeOf(sheet).height;
        return Column(children: [
                AppFormSheetHeader(
                  title: '${editing ? 'Edit' : 'Add'} $kind',
                  onClose: () => Navigator.pop(sheet),
                  padding: const EdgeInsets.fromLTRB(20, 0, 8, 0),
                  titleStyle: Theme.of(sheet).textTheme.titleLarge,
                ),
                const Divider(height: 1),
                Expanded(child: CatalogueForms(
                  kind: formKind, artists: _artists, labels: _labels, companies: _companies,
                  publishers: _publishers, distributors: _distributors, releases: _releases,
                  platforms: _platforms, territories: _territories, audioFiles: _audioFiles,
                  initialValues: initialValues, isEditing: editing,
                  onGenerateIsrc: _service.nextReleaseTrackIsrc,
                  onCreateArtist: (name) async {
                    await _service.createArtist(name);
                    final updated = await _service.artists();
                    if (mounted) _setState(() => _artists = updated);
                    return updated;
                  },
                  onCreateCompany: (name) async {
                    await _service.createCompany(name);
                    final updated = await _service.companies();
                    if (mounted) _setState(() => _companies = updated);
                    return updated;
                  },
                  onCreatePublisher: (name) async {
                    await _service.createPublisher(name);
                    final updated = await _service.publishers();
                    if (mounted) _setState(() => _publishers = updated);
                    return updated;
                  },
                  onSave: (values) async {
                    await _saveEntry(kind, values, existing: existing);
                    if (mounted) Navigator.pop(sheet);
                  },
                )),
              ]);
      },
    );
  }

  Future<void> _openRoyaltyForm({Map<String, Object?>? existing}) async {
    final editing = existing != null;
    await AppFormSheet.show<void>(
      context: context,
      useRootNavigator: true, isScrollControlled: true, useSafeArea: true,
      showDragHandle: true, backgroundColor: Colors.transparent,
      maxHeightFactor: .98, manageKeyboardInsets: false,
      builder: (sheet) {
        final keyboard = MediaQuery.viewInsetsOf(sheet).bottom;
        final height = MediaQuery.sizeOf(sheet).height;
        return Column(children: [
                AppFormSheetHeader(
                  title: editing ? 'Edit Royalty' : 'Add Royalty',
                  onClose: () => Navigator.pop(sheet),
                  padding: const EdgeInsets.fromLTRB(20, 0, 8, 0),
                  titleStyle: Theme.of(sheet).textTheme.titleLarge,
                ),
                const Divider(height: 1),
                Expanded(child: RoyaltyForms(
                  artists: _artists, labels: _labels, publishers: _publishers,
                  distributors: _distributors, releases: _releases, releaseTracks: _releaseTracks,
                  wallets: _wallets, rightsHolders: _rightsHolders,
                  ownerships: _ownerships,
                  receivedRecords: _royalties.where((r) => r['record_type'] == 'received').toList(),
                  initialValues: existing ?? const {}, isEditing: editing,
                  onSave: (values) async {
                    await _saveEntry('Royalty', values, existing: existing);
                    if (sheet.mounted) Navigator.pop(sheet);
                  },
                )),
              ]);
      },
    );
  }

  Future<void> _openEmptyEntry(String kind) async {
    if (kind == 'Contributor') { await _openContributorProfileEditor(); return; }
    if (kind == 'Royalty') { await _openRoyaltyForm(); return; }
    await AppFormSheet.show<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Colors.transparent,
      maxHeightFactor: .98, manageKeyboardInsets: false,
      builder: (sheet) {
        final keyboard = MediaQuery.viewInsetsOf(sheet).bottom;
        final height = MediaQuery.sizeOf(sheet).height;
        return Column(
                children: [
                  AppFormSheetHeader(
                    title: 'Add $kind',
                    onClose: () => Navigator.pop(sheet),
                    padding: const EdgeInsets.fromLTRB(20, 0, 8, 0),
                    titleStyle: Theme.of(sheet).textTheme.titleLarge,
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: CatalogueForms(
                      kind: kind,
                      artists: _artists,
                      labels: _labels,
                      companies: _companies,
                      publishers: _publishers,
                      distributors: _distributors,
                      releases: _releases,
                      platforms: _platforms,
                      territories: _territories,
                      audioFiles: _audioFiles,
                      onGenerateIsrc: _service.nextReleaseTrackIsrc,
                      onCreateArtist: (name) async {
                    await _service.createArtist(name);
                    final updated = await _service.artists();
                    if (mounted) _setState(() => _artists = updated);
                    return updated;
                  },
                  onCreateCompany: (name) async {
                    await _service.createCompany(name);
                    final updated = await _service.companies();
                    if (mounted) _setState(() => _companies = updated);
                    return updated;
                  },
                      onSave: (values) async {
                        await _saveEntry(kind, values);
                        if (mounted && sheet.mounted) Navigator.pop(sheet);
                      },
                    ),
                  ),
                ],
              );
      },
    );
  }

  Future<void> _showLinkedReleases(String name, List<Map<String,Object?>> releases, VoidCallback onEdit) async {
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true, isScrollControlled: true, showDragHandle: true,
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
                  leading: CircleAvatar(backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha: .16), child: Text(release['release_number'].toString(), style: TextStyle(color: Theme.of(context).colorScheme.primary))),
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
    final details = <(String, String)>[
      ('Legal / Stage Name', 'legal_name'),
      ('Phone Number', 'phone'),
      ('Email', 'email'),
      ('Address', 'address'),
      ('City', 'city'),
      ('Country', 'country'),
      ('Spotify Profile', 'spotify_profile'),
      ('YouTube Channel', 'youtube_channel'),
      ('Apple Music Profile', 'apple_music_profile'),
      ('Social Media Links', 'social_media_links'),
      ('Notes / Biography', 'notes'),
    ].where((field) => (artist[field.$2]?.toString().trim() ?? '').isNotEmpty)
      .toList(growable: false);
    final photoPath = artist['photo_path']?.toString();
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true, isScrollControlled: true, showDragHandle: true,
      builder: (sheet) => SafeArea(child: SizedBox(
        height: MediaQuery.sizeOf(sheet).height * .82,
        child: Column(children: [
          ListTile(
            leading: CircleAvatar(
              radius: 26,
              backgroundImage: photoPath == null || photoPath.isEmpty ? null : FileImage(File(photoPath)),
              child: photoPath == null || photoPath.isEmpty ? const Icon(Icons.person_outline) : null,
            ),
            title: Text(artist['display_name'].toString(), style: Theme.of(sheet).textTheme.titleLarge),
            trailing: IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () {
              Navigator.pop(sheet);
              _editNamedRecord('Artist', artist);
            }),
          ),
          const Divider(height: 1),
          Expanded(child: ListView(children: [
            if (details.isEmpty)
              const Padding(padding: EdgeInsets.all(18), child: Text('No additional artist details'))
            else ...[
              const Padding(padding: EdgeInsets.fromLTRB(16, 14, 16, 4),
                child: Text('Artist Details', style: TextStyle(fontWeight: FontWeight.w700))),
              ...details.map((field) => ListTile(
                dense: true, title: Text(field.$1),
                subtitle: Text(artist[field.$2].toString()),
              )),
            ],
          ])),
        ]),
      )),
    );
  }

  Future<void> _showLabel(Map<String,Object?> label) async {
    final releases = await _service.releasesForLabel(label['id'].toString());
    if (!mounted) return;
    _showNamedRecord('Label', label, linkedReleases: releases);
  }

  Future<void> _showNamedRecord(
    String kind,
    Map<String, Object?> row, {
    List<Map<String, Object?>> linkedReleases = const [],
  }) async {
    final fields = switch (kind) {
      'Label' => <(String, String)>[
        ('Company', 'company_name'),
        ('Contact Person', 'contact_person'),
        ('Email', 'email'),
        ('Phone', 'phone'),
        ('Website', 'website'),
        ('Notes', 'notes'),
      ],
      'Company' => <(String, String)>[
        ('Contact Person', 'contact_person'),
        ('Email', 'email'),
        ('Phone', 'phone'),
        ('Website', 'website'),
        ('Address', 'address'),        ('Country', 'country'),
        ('Notes', 'notes'),
      ],
      'Publisher' => <(String, String)>[
        ('Contact Person', 'contact_person'),
        ('Email', 'email'),
        ('Phone', 'phone'),
        ('Website', 'website'),
        ('Address', 'address'),
        ('Country', 'country'),
        ('Notes', 'notes'),
      ],
      'Distributor' => <(String, String)>[
        ('Contact Person', 'contact_person'),
        ('Email', 'email'),
        ('Phone', 'phone'),
        ('Website', 'website'),
        ('Distribution Portal', 'portal_url'),
        ('Address', 'address'),
        ('Country', 'country'),
        ('Notes', 'notes'),
      ],
      _ => <(String, String)>[],
    };
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(sheet).height * .72,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              Text(
                row['name']?.toString() ?? kind,
                style: Theme.of(sheet).textTheme.titleLarge,
              ),
              const SizedBox(height: 14),
              ...fields.where((field) =>
                (row[field.$2]?.toString().trim() ?? '').isNotEmpty
              ).map((field) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(field.$1,
                      style: Theme.of(sheet).textTheme.labelMedium?.copyWith(
                        color: Theme.of(sheet).colorScheme.onSurfaceVariant,
                      )),
                    const SizedBox(height: 3),
                    SelectableText(row[field.$2].toString(),
                      style: Theme.of(sheet).textTheme.bodyLarge),
                  ],
                ),
              )),
              if (linkedReleases.isNotEmpty) ...[
                const Divider(height: 24),
                Text('Linked Releases',
                  style: Theme.of(sheet).textTheme.titleMedium),
                ...linkedReleases.map((release) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    child: Text(release['release_number'].toString()),
                  ),
                  title: Text(release['title'].toString()),
                  subtitle: Text(
                    '${release['release_type']} • ${release['track_count']} tracks',
                  ),
                  onTap: () {
                    Navigator.pop(sheet);
                    _showRelease(release);
                  },
                )),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _addTrackFromTracksScreen() async {
    if (_releases.isEmpty) {
      _showMessage('Add a Release before adding a Track.');
      return;
    }
    final releaseId = await _chooseOne('Select Release', _releases, 'id', 'title');
    if (releaseId == null || releaseId.isEmpty || !mounted) return;
    final matching = _releases.where((row) => row['id']?.toString() == releaseId);
    if (matching.isEmpty) return;
    await _openTrackForm(matching.first);
  }

  Future<void> _openTrackForm(Map<String, Object?> release) async {
    final titleController = TextEditingController();
    final isrcController = TextEditingController();
    final notesController = TextEditingController();
    String? mediaFileId;
    String? composerArtistId;
    String? lyricistArtistId;
    String? featureArtistId;
    String? compilationArtistId;
    var artistSource = 'release';
    var aiGenerated = false;
    var saving = false;
    final formKey = GlobalKey<FormState>();

    await AppFormSheet.show<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Colors.transparent,
      maxHeightFactor: .98,
      manageKeyboardInsets: true,
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, setSheetState) => Column(
          children: [
            AppFormSheetHeader(
              title: 'Add Track',
              onClose: () => Navigator.pop(sheet),
              padding: const EdgeInsets.fromLTRB(20, 0, 8, 0),
              titleStyle: Theme.of(sheet).textTheme.titleLarge,
            ),
            const Divider(height: 1),
            Expanded(
              child: Form(
                key: formKey,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                  children: [
                    InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Release',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      child: Text(release['title']?.toString() ?? 'Release'),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: titleController,
                      autofocus: true,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Track title',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) => (value?.trim().isEmpty ?? true)
                          ? 'Track title is required.'
                          : null,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: isrcController,
                      textCapitalization: TextCapitalization.characters,
                      decoration: InputDecoration(
                        labelText: 'ISRC',
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          tooltip: 'Generate ISRC',
                          icon: const Icon(Icons.auto_awesome),
                          onPressed: () async {
                            try {
                              final code = await _service.nextReleaseTrackIsrc();
                              if (sheet.mounted) {
                                setSheetState(() => isrcController.text = code);
                              }
                            } catch (error) {
                              if (sheet.mounted) {
                                _showMessage('Could not generate ISRC: $error');
                              }
                            }
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String?>(
                      initialValue: mediaFileId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Audio File',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('No audio linked'),
                        ),
                        ..._audioFiles.map((file) => DropdownMenuItem<String?>(
                          value: file['id']?.toString(),
                          child: Text(
                            file['original_name']?.toString() ?? 'Audio file',
                            overflow: TextOverflow.ellipsis,
                          ),
                        )),
                      ],
                      onChanged: (value) => setSheetState(() => mediaFileId = value),
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('AI Content'),
                      value: aiGenerated,
                      onChanged: (value) => setSheetState(() => aiGenerated = value),
                    ),
                    if (release['release_type']?.toString() == 'compilation') ...[
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        initialValue: artistSource,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Track Artist',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(value: 'release', child: Text('Release Artist')),
                          DropdownMenuItem(value: 'other', child: Text('Other Artist')),
                        ],
                        onChanged: (value) => setSheetState(() {
                          artistSource = value ?? 'release';
                          if (artistSource == 'release') compilationArtistId = null;
                        }),
                      ),
                      if (artistSource == 'other') ...[
                        const SizedBox(height: 10),
                        DropdownButtonFormField<String?>(
                          initialValue: compilationArtistId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Other Artist',
                            border: OutlineInputBorder(),
                          ),
                          items: [
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text('Select artist'),
                            ),
                            ..._artists.map((artist) => DropdownMenuItem<String?>(
                              value: artist['id']?.toString(),
                              child: Text(artist['display_name']?.toString() ?? ''),
                            )),
                          ],
                          onChanged: (value) => setSheetState(() => compilationArtistId = value),
                        ),
                      ],
                    ],
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String?>(
                      initialValue: composerArtistId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Composer',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<String?>(value: null, child: Text('Not selected')),
                        ..._artists.map((artist) => DropdownMenuItem<String?>(
                          value: artist['id']?.toString(),
                          child: Text(artist['display_name']?.toString() ?? ''),
                        )),
                      ],
                      onChanged: (value) => setSheetState(() => composerArtistId = value),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String?>(
                      initialValue: lyricistArtistId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Lyricist',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<String?>(value: null, child: Text('Not selected')),
                        ..._artists.map((artist) => DropdownMenuItem<String?>(
                          value: artist['id']?.toString(),
                          child: Text(artist['display_name']?.toString() ?? ''),
                        )),
                      ],
                      onChanged: (value) => setSheetState(() => lyricistArtistId = value),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String?>(
                      initialValue: featureArtistId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Feature Artist',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<String?>(value: null, child: Text('Not selected')),
                        ..._artists.map((artist) => DropdownMenuItem<String?>(
                          value: artist['id']?.toString(),
                          child: Text(artist['display_name']?.toString() ?? ''),
                        )),
                      ],
                      onChanged: (value) => setSheetState(() => featureArtistId = value),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: notesController,
                      minLines: 2,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        labelText: 'Notes',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: saving ? null : () async {
                    if (!formKey.currentState!.validate()) return;
                    setSheetState(() => saving = true);
                    try {
                      await _service.createReleaseTrack(
                        title: titleController.text.trim(),
                        releaseId: release['id'].toString(),
                        isrc: isrcController.text.trim(),
                        mediaFileId: mediaFileId,
                        aiGenerated: aiGenerated,
                        artistSource: artistSource,
                        artistId: compilationArtistId,
                        composerArtistId: composerArtistId,
                        lyricistArtistId: lyricistArtistId,
                        featureArtistId: featureArtistId,
                        notes: notesController.text.trim(),
                      );
                      if (sheet.mounted) Navigator.pop(sheet);
                      await _refreshRecords();
                      if (mounted) _showMessage('Track added successfully.');
                    } catch (error) {
                      if (sheet.mounted) {
                        setSheetState(() => saving = false);
                        _showMessage('Could not add Track: $error');
                      }
                    }
                  },
                  icon: saving
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.save_outlined),
                  label: Text(saving ? 'Saving…' : 'Save Track'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    titleController.dispose();
    isrcController.dispose();
    notesController.dispose();
  }

  Future<void> _editRelease(Map<String,Object?> row) => _openForm('Release',existing:row);
  Future<void> _editNamedRecord(String kind,Map<String,Object?> row) => _openForm(kind,existing:row);

  Future<void> _showComposition(Map<String, Object?> composition) async {
    final credits = await _compositionService.creditsForComposition(
      composition['id'].toString(),
    );
    if (!mounted) return;

    final details = <(String, String)>[
      ('Composition Type', composition['composition_type']?.toString() ?? ''),
      ('ISWC', composition['iswc']?.toString() ?? ''),
      ('Publisher', composition['publisher_name']?.toString() ?? ''),
      ('Original Work Title', composition['original_work_title']?.toString() ?? ''),
      ('Original Composer', composition['original_composer']?.toString() ?? ''),
      ('Adaptation Details', composition['adaptation_details']?.toString() ?? ''),
      ('Arrangement Details', composition['arrangement_details']?.toString() ?? ''),
      ('Notes', composition['notes']?.toString() ?? ''),
    ];

    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.of(sheetContext).size.height * .78,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            Text(
              composition['title']?.toString() ?? 'Composition',
              style: Theme.of(sheetContext).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            ...details.where((field) => field.$2.trim().isNotEmpty).map((field) =>
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      field.$1,
                      style: Theme.of(sheetContext).textTheme.labelMedium?.copyWith(
                        color: Theme.of(sheetContext).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 3),
                    SelectableText(
                      field.$2,
                      style: Theme.of(sheetContext).textTheme.bodyLarge,
                    ),
                  ],
                ),
              ),
            ),
            if (credits.isNotEmpty) ...[
              const Divider(height: 24),
              Text('Credits', style: Theme.of(sheetContext).textTheme.titleMedium),
              const SizedBox(height: 8),
              ...credits.map((credit) => ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: const Icon(Icons.person_outline),
                title: Text(credit['display_name']?.toString() ?? 'Artist'),
                subtitle: Text(credit['credit_role']?.toString() ?? 'Credit'),
              )),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _showRelease(Map<String, Object?> release) async {
    final id = release['id'].toString();
    final releaseType = release['release_type']?.toString() ?? '';
    final displayReleaseType = releaseType.isEmpty
        ? releaseType
        : '${releaseType[0].toUpperCase()}${releaseType.substring(1)}';
    final tracks = await _service.releaseTracks(id);
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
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
              const SizedBox(height: 6),
              Text('$displayReleaseType • Release No. ${release['release_number']}'),
              if ((release['upc']?.toString() ?? '').isNotEmpty) Text('UPC/EAN: ${release['upc']}'),
              Text('Label: ${release['label_name'] ?? '—'}'),
              Text('Company: ${release['company_name'] ?? '—'}'),
              Text('Distributor: ${release['distributor_name'] ?? '—'}'),
              const SizedBox(height: 12),
              Text('Tracks', style: Theme.of(sheetContext).textTheme.titleMedium),
              ...tracks.map((track) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.music_note_outlined),
                    title: Text(track['title'].toString()),
                    subtitle: Text('ISRC: ${track['isrc'] ?? 'Not assigned'}'),
                  ),
                ]),
              )),
              const SizedBox(height: 8),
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

  Future<void> _recordRoyaltyPayment(Map<String, Object?> record) async {
    final amountController = TextEditingController();
    final dateController = TextEditingController(text: DateTime.now().toIso8601String().split('T').first);
    final formKey = GlobalKey<FormState>();
    bool showValidationErrors = false;
    final remainingAmount = (record['remaining_amount'] as num?)?.toDouble() ?? 0;
    final currency = record['currency_code']?.toString().toUpperCase() ?? '';
    final wallets = _wallets.where((wallet) =>
      (wallet['currency'] ?? 'PKR').toString().toUpperCase() == currency).toList();
    int? walletId = wallets.isEmpty ? null : (wallets.first['id'] as num).toInt();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Record Royalty Payout'),
          content: Form(
            key: formKey,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('Remaining: ${remainingAmount.toStringAsFixed(2)} $currency'),
              const SizedBox(height: 12),
              TextFormField(
                controller: amountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: showValidationErrors && amountController.text.trim().isEmpty ? 'Required' :
                      showValidationErrors && (double.tryParse(amountController.text.trim()) == null ||
                        (double.tryParse(amountController.text.trim()) ?? 0) <= 0 ||
                        (double.tryParse(amountController.text.trim()) ?? 0) > remainingAmount)
                        ? 'Invalid amount' : 'Payment amount',
                  labelStyle: showValidationErrors && (amountController.text.trim().isEmpty ||
                    double.tryParse(amountController.text.trim()) == null ||
                    (double.tryParse(amountController.text.trim()) ?? 0) <= 0 ||
                    (double.tryParse(amountController.text.trim()) ?? 0) > remainingAmount)
                    ? TextStyle(color: Theme.of(context).colorScheme.error) : null,
                  floatingLabelStyle: showValidationErrors && (amountController.text.trim().isEmpty ||
                    double.tryParse(amountController.text.trim()) == null ||
                    (double.tryParse(amountController.text.trim()) ?? 0) <= 0 ||
                    (double.tryParse(amountController.text.trim()) ?? 0) > remainingAmount)
                    ? TextStyle(color: Theme.of(context).colorScheme.error) : null,
                  border: OutlineInputBorder(borderSide: BorderSide(color:
                    showValidationErrors && (amountController.text.trim().isEmpty ||
                      double.tryParse(amountController.text.trim()) == null ||
                      (double.tryParse(amountController.text.trim()) ?? 0) <= 0 ||
                      (double.tryParse(amountController.text.trim()) ?? 0) > remainingAmount)
                      ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.outline)),
                  enabledBorder: OutlineInputBorder(borderSide: BorderSide(color:
                    showValidationErrors && (amountController.text.trim().isEmpty ||
                      double.tryParse(amountController.text.trim()) == null ||
                      (double.tryParse(amountController.text.trim()) ?? 0) <= 0 ||
                      (double.tryParse(amountController.text.trim()) ?? 0) > remainingAmount)
                      ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.outline)),
                  focusedBorder: OutlineInputBorder(borderSide: BorderSide(color:
                    showValidationErrors && (amountController.text.trim().isEmpty ||
                      double.tryParse(amountController.text.trim()) == null ||
                      (double.tryParse(amountController.text.trim()) ?? 0) <= 0 ||
                      (double.tryParse(amountController.text.trim()) ?? 0) > remainingAmount)
                      ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.primary)),
                  errorStyle: const TextStyle(height: 0, fontSize: 0),
                  constraints: const BoxConstraints.tightFor(height: 52),
                ),
                onChanged: (_) { if (showValidationErrors) setDialogState(() {}); },
                validator: (value) {
                  final amount = double.tryParse(value?.trim() ?? '');
                  if (amount == null || !amount.isFinite || amount <= 0) return 'Enter a valid payment amount.';
                  if (amount > remainingAmount) return 'Payment exceeds remaining amount.';
                  return null;
                },
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: dateController,
                decoration: InputDecoration(
                  labelText: showValidationErrors && dateController.text.trim().isEmpty ? 'Required' :
                      showValidationErrors && DateTime.tryParse(dateController.text.trim()) == null ? 'Invalid date' :
                      'Payment date (YYYY-MM-DD)',
                  labelStyle: showValidationErrors && (dateController.text.trim().isEmpty ||
                    DateTime.tryParse(dateController.text.trim()) == null)
                    ? TextStyle(color: Theme.of(context).colorScheme.error) : null,
                  floatingLabelStyle: showValidationErrors && (dateController.text.trim().isEmpty ||
                    DateTime.tryParse(dateController.text.trim()) == null)
                    ? TextStyle(color: Theme.of(context).colorScheme.error) : null,
                  border: OutlineInputBorder(borderSide: BorderSide(color:
                    showValidationErrors && (dateController.text.trim().isEmpty ||
                      DateTime.tryParse(dateController.text.trim()) == null)
                      ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.outline)),
                  enabledBorder: OutlineInputBorder(borderSide: BorderSide(color:
                    showValidationErrors && (dateController.text.trim().isEmpty ||
                      DateTime.tryParse(dateController.text.trim()) == null)
                      ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.outline)),
                  focusedBorder: OutlineInputBorder(borderSide: BorderSide(color:
                    showValidationErrors && (dateController.text.trim().isEmpty ||
                      DateTime.tryParse(dateController.text.trim()) == null)
                      ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.primary)),
                  errorStyle: const TextStyle(height: 0, fontSize: 0),
                  constraints: const BoxConstraints.tightFor(height: 52),
                ),
                onChanged: (_) { if (showValidationErrors) setDialogState(() {}); },
                validator: (value) => DateTime.tryParse(value?.trim() ?? '') == null
                    ? 'Enter a valid payment date.' : null,
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                value: walletId, isExpanded: true,
                decoration: InputDecoration(
                  labelText: showValidationErrors && walletId == null ? 'Required' : 'Payment wallet',
                  labelStyle: showValidationErrors && walletId == null
                    ? TextStyle(color: Theme.of(context).colorScheme.error) : null,
                  floatingLabelStyle: showValidationErrors && walletId == null
                    ? TextStyle(color: Theme.of(context).colorScheme.error) : null,
                  border: OutlineInputBorder(borderSide: BorderSide(color:
                    showValidationErrors && walletId == null
                      ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.outline)),
                  enabledBorder: OutlineInputBorder(borderSide: BorderSide(color:
                    showValidationErrors && walletId == null
                      ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.outline)),
                  focusedBorder: OutlineInputBorder(borderSide: BorderSide(color:
                    showValidationErrors && walletId == null
                      ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.primary)),
                  errorStyle: const TextStyle(height: 0, fontSize: 0),
                  constraints: const BoxConstraints.tightFor(height: 52),
                ),
                items: wallets.map((wallet) => DropdownMenuItem<int>(
                  value: (wallet['id'] as num).toInt(),
                  child: Text(wallet['name']?.toString() ?? 'Wallet'),
                )).toList(),
                onChanged: (value) => setDialogState(() => walletId = value),
                validator: (value) => value == null ? 'Select a payment wallet.' : null,
              ),
              if (wallets.isEmpty)
                const Padding(padding: EdgeInsets.only(top: 8),
                  child: Text('No wallet with matching currency is available.')),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                setDialogState(() => showValidationErrors = true);
                if (!formKey.currentState!.validate()) return;
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Save payout'),            ),
          ],
        ),
      ),
    );
    if (result == true) {
      try {
        await _royaltyService.addPayment(
          payableId: record['id'].toString(),
          amount: double.parse(amountController.text.trim()),
          paymentDate: dateController.text.trim(),
          walletId: walletId!,
        );
        await _loadRecords();
        if (mounted) {
          Navigator.of(context).pop();
          _showMessage('Royalty payout recorded successfully.');
        }
      } catch (error) {
        if (mounted) _showMessage('Could not record payout: $error');
      }
    }
    amountController.dispose();
    dateController.dispose();
  }

  Future<void> _openReports({bool replaceSectionStack = false}) async {
    final paymentHistory = <String, List<Map<String, Object?>>>{};
    for (final record in _royalties.where((row) => row['record_type'] == 'payable')) {
      final id = record['id'].toString();
      paymentHistory[id] = await _royaltyService.payments(id);
    }
    if (!mounted) return;
    final route = MaterialPageRoute<void>(
      settings: const RouteSettings(name: 'catalogue:Royalty Reports'),
      builder: (_) => RoyaltyReport(
        records: _royalties,
        paymentsByPayable: paymentHistory,
        onAddPayment: _recordRoyaltyPayment,
      ),
    );
    final navigator = _sectionNavigatorKey.currentState;
    if (navigator == null) return;
    if (replaceSectionStack) {
      await navigator.pushAndRemoveUntil<void>(route, (existing) => false);
      return;
    }
    await navigator.push(route);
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
                    style: FilledButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.primary,
                      foregroundColor: Colors.white,
                    ),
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
        Icon(Icons.search_off, size: 42, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 12),
        Text('No matching records', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        Text('Try a different search or filter.', textAlign: TextAlign.center,
          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ],
    )),
  );

  List<String> _tabFilterOptions(String tab) => switch (tab) {
    'Releases' => ['All', 'Single', 'EP', 'Album', 'Compilation'],
    'Royalties' => ['All', 'Received', 'Payable'],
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
              prefixIcon: Icon(Icons.search, color: Theme.of(context).colorScheme.primary),
              suffixIcon: query.isEmpty ? null : IconButton(
                tooltip: 'Clear search',
                onPressed: () {
                  _searchController.clear();
                  _setState(() => _tabSearchQueries.remove(tab));
                },
                icon: const Icon(Icons.clear),
              ),
              border: const OutlineInputBorder(),
            ),
            onChanged: (value) => _setState(() => _tabSearchQueries[tab] = value),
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
                    onSelected: (_) => _setState(() => _tabFilterModes[tab] = option),
                  ),
                )).toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _namedEntityListTile({
    required Map<String, Object?> row,
    required String kind,
    required String title,
    required String subtitle,
    required IconData icon,
    required VoidCallback onTap,
    VoidCallback? onEdit,
    VoidCallback? onDelete,
  }) {
    final selected = _selectedRecords[kind]?.contains(row['id'].toString()) ?? false;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        dense: true,
        visualDensity: const VisualDensity(vertical: -1),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        leading: CircleAvatar(
          radius: 20,
          backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha: .16),
          child: Icon(icon, color: Theme.of(context).colorScheme.primary),
        ),
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
        onTap: _selectionMode ? () => _toggleRecordSelection(kind, row) : onTap,
        onLongPress: () {
          if (!_selectionMode) {
            _setState(() {
              _selectionMode = true;
              _selectedRecords.clear();
            });
          }
          _toggleRecordSelection(kind, row);
        },
        trailing: _selectionMode
            ? Checkbox(
                visualDensity: VisualDensity.compact,
                value: selected,
                onChanged: (_) => _toggleRecordSelection(kind, row),
              )
            : PopupMenuButton<String>(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 42, minHeight: 36),
                iconSize: 20,
                tooltip: 'Record actions',
                onSelected: (action) {
                  if (action == 'edit') {
                    if (onEdit != null) { onEdit(); } else { _editNamedRecord(kind, row); }
                  } else if (action == 'delete') {
                    if (onDelete != null) { onDelete(); } else { _deleteCatalogueRecord(kind, row); }
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
      ),
    );
  }

  Widget _artistListTile(Map<String, Object?> artist) {
    final selected = _selectedRecords['Artist']?.contains(artist['id'].toString()) ?? false;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        dense: true,
        visualDensity: const VisualDensity(vertical: -1),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        leading: CircleAvatar(radius: 20, backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha: .16), child: Icon(Icons.person_outline, color: Theme.of(context).colorScheme.primary)),
        title: Text(artist['display_name'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          (artist['legal_name']?.toString() ?? '').isEmpty
              ? 'Artist'
              : 'Legal name: ${artist['legal_name']}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: _selectionMode
            ? () => _toggleRecordSelection('Artist', artist)
            : () => _showArtist(artist),
        onLongPress: () {
          if (!_selectionMode) {
            _setState(() {
              _selectionMode = true;
              _selectedRecords.clear();
            });
          }
          _toggleRecordSelection('Artist', artist);
        },
        trailing: _selectionMode
            ? Checkbox(
                visualDensity: VisualDensity.compact,
                value: selected,
                onChanged: (_) => _toggleRecordSelection('Artist', artist),
              )
            : PopupMenuButton<String>(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 42, minHeight: 36),
                iconSize: 20,
                tooltip: 'Record actions',
                onSelected: (action) {
                  if (action == 'edit') {
                    _editNamedRecord('Artist', artist);
                  } else if (action == 'delete') {
                    _deleteCatalogueRecord('Artist', artist);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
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
    bool listLayout = false,
  }) {
    final controls = _openTabSearches.contains(tabName)
        ? _tabSearchControls(tabName)
        : null;
    if (rows.isEmpty) {
      final searching = (_tabSearchQueries[tabName] ?? '').trim().isNotEmpty ||
          _filterModeFor(tabName) != 'All';
      if (searching) {
        final scheme = Theme.of(context).colorScheme;
        return Column(
          children: [
            if (controls != null) controls,
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.search_off_rounded, size: 48, color: Theme.of(context).colorScheme.primary),
                      const SizedBox(height: 12),                      Text('No matching records',
                        style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 6),
                      Text('Try another search or filter.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: scheme.onSurfaceVariant)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      }

      final addKind = switch (tabName) {
        'Artists' => 'Artist',
        'Contributors' => 'Contributor',
        'Contributors' => 'Contributor',
        'Labels' => 'Label',
        'Companies' => 'Company',
        'Publishers' => 'Publisher',
        'Distributors' => 'Distributor',
        'Stores / Platforms' => 'Platform',
        'Releases' => 'Release',
        'Compositions' => 'Composition',
        'Royalties' => 'Royalty',
        _ => tabName,
      };
      return Column(
        children: [
          if (controls != null) controls,
          Expanded(
            child: _empty(
              emptyTitle,
              emptyText,
              icon,
              addLabel: 'Add $addKind',
              onAdd: () => _openEmptyEntry(addKind),
            ),
          ),
        ],
      );
    }

    return Column(
      children: [
        if (controls != null) controls,
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadRecords,
            child: listLayout
                ? ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
                    itemCount: rows.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (context, index) => itemBuilder(rows[index]),
                  )
                : GridView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 20),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      childAspectRatio: 1.18,
                    ),
                    itemCount: rows.length,
                    itemBuilder: (context, index) => itemBuilder(rows[index]),
                  ),
          ),
        ),
      ],
    );
  }

  Future<void> _editRoyalty(Map<String, Object?> row) =>
      _openForm('Royalty', existing: row);

  Future<void> _deleteCatalogueRecord(String kind, Map<String, Object?> row) async {
    final name = (row['display_name'] ?? row['title'] ?? row['name'] ?? row['distributor'] ?? row['publisher'] ?? row['rights_holder_name'] ?? row['payee_name'] ?? kind).toString();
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
      if (kind == 'Composition') {
        await _compositionService.deleteComposition(row['id'].toString());
      } else if (kind == 'Royalty') {
        await _royaltyService.deleteRecord(row);
      } else if (kind == 'Platform') {
        await _service.deletePlatform(row['id'].toString());
      } else {
        await _service.deleteCatalogueRecord(kind, row['id'].toString());
      }
      await _loadRecords();
      if (mounted) _showMessage('$kind deleted successfully.');
    } catch (error) {
      if (mounted) _showMessage('Could not delete $kind. It may be linked to other catalogue records. $error');
    }
  }

  void _toggleRecordSelection(String kind, Map<String, Object?> row) {
    final id = row['id'].toString();
    _setState(() {
      final ids = _selectedRecords.putIfAbsent(kind, () => <String>{});
      if (!ids.add(id)) ids.remove(id);
      if (ids.isEmpty) _selectedRecords.remove(kind);
    });
  }

  Widget _recordCard({required Map<String, Object?> row, required String kind, required Widget leading, required String title, String? subtitle, required VoidCallback onTap}) {
    final selected = _selectedRecords[kind]?.contains(row['id'].toString()) ?? false;
    return Card(margin: EdgeInsets.zero, clipBehavior: Clip.antiAlias, child: InkWell(
      onTap: _selectionMode ? () => _toggleRecordSelection(kind, row) : onTap,
      onLongPress: () { if (!_selectionMode) _setState(() { _selectionMode = true; _selectedRecords.clear(); }); _toggleRecordSelection(kind, row); },
      child: Padding(padding: const EdgeInsets.all(10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [SizedBox(width: 34, height: 34, child: FittedBox(child: leading)), const Spacer(),
          if (_selectionMode) Checkbox(visualDensity: VisualDensity.compact, value: selected, onChanged: (_) => _toggleRecordSelection(kind, row))
          else PopupMenuButton<String>(padding: EdgeInsets.zero, constraints: const BoxConstraints(minWidth: 42, minHeight: 36), iconSize: 20, tooltip: 'Record actions',
            onSelected: (action) { if (action == 'edit') { switch (kind) {
              case 'Artist': _editNamedRecord('Artist', row); break; case 'Label': _editNamedRecord('Label', row); break;
              case 'Company': _editNamedRecord('Company', row); break; case 'Publisher': _editNamedRecord('Publisher', row); break; case 'Distributor': _editNamedRecord('Distributor', row); break;
              case 'Release': _editRelease(row); break; case 'Royalty': _editRoyalty(row); break;
              case 'Composition': _openForm('Composition', existing: row); break;
            }} else if (action == 'delete') { _deleteCatalogueRecord(kind, row); } },
            itemBuilder: (_) => const [PopupMenuItem(value: 'edit', child: Text('Edit')), PopupMenuItem(value: 'delete', child: Text('Delete'))],
          ),
        ]), const SizedBox(height: 8),
        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        if (subtitle != null && subtitle.isNotEmpty) ...[const SizedBox(height: 3), Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant))],
      ]))),
    );
  }

  Future<void> _saveEntry(
    String kind, Map<String, Object?> data, {Map<String, Object?>? existing}
  ) async {
    final name = data['name'] as String? ?? '';
    final rawNotes = (data['notes'] as String? ?? '').trim();
    final notes = rawNotes.isEmpty ? null : rawNotes;
    final editing = existing != null;
    if (kind == 'Artist') {
      final selectedPhoto = data['artistPhotoPath']?.toString();
      final oldPhoto = existing?['photo_path']?.toString();
      String? photoPath = oldPhoto;
      if (data['clearArtistPhoto'] == true) {
        photoPath = null;
      } else if (selectedPhoto != null && selectedPhoto.isNotEmpty && selectedPhoto != oldPhoto) {
        final directory = await MySpaceService.instance.filesDirectory;
        final photoDirectory = Directory(p.join(directory.path, 'artist_profiles'));
        await photoDirectory.create(recursive: true);
        final extension = p.extension(selectedPhoto).toLowerCase();
        final target = p.join(photoDirectory.path,
          'artist_${DateTime.now().microsecondsSinceEpoch}${extension.isEmpty ? '.jpg' : extension}');
        photoPath = (await File(selectedPhoto).copy(target)).path;
      }
      final legal = (data['legal'] as String? ?? '').trim();
      final phone = (data['phone'] as String? ?? '').trim();
      final email = (data['email'] as String? ?? '').trim();
      final address = (data['address'] as String? ?? '').trim();
      final city = (data['city'] as String? ?? '').trim();
      final country = (data['country'] as String? ?? '').trim();
      final spotify = (data['spotifyProfile'] as String? ?? '').trim();
      final youtube = (data['youtubeChannel'] as String? ?? '').trim();
      final appleMusic = (data['appleMusicProfile'] as String? ?? '').trim();
      final socialLinks = (data['socialMediaLinks'] as String? ?? '').trim();
      final optional = (String value) => value.isEmpty ? null : value;
      if (editing) {
        await _service.updateArtist(existing['id'].toString(), name,
          legalName: optional(legal), photoPath: photoPath, phone: optional(phone),
          email: optional(email), address: optional(address), city: optional(city),
          country: optional(country), spotifyProfile: optional(spotify),
          youtubeChannel: optional(youtube), appleMusicProfile: optional(appleMusic),
          socialMediaLinks: optional(socialLinks), notes: notes);
      } else {
        await _service.createArtist(name,
          legalName: optional(legal), photoPath: photoPath, phone: optional(phone),
          email: optional(email), address: optional(address), city: optional(city),
          country: optional(country), spotifyProfile: optional(spotify),
          youtubeChannel: optional(youtube), appleMusicProfile: optional(appleMusic),
          socialMediaLinks: optional(socialLinks), notes: notes);
      }
      if (data['clearArtistPhoto'] == true && oldPhoto != null && oldPhoto.isNotEmpty) {
        final photoDirectory = p.join((await MySpaceService.instance.filesDirectory).path, 'artist_profiles');
        if (p.isWithin(photoDirectory, oldPhoto)) {
          final oldFile = File(oldPhoto);
          if (await oldFile.exists()) await oldFile.delete();
        }
      }
    } else if (kind == 'Platform') {
      await _service.savePlatform(
        id: editing ? existing['id'].toString() : null,
        name: name,
        type: data['platformType']?.toString() ?? 'streaming',
        website: (data['website'] as String? ?? '').trim(),
        active: data['platformActive'] == true,
        territoryIds: (data['platformTerritoryIds'] as List?)
            ?.map((value) => value.toString()).toList() ?? const [],
      );
    } else if (kind == 'Label') {
      final companyId = data['labelCompanyId']?.toString() ?? '';
      final website = (data['website'] as String? ?? '').trim();
      final contactPerson = (data['contactPerson'] as String? ?? '').trim();
      final email = (data['email'] as String? ?? '').trim();
      final phone = (data['phone'] as String? ?? '').trim();
      if (editing) await _service.updateLabel(existing['id'].toString(), name,
        companyId: companyId, website: website.isEmpty ? null : website,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone, notes: notes);
      else await _service.createLabel(name, companyId: companyId,
        website: website.isEmpty ? null : website,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone, notes: notes);
    } else if (kind == 'Publisher') {
      final website = (data['website'] as String? ?? '').trim();
      final contactPerson = (data['contactPerson'] as String? ?? '').trim();
      final email = (data['email'] as String? ?? '').trim();
      final phone = (data['phone'] as String? ?? '').trim();
      final address = (data['address'] as String? ?? '').trim();
      final country = (data['country'] as String? ?? '').trim();
      if (editing) await _service.updatePublisher(existing['id'].toString(), name,
        website: website.isEmpty ? null : website, contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone,
        address: address.isEmpty ? null : address, country: country.isEmpty ? null : country, notes: notes);
      else await _service.createPublisher(name,
        website: website.isEmpty ? null : website, contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone,
        address: address.isEmpty ? null : address, country: country.isEmpty ? null : country, notes: notes);
    } else if (kind == 'Distributor') {
      final website = (data['website'] as String? ?? '').trim();
      final portalUrl = (data['portalUrl'] as String? ?? '').trim();
      final contactPerson = (data['contactPerson'] as String? ?? '').trim();
      final email = (data['email'] as String? ?? '').trim();
      final phone = (data['phone'] as String? ?? '').trim();
      final address = (data['address'] as String? ?? '').trim();
      final country = (data['country'] as String? ?? '').trim();
      if (editing) await _service.updateDistributor(existing['id'].toString(), name,
        website: website.isEmpty ? null : website, portalUrl: portalUrl.isEmpty ? null : portalUrl,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone,
        address: address.isEmpty ? null : address, country: country.isEmpty ? null : country, notes: notes);
      else await _service.createDistributor(name,
        website: website.isEmpty ? null : website, portalUrl: portalUrl.isEmpty ? null : portalUrl,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone,
        address: address.isEmpty ? null : address, country: country.isEmpty ? null : country, notes: notes);
    } else if (kind == 'Company') {
      final website = (data['website'] as String? ?? '').trim();
      final contactPerson = (data['contactPerson'] as String? ?? '').trim();
      final email = (data['email'] as String? ?? '').trim();
      final phone = (data['phone'] as String? ?? '').trim();
      final address = (data['address'] as String? ?? '').trim();
      final country = (data['country'] as String? ?? '').trim();
      if (editing) await _service.updateCompany(existing['id'].toString(), name,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone,
        website: website.isEmpty ? null : website, address: address.isEmpty ? null : address,
        country: country.isEmpty ? null : country, notes: notes);
      else await _service.createCompany(name,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone,
        website: website.isEmpty ? null : website, address: address.isEmpty ? null : address,
        country: country.isEmpty ? null : country, notes: notes);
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
        final target = p.join(artworkDirectory.path, 'release_${DateTime.now().microsecondsSinceEpoch}${extension.isEmpty ? '.jpg' : extension}');
        artworkPath = (await File(selectedArtwork).copy(target)).path;
      }
      final date = data['date'] as String;
      final upc = data['upc'] as String;
      final releaseType = data['releaseType'] as String;
      final labelId = data['labelId'] as String?;
      final companyId = data['companyId'] as String?;
      final distributorId = data['distributorId'] as String?;
      final trackValues = (data['tracks'] as List<Map<String, Object?>>? ?? const <Map<String, Object?>>[])
          .map((track) => Map<String, Object?>.of(track)).toList();
      final platformTerritoryConfig = <String, Map<String, Object?>>{};
      final rawPlatformTerritories = data['releasePlatformTerritories'];
      if (rawPlatformTerritories is Map) {
        for (final entry in rawPlatformTerritories.entries) {
          if (entry.value is Map) {
            platformTerritoryConfig[entry.key.toString()] =
                Map<String, Object?>.from(entry.value as Map);
          }
        }
      }
      if (editing) {
        await _service.updateRelease(id: existing['id'].toString(), title: name,
          releaseType: releaseType, releaseDate: date.isEmpty ? null : date,
          upc: upc.isEmpty ? null : upc, labelId: labelId, companyId: companyId,
          distributorId: distributorId, notes: notes, artworkPath: artworkPath,
          mainArtistId: data['mainArtistId']?.toString(),
          clearArtwork: data['clearArtwork'] == true);
        await _service.replaceReleaseTracks(existing['id'].toString(),
          trackValues);
        await _service.replaceReleasePlatforms(existing['id'].toString(),
          (data['platformIds'] as List?)?.map((value) => value.toString()).toList() ?? const [],
          distribution: platformTerritoryConfig);
      } else {
        final releaseId = await _service.createRelease(title: name, releaseType: releaseType,
          releaseDate: date.isEmpty ? null : date, upc: upc.isEmpty ? null : upc,
          labelId: labelId, companyId: companyId, distributorId: distributorId, notes: notes,
          artworkPath: artworkPath, mainArtistId: data['mainArtistId']?.toString());
        await _service.replaceReleaseTracks(releaseId,
          trackValues);
        await _service.replaceReleasePlatforms(releaseId,
          (data['platformIds'] as List?)?.map((value) => value.toString()).toList() ?? const [],
          distribution: platformTerritoryConfig);
      }
    } else if (kind == 'Composition') {
      final iswc = (data['iswc'] as String? ?? '').trim();
      final publisher = (data['publisher'] as String? ?? '').trim();
      final publisherId = data['publisherId']?.toString();
      final credits = data['credits'] as Map<String, List<String>>? ?? <String, List<String>>{};
      final compositionType = data['compositionType']?.toString() ?? 'original';
      final originalWorkTitle = data['originalWorkTitle']?.toString();
      final originalComposer = data['originalComposer']?.toString();
      final adaptationDetails = data['adaptationDetails']?.toString();
      final arrangementDetails = data['arrangementDetails']?.toString();
      final includedCompositionsJson = data['includedCompositions']?.toString() ?? '[]';
      if (editing) {
        await _compositionService.updateComposition(
          id: existing['id'].toString(), title: name,
          iswc: iswc.isEmpty ? null : iswc,
          publisherName: publisher.isEmpty ? null : publisher,
          publisherId: publisherId,
          notes: notes,
          compositionType: compositionType,
          originalWorkTitle: originalWorkTitle,
          originalComposer: originalComposer,
          adaptationDetails: adaptationDetails,
          arrangementDetails: arrangementDetails,
          includedCompositionsJson: includedCompositionsJson,
          credits: credits,
        );
      } else {
        await _compositionService.createComposition(
          title: name, iswc: iswc.isEmpty ? null : iswc,
          publisherName: publisher.isEmpty ? null : publisher,
          publisherId: publisherId,
          notes: notes,
          compositionType: compositionType,
          originalWorkTitle: originalWorkTitle,
          originalComposer: originalComposer,
          adaptationDetails: adaptationDetails,
          arrangementDetails: arrangementDetails,
          includedCompositionsJson: includedCompositionsJson,
          credits: credits,
        );
      }
    } else if (kind == 'Royalty') {
      final recordType = data['record_type']?.toString() ?? 'received';
      if (recordType == 'received') {
        final args = {
          'sourceName': (data['type']?.toString() == 'publisher' ? data['publisher'] : data['distributor'])?.toString() ?? '',
          'sourceType': data['type']?.toString() ?? 'company',
          'labelName': data['label_name']?.toString(),
          'periodStart': data['period_start']?.toString() ?? '',
          'periodEnd': data['period_end']?.toString() ?? '',
          'receivedDate': data['received_date']?.toString() ?? '',
          'grossAmount': (data['gross_amount'] as num?)?.toDouble() ?? 0,
          'deductions': (data['deductions'] as num?)?.toDouble() ?? 0,
          'currencyCode': data['currency_code']?.toString() ?? '',
          'walletId': (data['wallet_id'] as num?)?.toInt() ?? 0,
          'statementPath': data['statement_path']?.toString(),
          'reference': data['reference']?.toString(),
          'notes': data['notes']?.toString(),
        };
        if (editing) {
          await _royaltyService.updateReceived(
            id: existing['id'].toString(),
            sourceName: args['sourceName'] as String,
            sourceType: args['sourceType'] as String,
            labelName: args['labelName'] as String?,
            periodStart: args['periodStart'] as String,
            periodEnd: args['periodEnd'] as String,
            receivedDate: args['receivedDate'] as String,
            grossAmount: args['grossAmount'] as double,
            deductions: args['deductions'] as double,
            currencyCode: args['currencyCode'] as String,
            walletId: args['walletId'] as int,
            statementPath: args['statementPath'] as String?,
            reference: args['reference'] as String?,
            notes: args['notes'] as String?,
          );
        } else {
          await _royaltyService.createReceived(
            sourceName: args['sourceName'] as String,
            sourceType: args['sourceType'] as String,
            labelName: args['labelName'] as String?,
            periodStart: args['periodStart'] as String,
            periodEnd: args['periodEnd'] as String,
            receivedDate: args['receivedDate'] as String,
            grossAmount: args['grossAmount'] as double,
            deductions: args['deductions'] as double,
            currencyCode: args['currencyCode'] as String,            walletId: args['walletId'] as int,
            statementPath: args['statementPath'] as String?,
            reference: args['reference'] as String?,
            notes: args['notes'] as String?,
          );
        }
      } else {
        final args = {
          'receivedId': data['received_id']?.toString(),
          'rightsHolderId': data['rights_holder_id']?.toString(),
          'rightsHolderName': data['rights_holder_name']?.toString() ?? '',
          'assetType': data['asset_type']?.toString() ?? 'release',
          'assetId': data['asset_id']?.toString() ?? '',
          'assetName': data['asset_name']?.toString() ?? '',
          'sharePercent': (data['share_percent'] as num?)?.toDouble() ?? 0,
          'payableAmount': (data['payable_amount'] as num?)?.toDouble() ?? 0,
          'currencyCode': data['currency_code']?.toString() ?? '',
          'notes': data['notes']?.toString(),
        };
        if (editing) {
          await _royaltyService.updatePayable(
            id: existing['id'].toString(),
            receivedId: args['receivedId'] as String?,
            rightsHolderId: args['rightsHolderId'] as String?,
            rightsHolderName: args['rightsHolderName'] as String,
            assetType: args['assetType'] as String,
            assetId: args['assetId'] as String,
            assetName: args['assetName'] as String,
            sharePercent: args['sharePercent'] as double,
            payableAmount: args['payableAmount'] as double,
            currencyCode: args['currencyCode'] as String,
            notes: args['notes'] as String?,
          );
        } else {
          await _royaltyService.createPayable(
            receivedId: args['receivedId'] as String?,
            rightsHolderId: args['rightsHolderId'] as String?,
            rightsHolderName: args['rightsHolderName'] as String,
            assetType: args['assetType'] as String,
            assetId: args['assetId'] as String,
            assetName: args['assetName'] as String,
            sharePercent: args['sharePercent'] as double,
            payableAmount: args['payableAmount'] as double,
            currencyCode: args['currencyCode'] as String,
            notes: args['notes'] as String?,
          );
        }
      }
    }
    await _refreshRecords();
    if (mounted) _showMessage('$kind ${editing ? 'updated' : 'added'} successfully.');
  }

  Future<List<Map<String, Object?>>> searchCatalogueRecords(String query) async {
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
    _resetSectionStack(_activeTabName);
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

  Future<void> openRoyaltyReports() async => _openReports();

  Future<void> openRightsManagement() async {
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => RightsManagementScreen(
        onOpenSection: (kind) => openRightsSection(kind),
      ),
    ));
  }

  Future<void> _openPlusSheet({int initialIndex = 2}) async {
    final actions = <String, IconData>{
      'Artist': Icons.person_outline,
      'Composition': Icons.library_music_outlined,
      'Release': Icons.album_outlined,
      'Rights': Icons.verified_user_outlined,
      'Royalty': Icons.payments_outlined,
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
            'Artist' => ArtistForm(artists: _artists, labels: _labels, publishers: _publishers,
              companies: _companies, distributors: _distributors, releases: _releases, onSave: save),
            'Release' => ReleaseForm(artists: _artists, labels: _labels, publishers: _publishers,
              companies: _companies, distributors: _distributors, releases: _releases,
              platforms: _platforms,
              audioFiles: _audioFiles, onSave: save),
            'Composition' => CompositionForm(artists: _artists, labels: _labels, publishers: _publishers,
              companies: _companies, distributors: _distributors, releases: _releases, onSave: save),
            'Rights' => const CatalogueRightsForm(),
            'Royalty' => RoyaltyForms(artists: _artists, labels: _labels, publishers: _publishers,
              distributors: _distributors, releases: _releases, releaseTracks: _releaseTracks,
              wallets: _wallets, rightsHolders: _rightsHolders, ownerships: _ownerships,
              receivedRecords: _royalties.where((r) => r['record_type'] == 'received').toList(),
              onSave: save),
            _ => throw StateError('Unsupported catalogue form.'),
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


  static const _catalogueSectionNamesByKey = CatalogSectionScreen._sectionNamesByKey;

  void _openCatalogueSection(String sectionKey) {
    final section = _catalogueSectionNamesByKey[sectionKey];
    if (section == null || !_catalogueTabNames.contains(section)) return;
    _showCatalogueSection(section);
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

    final sections = <({String title, int count, IconData icon, String sectionKey})>[
      (title: 'Artists', count: _artists.length, icon: Icons.person_outline, sectionKey: 'artists'),
      (title: 'Releases', count: _releases.length, icon: Icons.album_outlined, sectionKey: 'releases'),
      (title: 'Compositions', count: _compositions.length, icon: Icons.library_music_outlined, sectionKey: 'compositions'),
      (title: 'Royalties', count: _royalties.length, icon: Icons.payments_outlined, sectionKey: 'royalties'),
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

    Widget metricCard(({String title, int count, IconData icon, String sectionKey}) item) => Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openCatalogueSection(item.sectionKey),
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
            itemCount: sections.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 9,
              mainAxisSpacing: 9,
              mainAxisExtent: 58,
            ),
            itemBuilder: (context, index) => metricCard(sections[index]),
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
                      Text('Your latest catalogue activity will appear here.', textAlign: TextAlign.center,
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: widget.showAppBar ? AppBar(
        title: Text(_activeTabName),
        actions: [
          IconButton(
            tooltip: _searchOpen ? 'Close search' : 'Search $_activeTabName',
            icon: Icon(_searchOpen ? Icons.close_rounded : Icons.search_rounded),
            onPressed: _toggleSearch,
          ),
          ...(_activeTabName == 'Territories'
            ? [
                PopupMenuButton<String>(
                  tooltip: 'Manage territories',
                  icon: const Icon(Icons.add),
                  onSelected: (value) => _openTerritoryEditor(
                    initialType: value,
                  ),
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'region',
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.add_location_alt_outlined),
                        title: Text('Add Region'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'country',
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.flag_outlined),
                        title: Text('Add Country'),
                      ),
                    ),
                  ],
                ),
              ]
            : _activeTabName == 'Artists'
                ? [
                    IconButton(
                      tooltip: 'Add Artist',
                      icon: const Icon(Icons.add),
                      onPressed: () => _openEmptyEntry('Artist'),
                    ),
                  ]
                : _activeTabName == 'Compositions'
                ? [
                    IconButton(
                      tooltip: 'Add Composition',
                      icon: const Icon(Icons.add),
                      onPressed: () => _openEmptyEntry('Composition'),
                    ),
                  ]
                : _activeTabName == 'Releases'
                ? [
                    IconButton(
                      tooltip: 'Add Release',
                      icon: const Icon(Icons.add),
                      onPressed: () => _openEmptyEntry('Release'),
                    ),
                  ]
                : _activeTabName == 'Tracks'
                ? [
                    IconButton(
                      tooltip: 'Add Track',
                      icon: const Icon(Icons.add),
                      onPressed: _addTrackFromTracksScreen,
                    ),
                  ]
                : _activeTabName == 'Contributors'
                ? [
                    IconButton(
                      tooltip: 'Add Contributor',
                      icon: const Icon(Icons.add),
                      onPressed: () => _openContributorProfileEditor(),
                    ),
                  ]
                : _activeTabName == 'Stores / Platforms'
                ? [
                    IconButton(
                      tooltip: 'Distribution Integrations',
                      icon: const Icon(Icons.tune),
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => DistributionManagementScreen(
                          platforms: _platforms,
                          distributors: _distributors,
                        ),
                      )),
                    ),
                    IconButton(
                      tooltip: 'Add Platform',
                      icon: const Icon(Icons.add),
                      onPressed: () => _openEmptyEntry('Platform'),
                    ),
                  ]
                : const {
                    'Companies': 'Company',
                    'Publishers': 'Publisher',
                    'Labels': 'Label',
                    'Distributors': 'Distributor',
                    'Rights Holders': 'Rights Holder',
                    'Ownerships': 'Ownership',
                    'Licenses': 'License',
                    'Claims': 'Claim',
                  }.containsKey(_activeTabName)
                    ? [
                        IconButton(
                          tooltip: 'Add ${const {
                            'Companies': 'Company',
                            'Publishers': 'Publisher',
                            'Labels': 'Label',
                            'Distributors': 'Distributor',
                            'Rights Holders': 'Rights Holder',
                            'Ownerships': 'Ownership',
                            'Licenses': 'License',
                            'Claims': 'Claim',
                          }[_activeTabName]}',
                          icon: const Icon(Icons.add),
                          onPressed: () async {
                            final catalogueKind = const {
                              'Companies': 'Company',
                              'Publishers': 'Publisher',
                              'Labels': 'Label',
                              'Distributors': 'Distributor',
                            }[_activeTabName];
                            if (catalogueKind != null) {
                              await _openEmptyEntry(catalogueKind);
                              return;
                            }
                            final rightsKind = const {
                              'Rights Holders': 'Rights Holder',
                              'Ownerships': 'Ownership',
                              'Licenses': 'License',
                              'Claims': 'Claim',
                            }[_activeTabName];
                            if (rightsKind != null) {
                              await RightsManagementScreen.openSectionEntry(context, rightsKind);
                              await _loadRecords();
                            }
                          },
                        ),
                      ]
                    : null) ?? const <Widget>[],
        ],
      ) : null,
      body: Navigator(
        key: _sectionNavigatorKey,
        observers: [_sectionNavigatorObserver],
        onGenerateInitialRoutes: (navigator, initialRoute) => [
          MaterialPageRoute<void>(
            settings: RouteSettings(name: 'catalogue:${widget.initialSection}'),
            builder: (_) => _sectionPage(widget.initialSection),
          ),
        ],
      ),
      floatingActionButton: _activeTabName == 'Royalties'
          ? FloatingActionButton.extended(
              onPressed: () => _openEmptyEntry('Royalty'),
              icon: const Icon(Icons.add),
              label: const Text('Add Royalty'),
            )
          : null,
    );
  }

  static const List<String> _contributorRoleOptions = CatalogueService.contributorRoleOptions;

  Future<void> _openContributorProfileEditor({Map<String, Object?>? existing}) async {
    final name = TextEditingController(text: existing?['display_name']?.toString() ?? '');
    final legalName = TextEditingController(text: existing?['legal_name']?.toString() ?? '');
    final email = TextEditingController(text: existing?['email']?.toString() ?? '');
    final phone = TextEditingController(text: existing?['phone']?.toString() ?? '');
    final notes = TextEditingController(text: existing?['notes']?.toString() ?? '');
    final formKey = GlobalKey<FormState>();
    final selectedRoles = <String>{
      ...(existing?['contributor_roles']?.toString() ?? '')
          .split(',').map((value) => value.trim()).where(_contributorRoleOptions.contains),
    };
    try {
      await AppFormSheet.show<void>(
        context: context, useRootNavigator: true, isScrollControlled: true,
        useSafeArea: true, showDragHandle: true,
        backgroundColor: Colors.transparent, manageKeyboardInsets: true,
        builder: (sheet) => StatefulBuilder(
          builder: (sheetContext, setSheetState) => Column(children: [
            AppFormSheetHeader(
              title: existing == null ? 'Add Contributor' : 'Edit Contributor',
              onClose: () => Navigator.pop(sheet),
              padding: const EdgeInsets.fromLTRB(20, 0, 8, 0),
              titleStyle: Theme.of(sheet).textTheme.titleLarge,
            ),
            const Divider(height: 1),
            Expanded(child: Form(key: formKey, child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
              children: [
                TextFormField(controller: name, autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Contributor Name', border: OutlineInputBorder()),
                  validator: (value) => value == null || value.trim().isEmpty ? 'Contributor name is required.' : null),
                const SizedBox(height: 12),
                TextFormField(controller: legalName, textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Legal Name', border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextFormField(controller: email, keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextFormField(controller: phone, keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Phone', border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextFormField(controller: notes, minLines: 3, maxLines: 5,
                  decoration: const InputDecoration(labelText: 'Notes / Biography', alignLabelWithHint: true, border: OutlineInputBorder())),
                const SizedBox(height: 18),
                Text('Contributor Roles', style: Theme.of(sheetContext).textTheme.titleSmall),
                const SizedBox(height: 4),
                for (final role in _contributorRoleOptions)
                  CheckboxListTile(
                    dense: true, contentPadding: EdgeInsets.zero,
                    title: Text(role), value: selectedRoles.contains(role),
                    onChanged: (checked) => setSheetState(() {
                      if (checked == true) {
                        selectedRoles.add(role);
                      } else {
                        selectedRoles.remove(role);
                      }
                    }),
                  ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () async {
                    if (!formKey.currentState!.validate()) return;
                    try {
                      await _service.saveContributor(
                        id: existing?['id']?.toString(), displayName: name.text,
                        legalName: legalName.text, email: email.text,
                        phone: phone.text, notes: notes.text,
                      );
                      await _refreshRecords();
                      final contributorId = existing?['id']?.toString() ??
                          _contributors.firstWhere((row) =>
                            row['display_name']?.toString().trim() == name.text.trim()
                          )['id'].toString();
                      await _service.setContributorRoles(contributorId, selectedRoles.toList());
                      await _refreshRecords();
                      if (sheet.mounted) Navigator.pop(sheet);
                      if (mounted) _showMessage(existing == null
                          ? 'Contributor added.' : 'Contributor updated.');
                    } catch (error) {
                      if (mounted) _showMessage('Unable to save contributor: $error');
                    }
                  },
                  icon: const Icon(Icons.save_outlined),
                  label: Text(existing == null ? 'Add Contributor' : 'Save Changes'),
                ),
              ],
            ))),
          ]),
        ),
      );
    } finally {
      name.dispose(); legalName.dispose(); email.dispose(); phone.dispose(); notes.dispose();
    }
  }

  Future<void> _deleteContributor(Map<String, Object?> row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Contributor?'),
        content: Text('Delete ${row['display_name']} and all assigned roles?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed != true) return;
    await _service.deleteContributor(row['id'].toString());
    await _refreshRecords();
  }
  Future<void> _openTerritoryEditor({Map<String, Object?>? existing, String initialType = 'region'}) async {
    final nameController = TextEditingController(text: existing?['name']?.toString() ?? '');
    String type = existing?['territory_type']?.toString() ?? initialType;
    String? parent = existing?['parent_region']?.toString();
    final regions = _territories
        .where((row) => row['territory_type'] == 'region')
        .map((row) => row['name'].toString()).toList();
    if (type == 'country' && parent == null && regions.isNotEmpty) parent = regions.first;
    final formKey = GlobalKey<FormState>();
    try {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: Text(existing == null ? 'Add Territory' : 'Edit Territory'),
            content: SizedBox(
              width: 360,
              child: Form(
                key: formKey,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextFormField(
                    controller: nameController,
                    autofocus: true,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Name'),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Name is required' : null,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: type,
                    decoration: const InputDecoration(labelText: 'Type'),
                    items: const [
                      DropdownMenuItem(value: 'region', child: Text('Region')),
                      DropdownMenuItem(value: 'country', child: Text('Country')),
                    ],
                    onChanged: (value) => setDialogState(() {
                      type = value ?? 'country';
                      if (type == 'region') parent = null;
                      else if (parent == null && regions.isNotEmpty) parent = regions.first;
                    }),
                  ),
                  if (type == 'country') ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: regions.contains(parent) ? parent : null,
                      decoration: const InputDecoration(labelText: 'Region'),
                      items: regions.map((region) => DropdownMenuItem(
                        value: region, child: Text(region),
                      )).toList(),
                      onChanged: (value) => setDialogState(() => parent = value),
                      validator: (value) => value == null ? 'Select a region' : null,
                    ),
                  ],
                ]),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel')),
              FilledButton(
                onPressed: () async {
                  if (!formKey.currentState!.validate()) return;
                  try {
                    await _service.saveTerritory(
                      id: existing?['id']?.toString(),
                      name: nameController.text,
                      type: type,
                      parentRegion: parent,
                    );
                    await _refreshRecords();
                    if (dialogContext.mounted) Navigator.pop(dialogContext);
                  } catch (error) {
                    _showMessage('Unable to save territory: $error');
                  }
                },
                child: const Text('Save'),
              ),
            ],
          ),
        ),
      );
    } finally {
      nameController.dispose();
    }
  }

  Future<void> _deleteTerritory(Map<String, Object?> row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Territory?'),
        content: Text('Delete ${row['name']}? If it is a region, its country entries will also be deleted.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed != true) return;
    await _service.deleteTerritory(row['id'].toString());
    await _refreshRecords();
  }

  Widget _catalogueSectionPageFor(String section) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Catalogue could not be loaded'),
          const SizedBox(height: 8),
          Text(_error!, textAlign: TextAlign.center),
          TextButton.icon(onPressed: _loadRecords, icon: const Icon(Icons.refresh), label: const Text('Retry')),
        ]),
      ));
    }
    return switch (section) {
      'Artists' => _catalogueList(
        _visibleRows(_artists, 'Artists'),
        (artist) => _artistListTile(artist),
        'No artists yet',
        'Add artists once and reuse them in composition credits.',
        Icons.people_outline,
        tabName: 'Artists',
        listLayout: true,
      ),
      'Labels' => _catalogueList(
        _visibleRows(_labels, 'Labels'),
        (row) => _namedEntityListTile(
          row: row, kind: 'Label', title: row['name'].toString(),
          subtitle: 'Company: ${row['company_name'] ?? '—'}',
          icon: Icons.label_outline, onTap: () => _showLabel(row),
        ),
        'No labels yet', 'Add record labels for your releases.',
        Icons.label_outline, tabName: 'Labels', listLayout: true,
      ),
      'Companies' => _catalogueList(
        _visibleRows(_companies, 'Companies'),
        (row) => _namedEntityListTile(
          row: row, kind: 'Company', title: row['name'].toString(),
          subtitle: 'Own company', icon: Icons.business_outlined,
          onTap: () => _showNamedRecord('Company', row),
        ),
        'No companies yet', 'Add your own companies; labels are linked to a company.',
        Icons.business_outlined, tabName: 'Companies', listLayout: true,
      ),
      'Publishers' => _catalogueList(
        _visibleRows(_publishers, 'Publishers'),
        (row) => _namedEntityListTile(
          row: row, kind: 'Publisher', title: row['name'].toString(),
          subtitle: 'Publishing company', icon: Icons.account_balance_outlined,
          onTap: () => _showNamedRecord('Publisher', row),
        ),
        'No publishers yet', 'Manage independent publishing companies used by compositions.',
        Icons.account_balance_outlined, tabName: 'Publishers', listLayout: true,
      ),
      'Stores / Platforms' => _catalogueList(
        _visibleRows(_platforms, 'Stores / Platforms'),
        (row) => _namedEntityListTile(
          row: row, kind: 'Platform', title: row['name'].toString(),
          subtitle: '${switch (row['platform_type']) {
            'streaming' => 'Streaming',
            'download_store' => 'Download Store',
            'video_platform' => 'Video Platform',
            _ => 'Platform',
          }} • ${row['is_active'] == 1 ? 'Active' : 'Inactive'}',
          icon: Icons.public_outlined,
          onTap: () {},
          onEdit: () => _openForm('Platform', existing: row),
        ),
        'No stores / platforms yet',
        'Manage streaming services, download stores and video platforms.',
        Icons.public_outlined, tabName: 'Stores / Platforms', listLayout: true,
      ),
      'Distributors' => _catalogueList(
        _visibleRows(_distributors, 'Distributors'),
        (row) => _namedEntityListTile(
          row: row, kind: 'Distributor', title: row['name'].toString(),
          subtitle: 'Distribution company', icon: Icons.local_shipping_outlined,
          onTap: () => _showNamedRecord('Distributor', row),
        ),
        'No distributors yet', 'Manage distribution companies for your releases.',
        Icons.local_shipping_outlined, tabName: 'Distributors', listLayout: true,
      ),
      'Releases' => _catalogueList(
        _visibleRows(_releases, 'Releases'),
        (release) => _namedEntityListTile(
          row: release,
          kind: 'Release',
          title: release['title'].toString(),
          subtitle: '${release['release_type']} • ${release['track_count']} tracks • UPC: ${release['upc']?.toString() ?? 'Not assigned'}',
          icon: Icons.album_outlined,
          onTap: () => _showRelease(release),
          onEdit: () => _editRelease(release),
        ),
        'No releases yet',
        'Add a Single, EP or Album to start your music catalogue.',
        Icons.album_outlined,
        tabName: 'Releases',
        listLayout: true,
      ),
      'Tracks' => _catalogueList(
        _visibleRows(_releaseTracks, 'Tracks'),
        (track) {
          final matchingReleases = _releases.where((row) => row['id']?.toString() == track['release_id']?.toString()).toList();
          final release = matchingReleases.isEmpty ? null : matchingReleases.first;
          return Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              dense: true,
              leading: const CircleAvatar(child: Icon(Icons.audiotrack_outlined)),
              title: Text(track['title']?.toString() ?? 'Untitled track'),
              subtitle: Text('${track['release_title'] ?? 'Release'} • ISRC: ${track['isrc'] ?? 'Not assigned'}'),
              trailing: const Icon(Icons.edit_outlined, size: 19),
              onTap: release == null ? null : () => _editRelease(release),
            ),
          );
        },
        'No tracks yet',
        'Tracks are created and edited inside their existing Release form.',
        Icons.audiotrack_outlined,
        tabName: 'Tracks',
        listLayout: true,
      ),
      'Contributors' => _catalogueList(
        _visibleRows(_contributors, 'Contributors'),
        (row) => _namedEntityListTile(
          row: row, kind: 'Contributor',
          title: row['display_name']?.toString() ?? '',
          subtitle: (row['contributor_roles']?.toString() ?? '').isEmpty ? 'No roles assigned' : row['contributor_roles'].toString(),
          icon: Icons.groups_outlined,
          onTap: () => _openContributorProfileEditor(existing: row),
          onEdit: () => _openContributorProfileEditor(existing: row),
          onDelete: () => _deleteContributor(row),
        ),
        'No contributors yet',
        'Add contributor profiles, then assign their professional roles.',
        Icons.groups_outlined,
        tabName: 'Contributors',
        listLayout: true,
      ),
      'Territories' => _catalogueList(
        _visibleRows(_territories, 'Territories'),
        (row) => _namedEntityListTile(
          row: row, kind: 'Territory',
          title: row['name']?.toString() ?? '',
          subtitle: row['territory_type'] == 'region'
              ? 'Region'
              : 'Country • ${row['parent_region'] ?? '—'}',
          icon: Icons.public_outlined,
          onTap: () {},
          onEdit: () => _openTerritoryEditor(existing: row),
          onDelete: () => _deleteTerritory(row),
        ),
        'No territories yet',
        'Manage the same regions and countries used in Rights Management territory selection.',
        Icons.public_outlined, tabName: 'Territories', listLayout: true,
      ),
      'Compositions' => _catalogueList(
        _visibleRows(_compositions, 'Compositions'),
        (composition) => _namedEntityListTile(
          row: composition,
          kind: 'Composition',
          title: composition['title'].toString(),
          subtitle: 'ISWC: ${composition['iswc'] ?? 'Not assigned'} • Publisher: ${composition['publisher_name'] ?? '—'}',
          icon: Icons.library_music_outlined,
          onTap: () => _showComposition(composition),
          onEdit: () => _openForm('Composition', existing: composition),
        ),
        'No compositions yet',
        'Register compositions, composers, lyricists, ISWC and publishing details.',
        Icons.library_music_outlined,
        tabName: 'Compositions',
        listLayout: true,
      ),
      'Rights Holders' => RightsManagementScreen.sectionPage('Rights Holder', embedded: true),
      'Ownerships' => RightsManagementScreen.sectionPage('Ownership', embedded: true),
      'Licenses' => RightsManagementScreen.sectionPage('License', embedded: true),
      'Claims' => RightsManagementScreen.sectionPage('Claim', embedded: true),
      'Royalties' => _catalogueList(
        _visibleRows(_royalties, 'Royalties'),
        (royalty) => _namedEntityListTile(
          row: royalty,
          kind: 'Royalty',
          title: ((royalty['type'] == 'publisher' ? royalty['publisher'] : royalty['distributor']) ?? royalty['rights_holder_name'] ?? royalty['payee_name'] ?? 'Royalty').toString(),
          subtitle: royalty['record_type'] == 'received'
              ? 'Received • ${royalty['currency_code']} ${royalty['net_amount']} • ${royalty['received_date']}'
              : '${royalty['asset_name']} • ${royalty['currency_code']} ${royalty['remaining_amount']} remaining • ${royalty['status']}',
          icon: Icons.payments_outlined,
          onTap: () => _editRoyalty(royalty),
          onEdit: () => _editRoyalty(royalty),
        ),
        'No royalty records yet',
        'Record royalty periods, gross earnings, deductions and payments.',
        Icons.payments_outlined,
        tabName: 'Royalties',
        listLayout: true,
      ),
      _ => _overviewPage(),
    };
  }

}

class _CatalogSectionNavigatorObserver extends NavigatorObserver {
  _CatalogSectionNavigatorObserver(this.onChanged);

  final ValueChanged<String?> onChanged;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    onChanged(route.settings.name);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    onChanged(previousRoute?.settings.name);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    onChanged(newRoute?.settings.name);
  }
}
