import 'package:flutter/material.dart' hide BottomSheet;
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/space/catalog/screens/artists_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/artwork_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/catalog_identifier_controls_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/compositions_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/distribution_management_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/releases_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/reports_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/royalties_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/royalty_category_link_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/stores_platforms_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/tracks_screen.dart';
import 'package:my_finance/modules/space/catalog/services/catalog_management_data.dart';
import 'package:my_finance/modules/space/services/workspace_data_notifier.dart';
import 'package:my_finance/modules/space/catalog/actions/catalog_form_actions.dart';
import 'package:my_finance/modules/space/catalog/services/catalog_service.dart';
import 'package:my_finance/modules/space/catalog/services/composition_service.dart';
import 'package:my_finance/modules/space/catalog/services/royalty_service.dart';
import 'package:my_finance/modules/space/catalog/widgets/catalog_forms.dart';
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/modules/space/catalog/widgets/royalty_forms.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';
import 'package:my_finance/modules/space/industry_partners/services/industry_partners_data.dart';
import 'package:my_finance/modules/space/industry_partners/services/industry_partners_service.dart';
import 'package:my_finance/modules/space/screens/space_section_host.dart';
import 'package:my_finance/modules/space/navigation/space_navigation.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';

/// Shared state and helpers for Catalog's section screens.
/// Keeps common loading, CRUD, navigation and Workspace refresh behavior in one place.
abstract class CatalogSectionState<T extends StatefulWidget> extends State<T> {
  SpaceSectionHost get host => widget as SpaceSectionHost;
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
        builder: (_, __, ___) => buildSectionPage(page) ?? const SizedBox.shrink(),
      );

  Widget? buildSectionPage(String page) => catalogPageFor(page);

  Future<void> handleInitialSearchResult(Map<String, Object?> result) async {
    await openSearchResult(result);
  }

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
      host.onPageChanged?.call(page);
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
  bool loading = false;
  String royaltyRecordsTab = 'received';
  String creatorRoleTab = 'Artist';
  String royaltyReportType = 'All';
  String royaltyReportCurrency = 'All';
  String royaltyReportPeriod = 'All time';
  DateTime? royaltyReportStartDate;
  DateTime? royaltyReportEndDate;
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
  List<Map<String, Object?>> royaltyPayments = [];
  Future<Map<String, Object?>>? royaltyBaseSummaryFuture;
  List<Map<String, dynamic>> wallets = [];
  List<Map<String, Object?>> recentActivity = [];
  bool selectionMode = false;
  final Map<String, Set<String>> selectedRecords = {};
  int get selectedCount => selectedRecords.values.fold(0, (sum, ids) => sum + ids.length);

  Future<void>? loadInProgress;

  @override
  void initState() {
    super.initState();
    WorkspaceDataNotifier.revision.addListener(_onWorkspaceDataChanged);
    activeTabName = host.initialPage;
    loadRecords().then((_) async {
      if (!mounted || loading || error != null) return;
      if (host.initialPage != 'Tracks' && host.initialAction == 'add') {
        await openAddSheet();
        if (mounted) Navigator.of(context).pop();
      } else if (host.initialSearchResult != null) {
        await handleInitialSearchResult(host.initialSearchResult!);
      }
    });
  }

  static const catalogTabNames = [
    'Catalog', 'Artists', 'Releases', 'Tracks', 'Compositions',
    'Royalties', 'Royalty Records', 'Stores / Platforms',
  ];

  void _onWorkspaceDataChanged() {
    if (mounted) refreshRecords();
  }

  @override
  void dispose() {
    WorkspaceDataNotifier.revision.removeListener(_onWorkspaceDataChanged);
    searchController.dispose();
    viewRevision.dispose();
    super.dispose();
  }

  Future<void> openRoyaltyRecordsRoot() async {
    if (!mounted) return;
    updateView(() => activeTabName = 'Royalty Records');
    await Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: 'catalog:Royalty Records'),
        builder: (_) => DefaultTabController(
          length: 2,
          initialIndex: royaltyRecordsTab == 'paid' ? 1 : 0,
          child: Scaffold(
            appBar: SpaceAppBar(
              title: Text(appText(context, 'Royalty Records', 'Royalty Records')),
              actions: [
                IconButton(
                  tooltip: searchOpen ? appText(context, 'Close search', 'Close search') : appText(context, 'Search Royalty Records', 'Search Royalty Records'),
                  icon: Icon(searchOpen ? Icons.close_rounded : Icons.search_rounded),
                  onPressed: toggleSearch,
                ),
              ],
              bottom: TabBar(
                labelColor: Theme.of(context).colorScheme.primary,
                unselectedLabelColor: Theme.of(context).hintColor,
                indicatorColor: Theme.of(context).colorScheme.primary,
                onTap: (index) => updateView(() => royaltyRecordsTab = index == 0 ? 'received' : 'paid'),
                tabs: const [
                  Tab(text: 'Royalties Received'),
                  Tab(text: 'Royalties Paid'),
                ],
              ),
            ),
            body: buildCatalogPage('Royalty Records'),
          ),
        ),
      ),
    );
    if (mounted) updateView(() => activeTabName = 'Royalties');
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

  Future<void> loadRecords({bool showLoading = false}) {
    final activeLoad = loadInProgress;
    if (activeLoad != null) return activeLoad;
    late final Future<void> nextLoad;
    nextLoad = performLoadRecords(showLoading: showLoading).whenComplete(() {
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
    await loadRecords(showLoading: false);
  }

  Future<void> performLoadRecords({bool showLoading = false}) async {
    if (showLoading) updateView(() { loading = true; error = null; });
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
        royaltyPayments = catalog['royaltyPayments'] as List<Map<String, Object?>>;
        royaltyBaseSummaryFuture = null;
        recentActivity = catalog['recentActivity'] as List<Map<String, Object?>>;
        wallets = catalog['wallets'] as List<Map<String, dynamic>>;
        labels = partners['labels'] as List<Map<String, Object?>>;
        companies = partners['companies'] as List<Map<String, Object?>>;
        publishers = partners['publishers'] as List<Map<String, Object?>>;
        distributors = partners['distributors'] as List<Map<String, Object?>>;
        loading = false;
        error = null;
      });
    } catch (exception) {
      if (!mounted) return;
      updateView(() {
        error = exception.toString();
        loading = false;
      });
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
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(appText(context, 'Cancel', 'Cancel'))),
          TextButton(onPressed: () => Navigator.pop(dialogContext, optional ? '' : controller.text.trim()), child: Text(optional ? appText(context, 'Skip', 'Skip') : appText(context, 'Save', 'Save'))),
          if (optional)
            FilledButton(onPressed: () => Navigator.pop(dialogContext, controller.text.trim()), child: Text(appText(context, 'Save', 'Save'))),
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
              ListTile(title: Text(appText(context, 'None', 'None')), onTap: () => Navigator.pop(dialogContext, '')),
              if (rows.isEmpty)
                ListTile(title: Text(appText(context, 'No records added yet.', 'No records added yet.')))
              else
                ...rows.map((row) => ListTile(
                  title: Text(row[nameKey]?.toString() ?? ''),
                  onTap: () => Navigator.pop(dialogContext, row[idKey].toString()),
                )),
            ],
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(appText(context, 'Cancel', 'Cancel')))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canPopOuterRoute = ModalRoute.of(context)?.canPop ?? false;
    final showBackButton = canGoBack || canPopOuterRoute;
    return Scaffold(
      appBar: host.showAppBar ? SpaceAppBar(
        leading: showBackButton
            ? IconButton(
                tooltip: appText(context, 'Back', 'Back'),
                icon: const Icon(Icons.arrow_back),
                onPressed: canGoBack
                    ? goBack
                    : () => Navigator.of(context).maybePop(),
              )
            : null,
        automaticallyImplyLeading: false,
        title: Text(appText(context, activeTabName == 'Artists' ? 'Creators' : activeTabName, activeTabName == 'Artists' ? 'Creators' : activeTabName)),
        actions: [
          if (activeTabName != 'Royalties' || activeTabName == 'Royalty Records')
            IconButton(
              tooltip: searchOpen ? appText(context, 'Close search', 'Close search') : '${appText(context, 'Search', 'Search')} $activeTabName',
              icon: Icon(searchOpen ? Icons.close_rounded : Icons.search_rounded),
              onPressed: toggleSearch,
            ),
          ...(activeTabName == 'Artists'
                ? [
                    IconButton(
                      tooltip: appText(context, 'Add Creator', 'Add Creator'),
                      icon: const Icon(Icons.add),
                      onPressed: () => openEmptyEntry('Artist'),
                    ),
                  ]
                : activeTabName == 'Compositions'
                ? [
                    IconButton(
                      tooltip: appText(context, 'Add Composition', 'Add Composition'),
                      icon: const Icon(Icons.add),
                      onPressed: () => openEmptyEntry('Composition'),
                    ),
                  ]
                : activeTabName == 'Releases'
                ? [
                    IconButton(
                      tooltip: appText(context, 'Add Release', 'Add Release'),
                      icon: const Icon(Icons.add),
                      onPressed: () => openEmptyEntry('Release'),
                    ),
                  ]
                : activeTabName == 'Royalties'
                ? [
                    IconButton(
                      tooltip: appText(context, 'Royalty records', 'Royalty records'),
                      icon: const Icon(Icons.receipt_long_outlined),
                      onPressed: openRoyaltyRecordsRoot,
                    ),
                    IconButton(
                      tooltip: appText(context, 'Category Link', 'Category Link'),
                      icon: const Icon(Icons.link_rounded),
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) => RoyaltyCategoryLinkScreen(
                          distributors: distributors,
                          publishers: publishers,
                          labels: labels,
                          companies: companies,
                          artists: artists,
                        ),
                      ),
                    ),
                    IconButton(tooltip: appText(context, 'Add Royalty', 'Add Royalty'), icon: const Icon(Icons.add), onPressed: () => openEmptyEntry('Royalty')),
                  ]
                : activeTabName == 'Royalty Records'
                ? [
                    IconButton(
                      tooltip: searchOpen ? appText(context, 'Close search', 'Close search') : appText(context, 'Search Royalty Records', 'Search Royalty Records'),
                      icon: Icon(searchOpen ? Icons.close_rounded : Icons.search_rounded),
                      onPressed: toggleSearch,
                    ),
                  ]
                : activeTabName == 'Stores / Platforms'
                ? [
                    IconButton(
                      tooltip: appText(context, 'Distribution Integrations', 'Distribution Integrations'),
                      icon: const Icon(Icons.tune),
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => DistributionManagementScreen(
                          platforms: platforms,
                          distributors: distributors,
                        ),
                      )),
                    ),
                    IconButton(
                      tooltip: appText(context, 'Add Platform', 'Add Platform'),
                      icon: const Icon(Icons.add),
                      onPressed: () => openEmptyEntry('Platform'),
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
            settings: RouteSettings(name: 'catalog:${host.initialPage}'),
            builder: (_) => buildCatalogPage(host.initialPage),
          ),
        ],
      ),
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

extension CatalogPages on CatalogSectionState {
  Widget? catalogPage(String page) {
    return switch (page) {
      'Artists' => artistsPage(),
      'Stores / Platforms' => storesPlatformsPage(),
      'Releases' => releasesPage(),
      'Tracks' => tracksPage(),
      'Compositions' => compositionsPage(),
      'Royalties' => royaltiesPage(),
      'Royalty Records' => royaltiesPage(recordsOnly: true),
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
    'Compositions', 'Royalties', 'Royalty Records',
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
    await BottomSheet.tabbed<void>(
      context: context,
      title: appText(context, 'Add to Catalog', 'Add to Catalog'),
      initialIndex: initialIndex,
      scrollableTabs: true,
      tabs: actions.entries.map((entry) {
        final displayName = entry.key == 'Artist' ? 'Creator' : entry.key;
        return AppBottomSheetTab(
          label: appText(context, displayName, displayName),
          title: '${appText(context, 'Add', 'Add')} ${appText(context, displayName, displayName)}',
          icon: entry.value,
          builder: (formContext) {
            final save = (Map<String, Object?> values) async {
              await saveEntry(entry.key, values);
              if (formContext.mounted) Navigator.pop(formContext);
            };
            return switch (entry.key) {
              'Artist' => ArtistForm(artists: artists, labels: labels, publishers: publishers,
                companies: companies, distributors: distributors, releases: releases, onSave: save),
              'Release' => ReleaseForm(artists: artists, labels: labels, publishers: publishers,
                companies: companies, distributors: distributors, releases: releases,
                platforms: platforms, audioFiles: audioFiles, onSave: save),
              'Composition' => CompositionForm(artists: artists, labels: labels, publishers: publishers,
                companies: companies, distributors: distributors, releases: releases, onSave: save),
              'Royalty' => RoyaltyForms(artists: artists, labels: labels, companies: companies, publishers: publishers,
                distributors: distributors, wallets: wallets, onSave: save),
              _ => throw StateError('Unsupported catalog form.'),
            };
          },
        );
      }).toList(),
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
              Text(appText(context, 'Catalog could not be loaded', 'Catalog could not be loaded')),
              const SizedBox(height: 8),
              Text(error!, textAlign: TextAlign.center),
              TextButton.icon(
                onPressed: loadRecords,
                icon: const Icon(Icons.refresh),
                label: Text(appText(context, 'Retry', 'Retry')),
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
      case 'Creator':
      case 'Artist': await showArtist(row); break;
      case 'Release': await showRelease(row); break;
      case 'Composition': await openForm('Composition', existing: row); break;
      case 'Royalty': await editRoyalty(row); break;
    }
  }

  Future<void> openAddSheet({int initialIndex = 2}) async => openPlusSheet(initialIndex: initialIndex);

}

/// Mounted inside the existing Catalog tab (offstage) to reuse the
/// catalog data and form actions without pushing an intermediate route.
class CatalogAddRecordController extends StatefulWidget implements SpaceSectionHost {
  const CatalogAddRecordController({super.key});

  @override
  String get initialPage => 'Catalog';
  @override
  bool get showAppBar => false;
  @override
  String? get initialAction => null;
  @override
  Map<String, Object?>? get initialSearchResult => null;
  @override
  ValueChanged<String>? get onPageChanged => null;

  @override
  CatalogAddRecordControllerState createState() => CatalogAddRecordControllerState();
}

class CatalogAddRecordControllerState
    extends CatalogSectionState<CatalogAddRecordController> {
  Future<void> openAddRecord() async {
    await loadRecords();
    if (!mounted || loading || error != null) return;
    await openAddSheet();
  }
}

/// Catalog overview entry point. Each item opens its catalog list and CRUD flow.
class CatalogScreen extends StatelessWidget {
  const CatalogScreen({super.key});

  Widget _pageForKey(String key) => switch (key) {
    'artists' => const ArtistsScreen(),
    'artwork' => const ArtworkScreen(),
    'compositions' => const CompositionsScreen(),
    'releases' => const ReleasesScreen(),
    'tracks' => const TracksScreen(),
    'stores_platforms' => const StoresPlatformsScreen(),
    'identifier' => const CatalogIdentifierControlsScreen(),
    _ => throw ArgumentError.value(key, 'key', 'Unknown catalog page'),
  };

  static const _entries = <({String title, String subtitle, String pageKey, IconData icon})>[
    (title: 'Creators', subtitle: 'Manage creator profiles', pageKey: 'artists', icon: Icons.person_outline_rounded),
    (title: 'Compositions', subtitle: 'Manage compositions and credits', pageKey: 'compositions', icon: Icons.library_music_outlined),
    (title: 'Releases', subtitle: 'Manage releases and their details', pageKey: 'releases', icon: Icons.album_outlined),
    (title: 'Artwork', subtitle: 'Create and manage music release artwork', pageKey: 'artwork', icon: Icons.image_outlined),
    (title: 'Tracks', subtitle: 'Manage tracks within releases', pageKey: 'tracks', icon: Icons.audiotrack_outlined),
    (title: 'Stores / Platforms', subtitle: 'Manage music, video and download platforms', pageKey: 'stores_platforms', icon: Icons.public_outlined),
    (title: 'Identifier', subtitle: 'UPC and ISRC profile settings', pageKey: 'identifier', icon: Icons.qr_code_2_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: SpaceAppBar(title: Text(appText(context, 'Catalog', 'Catalog'))),
      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 24),
        itemCount: _entries.length + 1,
        separatorBuilder: (_, __) => const SizedBox(height: 9),
        itemBuilder: (context, index) {
          if (index == _entries.length) {
            return Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => pushSpacePage(context, const ReportsScreen()),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: colors.primaryContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(Icons.analytics_outlined, color: colors.primary),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(appText(context, 'Catalog Reports', 'Catalog Reports'), style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                            const SizedBox(height: 2),
                            Text(appText(context, 'Detailed reports for your catalog', 'Detailed reports for your catalog'), style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded),
                    ],
                  ),
                ),
              ),
            );
          }
          final entry = _entries[index];
          return Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => pushSpacePage(context, _pageForKey(entry.pageKey)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(entry.icon, color: colors.primary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(appText(context, entry.title, entry.title), style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text(appText(context, entry.subtitle, entry.subtitle), style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
