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
import '../services/catalog_service.dart';
import '../services/catalog_management_data.dart';
import 'package:my_finance/modules/space/industry_partners/services/industry_partners_data.dart';
import 'package:my_finance/modules/space/industry_partners/services/industry_partners_service.dart';
import '../services/royalty_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'distribution_management_screen.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import '../services/composition_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';

import 'catalog_screen.dart';
import 'catalog_list.dart';
import 'catalog_form_actions.dart';
import 'artists_screen.dart';
import 'stores_platforms_screen.dart';
import 'releases_screen.dart';
import 'compositions_screen.dart';
import 'tracks_screen.dart';
import 'contributors_screen.dart';
import 'royalties_screen.dart';
import 'package:my_finance/modules/space/industry_partners/screens/labels_screen.dart';
import 'package:my_finance/modules/space/industry_partners/screens/companies_screen.dart';
import 'package:my_finance/modules/space/industry_partners/screens/publishers_screen.dart';
import 'package:my_finance/modules/space/industry_partners/screens/distributors_screen.dart';
export 'catalog_screen.dart';
export 'catalog_list.dart';
export 'catalog_form_actions.dart';
export 'artists_screen.dart';
export 'stores_platforms_screen.dart';
export 'releases_screen.dart';
export 'compositions_screen.dart';
export 'tracks_screen.dart';
export 'contributors_screen.dart';
export 'royalties_screen.dart';
export 'package:my_finance/modules/space/industry_partners/screens/labels_screen.dart';
export 'package:my_finance/modules/space/industry_partners/screens/companies_screen.dart';
export 'package:my_finance/modules/space/industry_partners/screens/publishers_screen.dart';
export 'package:my_finance/modules/space/industry_partners/screens/distributors_screen.dart';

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

  @override
  State<CatalogDataScreen> createState() => CatalogDataScreenState();
}

class CatalogDataScreenState extends State<CatalogDataScreen> {
  final service = CatalogService();
  final compositionService = CompositionService();
  final royaltyService = RoyaltyService();
  final mediaLibrary = MediaLibraryService();
  late final catalogManagementData = CatalogManagementData(
    catalog: service,
    compositions: compositionService,
    royalties: royaltyService,
    mediaLibrary: mediaLibrary,
  );
  final industryPartnersService = IndustryPartnersService();
  late final industryPartnersData = IndustryPartnersData(service: industryPartnersService);
  late String activeTabName;
  final GlobalKey<NavigatorState> pageNavigatorKey =
      GlobalKey<NavigatorState>();
  final ValueNotifier<int> viewRevision = ValueNotifier<int>(0);
  late final CatalogPageNavigatorObserver pageNavigatorObserver =
      CatalogPageNavigatorObserver(onPageRouteChanged);

  void updateView(VoidCallback callback) {
    if (!mounted) return;
    super.setState(callback);
    viewRevision.value++;
  }

  Widget buildCatalogPage(String page) => ValueListenableBuilder<int>(
        valueListenable: viewRevision,
        builder: (_, __, ___) => catalogPageFor(page),
      );

  bool get canGoBack =>
      pageNavigatorKey.currentState?.canPop() ?? false;

  void goBack() {
    if (!mounted || !canGoBack) return;
    pageNavigatorKey.currentState?.pop();
  }

  void onPageRouteChanged(String? routeName) {
    const prefix = 'catalog:';
    if (routeName == null || !routeName.startsWith(prefix)) return;
    final page = routeName.substring(prefix.length);
    if (!catalogTabNames.contains(page)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || page == activeTabName) return;
      updateView(() => activeTabName = page);
      widget.onPageChanged?.call(page);
    });
  }

  void resetPageStack(String page) {
    void reset() {
      if (!mounted) return;
      final navigator = pageNavigatorKey.currentState;
      if (navigator == null) return;
      navigator.pushAndRemoveUntil<void>(
        MaterialPageRoute<void>(
          settings: RouteSettings(name: 'catalog:$page'),
          builder: (_) => buildCatalogPage(page),
        ),
        (route) => false,
      );
    }

    if (pageNavigatorKey.currentState == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => reset());
    } else {
      reset();
    }
  }
  bool loading = true;
  bool overviewSearchOpen = false;
  final Set<String> openTabSearches = {};
  bool get searchOpen => activeTabName == 'Catalog'
      ? overviewSearchOpen
      : openTabSearches.contains(activeTabName);
  String searchQuery = '';
  String searchFilter = 'All';
  final Map<String, String> tabSearchQueries = {};
  final Map<String, String> tabFilterModes = {};
  final searchController = TextEditingController();
  String? error;
  List<Map<String, Object?>> releases = [];
  List<Map<String, Object?>> releaseTracks = [];
  int releaseTrackCount = 0;
  int releaseTracksMissingIsrc = 0;
  List<Map<String, Object?>> compositions = [];
  List<Map<String, Object?>> audioFiles = [];
  List<Map<String, Object?>> artists = [];
  List<Map<String, Object?>> contributors = [];
  List<Map<String, Object?>> labels = [];
  List<Map<String, Object?>> companies = [];
  List<Map<String, Object?>> publishers = [];
  List<Map<String, Object?>> distributors = [];
  List<Map<String, Object?>> platforms = [];
  List<Map<String, Object?>> royalties = [];
  List<Map<String, dynamic>> wallets = [];
  List<Map<String, Object?>> recentActivity = [];
  bool selectionMode = false;
  final Map<String, Set<String>> selectedRecords = {};
  int get selectedCount => selectedRecords.values.fold(0, (sum, ids) => sum + ids.length);

  Future<void>? loadInProgress;

  @override
  void initState() {
    super.initState();
    activeTabName = widget.initialPage;
    loadRecords().then((_) async {
      if (!mounted || loading || error != null) return;
      if (widget.initialAction == 'add') {
        await openAddSheet();
      } else if (widget.initialSearchResult != null) {
        await openSearchResult(widget.initialSearchResult!);
      }
    });
  }

  static const catalogTabNames = [
    'Catalog', 'Artists', 'Labels', 'Companies', 'Publishers', 'Distributors', 'Releases', 'Tracks', 'Compositions', 'Contributors', 'Royalties',
    'Stores / Platforms', 'Royalty Reports',
  ];

  @override
  void dispose() {
    searchController.dispose();
    viewRevision.dispose();
    super.dispose();
  }

  void showCatalogPage(String page, {bool addToHistory = true}) {
    if (!catalogTabNames.contains(page)) return;
    if (addToHistory && page == activeTabName) return;
    searchController.text = page == 'Catalog'
        ? searchQuery
        : (tabSearchQueries[page] ?? '');

    void navigate() {
      if (!mounted) return;
      final navigator = pageNavigatorKey.currentState;
      if (navigator == null) return;
      final route = MaterialPageRoute<void>(
        settings: RouteSettings(name: 'catalog:$page'),
        builder: (_) => buildCatalogPage(page),
      );
      if (addToHistory) {
        navigator.push<void>(route);
      } else {
        navigator.pushAndRemoveUntil<void>(route, (route) => false);
      }
    }

    if (pageNavigatorKey.currentState == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => navigate());
    } else {
      navigate();
    }
  }

  Future<void> loadRecords() {
    final activeLoad = loadInProgress;
    if (activeLoad != null) return activeLoad;
    late final Future<void> nextLoad;
    nextLoad = performLoadRecords().whenComplete(() {
      if (identical(loadInProgress, nextLoad)) loadInProgress = null;
    });
    loadInProgress = nextLoad;
    return nextLoad;
  }

  Future<void> refreshRecords() async {
    // If the initial/another load is still running, wait for it first.
    // Then always start a fresh read so a newly saved record cannot be
    // hidden behind an older in-flight catalog request.
    final activeLoad = loadInProgress;
    if (activeLoad != null) {
      await activeLoad;
    }
    if (!mounted) return;
    await loadRecords();
  }

  Future<void> performLoadRecords() async {
    updateView(() { loading = true; error = null; });
    try {
      final results = await Future.wait<Map<String, Object?>>([
        catalogManagementData.load(),
        industryPartnersData.load(),
      ]);
      final catalog = results[0];
      final partners = results[1];
      if (!mounted) return;
      updateView(() {
        releases = catalog['releases'] as List<Map<String, Object?>>;
        releaseTracks = catalog['releaseTracks'] as List<Map<String, Object?>>;
        releaseTrackCount = (catalog['releaseTrackCount'] as num?)?.toInt() ?? 0;
        releaseTracksMissingIsrc = (catalog['releaseTracksMissingIsrc'] as num?)?.toInt() ?? 0;
        compositions = catalog['compositions'] as List<Map<String, Object?>>;
        audioFiles = catalog['audioFiles'] as List<Map<String, Object?>>;
        artists = catalog['artists'] as List<Map<String, Object?>>;
        contributors = catalog['contributors'] as List<Map<String, Object?>>;
        platforms = catalog['platforms'] as List<Map<String, Object?>>;
        royalties = catalog['royalties'] as List<Map<String, Object?>>;
        recentActivity = catalog['recentActivity'] as List<Map<String, Object?>>;
        wallets = catalog['wallets'] as List<Map<String, dynamic>>;
        labels = partners['labels'] as List<Map<String, Object?>>;
        companies = partners['companies'] as List<Map<String, Object?>>;
        publishers = partners['publishers'] as List<Map<String, Object?>>;
        distributors = partners['distributors'] as List<Map<String, Object?>>;
        loading = false;
      });
    } catch (exception) {
      if (!mounted) return;
      updateView(() { error = exception.toString(); loading = false; });
    }
  }

  void showMessage(String value) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<String?> ask(String title, String label, {String initial = '', bool optional = false}) async {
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

  Future<String?> chooseOne(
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: widget.showAppBar ? AppBar(
        title: Text(activeTabName),
        actions: [
          IconButton(
            tooltip: searchOpen ? 'Close search' : 'Search $activeTabName',
            icon: Icon(searchOpen ? Icons.close_rounded : Icons.search_rounded),
            onPressed: toggleSearch,
          ),
          ...(activeTabName == 'Artists'
                ? [
                    IconButton(
                      tooltip: 'Add Artist',
                      icon: const Icon(Icons.add),
                      onPressed: () => openEmptyEntry('Artist'),
                    ),
                  ]
                : activeTabName == 'Compositions'
                ? [
                    IconButton(
                      tooltip: 'Add Composition',
                      icon: const Icon(Icons.add),
                      onPressed: () => openEmptyEntry('Composition'),
                    ),
                  ]
                : activeTabName == 'Releases'
                ? [
                    IconButton(
                      tooltip: 'Add Release',
                      icon: const Icon(Icons.add),
                      onPressed: () => openEmptyEntry('Release'),
                    ),
                  ]
                : activeTabName == 'Tracks'
                ? [
                    IconButton(
                      tooltip: 'Add Track',
                      icon: const Icon(Icons.add),
                      onPressed: addTrackFromTracksScreen,
                    ),
                  ]
                : activeTabName == 'Contributors'
                ? [
                    IconButton(
                      tooltip: 'Add Contributor',
                      icon: const Icon(Icons.add),
                      onPressed: () => openContributorProfileEditor(),
                    ),
                  ]
                : activeTabName == 'Stores / Platforms'
                ? [
                    IconButton(
                      tooltip: 'Distribution Integrations',
                      icon: const Icon(Icons.tune),
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => DistributionManagementScreen(
                          platforms: platforms,
                          distributors: distributors,
                        ),
                      )),
                    ),
                    IconButton(
                      tooltip: 'Add Platform',
                      icon: const Icon(Icons.add),
                      onPressed: () => openEmptyEntry('Platform'),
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
                  }.containsKey(activeTabName)
                    ? [
                        IconButton(
                          tooltip: 'Add ${const {
                            'Companies': 'Company',
                            'Publishers': 'Publisher',
                            'Labels': 'Label',
                            'Distributors': 'Distributor',
                          }[activeTabName]}',
                          icon: const Icon(Icons.add),
                          onPressed: () async {
                            final catalogKind = const {
                              'Companies': 'Company',
                              'Publishers': 'Publisher',
                              'Labels': 'Label',
                              'Distributors': 'Distributor',
                            }[activeTabName];
                            if (catalogKind != null) {
                              await openEmptyEntry(catalogKind);
                              return;
                            }
                          },
                        ),
                      ]
                    : null) ?? const <Widget>[],
        ],
      ) : null,
      body: Navigator(
        key: pageNavigatorKey,
        observers: [pageNavigatorObserver],
        onGenerateInitialRoutes: (navigator, initialRoute) => [
          MaterialPageRoute<void>(
            settings: RouteSettings(name: 'catalog:${widget.initialPage}'),
            builder: (_) => buildCatalogPage(widget.initialPage),
          ),
        ],
      ),
      floatingActionButton: activeTabName == 'Royalties'
          ? FloatingActionButton.extended(
              onPressed: () => openEmptyEntry('Royalty'),
              icon: const Icon(Icons.add),
              label: const Text('Add Royalty'),
            )
          : null,
    );
  }


}

class CatalogPageNavigatorObserver extends NavigatorObserver {
  CatalogPageNavigatorObserver(this.onChanged);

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
