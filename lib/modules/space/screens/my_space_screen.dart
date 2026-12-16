import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:my_finance/modules/space/screens/space_pdf_reader_screen.dart';
import 'package:my_finance/modules/space/screens/space_tools_screen.dart';
import 'package:my_finance/modules/space/screens/space_documents_screen.dart';
import 'package:my_finance/modules/space/services/documents_service.dart';
import 'package:my_finance/modules/space/screens/work_screen.dart';
import 'package:my_finance/modules/space/screens/agreements_screen.dart';
import 'package:my_finance/modules/space/screens/e_stamp_scanner_screen.dart';
import 'package:my_finance/modules/space/screens/my_space_management_screen.dart';
import 'package:my_finance/modules/studio/presentation/ai_music/ai_music_screen.dart';
import 'package:my_finance/modules/space/content_id/presentation/content_id_screen.dart';
import 'package:my_finance/modules/space/catalog/catalogue_screen.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;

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
  final _catalogueKey = GlobalKey<CatalogueScreenState>();
  final Map<int, GlobalKey<NavigatorState>> _tabNavigatorKeys = {
    for (final index in const [1, 2, 3, 4, 5, 6]) index: GlobalKey<NavigatorState>(),
  };
  late final Map<int, _SpaceTabNavigatorObserver> _tabNavigatorObservers = {
    for (final index in const [1, 2, 3, 4, 5, 6])
      index: _SpaceTabNavigatorObserver(_onTabNavigationChanged),
  };
  late Future<List<Map<String, Object?>>> _bookItems;
  int _selectedTabIndex = 1;
  bool _suppressNextPageHaptic = false;
  late final PageController _pageController;
  static const List<int> _swipeOrder = [1, 2, 3, 6, 5, 4];
  int? _catalogueReturnTabIndex;
  String _catalogueSectionTitle = 'Catalog';

  // Shared labels keep the bottom navigation and AppBar in sync.
  static const Map<int, String> _tabLabels = {
    1: 'Books',
    2: 'Docs',
    3: 'Studio',
    4: 'Work',
    5: 'Catalog',
    6: 'C-ID',
  };

  static const Map<int, IconData> _tabIcons = {
    1: Icons.menu_book_outlined,
    2: Icons.description_outlined,
    3: Icons.graphic_eq,
    4: Icons.work_outline_rounded,
    5: Icons.library_music_outlined,
    6: Icons.fingerprint_rounded,
  };

  String get _appBarTitle => _selectedTabIndex == 5
      ? _catalogueSectionTitle
      : (_selectedTabIndex == 6
          ? 'Content ID'
          : (_tabLabels[_selectedTabIndex] ?? 'My Space'));

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: 0);
    _refresh();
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
        if (index != 5) _catalogueReturnTabIndex = null;
      });
    }
  }

  void _onTabNavigationChanged() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  void _refresh() {
    _bookItems = _space.getItems(fileType: 'book');
  }

  Future<void> _openAgreementForm() async {
    if (!mounted) return;
    _selectTab(4);
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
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
                  : height * .94,
            ),
            child: Container(
              decoration: BoxDecoration(
                color: Theme.of(sheet).colorScheme.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: const AgreementFormScreen(),
            ),
          ),
        );
      },
    );
    if (!mounted) return;
    _workKey.currentState?.refreshAgreements();
  }

  Future<void> _openSpaceSearch() async {
    await _tabNavigatorKeys[_selectedTabIndex]!.currentState?.push<void>(
      MaterialPageRoute(
        builder: (_) => _SpaceSearchScreen(
          space: _space,
          onOpen: (item) => _openItem(item, navigator: _tabNavigatorKeys[_selectedTabIndex]?.currentState),
          onOpenDocument: (document) => _documentsKey.currentState?.openDocumentFromSearch(
            document, navigator: _tabNavigatorKeys[_selectedTabIndex]?.currentState,
          ),
          catalogueKey: _catalogueKey,
          onOpenCatalogueRecord: (record) {
            final returnTab = _selectedTabIndex;
            setState(() => _catalogueReturnTabIndex = returnTab == 5 ? null : returnTab);
            _selectTab(5);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _catalogueKey.currentState?.openSearchResult(record);
            });
          },
          showEStampScanner: _selectedTabIndex == 4,
          onOpenAgreement: (record) async {
            await _workKey.currentState?.openAgreementDetails(record);
          },
        ),
      ),
    );
  }

  Future<void> _addFile() async {
    const allowed = ['pdf'];
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowMultiple: true,
        withData: false,
        allowedExtensions: allowed,
      );
      if (result == null || result.files.isEmpty) return;
      var added = 0;
      final failures = <String>[];
      for (final picked in result.files) {
        final path = picked.path;
        if (path == null) { failures.add(picked.name); continue; }
        try { await _space.addFile(File(path), picked.name); added++; }
        catch (_) { failures.add(picked.name); }
      }
      if (!mounted) return;
      setState(_refresh);
      final message = failures.isEmpty ? '$added file(s) imported successfully.' : '$added imported; ' + failures.length.toString() + ' failed: ' + failures.take(3).join(', ');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Unable to add file: $e')));
    }
  }

  Future<void> _openItem(Map<String, Object?> item, {NavigatorState? navigator}) async {
    final path = item['file_path'] as String;
    if (!await File(path).exists()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('This space file is missing.')));
      return;
    }
    final extension = p.extension(path).toLowerCase();
    if (extension == '.pdf') {
      await (navigator ?? _tabNavigatorKeys[1]!.currentState)?.push<void>(MaterialPageRoute<void>(builder: (_) => SpacePdfReaderScreen(item: item)));
    } else {
      await OpenFilex.open(path);
    }
    if (mounted) setState(() => _bookItems = _space.getItems(fileType: 'book'));
  }

  Future<void> _moveItemToFolder(Map<String, Object?> item) async {
    final folders = await _space.getCollections();
    if (!mounted) return;
    if (folders.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Create a folder first in Space Tools.')));
      return;
    }
    final current = item['collection_id'] as int?;
    final selected = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Move to folder'),
        children: folders.map((folder) => SimpleDialogOption(
          onPressed: () => Navigator.pop(context, folder['id'] as int),
          child: Row(children: [
            const Icon(Icons.folder_outlined),
            const SizedBox(width: 12),
            Expanded(child: Text(folder['name'] as String)),
            if (current == folder['id']) const Icon(Icons.check, color: Colors.green),
          ]),
        )).toList(),
      ),
    );
    if (selected == null) return;
    await _space.moveItemToCollection(item['id'] as int, selected);
    if (mounted) {
      setState(_refresh);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('File moved to folder.')));
    }
  }

  Future<void> _deleteItem(Map<String, Object?> item) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove from My Space?'),
        content: Text('“${item['title']}” will be removed from this device.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remove')),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await _space.deleteItem(item);
      if (mounted) setState(_refresh);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Unable to remove file: $e')));
    }
  }

  Widget _buildItems(Future<List<Map<String, Object?>>> future) {
    return _buildBookList(future);
  }

  Widget _buildBookList(Future<List<Map<String, Object?>>> future) {
    final colors = Theme.of(context).colorScheme;
    return FutureBuilder<List<Map<String, Object?>>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Unable to load My Space: ${snapshot.error}')));
        final items = snapshot.data ?? [];
        if (items.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Icon(Icons.menu_book_rounded, size: 26, color: colors.onPrimaryContainer),
                  ),
                  const SizedBox(height: 9),
                  Text('Books', textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text('Add PDF books to your space.',
                    maxLines: 1, softWrap: false, textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
                  const SizedBox(height: 11),
                  FilledButton.icon(
                    onPressed: _addFile,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Add Book'),
                  ),
                ],
              ),
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),          itemBuilder: (context, index) {            final item = items[index];
            final size = (item['file_size'] as int) / (1024 * 1024);
            final progress = (item['last_page'] as int? ?? 1) > 1
                ? ' • Page ${item['last_page']}' : '';
            return Card(
              child: ListTile(
                onTap: () => _openItem(item),
                leading: CircleAvatar(
                  backgroundColor: colors.primaryContainer,
                  child: Icon(Icons.menu_book_rounded, color: colors.onPrimaryContainer),
                ),
                title: Text(item['title'] as String, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text('Book • ${size.toStringAsFixed(1)} MB$progress', maxLines: 2),
                trailing: PopupMenuButton<String>(
                  useRootNavigator: true,
                  onSelected: (value) {
                    if (value == 'open') _openItem(item);
                    if (value == 'delete') _deleteItem(item);
                    if (value == 'folder') _moveItemToFolder(item);
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'open', child: Text('Open')),
                    PopupMenuItem(value: 'folder', child: Text('Move to folder')),
                    PopupMenuItem(value: 'delete', child: Text('Remove')),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _openManagement() async {
    final originTab = _selectedTabIndex;
    await _tabNavigatorKeys[originTab]!.currentState?.push<void>(
      MaterialPageRoute(
        builder: (_) => ManagementScreen(
          catalogueKey: _catalogueKey,
          onOpenRightsSection: (kind) {
            if (!mounted) return;
            final section = switch (kind) {
              'Rights Holder' => 'Rights Holders',
              'Ownership' => 'Ownerships',
              'License' => 'Licenses',
              'Claim' => 'Claims',
              _ => null,
            };
            if (section == null) return;
            _tabNavigatorKeys[originTab]?.currentState?.push<void>(
              MaterialPageRoute<void>(
                builder: (_) => CatalogueScreen(initialSection: section, showAppBar: true),
              ),
            );
          },
          onOpenRoyaltyReport: () {
            if (!mounted) return;
            _tabNavigatorKeys[originTab]?.currentState?.push<void>(
              MaterialPageRoute<void>(
                builder: (_) => const CatalogueScreen(
                  initialSection: 'Royalties',
                  openRoyaltyReportsOnStart: true,
                  showAppBar: true,
                ),
              ),
            );
          },
          onOpenCatalogManagement: (section) {
            if (!mounted) return;
            final target = switch (section) {
              'Artists' => 'Artists',
              'Compositions' => 'Compositions',
              'Releases' => 'Releases',
              'Tracks' => 'Tracks',
              'Contributors' => 'Contributors',
              'Territories' => 'Territories',
              'Stores / Platforms' => 'Stores / Platforms',
              _ => 'Catalog',
            };
            _tabNavigatorKeys[originTab]?.currentState?.push<void>(
              MaterialPageRoute<void>(
                builder: (_) => CatalogueScreen(initialSection: target, showAppBar: true),
              ),
            );
          },
          onOpenCatalogEntity: (entity) {
            if (!mounted) return;
            final section = switch (entity) {
              'Company' => 'Companies',
              'Publisher' => 'Publishers',
              'Label' => 'Labels',
              'Distributor' => 'Distributors',
              _ => 'Catalog',
            };
            _tabNavigatorKeys[originTab]?.currentState?.push<void>(
              MaterialPageRoute<void>(
                builder: (_) => CatalogueScreen(initialSection: section, showAppBar: true),
              ),
            );
          },
        ),
      ),
    );
  }

  bool get _canHandleCatalogueBack => _selectedTabIndex == 5 &&
      ((_catalogueKey.currentState?.canGoBack ?? false) ||
          _catalogueReturnTabIndex != null);

  bool get _activeTabCanPop =>
      _tabNavigatorObservers[_selectedTabIndex]?.canPop ?? false;
  bool get _canHandleBack => _activeTabCanPop || _canHandleCatalogueBack;

  void _handleBack() {
    final navigator = _tabNavigatorKeys[_selectedTabIndex]?.currentState;
    if (navigator?.canPop() ?? false) {
      navigator!.pop();
      return;
    }
    if (_canHandleCatalogueBack) {
      _handleCatalogueBack();
      return;
    }
  }

  void _handleCatalogueBack() {
    if (_catalogueKey.currentState?.canGoBack ?? false) {
      _catalogueKey.currentState?.goBack();
    } else if (_catalogueReturnTabIndex != null) {
      final target = _catalogueReturnTabIndex!;
      setState(() => _catalogueReturnTabIndex = null);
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
          titleSpacing: _canHandleCatalogueBack ? 8 : 16,
        ),
      ),
      child: PopScope<Object?>(
      canPop: !_canHandleBack,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _canHandleBack) _handleBack();
      },
      child: Scaffold(
      appBar: (_selectedTabIndex == 3 || _activeTabCanPop) ? null : AppBar(
        automaticallyImplyLeading: false,
        leading: _canHandleCatalogueBack
            ? IconButton(
                tooltip: 'Back',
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
      bottomNavigationBar: _selectedTabIndex == 3
          ? null
          : (_selectedTabIndex == 5 &&
              !_activeTabCanPop &&
              const {
                'Companies', 'Distributors', 'Labels', 'Publishers',
                'Rights Holders', 'Ownerships', 'Licenses', 'Claims',
              }.contains(_catalogueSectionTitle))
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
                    children: [1, 2, 6]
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
                        _selectTab(2);
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (!mounted) return;
                          _documentsKey.currentState?.showAddDocumentForm();
                        });
                      } else if (type == 'agreement') {
                        _openAgreementForm();
                      } else if (type == 'catalogue') {
                        _selectTab(5);
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (!mounted) return;
                          _catalogueKey.currentState?.openAddSheet();
                        });
                      } else {
                        _addFile();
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
                      _addMenuItem('book', Icons.menu_book_outlined, 'Add Book'),
                      _addMenuItem('document', Icons.description_outlined, 'Add Document'),
                      _addMenuItem('agreement', Icons.handshake_outlined, 'Add Agmt'),
                      _addMenuItem('catalogue', Icons.library_music_outlined, 'Add Record'),
                    ],
                  ),
                Expanded(
                  child: Row(
                    children: [5, 3, 4]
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

  
  Widget _buildTabNavigator(int index) {
    return Navigator(
      key: _tabNavigatorKeys[index],
      observers: [_tabNavigatorObservers[index]!],
      onGenerateInitialRoutes: (navigator, initialRoute) => [
        MaterialPageRoute<void>(
          settings: RouteSettings(name: 'my-space-tab-$index'),
          builder: (_) => switch (index) {
            1 => _buildItems(_bookItems),
            2 => SpaceDocumentsScreen(key: _documentsKey),
            3 => const AiMusicScreen(),
            4 => WorkScreen(key: _workKey),
            5 => CatalogueScreen(
              key: _catalogueKey,
              onSectionChanged: (title) {
                if (!mounted || _catalogueSectionTitle == title) return;
                setState(() => _catalogueSectionTitle = title);
              },
            ),
            6 => const ContentIdScreen(embedded: true),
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
  const _SpaceSearchScreen({required this.space, required this.onOpen, required this.onOpenDocument, required this.catalogueKey, required this.onOpenCatalogueRecord, required this.showEStampScanner, required this.onOpenAgreement});
  final MySpaceService space;
  final Future<void> Function(Map<String, Object?> item) onOpen;
  final void Function(SpaceDocumentModel document) onOpenDocument;
  final GlobalKey<CatalogueScreenState> catalogueKey;
  final void Function(Map<String, Object?> record) onOpenCatalogueRecord;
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
    'All': 'All', 'book': 'Books', 'document': 'Docs', 'agreements': 'Agreements', 'catalogue': 'Catalog',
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
      if (_type == 'All' || _type == 'book') {
        final items = await widget.space.getItems(fileType: 'book');
        for (final item in items) {
          final searchable = [item['title'], item['file_name'], item['file_path']]
              .whereType<Object>().join(' ');
          if (_containsAllTerms(searchable, q)) results.add(_SpaceSearchResult.book(item));
        }
      }
      if (_type == 'All' || _type == 'agreements') {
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
      if (_type == 'All' || _type == 'catalogue') {
        final catalogueRecords = await widget.catalogueKey.currentState
            ?.searchCatalogueRecords(q) ?? <Map<String, Object?>>[];
        for (final record in catalogueRecords) {
          results.add(_SpaceSearchResult.catalogue(record));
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
    if (result.catalogue != null) {
      final record = result.catalogue!;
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
        onTap: () => widget.onOpenCatalogueRecord(record),
      );
    }
    if (result.section != null) {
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
    final item = result.item!;
    return ListTile(
      leading: const CircleAvatar(child: Icon(Icons.menu_book_rounded)),
      title: Text(item['title']?.toString() ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: const Text('Book'),
      onTap: () { Navigator.pop(context); widget.onOpen(item); },
    );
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
  final Map<String, Object?>? item;
  final SpaceDocumentModel? document;
  final Map<String, Object?>? record;
  final Map<String, Object?>? catalogue;
  final String? section;
  const _SpaceSearchResult._({this.item, this.document, this.record, this.catalogue, this.section});
  factory _SpaceSearchResult.book(Map<String, Object?> item) => _SpaceSearchResult._(item: item);
  factory _SpaceSearchResult.document(SpaceDocumentModel document) => _SpaceSearchResult._(document: document);
  factory _SpaceSearchResult.record(Map<String, Object?> record, String section) =>
      _SpaceSearchResult._(record: record, section: section);
  factory _SpaceSearchResult.catalogue(Map<String, Object?> record) =>
      _SpaceSearchResult._(catalogue: record);
  String get title => document?.title ?? catalogue?['title']?.toString() ?? record?['title']?.toString() ?? item?['title']?.toString() ?? '';
}
