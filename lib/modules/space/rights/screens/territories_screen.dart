import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';
import '../services/rights_management_service.dart';

/// Manages the territory catalog used by rights ownership and licensing records.
class TerritoriesScreen extends StatefulWidget {
  const TerritoriesScreen({super.key});

  @override
  State<TerritoriesScreen> createState() => _TerritoriesScreenState();
}

class _TerritoriesScreenState extends State<TerritoriesScreen> {
  final _service = RightsManagementService();
  late Future<List<Map<String, Object?>>> _records = _loadRecords();
  final _searchController = TextEditingController();
  bool _searchOpen = false;
  String _searchQuery = '';

  Future<List<Map<String, Object?>>> _loadRecords() async {
    await _service.ensureDefaultTerritories();
    return _service.territories();
  }

  void _onAppDataChanged() {
    if (mounted) _refresh();
  }

  @override
  void initState() {
    super.initState();
    AppRefreshController.revision.addListener(_onAppDataChanged);
  }

  Future<void> _refresh() async {
    final rows = await _loadRecords();
    if (!mounted) return;
    setState(() => _records = Future.value(rows));
  }

  Future<void> _edit({Map<String, Object?>? record, String initialType = 'region'}) async {
    final nameController = TextEditingController(text: record?['name']?.toString() ?? '');
    String type = record?['territory_type']?.toString() ?? initialType;
    String? parent = record?['parent_region']?.toString();
    final current = await _records;
    final regions = current.where((row) => row['territory_type'] == 'region')
        .map((row) => row['name'].toString()).toList();
    if (type == 'country' && parent == null && regions.isNotEmpty) parent = regions.first;
    final formKey = GlobalKey<FormState>();
    try {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: Text(record == null ? appText(context, 'Add Territory', 'علاقہ شامل کریں') : appText(context, 'Edit Territory', 'علاقے میں ترمیم کریں')),
            content: SizedBox(
              width: 360,
              child: Form(
                key: formKey,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextFormField(
                    controller: nameController,
                    autofocus: true,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(labelText: appText(context, 'Name', 'نام')),
                    validator: (value) => value == null || value.trim().isEmpty ? appText(context, 'Name is required', 'نام درج کرنا ضروری ہے') : null,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: type,
                    decoration: InputDecoration(labelText: appText(context, 'Type', 'قسم')),
                    items: [
                      DropdownMenuItem(value: 'region', child: Text(appText(context, 'Region', 'علاقہ'))),
                      DropdownMenuItem(value: 'country', child: Text(appText(context, 'Country', 'ملک'))),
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
                      decoration: InputDecoration(labelText: appText(context, 'Region', 'علاقہ')),
                      items: regions.map((region) => DropdownMenuItem(value: region, child: Text(region))).toList(),
                      onChanged: (value) => setDialogState(() => parent = value),
                      validator: (value) => value == null ? appText(context, 'Select a region', 'علاقہ منتخب کریں') : null,
                    ),
                  ],
                ]),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(appText(context, 'Cancel', 'منسوخ کریں'))),
              FilledButton(
                onPressed: () async {
                  if (!formKey.currentState!.validate()) return;
                  try {
                    await _service.saveTerritory(
                      id: record?['id']?.toString(),
                      name: nameController.text,
                      type: type,
                      parentRegion: parent,
                    );
                    if (dialogContext.mounted) Navigator.pop(dialogContext);
                    await _refresh();
                  } catch (error) {
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${appText(context, 'Unable to save territory', 'Unable to save territory')}: $error')));
                  }
                },
                child: Text(appText(context, 'Save', 'Save')),
              ),
            ],
          ),
        ),
      );
    } finally {
      nameController.dispose();
    }
  }

  Future<void> _delete(Map<String, Object?> row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(appText(context, 'Delete Territory?', 'Delete Territory?')),
        content: Text('${appText(context, 'Delete', 'حذف کریں')} ${row['name']}? ${appText(context, 'If it is a region, its country entries will also be deleted.', 'If it is a region, its country entries will also be deleted.')}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(appText(context, 'Cancel', 'منسوخ کریں'))),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(appText(context, 'Delete', 'حذف کریں'))),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _service.deleteTerritory(row['id'].toString());
      await _refresh();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${appText(context, 'Unable to delete territory', 'Unable to delete territory')}: $error')));
    }
  }

  @override
  void dispose() {
    AppRefreshController.revision.removeListener(_onAppDataChanged);
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: SpaceAppBar(
        title: _searchOpen
            ? TextField(
                controller: _searchController,
                autofocus: true,
                onChanged: (value) => setState(() => _searchQuery = value),
                decoration: InputDecoration(hintText: appText(context, 'Search Territories', 'Search Territories'), border: InputBorder.none),
              )
            : Text(appText(context, 'Territories', 'Territories')),
        actions: [
          IconButton(
            tooltip: _searchOpen ? appText(context, 'Close search', 'تلاش بند کریں') : appText(context, 'Search Territories', 'علاقے تلاش کریں'),
            icon: Icon(_searchOpen ? Icons.close_rounded : Icons.search_rounded),
            onPressed: () => setState(() {
              _searchOpen = !_searchOpen;
              if (!_searchOpen) { _searchQuery = ''; _searchController.clear(); }
            }),
          ),
          PopupMenuButton<String>(
            tooltip: appText(context, 'Add Territory', 'Add Territory'),
            icon: const Icon(Icons.add),
            onSelected: (type) => _edit(initialType: type),
            itemBuilder: (_) => [
              PopupMenuItem(value: 'region', child: ListTile(contentPadding: EdgeInsets.zero, leading: Icon(Icons.add_location_alt_outlined), title: Text(appText(context, 'Add Region', 'Add Region')))),
              PopupMenuItem(value: 'country', child: ListTile(contentPadding: EdgeInsets.zero, leading: Icon(Icons.flag_outlined), title: Text(appText(context, 'Add Country', 'Add Country')))),
            ],
          ),
        ],
      ),
      body: FutureBuilder<List<Map<String, Object?>>>(
        future: _records,
        builder: (context, snapshot) {
          // Keep existing records/empty state visible during background refresh.
          if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(appText(context, 'Territories could not be loaded.', 'علاقے لوڈ نہیں ہو سکے۔')),
            TextButton.icon(onPressed: _refresh, icon: const Icon(Icons.refresh), label: Text(appText(context, 'Retry', 'دوبارہ کوشش کریں'))),
          ]));
          final rows = snapshot.data ?? const <Map<String, Object?>>[];
          final query = _searchQuery.trim().toLowerCase();
          final visible = rows.where((row) => query.isEmpty ||
              '${row['name']} ${row['territory_type']} ${row['parent_region']}'.toLowerCase().contains(query)).toList();
          if (visible.isEmpty) return Center(child: Text(rows.isEmpty ? appText(context, 'No territories yet.', 'ابھی کوئی علاقہ موجود نہیں۔') : appText(context, 'No matching territories.', 'کوئی مماثل علاقہ نہیں ملا۔')));
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 12, AppPagePadding.defaultHorizontal, 96),
              itemCount: visible.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final row = visible[index];
                final isRegion = row['territory_type'] == 'region';
                return Card(
                  margin: EdgeInsets.zero,
                  child: ListTile(
                    leading: CircleAvatar(child: Icon(isRegion ? Icons.public_outlined : Icons.flag_outlined)),
                    title: Text(row['name']?.toString() ?? ''),
                    subtitle: Text(isRegion ? appText(context, 'Region', 'علاقہ') : '${appText(context, 'Country', 'ملک')} • ${row['parent_region'] ?? '—'}'),
                    trailing: PopupMenuButton<String>(
                      onSelected: (action) { if (action == 'edit') _edit(record: row); if (action == 'delete') _delete(row); },
                      itemBuilder: (_) => [
                        PopupMenuItem(value: 'edit', child: ListTile(dense: true, leading: Icon(Icons.edit_outlined), title: Text(appText(context, 'Edit', 'ترمیم کریں')))),
                        PopupMenuItem(value: 'delete', child: ListTile(dense: true, leading: Icon(Icons.delete_outline), title: Text(appText(context, 'Delete', 'حذف کریں')))),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
