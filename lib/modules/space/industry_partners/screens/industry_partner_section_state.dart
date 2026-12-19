import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/catalog/screens/catalog_section_state.dart' show CatalogSectionHost;
import 'package:my_finance/modules/space/catalog/services/catalog_service.dart';
import 'package:my_finance/modules/space/catalog/services/catalog_management_data.dart';
import 'package:my_finance/modules/space/catalog/services/composition_service.dart';
import 'package:my_finance/modules/space/catalog/services/royalty_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';
import 'package:my_finance/modules/space/industry_partners/services/industry_partners_data.dart';
import 'package:my_finance/modules/space/industry_partners/services/industry_partners_service.dart';
import 'package:my_finance/modules/space/industry_partners/actions/industry_partner_form_actions.dart';

abstract class IndustryPartnersSectionState<T extends StatefulWidget> extends State<T> {
  CatalogSectionHost get host => widget as CatalogSectionHost;
  final service = CatalogService();
  final industryPartnersService = IndustryPartnersService();
  late final industryPartnersData = IndustryPartnersData(service: industryPartnersService);
  late final catalogManagementData = CatalogManagementData(
    catalog: service,
    compositions: CompositionService(),
    royalties: RoyaltyService(),
    mediaLibrary: MediaLibraryService(),
  );

  String activeTabName = 'Companies';
  bool loading = true;
  String? error;
  bool selectionMode = false;
  bool overviewSearchOpen = false;
  final Set<String> openTabSearches = {};
  final Map<String, String> tabSearchQueries = {};
  final Map<String, String> tabFilterModes = {};
  final Map<String, Set<String>> selectedRecords = {};
  final searchController = TextEditingController();

  List<Map<String, Object?>> artists = [];
  List<Map<String, Object?>> labels = [];
  List<Map<String, Object?>> companies = [];
  List<Map<String, Object?>> publishers = [];
  List<Map<String, Object?>> distributors = [];
  List<Map<String, Object?>> releases = [];
  List<Map<String, Object?>> platforms = [];
  List<Map<String, Object?>> audioFiles = [];

  bool get searchOpen => openTabSearches.contains(activeTabName);

  void updateView(VoidCallback callback) {
    if (!mounted) return;
    setState(callback);
  }

  @override
  void initState() {
    super.initState();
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

  Future<void> loadRecords() async {
    if (!mounted) return;
    updateView(() { loading = true; error = null; });
    try {
      final results = await Future.wait<Map<String, Object?>>([
        industryPartnersData.load(),
        catalogManagementData.load(),
      ]);
      if (!mounted) return;
      final partners = results[0];
      final catalog = results[1];
      updateView(() {
        labels = partners['labels'] as List<Map<String, Object?>>;
        companies = partners['companies'] as List<Map<String, Object?>>;
        publishers = partners['publishers'] as List<Map<String, Object?>>;
        distributors = partners['distributors'] as List<Map<String, Object?>>;
        artists = catalog['artists'] as List<Map<String, Object?>>;
        releases = catalog['releases'] as List<Map<String, Object?>>;
        platforms = catalog['platforms'] as List<Map<String, Object?>>;
        audioFiles = catalog['audioFiles'] as List<Map<String, Object?>>;
        loading = false;
      });
    } catch (exception) {
      if (!mounted) return;
      updateView(() { error = exception.toString(); loading = false; });
    }
  }

  Future<void> refreshRecords() => loadRecords();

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

  Future<List<Map<String, Object?>>> createCompanyReference(String name) async {
    await industryPartnersService.createCompany(name);
    final updated = await industryPartnersService.companies();
    if (mounted) updateView(() => companies = updated);
    return updated;
  }

  Future<List<Map<String, Object?>>> createPublisherReference(String name) async {
    await industryPartnersService.createPublisher(name);
    final updated = await industryPartnersService.publishers();
    if (mounted) updateView(() => publishers = updated);
    return updated;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: host.showAppBar ? AppBar(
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
    searchController.dispose();
    super.dispose();
  }
}
