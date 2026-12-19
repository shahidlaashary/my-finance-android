import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:my_finance/modules/space/screens/space_documents_screen.dart';
import 'package:my_finance/modules/space/services/documents_service.dart';
import 'package:my_finance/modules/space/screens/work_screen.dart';
import 'package:my_finance/modules/space/screens/agreements_screen.dart';
import 'package:my_finance/modules/space/screens/e_stamp_scanner_screen.dart';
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
          : (_tabLabels[_selectedTabIndex] ?? 'My Space'));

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
        builder: (_) => _SpaceSearchScreen(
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
                            builder: (_) => _catalogPageForKey('artists', initialAction: 'add'),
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

class _SpaceSearchScreen extends StatefulWidget {
  const _SpaceSearchScreen({required this.space, required this.onOpenDocument, required this.catalogKey, required this.onOpenCatalogRecord, required this.showEStampScanner, required this.onOpenAgreement});
  final MySpaceService space;
  final void Function(SpaceDocumentModel document) onOpenDocument;
  final GlobalKey<CatalogTabScreenState> catalogKey;
  final void Function(Map<String, Object?> record) onOpenCatalogRecord;
  final bool showEStampScanner;
  final Future<void> Function(Map<String, Object?> agreement) onOpenAgreement;
  @override
  State<_SpaceSearchScreen> createState() => _SpaceSearchScreenState();
}
class _SpaceSearchScreenState extends State<_SpaceSearchScreen> {
  final _controller = TextEditingController();
  Timer? _debounce;
  List<_SpaceSearchResult> _results = [];
  String _type = 'All';
  String _documentCategory = 'All';  String _documentStatusFilter = 'All';
  bool _loading = false;
  String? _error;
  int _request = 0;
  static const _types = <String, String>{
    'All': 'All', 'document': 'Docs', 'agreements': 'Agreements', 'catalog': 'Catalog',
  };
  static const _categories = [
    'All', 'Personal', 'Vehicle', 'Education', 'Property',
    'Financial', 'Bills & Receipts', 'Business', 'Other',
  ];
  static const _documentStatusOptions = ['All', 'Favorites', 'Expiring Soon', 'Expired'];

  @override
  void dispose() { _debounce?.cancel(); _controller.dispose(); super.dispose(); }

  String _normalise(String value) => value.toLowerCase()
      .replaceAll(RegExp(r'[\u200c\u200d]'), '')
      .replaceAll(RegExp(r'\s+'), ' ').trim();

  bool _containsAllTerms(String value, String search) {
    final text = _normalise(value);
    return _normalise(search).split(' ').where((term) => term.isNotEmpty).every(text.contains);
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    if (value.trim().isEmpty) {
      setState(() { _request++; _results = []; _loading = false; _error = null; });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 250), _runSearch);
  }

  Future<void> _runSearch() async {
    final q = _controller.text.trim();
    if (q.isEmpty) return;
    final request = ++_request;
    setState(() { _loading = true; _error = null; });
    try {
      final results = <_SpaceSearchResult>[];
      if (_type == 'All' || _type == 'document') {
        final documents = await DocumentsService.instance.getDocuments(
          category: _documentCategory, filter: _documentStatusFilter,
        );
        for (final document in documents) {
          final searchable = [
            document.title, document.documentNumber, document.category, document.notes,
            document.issueDate?.toIso8601String() ?? '',
            document.expiryDate?.toIso8601String() ?? '',
          ].join(' ');
          if (_containsAllTerms(searchable, q)) results.add(_SpaceSearchResult.document(document));
        }
      }
      if (_type == 'All' || _type == 'agreements') {
        final records = await widget.space.getAgreements();
        for (final record in records) {
          final searchable = [
            record['title'], record['category'], record['party_one'], record['party_two'],
            record['status'], record['start_date'], record['end_date'],
            record['description'], record['notes'],
          ].whereType<Object>().join(' ');
          if (_containsAllTerms(searchable, q)) results.add(_SpaceSearchResult.record(record, 'agreements'));
        }
      }
      if (_type == 'All' || _type == 'catalog') {
        final catalogRecords = await widget.catalogKey.currentState
            ?.searchCatalogRecords(q) ?? <Map<String, Object?>>[];
        for (final record in catalogRecords) {
          results.add(_SpaceSearchResult.catalog(record));
        }
      }
      results.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      if (!mounted || request != _request) return;
      setState(() { _results = results; _loading = false; });
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() { _loading = false; _error = 'Search could not be completed. Please try again.'; });
    }
  }

  void _changeType(String value) {
    setState(() => _type = value);
    if (_controller.text.trim().isNotEmpty) _runSearch();
  }

  Future<void> _openEStampScanner() async {
    final scanned = await Navigator.push<EStampScanResult>(
      context,
      MaterialPageRoute(builder: (_) => const EStampScannerScreen()),
    );
    if (scanned == null || !mounted) return;

    try {
      if (scanned.isQrCode) {
        final agreement = await widget.space.getAgreementByEStampId(scanned.value);
        if (!mounted) return;
        if (agreement == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No matching E-Stamp Agreement found in this application.')),
          );
          return;
        }
        Navigator.pop(context);
        await widget.onOpenAgreement(agreement);
        return;
      }

      final vendor = await widget.space.getEStampVendorByBarcode(scanned.value);
      if (!mounted) return;
      if (vendor == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No matching Vendor Information found for this barcode.')),
        );
        return;
      }
      await showModalBottomSheet<void>(
        context: context,
      useRootNavigator: true,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (sheetContext) {
          final fields = <String, String>{
            'Vendor Name': 'vendor_name',
            'City': 'city',
            'Province': 'province',
            'Province Code': 'province_code',
            'City Code': 'city_code',
            'Barcode Serial': 'barcode_value',
          };
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Vendor Information', style: Theme.of(sheetContext).textTheme.titleLarge),
                  const SizedBox(height: 14),
                  for (final field in fields.entries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(field.key, style: Theme.of(sheetContext).textTheme.labelMedium),
                          const SizedBox(height: 3),
                          Text(vendor[field.value]?.toString() ?? '—'),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to process the scanned code: $error')),
      );
    }
  }

  Future<void> _showFilters() async {
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true, showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Document filters', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 14),
              Text('Category', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: _categories.map((value) => ChoiceChip(
                label: Text(value), selected: _documentCategory == value,
                onSelected: (_) => setSheetState(() => _documentCategory = value),
              )).toList()),
              const SizedBox(height: 16),
              Text('Status', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: _documentStatusOptions.map((value) => ChoiceChip(
                label: Text(value), selected: _documentStatusFilter == value,
                onSelected: (_) => setSheetState(() => _documentStatusFilter = value),
              )).toList()),
              const SizedBox(height: 18),
              Row(children: [
                TextButton(onPressed: () => setSheetState(() {
                  _documentCategory = 'All'; _documentStatusFilter = 'All';
                }), child: const Text('Reset')),
                const Spacer(),
                FilledButton(onPressed: () {
                  Navigator.pop(sheetContext);
                  if (_controller.text.trim().isNotEmpty) _runSearch();
                  setState(() {});
                }, child: const Text('Apply')),
              ]),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _buildResult(_SpaceSearchResult result) {
    if (result.document != null) {
      final document = result.document!;
      final detail = [
        document.category,
        if (document.documentNumber.isNotEmpty) document.documentNumber,
        if (document.isFavorite) 'Favorite',
      ].join(' • ');
      return ListTile(
        leading: const CircleAvatar(child: Icon(Icons.description_outlined)),
        title: Text(document.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis),
        onTap: () => widget.onOpenDocument(document),
      );
    }
    if (result.catalog != null) {
      final record = result.catalog!;
      final kind = record['kind']?.toString() ?? 'Catalog';
      final detail = record['subtitle']?.toString() ?? kind;
      final icon = switch (kind) {
        'Artist' => Icons.person_outline,
        'Label' => Icons.label_outline,
        'Company' => Icons.business_outlined,
        'Distributor' => Icons.local_shipping_outlined,
        'Release' => Icons.album_outlined,
        'Composition' => Icons.library_music_outlined,
        'Royalty' => Icons.payments_outlined,
        _ => Icons.library_music_outlined,
      };
      return ListTile(
        leading: CircleAvatar(child: Icon(icon)),
        title: Text(record['title']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text('Catalog • $detail', maxLines: 2, overflow: TextOverflow.ellipsis),
        onTap: () => widget.onOpenCatalogRecord(record),
      );
    }
    if (result.page != null) {
      final record = result.record!;
      const isAgreement = true;
      final detail = [
        record['category'], record['status'],
        if (isAgreement) record['party_one'], if (isAgreement) record['party_two'],
      ].whereType<Object>().where((v) => v.toString().trim().isNotEmpty).join(' • ');
      return ListTile(
        leading: const CircleAvatar(child: Icon(Icons.handshake_outlined)),
        title: Text(record['title']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text('Agreement' + (detail.isEmpty ? '' : ' • ' + detail),
            maxLines: 2, overflow: TextOverflow.ellipsis),
        onTap: () {
          showModalBottomSheet<void>(
            context: context,
      useRootNavigator: true, isScrollControlled: true, showDragHandle: true,
            builder: (ctx) => SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                child: SingleChildScrollView(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(record['title']?.toString() ?? '', style: Theme.of(ctx).textTheme.titleLarge),
                    const SizedBox(height: 12),
                    for (final field in <String, String>{
                      'Category': 'category', 'Status': 'status',
                      'First Party': 'party_one', 'Second Party': 'party_two',
                      'Start Date': 'start_date', 'End Date': 'end_date',
                      'Description': 'description', 'Notes': 'notes',
                    }.entries)
                      if ((record[field.value]?.toString() ?? '').trim().isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(field.key, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 3),
                            Text(record[field.value].toString()),
                          ]),
                        ),
                  ],
                )),
              ),
            ),
          );
        },
      );
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Search My Space'),
        actions: [IconButton(
          tooltip: 'Document filters', onPressed: _showFilters,
          icon: const Icon(Icons.tune_rounded),
        )],
      ),
      body: Column(children: [
        Padding(          padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
          child: TextField(
            controller: _controller, autofocus: true, onChanged: _onQueryChanged,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) { _debounce?.cancel(); _runSearch(); },
            decoration: InputDecoration(              hintText: 'Search My Space',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.showEStampScanner)
                    IconButton(
                      tooltip: 'Scan E-Stamp Barcode or QR Code',
                      onPressed: _openEStampScanner,
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                    ),
                  if (_controller.text.isNotEmpty)
                    IconButton(
                      tooltip: 'Clear search',
                      onPressed: () { _controller.clear(); _onQueryChanged(''); },
                      icon: const Icon(Icons.close_rounded),
                    ),
                ],
              ),
              isDense: true, filled: true,
              fillColor: colors.surfaceContainerHighest.withValues(alpha: .45),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            ),
          ),
        ),
        SizedBox(
          height: 42,
          child: ListView(
            scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12),
            children: _types.entries.map((entry) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: ChoiceChip(
                label: Text(entry.value), selected: _type == entry.key,
                onSelected: (_) => _changeType(entry.key), visualDensity: VisualDensity.compact,
              ),
            )).toList(),
          ),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: _loading ? const Center(child: CircularProgressIndicator())
              : _error != null ? Center(child: Text(_error!))
              : _controller.text.trim().isEmpty ? const SizedBox.shrink()
              : _results.isEmpty ? const Center(child: Text('No matching items found.'))
              : ListView.separated(
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  itemCount: _results.length,
                  separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
                  itemBuilder: (_, index) => _buildResult(_results[index]),
                ),
        ),
      ]),
    );
  }
}

class _SpaceSearchResult {
  final SpaceDocumentModel? document;
  final Map<String, Object?>? record;
  final Map<String, Object?>? catalog;
  final String? page;
  const _SpaceSearchResult._({this.document, this.record, this.catalog, this.page});
  factory _SpaceSearchResult.document(SpaceDocumentModel document) => _SpaceSearchResult._(document: document);
  factory _SpaceSearchResult.record(Map<String, Object?> record, String page) =>
      _SpaceSearchResult._(record: record, page: page);
  factory _SpaceSearchResult.catalog(Map<String, Object?> record) =>
      _SpaceSearchResult._(catalog: record);
  String get title => document?.title ?? catalog?['title']?.toString() ?? record?['title']?.toString() ?? '';
}
