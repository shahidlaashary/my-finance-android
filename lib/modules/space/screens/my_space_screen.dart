import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:my_finance/modules/space/documents/screens/space_documents_screen.dart';
import 'package:my_finance/modules/space/work/screens/work_screen.dart';
import 'package:my_finance/modules/space/work/screens/agreements_screen.dart';
import 'package:my_finance/modules/space/screens/my_space_management_screen.dart';
import 'package:my_finance/modules/space/ai_music/presentation/screens/ai_music_screen.dart';
import 'package:my_finance/modules/space/content_id/presentation/content_id_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/catalog_tab_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/artists_screen.dart';
import 'package:my_finance/modules/space/industry_partners/screens/labels_screen.dart';
import 'package:my_finance/modules/space/industry_partners/screens/companies_screen.dart';
import 'package:my_finance/modules/space/industry_partners/screens/publishers_screen.dart';
import 'package:my_finance/modules/space/industry_partners/screens/distributors_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/compositions_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/contributors_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/releases_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/tracks_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/stores_platforms_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/royalties_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/royalty_reports_screen.dart';
import 'package:my_finance/modules/space/rights/screens/rights_holder_screen.dart' as rights_pages;
import 'package:my_finance/modules/space/rights/screens/ownership_screen.dart' as rights_pages;
import 'package:my_finance/modules/space/rights/screens/license_screen.dart' as rights_pages;
import 'package:my_finance/modules/space/rights/screens/claims_screen.dart' as rights_pages;
import 'package:my_finance/modules/space/rights/screens/rights_tab_screen.dart';
import 'package:my_finance/modules/space/rights/screens/reports_screen.dart' as rights_reports;
import 'package:my_finance/modules/space/screens/space_search_screen.dart';
import 'package:my_finance/modules/space/rights/screens/territories_screen.dart' as rights_pages;
import 'package:my_finance/modules/space/catalog/screens/reports_screen.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';

/// Independent My Space library mein files aur media browse karne ki main screen.
class MySpaceScreen extends StatefulWidget {
  const MySpaceScreen({super.key});

  @override
  State<MySpaceScreen> createState() => _MySpaceScreenState();
}

class _MySpaceScreenState extends State<MySpaceScreen> {
  final _space = MySpaceService.instance;
  final _documentsKey = GlobalKey<SpaceDocumentsScreenState>();
  final _workKey = GlobalKey<WorkScreenState>();
  final _catalogTabKey = GlobalKey<CatalogTabScreenState>();
  final _aiMusicKey = GlobalKey<AiMusicScreenState>();
  final Map<int, GlobalKey<NavigatorState>> _tabNavigatorKeys = {
    for (final index in const [1, 2, 3, 4, 5, 6]) index: GlobalKey<NavigatorState>(),
  };
  late final Map<int, _SpaceTabNavigatorObserver> _tabNavigatorObservers = {
    for (final index in const [1, 2, 3, 4, 5, 6])
      index: _SpaceTabNavigatorObserver(_onTabNavigationChanged),
  };
  int _selectedTabIndex = 5;
  bool _suppressNextPageHaptic = false;
  late final PageController _pageController;
  static const List<int> _swipeOrder = [1, 2, 3, 4, 5, 6];
  int? _catalogReturnTabIndex;
  String _catalogPageTitle = 'Catalog';

  // Shared labels keep the bottom navigation and AppBar in sync.
  static const Map<int, String> _tabLabels = {
    1: 'AI Music',
    2: 'Catalog',
    3: 'C-ID',
    4: 'Rights',
    5: 'Docs',
    6: 'Work',
  };

  static const Map<int, IconData> _tabIcons = {
    1: Icons.auto_awesome_rounded,
    2: Icons.library_music_outlined,
    3: Icons.fingerprint_rounded,
    4: Icons.gavel_rounded,
    5: Icons.description_outlined,
    6: Icons.work_outline_rounded,
  };

  String get _appBarTitle => _selectedTabIndex == 2
      ? _catalogPageTitle
      : (_selectedTabIndex == 3
          ? 'Content ID'
          : (_selectedTabIndex == 5
              ? 'Documents'
              : (_tabLabels[_selectedTabIndex] ?? 'My Space')));

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: _swipeOrder.indexOf(_selectedTabIndex));
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _selectTab(int index) {
    final page = _swipeOrder.indexOf(index);
    if (page < 0 || index == _selectedTabIndex) return;
    if (_pageController.hasClients && _pageController.page?.round() != page) {
      _suppressNextPageHaptic = true;
      _pageController.jumpToPage(page);
    }
    _onPageChanged(page, fromSwipe: false);
  }

  void _onPageChanged(int page, {bool fromSwipe = true}) {
    if (!mounted) return;
    if (page < 0 || page >= _swipeOrder.length) return;
    final index = _swipeOrder[page];
    if (mounted && _selectedTabIndex != index) {
      if (fromSwipe && !_suppressNextPageHaptic) {
        HapticFeedback.selectionClick();
      }
      _suppressNextPageHaptic = false;
      setState(() {
        _selectedTabIndex = index;
        if (index != 2) _catalogReturnTabIndex = null;
      });
    }
  }

  void _onTabNavigationChanged() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }


  Future<void> _openAgreementForm() async {
    if (!mounted) return;
    _selectTab(6);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await showAgreementFormSheet(context);
    if (!mounted) return;
    _workKey.currentState?.refreshAgreements();
  }

  Future<void> _openSpaceSearch() async {
    await _tabNavigatorKeys[_selectedTabIndex]!.currentState?.push<void>(
      MaterialPageRoute(
        builder: (_) => SpaceSearchScreen(
          space: _space,
          onOpenDocument: (document) => _documentsKey.currentState?.openDocumentFromSearch(
            document, navigator: _tabNavigatorKeys[_selectedTabIndex]?.currentState,
          ),
          catalogKey: _catalogTabKey,
          onOpenCatalogRecord: (record) {
            final returnTab = _selectedTabIndex;
            setState(() => _catalogReturnTabIndex = returnTab == 2 ? null : returnTab);
            _selectTab(2);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              final pageKey = switch (record['kind']?.toString()) {
                'Artist' => 'artists', 'Label' => 'labels', 'Company' => 'companies',
                'Distributor' => 'distributors', 'Publisher' => 'publishers', 'Release' => 'releases',
                'Composition' => 'compositions', 'Royalty' => 'royalties', _ => 'artists',
              };
              final destination = _catalogPageForKey(
                pageKey,
                initialSearchResult: record,
              );
              _tabNavigatorKeys[2]?.currentState?.push<void>(
                MaterialPageRoute<void>(builder: (_) => destination),
              );
            });
          },
          showEStampScanner: _selectedTabIndex == 6,
          onOpenAgreement: (record) async {
            await _workKey.currentState?.openAgreementDetails(record);
          },
        ),
      ),
    );
  }

  Widget _catalogPageForKey(
    String pageKey, {
    String? initialAction,
    Map<String, Object?>? initialSearchResult,
  }) => switch (pageKey) {
    'artists' => ArtistsScreen(initialAction: initialAction, initialSearchResult: initialSearchResult),
    'labels' => LabelsScreen(initialAction: initialAction, initialSearchResult: initialSearchResult),
    'companies' => CompaniesScreen(initialAction: initialAction, initialSearchResult: initialSearchResult),
    'publishers' => PublishersScreen(initialAction: initialAction, initialSearchResult: initialSearchResult),
    'distributors' => DistributorsScreen(initialAction: initialAction, initialSearchResult: initialSearchResult),
    'compositions' => CompositionsScreen(initialAction: initialAction, initialSearchResult: initialSearchResult),
    'contributors' => ContributorsScreen(initialAction: initialAction, initialSearchResult: initialSearchResult),
    'releases' => ReleasesScreen(initialAction: initialAction, initialSearchResult: initialSearchResult),
    'tracks' => TracksScreen(initialAction: initialAction, initialSearchResult: initialSearchResult),
    'stores_platforms' => StoresPlatformsScreen(initialAction: initialAction, initialSearchResult: initialSearchResult),
    'royalties' => RoyaltiesScreen(initialAction: initialAction, initialSearchResult: initialSearchResult),
    'territories' => const rights_pages.TerritoriesScreen(),
    _ => throw ArgumentError.value(pageKey, 'pageKey', 'Unknown management section'),
  };

  void _pushRootSpacePage(Widget page) {
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute<void>(builder: (_) => page),
    );
  }

  Future<void> _openManagement() async {
    await Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ManagementScreen(
          onOpenRightsPage: (kind) {
            if (!mounted) return;
            final Widget destination = switch (kind) {
              'territories' => const rights_pages.TerritoriesScreen(),
              'rights_holders' => const rights_pages.RightsHolderScreen(),
              'ownerships' => const rights_pages.OwnershipScreen(),
              'licenses' => const rights_pages.LicenseScreen(),
              'claims' => const rights_pages.ClaimsScreen(),
              _ => throw ArgumentError.value(kind, 'kind', 'Unknown rights page'),
            };
            _pushRootSpacePage(destination);
          },
          onOpenRightsReports: () {
            if (!mounted) return;
            _pushRootSpacePage(const rights_reports.RightsReportsScreen());
          },
          onOpenReports: () {
            if (!mounted) return;
            _pushRootSpacePage(const ReportsScreen());
          },
          onOpenRoyaltyReport: () {
            if (!mounted) return;
            _pushRootSpacePage(const RoyaltyReportsScreen());
          },
          onOpenRoyalties: () {
            if (!mounted) return;
            _pushRootSpacePage(_catalogPageForKey('royalties'));
          },
          onOpenCatalogManagement: (page) {
            if (!mounted) return;
            final target = page;
            _pushRootSpacePage(_catalogPageForKey(target));
          },
          onOpenIndustryPartnerEntity: (entity) {
            if (!mounted) return;
            final page = switch (entity) {
              'Company' => 'companies', 'Publisher' => 'publishers',
              'Label' => 'labels', 'Distributor' => 'distributors', _ => 'artists',
            };
            _pushRootSpacePage(_catalogPageForKey(page));
          },
        ),
      ),
    );
  }

  bool get _canHandleCatalogBack => _selectedTabIndex == 2 && _catalogReturnTabIndex != null;

  bool get _activeTabCanPop =>
      _tabNavigatorObservers[_selectedTabIndex]?.canPop ?? false;
  bool get _canHandleAiMusicBack =>
      _selectedTabIndex == 1 && !(_aiMusicKey.currentState?.isHomeSection ?? true);
  bool get _canHandleBack =>
      _activeTabCanPop || _canHandleCatalogBack || _canHandleAiMusicBack;

  void _handleBack() {
    if (_canHandleAiMusicBack) {
      _aiMusicKey.currentState?.selectSection(0);
      return;
    }
    final navigator = _tabNavigatorKeys[_selectedTabIndex]?.currentState;
    if (navigator?.canPop() ?? false) {
      navigator!.pop();
      return;
    }
    if (_canHandleCatalogBack) {
      _handleCatalogBack();
      return;
    }
  }

  void _handleCatalogBack() {
    if (_catalogReturnTabIndex != null) {
      final target = _catalogReturnTabIndex!;
      setState(() => _catalogReturnTabIndex = null);
      _selectTab(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final spaceTheme = Theme.of(context);
    return Theme(
      data: spaceTheme.copyWith(
        appBarTheme: spaceTheme.appBarTheme.copyWith(
          leadingWidth: 36,
          titleSpacing: _canHandleCatalogBack ? 8 : 16,
        ),
      ),
      child: PopScope<Object?>(
      canPop: !_canHandleBack,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _canHandleBack) _handleBack();
      },
      child: Scaffold(
      appBar: _activeTabCanPop ? null : AppBar(
        automaticallyImplyLeading: false,
        leading: (_canHandleCatalogBack || _canHandleAiMusicBack)
            ? IconButton(
                tooltip: 'Back to AI Music home',
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: _handleBack,
              )
            : null,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        toolbarHeight: 56,
        title: Text(_appBarTitle, style: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: Theme.of(context).colorScheme.onSurface,
        )),
        actions: [
          if (_selectedTabIndex == 1)
            PopupMenuButton<int>(
              tooltip: 'AI Music settings',
              icon: const Icon(Icons.settings_outlined),
              onSelected: (page) => _aiMusicKey.currentState?.selectSection(page),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 5, child: ListTile(contentPadding: EdgeInsets.zero, leading: Icon(Icons.record_voice_over_outlined), title: Text('Voices'))),
                PopupMenuItem(value: 6, child: ListTile(contentPadding: EdgeInsets.zero, leading: Icon(Icons.build_outlined), title: Text('Tools'))),
              ],
            ),
          IconButton(
            tooltip: 'Search My Space',
            icon: const Icon(Icons.search_rounded),
            onPressed: _openSpaceSearch,
          ),
          IconButton(
            tooltip: 'Management',
            icon: const Icon(Icons.manage_accounts_outlined),
            onPressed: _openManagement,
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(
            height: 1,
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
      ),
      bottomNavigationBar: (_selectedTabIndex == 2 &&
              !_activeTabCanPop &&
              const {
                'Companies', 'Distributors', 'Labels', 'Publishers',
                'Rights Holders', 'Ownerships', 'Licenses', 'Claims',
              }.contains(_catalogPageTitle))
          ? null
          : Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.055), blurRadius: 14, offset: const Offset(0, -3))],
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 66,
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [1, 2, 3]
                        .map((index) => Expanded(child: _navItem(index)))
                        .toList(),
                  ),
                ),
                PopupMenuButton<String>(
                    tooltip: 'Add to My Space',
                    icon: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary,
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: Icon(Icons.add_rounded, color: Theme.of(context).colorScheme.onPrimary, size: 28),
                    ),
                    onSelected: (type) {
                      if (type == 'document') {
                        _selectTab(5);
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (!mounted) return;
                          _documentsKey.currentState?.showAddDocumentForm();
                        });
                      } else if (type == 'agreement') {
                        _openAgreementForm();
                      } else if (type == 'catalog') {
                        _selectTab(2);
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (!mounted) return;
                          _tabNavigatorKeys[2]?.currentState?.push<void>(MaterialPageRoute<void>(
                            builder: (_) => _catalogPageForKey('releases', initialAction: 'add'),
                          ));
                        });
                      }
                    },
                    position: PopupMenuPosition.under,
                    offset: const Offset(0, 4),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 0, maxWidth: 140),
                    color: Theme.of(context).colorScheme.surface,
                    elevation: 8,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                      side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: .8)),
                    ),
                    itemBuilder: (_) => [
                      _addMenuItem('document', Icons.description_outlined, 'Document'),
                      _addMenuItem('agreement', Icons.handshake_outlined, 'Agreement'),
                      _addMenuItem('catalog', Icons.library_music_outlined, 'Add Record'),
                    ],
                  ),
                Expanded(
                  child: Row(
                    children: [4, 5, 6]
                        .map((index) => Expanded(child: _navItem(index)))
                        .toList(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      body: PageView(
        controller: _pageController,
        physics: const PageScrollPhysics(),
        onPageChanged: _onPageChanged,
        children: _swipeOrder.map(_buildTabNavigator).toList(),
      ),
      ),
      ),
    );
  }

  
  Widget _buildRightsTab() {
    return RightsTabScreen(
      onOpenPage: (pageKey) {
        final Widget? page = switch (pageKey) {
          'rights_holders' => const rights_pages.RightsHolderScreen(),
          'ownerships' => const rights_pages.OwnershipScreen(),
          'licenses' => const rights_pages.LicenseScreen(),
          'claims' => const rights_pages.ClaimsScreen(),
          _ => null,
        };
        if (page == null) return;
        _pushRootSpacePage(page);
      },
    );
  }

  Widget _buildTabNavigator(int index) {
    return Navigator(
      key: _tabNavigatorKeys[index],
      observers: [_tabNavigatorObservers[index]!],
      onGenerateInitialRoutes: (navigator, initialRoute) => [
        MaterialPageRoute<void>(
          settings: RouteSettings(name: 'my-space-tab-$index'),
          builder: (_) => switch (index) {
            1 => AiMusicScreen(key: _aiMusicKey),
            2 => CatalogTabScreen(
              key: _catalogTabKey,
              onOpenPage: (pageKey) {
                final page = _catalogPageForKey(pageKey);
                _pushRootSpacePage(page);
              },
            ),
            3 => const ContentIdScreen(embedded: true),
            4 => _buildRightsTab(),
            5 => SpaceDocumentsScreen(key: _documentsKey),
            6 => WorkScreen(key: _workKey),
            _ => const SizedBox.shrink(),
          },
        ),
      ],
    );
  }

  PopupMenuItem<String> _addMenuItem(String value, IconData icon, String label) {
    final colors = Theme.of(context).colorScheme;
    return PopupMenuItem<String>(
      value: value,
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: colors.primary),
          const SizedBox(width: 9),
          Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: colors.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  Widget _navItem(int index) {
    final selected = _selectedTabIndex == index;
    final icon = _tabIcons[index] ?? Icons.circle_outlined;
    final label = _tabLabels[index] ?? '';
    final color = selected ? Theme.of(context).colorScheme.primary : Theme.of(context).hintColor;
    return InkWell(
      onTap: () {
          _selectTab(index);
        },
        child: SizedBox(
          height: 66,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 22, color: color),
              const SizedBox(height: 3),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: color)),
            ],
          ),
        ),
    );
  }
}

class _SpaceTabNavigatorObserver extends NavigatorObserver {
  _SpaceTabNavigatorObserver(this.onChanged);

  final VoidCallback onChanged;

  bool get canPop => navigator?.canPop() ?? false;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    onChanged();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    onChanged();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    onChanged();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    onChanged();
  }

}


