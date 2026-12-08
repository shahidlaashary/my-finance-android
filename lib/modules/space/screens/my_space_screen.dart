import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:my_finance/modules/space/screens/space_pdf_reader_screen.dart';
import 'package:my_finance/modules/space/screens/space_tools_screen.dart';
import 'package:my_finance/modules/space/screens/space_documents_screen.dart';
import 'package:my_finance/modules/space/screens/work_screen.dart';
import 'package:my_finance/modules/space/screens/agreements_screen.dart';
import 'package:my_finance/modules/space/screens/my_space_management_screen.dart';
import 'package:my_finance/modules/studio/presentation/dashboard/dashboard_screen.dart';
import 'package:my_finance/modules/space/catalog/catalogue_screen.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import 'package:my_finance/modules/space/services/space_documents_service.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;

const IconData books_space_outlined = Icons.menu_book_rounded;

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
  final _overviewKey = GlobalKey<_OverviewScreenState>();
  late Future<List<Map<String, Object?>>> _bookItems;
  int _selectedTabIndex = 0;
  bool _suppressNextPageHaptic = false;
  late final PageController _pageController;
  static const List<int> _swipeOrder = [0, 1, 2, 5, 3, 4];
  int? _catalogueReturnTabIndex;
  bool _returnToManagement = false;
  String _catalogueSectionTitle = 'Catalog';

  // Shared labels keep the bottom navigation and AppBar in sync.
  static const Map<int, String> _tabLabels = {
    0: 'Overview',
    1: 'Books',
    2: 'Docs',
    3: 'Studio',
    4: 'Work',
    5: 'Catalog',
  };

  static const Map<int, IconData> _tabIcons = {
    0: books_space_outlined,
    1: Icons.menu_book_outlined,
    2: Icons.description_outlined,
    3: Icons.fingerprint,
    4: Icons.work_outline_rounded,
    5: Icons.library_music_outlined,
  };

  String get _appBarTitle => _selectedTabIndex == 5
      ? _catalogueSectionTitle
      : (_tabLabels[_selectedTabIndex] ?? 'My Space');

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
    if (page < 0) return;
    if (index == 5) {
      _catalogueReturnTabIndex = null;
      _returnToManagement = false;
      _catalogueKey.currentState?.showCatalogueOverview();
    }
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
    if (index == 5) {
      _catalogueReturnTabIndex = null;
      _returnToManagement = false;
      _catalogueKey.currentState?.showCatalogueOverview();
    }
    if (mounted && _selectedTabIndex != index) {
      if (fromSwipe && !_suppressNextPageHaptic) {
        HapticFeedback.selectionClick();
      }
      _suppressNextPageHaptic = false;
      setState(() => _selectedTabIndex = index);
    }
  }

  void _refresh() {
    _bookItems = _space.getItems(fileType: 'book');
    _overviewKey.currentState?.refresh(bookItems: _bookItems);
  }

  Future<List<Map<String, Object?>>> _refreshBooks() {
    final next = _space.getItems(fileType: 'book');
    if (mounted) setState(() => _bookItems = next);
    return next;
  }

  Future<void> _openAgreementForm() async {
    if (!mounted) return;
    _selectTab(4);
    await Navigator.push(context, MaterialPageRoute(
      builder: (_) => const AgreementFormScreen(),
    ));
    if (!mounted) return;
    _workKey.currentState?.refreshAgreements();
  }

  Future<void> _openSpaceSearch() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => _SpaceSearchScreen(
          space: _space,
          onOpen: _openItem,
          onOpenDocument: (document) => _documentsKey.currentState?.openDocumentFromSearch(document),
          catalogueKey: _catalogueKey,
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

  Future<void> _openItem(Map<String, Object?> item) async {
    final path = item['file_path'] as String;
    if (!await File(path).exists()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('This space file is missing.')));
      return;
    }
    final extension = p.extension(path).toLowerCase();
    if (extension == '.pdf') {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => SpacePdfReaderScreen(item: item)));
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
    await Navigator.push(context, MaterialPageRoute(
      builder: (_) => ManagementScreen(
        catalogueKey: _catalogueKey,
        onOpenCatalogEntity: (entity) {
          if (!mounted) return;
          _catalogueReturnTabIndex = _selectedTabIndex;
          _returnToManagement = true;
          _selectTab(5);
          _catalogueKey.currentState?.openCatalogManagement(entity);
        },
      ),
    ));
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: _selectedTabIndex == 5 &&
                ((_catalogueKey.currentState?.canGoBack ?? false) || _returnToManagement || _catalogueReturnTabIndex != null)
            ? IconButton(
                tooltip: 'Back',
                icon: const Icon(Icons.arrow_back),
                onPressed: () {
                  if (_catalogueKey.currentState?.canGoBack ?? false) {
                    _catalogueKey.currentState?.goBack();
                  } else if (_returnToManagement) {
                    setState(() => _returnToManagement = false);
                    _openManagement();
                  } else if (_catalogueReturnTabIndex != null) {
                    final target = _catalogueReturnTabIndex!;
                    _catalogueReturnTabIndex = null;
                    _selectTab(target);
                  }
                },
              )
            : null,
        title: Text(_appBarTitle),
        actions: [
          IconButton(tooltip: 'Search My Space', icon: const Icon(Icons.search_rounded), onPressed: _openSpaceSearch),
          IconButton(
            tooltip: 'Management',
            icon: const Icon(Icons.manage_accounts_outlined),
            onPressed: _openManagement,
          ),
        ],
      ),
      bottomNavigationBar: Container(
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
                    children: [0, 1, 2]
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
                        _documentsKey.currentState?.showAddDocumentForm();
                      } else if (type == 'agreement') {
                        _openAgreementForm();
                      } else if (type == 'catalogue') {
                        _catalogueKey.currentState?.openAddSheet();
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
                      _addMenuItem('catalogue', Icons.library_music_outlined, 'Add Catalog'),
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
      body: PageView.builder(
        controller: _pageController,
        physics: const PageScrollPhysics(),
        onPageChanged: _onPageChanged,
        itemCount: _swipeOrder.length,
        itemBuilder: (context, page) {
          final index = _swipeOrder[page];
          return _MySpaceKeepAlivePage(
            key: ValueKey('my-space-tab-$index'),
            child: switch (index) {
              0 => _OverviewScreen(
                key: _overviewKey,
                space: _space,
                catalogueKey: _catalogueKey,
                bookItems: _bookItems,
                onRefreshBooks: _refreshBooks,
                onOpenBook: _openItem,
                onOpenDocument: (doc) => _documentsKey.currentState?.openDocumentFromSearch(doc),
              ),
              1 => _buildItems(_bookItems),
              2 => SpaceDocumentsScreen(key: _documentsKey),
              3 => const DashboardScreen(),
              4 => WorkScreen(key: _workKey),
              5 => CatalogueScreen(
                key: _catalogueKey,
                onSectionChanged: (title) {
                  if (!mounted || _catalogueSectionTitle == title) return;
                  setState(() => _catalogueSectionTitle = title);
                },
              ),
              _ => const SizedBox.shrink(),
            },
          );
        },
      ),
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

class _MySpaceKeepAlivePage extends StatefulWidget {
  const _MySpaceKeepAlivePage({super.key, required this.child});

  final Widget child;

  @override
  State<_MySpaceKeepAlivePage> createState() => _MySpaceKeepAlivePageState();
}

class _MySpaceKeepAlivePageState extends State<_MySpaceKeepAlivePage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class _SpaceSearchScreen extends StatefulWidget {
  const _SpaceSearchScreen({required this.space, required this.onOpen, required this.onOpenDocument, required this.catalogueKey});
  final MySpaceService space;
  final Future<void> Function(Map<String, Object?> item) onOpen;
  final void Function(SpaceDocumentModel document) onOpenDocument;
  final GlobalKey<CatalogueScreenState> catalogueKey;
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
      if (_type == 'All' || _type == 'document') {
        final documents = await SpaceDocumentsService.instance.getDocuments(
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

  Future<void> _showFilters() async {
    await showModalBottomSheet<void>(
      context: context, showDragHandle: true,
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
        onTap: () {
          Navigator.pop(context);
          widget.catalogueKey.currentState?.openSearchResult(record);
        },
      );
    }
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
        onTap: () { Navigator.pop(context); widget.onOpenDocument(document); },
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
          Navigator.pop(context);
          showModalBottomSheet<void>(
            context: context, isScrollControlled: true, showDragHandle: true,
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
              suffixIcon: _controller.text.isEmpty ? null : IconButton(
                tooltip: 'Clear search',
                onPressed: () { _controller.clear(); _onQueryChanged(''); },
                icon: const Icon(Icons.close_rounded),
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


class _OverviewScreen extends StatefulWidget {
  const _OverviewScreen({
    super.key,
    required this.space,
    required this.catalogueKey,
    required this.bookItems,
    required this.onRefreshBooks,
    required this.onOpenBook,
    required this.onOpenDocument,
  });
  final MySpaceService space;
  final GlobalKey<CatalogueScreenState> catalogueKey;
  final Future<List<Map<String, Object?>>> bookItems;
  final Future<List<Map<String, Object?>>> Function() onRefreshBooks;
  final Future<void> Function(Map<String, Object?>) onOpenBook;
  final void Function(SpaceDocumentModel) onOpenDocument;
  @override
  State<_OverviewScreen> createState() => _OverviewScreenState();
}
class _OverviewScreenState extends State<_OverviewScreen> {
  late Future<List<Map<String, Object?>>> _future;
  @override
  void initState() {
    super.initState();
    _future = _load(bookItems: widget.bookItems);
  }
  Future<void> refresh({Future<List<Map<String, Object?>>>? bookItems}) async {
    if (!mounted) return;
    final next = _load(bookItems: bookItems ?? widget.onRefreshBooks());
    setState(() => _future = next);
    await next;
  }
  Future<List<Map<String, Object?>>> _load({
    required Future<List<Map<String, Object?>>> bookItems,
  }) async {
    await Future<void>.delayed(Duration.zero);
    final values = await Future.wait<dynamic>([
      bookItems,
      SpaceDocumentsService.instance.getDocuments(),
      widget.space.getAgreements(),
      widget.catalogueKey.currentState?.getOverviewRecords() ?? Future.value(<Map<String, Object?>>[]),
    ]);
    final rows = <Map<String, Object?>>[];
    for (final item in values[0] as List<Map<String, Object?>>) {
      rows.add({'type':'Books','title':item['title'] ?? item['file_name'] ?? 'Book','subtitle':'Book','date':item['added_at'],'book':item});
    }
    for (final doc in values[1] as List<SpaceDocumentModel>) {
      rows.add({'type':'Docs','title':doc.title,'subtitle':doc.category,'date':doc.updatedAt.toIso8601String(),'document':doc});
    }
    for (final row in values[2] as List<Map<String, Object?>>) {
      final title=(row['template_title_snapshot']?.toString().trim().isNotEmpty ?? false)?row['template_title_snapshot'].toString():row['title']?.toString() ?? 'Agreement';
      rows.add({'type':'Agreements','title':title,'subtitle':[row['category'],row['status'],row['party_one'],row['party_two']].whereType<Object>().join(' • '),'date':row['updated_at'] ?? row['created_at'],'agreement':row});
    }
    for (final item in values[3] as List<Map<String, Object?>>) {
      final source=item['row'] as Map<String,Object?>?;
      rows.add({'type':'Catalog','title':item['title'] ?? 'Catalog record','subtitle':item['kind'] ?? 'Catalog','date':source?['updated_at'] ?? source?['created_at'],'catalogue':item});
    }
    rows.sort((x,y)=>(DateTime.tryParse(y['date']?.toString() ?? '') ?? DateTime(1970)).compareTo(DateTime.tryParse(x['date']?.toString() ?? '') ?? DateTime(1970)));
    return rows;
  }
  IconData _icon(String type)=>switch(type){'Books'=>Icons.menu_book_outlined,'Docs'=>Icons.description_outlined,'Agreements'=>Icons.handshake_outlined,_=>Icons.library_music_outlined};
  Future<void> _open(Map<String,Object?> row) async {
    if(row['book'] is Map<String,Object?>){await widget.onOpenBook(row['book'] as Map<String,Object?>);}
    else if(row['document'] is SpaceDocumentModel){widget.onOpenDocument(row['document'] as SpaceDocumentModel);}
    else if(row['catalogue'] is Map<String,Object?>){await widget.catalogueKey.currentState?.openSearchResult(row['catalogue'] as Map<String,Object?>);}
    else {
      final agreement=row['agreement'] as Map<String,Object?>?;
      if(agreement==null||!mounted)return;
      await showModalBottomSheet<void>(context:context,showDragHandle:true,builder:(ctx)=>SafeArea(child:Padding(padding:const EdgeInsets.all(20),child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[
        Text(row['title'].toString(),style:Theme.of(ctx).textTheme.titleLarge),const SizedBox(height:12),
        for(final field in <String,String>{'Status':'status','Category':'category','First Party':'party_one','Second Party':'party_two','Agreement Date':'agreement_date','End Date':'end_date','Description':'description'}.entries)
          if((agreement[field.value]?.toString() ?? '').trim().isNotEmpty)
            Padding(padding:const EdgeInsets.only(bottom:10),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(field.key,style:Theme.of(ctx).textTheme.labelMedium),Text(agreement[field.value].toString())])),
      ])))));
    }
  }
  @override
  Widget build(BuildContext context)=>FutureBuilder<List<Map<String,Object?>>>(future:_future,builder:(context,snapshot){
    if(snapshot.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());
    if(snapshot.hasError)return Center(child:TextButton.icon(onPressed:refresh,icon:const Icon(Icons.refresh),label:const Text('Unable to load Overview. Retry')));
    final all=snapshot.data ?? <Map<String,Object?>>[];
    final counts={for(final type in const ['Books','Docs','Agreements','Catalog'])type:all.where((r)=>r['type']==type).length};
    final recent=all.take(5).toList();final colors=Theme.of(context).colorScheme;
    Widget tile(Map<String,Object?> row)=>ListTile(dense:true,leading:CircleAvatar(child:Icon(_icon(row['type'].toString()))),title:Text(row['title'].toString(),maxLines:1,overflow:TextOverflow.ellipsis),subtitle:Text(row['type'].toString()+' • '+(row['subtitle']?.toString() ?? ''),maxLines:2,overflow:TextOverflow.ellipsis),onTap:()=>_open(row));
    Widget metric(String type,IconData icon)=>Expanded(child:Card(margin:EdgeInsets.zero,child:Padding(padding:const EdgeInsets.all(10),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Icon(icon,color:colors.primary),const SizedBox(height:5),Text((counts[type] ?? 0).toString(),style:Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight:FontWeight.bold)),Text(type,style:Theme.of(context).textTheme.labelSmall)]))));
    Widget heading(String title,String subtitle)=>Padding(padding:const EdgeInsets.only(bottom:9),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight:FontWeight.bold)),Text(subtitle,style:Theme.of(context).textTheme.bodySmall?.copyWith(color:colors.onSurfaceVariant))]));
    return RefreshIndicator(onRefresh: refresh, child:ListView(physics:const AlwaysScrollableScrollPhysics(),padding:const EdgeInsets.fromLTRB(16,12,16,24),children:[
      Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(borderRadius:BorderRadius.circular(18),gradient:const LinearGradient(colors:[Color(0xFF10283C),Color(0xFF1F5667),Color(0xFF267B7A)])),child:Row(children:[
        const Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('My Space',style:TextStyle(color:Colors.white,fontSize:18,fontWeight:FontWeight.bold)),Text('Your library and records at a glance',style:TextStyle(color:Colors.white70))])),
        Column(crossAxisAlignment:CrossAxisAlignment.end,children:[Text(all.length.toString(),style:const TextStyle(color:Colors.white,fontSize:27,fontWeight:FontWeight.bold)),const Text('TOTAL RECORDS',style:TextStyle(color:Colors.white70,fontSize:9))])
      ])),
      const SizedBox(height:14),Row(children:[metric('Books',Icons.menu_book_outlined),const SizedBox(width:8),metric('Docs',Icons.description_outlined)]),
      const SizedBox(height:8),Row(children:[metric('Agreements',Icons.handshake_outlined),const SizedBox(width:8),metric('Catalog',Icons.library_music_outlined)]),
      const SizedBox(height:20),heading('Recent Activity','Latest added and updated records'),
      Card(margin:EdgeInsets.zero,child:recent.isEmpty?const Padding(padding:EdgeInsets.all(20),child:Text('Your recent activity will appear here.')):Column(children:recent.asMap().entries.map((e)=>Column(children:[tile(e.value),if(e.key!=recent.length-1)const Divider(height:1)])).toList())),

    ]));
  });
}