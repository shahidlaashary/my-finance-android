import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/industry_partners/services/industry_partners_data.dart';
import 'package:my_finance/modules/space/industry_partners/services/industry_partners_service.dart';
import 'package:my_finance/modules/space/services/workspace_data_notifier.dart';
import 'package:my_finance/modules/space/screens/space_section_host.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';

/// Shared loading, filtering, selection and refresh state for partner section screens.
abstract class IndustryPartnersSectionState<T extends StatefulWidget> extends State<T> {
  Future<void> openIndustryPartnerForm(String kind, {Map<String, Object?>? existing});

  SpaceSectionHost get host => widget as SpaceSectionHost;
  final industryPartnersService = IndustryPartnersService();
  late final industryPartnersData = IndustryPartnersData(service: industryPartnersService);


  String activeTabName = 'Companies';
  bool loading = false;
  String? error;
  bool selectionMode = false;
  bool overviewSearchOpen = false;
  final Set<String> openTabSearches = {};
  final Map<String, String> tabSearchQueries = {};
  final Map<String, String> tabFilterModes = {};
  final Map<String, Set<String>> selectedRecords = {};
  final searchController = TextEditingController();
  Future<void>? _loadInProgress;

  List<Map<String, Object?>> labels = [];
  List<Map<String, Object?>> companies = [];
  List<Map<String, Object?>> publishers = [];
  List<Map<String, Object?>> distributors = [];

  bool get searchOpen => openTabSearches.contains(activeTabName);

  void updateView(VoidCallback callback) {
    if (!mounted) return;
    setState(callback);
  }

  @override
  void initState() {
    super.initState();
    WorkspaceDataNotifier.revision.addListener(_onWorkspaceDataChanged);
    activeTabName = host.initialPage;
    loadRecords().then((_) async {
      if (!mounted || loading || error != null) return;
      if (host.initialAction == 'add') {
        await openIndustryPartnerForm(_kindForPage(activeTabName));
      } else if (host.initialSearchResult != null) {
        await handleInitialSearchResult(host.initialSearchResult!);
      }
    });
  }

  String _kindForPage(String page) => switch (page) {
    'Companies' => 'Company',
    'Labels' => 'Label',
    'Publishers' => 'Publisher',
    'Distributors' => 'Distributor',
    _ => throw StateError('Unsupported Industry Partners page: $page'),
  };

  void _onWorkspaceDataChanged() {
    if (mounted) refreshRecords();
  }

  Future<void> loadRecords({bool showLoading = false}) {
    final activeLoad = _loadInProgress;
    if (activeLoad != null) return activeLoad;
    late final Future<void> nextLoad;
    nextLoad = _performLoadRecords(showLoading: showLoading).whenComplete(() {
      if (identical(_loadInProgress, nextLoad)) _loadInProgress = null;
    });
    _loadInProgress = nextLoad;
    return nextLoad;
  }

  Future<void> _performLoadRecords({bool showLoading = false}) async {
    if (!mounted) return;
    if (showLoading) updateView(() { loading = true; error = null; });
    try {
      final partners = await industryPartnersData.load();
      if (!mounted) return;
      updateView(() {
        labels = partners['labels'] as List<Map<String, Object?>>;
        companies = partners['companies'] as List<Map<String, Object?>>;
        publishers = partners['publishers'] as List<Map<String, Object?>>;
        distributors = partners['distributors'] as List<Map<String, Object?>>;
        loading = false;
        error = null;
      });
    } catch (exception) {
      if (!mounted) return;
      if (showLoading) updateView(() { error = exception.toString(); loading = false; });
    }
  }

  Future<void> refreshRecords() async {
    final activeLoad = _loadInProgress;
    if (activeLoad != null) await activeLoad;
    if (!mounted) return;
    await loadRecords(showLoading: false);
  }

  void showMessage(String value) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> handleInitialSearchResult(Map<String, Object?> result) async {
    final row = result['row'] as Map<String, Object?>;
    final kind = result['kind']?.toString() ?? '';
    await openIndustryPartnerSearchResult(kind, row);
  }

  Future<void> openIndustryPartnerSearchResult(String kind, Map<String, Object?> row);

  Widget? industryPartnerPage(String page);

  void toggleSearch() {
    updateView(() {
      if (searchOpen) {
        openTabSearches.remove(activeTabName);
        searchController.clear();
        tabSearchQueries.remove(activeTabName);
      } else {
        openTabSearches.add(activeTabName);
        searchController.text = tabSearchQueries[activeTabName] ?? '';
      }
    });
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: host.showAppBar ? SpaceAppBar(
        title: Text(activeTabName),
        actions: [
          IconButton(
            tooltip: searchOpen ? 'Close search' : 'Search $activeTabName',
            icon: Icon(searchOpen ? Icons.close_rounded : Icons.search_rounded),
            onPressed: toggleSearch,
          ),
          IconButton(
            tooltip: 'Add ${_kindForPage(activeTabName)}',
            icon: const Icon(Icons.add),
            onPressed: () => openIndustryPartnerForm(_kindForPage(activeTabName)),
          ),
        ],
      ) : null,
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
              ? Center(child: Text(error!))
              : industryPartnerPage(activeTabName) ?? const SizedBox.shrink(),
    );
  }

  @override
  void dispose() {
    WorkspaceDataNotifier.revision.removeListener(_onWorkspaceDataChanged);
    searchController.dispose();
    super.dispose();
  }
}
