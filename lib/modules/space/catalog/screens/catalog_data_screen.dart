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

part 'catalog_screen.dart';
part 'catalog_list.dart';
part 'partners_screen.dart';

part 'catalog_form_actions.dart';
part 'artists_screen.dart';
import 'artists_page.dart';
part 'stores_platforms_screen.dart';
import 'stores_platforms_page.dart';
part 'releases_screen.dart';
import 'releases_page.dart';
part 'compositions_screen.dart';
import 'compositions_page.dart';
part 'tracks_screen.dart';
import 'tracks_page.dart';
part 'contributors_screen.dart';
import 'contributors_page.dart';
part 'royalties_screen.dart';
import 'royalties_page.dart';
part 'labels_screen.dart';
import 'labels_page.dart';
part 'companies_screen.dart';
import 'companies_page.dart';
part 'publishers_screen.dart';
import 'publishers_page.dart';
part 'distributors_screen.dart';
import 'distributors_page.dart';

/// Shared Catalog page host. Each page is opened through a stable key.
class CatalogDataScreen extends StatefulWidget {
  const CatalogDataScreen({
    super.key,
    this.onPageChanged,
    this.initialPage = 'Artists',
    this.showAppBar = true,
    this.initialAction,
    this.initialSearchResult,
  });

  final ValueChanged<String>? onPageChanged;
  final String initialPage;
  final bool showAppBar;
  final String? initialAction;
  final Map<String, Object?>? initialSearchResult;

  static const Map<String, String> _pageNamesByKey = {
    'artists': 'Artists', 'labels': 'Labels', 'companies': 'Companies',
    'publishers': 'Publishers', 'distributors': 'Distributors',
    'releases': 'Releases', 'tracks': 'Tracks', 'compositions': 'Compositions',
    'contributors': 'Contributors',
    'royalties': 'Royalties', 'stores_platforms': 'Stores / Platforms',
  };

  static Widget? pageForKey(String pageKey) {
    final page = _pageNamesByKey[pageKey];
    if (page == null) return null;
    return CatalogDataScreen(initialPage: page, showAppBar: true);
  }

  @override
  State<CatalogDataScreen> createState() => CatalogDataScreenState();
}

class CatalogDataScreenState extends State<CatalogDataScreen> {
  final _service = CatalogService();
  final _compositionService = CompositionService();
  final _royaltyService = RoyaltyService();
  final _rightsService = RightsManagementService();
  final _mediaLibrary = MediaLibraryService();
  late final _catalogManagementData = CatalogManagementData(
    catalog: _service,
    compositions: _compositionService,
    royalties: _royaltyService,
    mediaLibrary: _mediaLibrary,
  );
  late final _industryPartnersData = IndustryPartnersData(catalog: _service);
  late String _activeTabName;
  final GlobalKey<NavigatorState> _pageNavigatorKey =
      GlobalKey<NavigatorState>();
  final ValueNotifier<int> _viewRevision = ValueNotifier<int>(0);
  late final _CatalogPageNavigatorObserver _pageNavigatorObserver =
      _CatalogPageNavigatorObserver(_onPageRouteChanged);

  void _setState(VoidCallback callback) {
    if (!mounted) return;
    setState(callback);
    _viewRevision.value++;
  }

  Widget _page(String page) => ValueListenableBuilder<int>(
        valueListenable: _viewRevision,
        builder: (_, __, ___) => _catalogPageFor(page),
      );

  bool get canGoBack =>
      _pageNavigatorKey.currentState?.canPop() ?? false;

  void goBack() {
    if (!mounted || !canGoBack) return;
    _pageNavigatorKey.currentState?.pop();
  }

  void _onPageRouteChanged(String? routeName) {
    const prefix = 'catalog:';
    if (routeName == null || !routeName.startsWith(prefix)) return;
    final page = routeName.substring(prefix.length);
    if (!_catalogTabNames.contains(page)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || page == _activeTabName) return;
      _setState(() => _activeTabName = page);
      widget.onPageChanged?.call(page);
    });
  }

  void _resetPageStack(String page) {
    void reset() {
      if (!mounted) return;
      final navigator = _pageNavigatorKey.currentState;
      if (navigator == null) return;
      navigator.pushAndRemoveUntil<void>(
        MaterialPageRoute<void>(
          settings: RouteSettings(name: 'catalog:$page'),
          builder: (_) => _page(page),
        ),
        (route) => false,
      );
    }

    if (_pageNavigatorKey.currentState == null) {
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
  List<Map<String, Object?>> _recentActivity = [];
  bool _selectionMode = false;
  final Map<String, Set<String>> _selectedRecords = {};
  int get _selectedCount => _selectedRecords.values.fold(0, (sum, ids) => sum + ids.length);

  Future<void>? _loadInProgress;

  @override
  void initState() {
    super.initState();
    _activeTabName = widget.initialPage;
    _loadRecords().then((_) async {
      if (!mounted || _loading || _error != null) return;
      if (widget.initialAction == 'add') {
        await openAddSheet();
      } else if (widget.initialSearchResult != null) {
        await openSearchResult(widget.initialSearchResult!);
      }
    });
  }

  static const _catalogTabNames = [
    'Catalog', 'Artists', 'Labels', 'Companies', 'Publishers', 'Distributors', 'Releases', 'Tracks', 'Compositions', 'Contributors', 'Royalties',
    'Stores / Platforms', 'Royalty Reports',
  ];

  @override
  void dispose() {
    _searchController.dispose();
    _viewRevision.dispose();
    super.dispose();
  }

  void _showCatalogPage(String page, {bool addToHistory = true}) {
    if (!_catalogTabNames.contains(page)) return;
    if (addToHistory && page == _activeTabName) return;
    _searchController.text = page == 'Catalog'
        ? _searchQuery
        : (_tabSearchQueries[page] ?? '');

    void navigate() {
      if (!mounted) return;
      final navigator = _pageNavigatorKey.currentState;
      if (navigator == null) return;
      final route = MaterialPageRoute<void>(
        settings: RouteSettings(name: 'catalog:$page'),
        builder: (_) => _page(page),
      );
      if (addToHistory) {
        navigator.push<void>(route);
      } else {
        navigator.pushAndRemoveUntil<void>(route, (route) => false);
      }
    }

    if (_pageNavigatorKey.currentState == null) {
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
    // hidden behind an older in-flight catalog request.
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
      final results = await Future.wait<Map<String, Object?>>([
        _catalogManagementData.load(),
        _industryPartnersData.load(),
      ]);
      final catalog = results[0];
      final partners = results[1];
      final territories = await _rightsService.territories();
      if (!mounted) return;
      _setState(() {
        _releases = catalog['releases'] as List<Map<String, Object?>>;
        _releaseTracks = catalog['releaseTracks'] as List<Map<String, Object?>>;
        _releaseTrackCount = (catalog['releaseTrackCount'] as num?)?.toInt() ?? 0;
        _releaseTracksMissingIsrc = (catalog['releaseTracksMissingIsrc'] as num?)?.toInt() ?? 0;
        _compositions = catalog['compositions'] as List<Map<String, Object?>>;
        _audioFiles = catalog['audioFiles'] as List<Map<String, Object?>>;
        _artists = catalog['artists'] as List<Map<String, Object?>>;
        _contributors = catalog['contributors'] as List<Map<String, Object?>>;
        _platforms = catalog['platforms'] as List<Map<String, Object?>>;
        _royalties = catalog['royalties'] as List<Map<String, Object?>>;
        _recentActivity = catalog['recentActivity'] as List<Map<String, Object?>>;
        _wallets = catalog['wallets'] as List<Map<String, dynamic>>;
        _labels = partners['labels'] as List<Map<String, Object?>>;
        _companies = partners['companies'] as List<Map<String, Object?>>;
        _publishers = partners['publishers'] as List<Map<String, Object?>>;
        _distributors = partners['distributors'] as List<Map<String, Object?>>;
        _territories = territories;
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

  static const _catalogPageNamesByKey = CatalogDataScreen._pageNamesByKey;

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
          ...(_activeTabName == 'Artists'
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
                          }[_activeTabName]}',
                          icon: const Icon(Icons.add),
                          onPressed: () async {
                            final catalogKind = const {
                              'Companies': 'Company',
                              'Publishers': 'Publisher',
                              'Labels': 'Label',
                              'Distributors': 'Distributor',
                            }[_activeTabName];
                            if (catalogKind != null) {
                              await _openEmptyEntry(catalogKind);
                              return;
                            }
                          },
                        ),
                      ]
                    : null) ?? const <Widget>[],
        ],
      ) : null,
      body: Navigator(
        key: _pageNavigatorKey,
        observers: [_pageNavigatorObserver],
        onGenerateInitialRoutes: (navigator, initialRoute) => [
          MaterialPageRoute<void>(
            settings: RouteSettings(name: 'catalog:${widget.initialPage}'),
            builder: (_) => _page(widget.initialPage),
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


}

class _CatalogPageNavigatorObserver extends NavigatorObserver {
  _CatalogPageNavigatorObserver(this.onChanged);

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
