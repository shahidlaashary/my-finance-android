import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import '../services/rights_management_service.dart';
import '../widgets/rights_forms.dart';

/// Lists and manages rights claims, including their status and supporting evidence.
class ClaimsScreen extends StatefulWidget {
  const ClaimsScreen({super.key});
  @override
  State<ClaimsScreen> createState() => _ClaimsScreenState();
}

class _ClaimsScreenState extends State<ClaimsScreen> {
  final _service = RightsManagementService();
  late Future<List<Map<String, Object?>>> _records = _loadRecords();
  final _searchController = TextEditingController();
  bool _searchOpen = false;
  String _searchQuery = '';

  Future<List<Map<String, Object?>>> _loadRecords() => _service.claims();
  void _onAppDataChanged() {
    if (mounted) _refresh();
  }

  @override
  void initState() {
    super.initState();
    AppRefreshController.revision.addListener(_onAppDataChanged);
  }

  Future<void> _refresh() async { final rows = await _loadRecords(); if (!mounted) return; setState(() => _records = Future.value(rows)); }

  String _title(Map<String, Object?> row) => row['title']?.toString() ?? 'Rights claim';
  String _subtitle(Map<String, Object?> row) => '${row['claim_type'] ?? 'Claim'} • ${row['status'] ?? 'draft'} • ${row['evidence_count'] ?? 0} evidence';

  Future<void> _openForm({Map<String, Object?>? record}) async {
    await AppBottomSheet.show<void>(
      context: context,
      useSharedSurface: true, useRootNavigator: true, isScrollControlled: true,
      useSafeArea: true, showDragHandle: true, backgroundColor: Colors.transparent,
      manageKeyboardInsets: true,
      builder: (_) => _ClaimsScreenEntry(record: record),
    );
    if (mounted) await _refresh();
  }

  Future<void> _delete(Map<String, Object?> row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(appText(context, 'Delete record?', 'ریکارڈ حذف کریں؟')),
        content: Text(appText(context, 'Are you sure you want to delete this record? This cannot be undone.', 'کیا آپ واقعی یہ ریکارڈ حذف کرنا چاہتے ہیں؟ یہ عمل واپس نہیں ہو سکتا۔')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(appText(context, 'Cancel', 'منسوخ کریں'))),
          FilledButton.tonal(onPressed: () => Navigator.pop(dialogContext, true), child: Text(appText(context, 'Delete', 'حذف کریں'))),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _service.deleteClaim(row['id'].toString());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(appText(context, 'Record deleted.', 'ریکارڈ حذف کر دیا گیا۔'))));
      await _refresh();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${appText(context, 'Could not delete record', 'ریکارڈ حذف نہیں ہو سکا')}: $error')));
    }
  }

  @override
  void dispose() { AppRefreshController.revision.removeListener(_onAppDataChanged); _searchController.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: SpaceAppBar(
        title: _searchOpen
          ? TextField(controller: _searchController, autofocus: true,
              onChanged: (value) => setState(() => _searchQuery = value),
              decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(hintText: appText(context, 'Search Claim', 'دعویٰ تلاش کریں'),)))
          : Text(appText(context, 'Claims', 'دعویٰ جات')),
        actions: [
          IconButton(
            tooltip: _searchOpen ? 'Close search' : 'Search Claim',
            icon: Icon(_searchOpen ? Icons.close_rounded : Icons.search_rounded),
            onPressed: () => setState(() { _searchOpen = !_searchOpen; if (!_searchOpen) { _searchQuery = ''; _searchController.clear(); } }),
          ),
          IconButton(tooltip: appText(context, 'Add Claim', 'دعویٰ شامل کریں'), icon: const Icon(Icons.add), onPressed: () => _openForm()),
        ],
      ),
      body: FutureBuilder<List<Map<String, Object?>>>(
        future: _records,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(appText(context, 'Records could not be loaded.', 'ریکارڈ لوڈ نہیں ہو سکے۔')),
            TextButton.icon(onPressed: _refresh, icon: const Icon(Icons.refresh), label: Text(appText(context, 'Retry', 'دوبارہ کوشش کریں'))),
          ]));
          final rows = snapshot.data ?? const <Map<String, Object?>>[];
          final query = _searchQuery.trim().toLowerCase();
          final visible = rows.where((row) => query.isEmpty || ('${_title(row)} ${_subtitle(row)} ${row.values.join(' ')}').toLowerCase().contains(query)).toList();
          if (rows.isEmpty) return LayoutBuilder(
            builder: (context, constraints) => RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.zero,
                children: [
                  SizedBox(
                    height: constraints.maxHeight,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.gavel_rounded, size: 42, color: Theme.of(context).colorScheme.primary),
                            const SizedBox(height: AppBottomSheet.fieldVerticalGap),
                            Text(appText(context, 'No claim records yet', 'ابھی کوئی دعویٰ موجود نہیں'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
                            const SizedBox(height: 18),
                            FilledButton.icon(onPressed: () => _openForm(), icon: const Icon(Icons.add), label: Text(appText(context, 'Add Claim', 'دعویٰ شامل کریں'))),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
          if (visible.isEmpty) return Center(child: Text(appText(context, 'No matching claim records.', 'کوئی مماثل دعویٰ نہیں ملا۔')));
          return RefreshIndicator(onRefresh: _refresh, child: ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 12, AppPagePadding.defaultHorizontal, 96),
            itemCount: visible.length, separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final row = visible[index];
              final editable = row['status'] == 'draft';
              return Card(margin: EdgeInsets.zero, child: ListTile(
                leading: CircleAvatar(child: Icon(Icons.gavel_rounded)),
                title: Text(_title(row), maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(_subtitle(row), maxLines: 2, overflow: TextOverflow.ellipsis),
                trailing: PopupMenuButton<String>(
                  onSelected: (action) { if (action == 'edit') _openForm(record: row); if (action == 'delete') _delete(row); },
                  itemBuilder: (_) => [
                    if (editable) PopupMenuItem(value: 'edit', child: ListTile(dense: true, leading: Icon(Icons.edit_outlined), title: Text(appText(context, 'Edit', 'ترمیم کریں')))),
                    if (editable) PopupMenuItem(value: 'delete', child: ListTile(dense: true, leading: Icon(Icons.delete_outline), title: Text(appText(context, 'Delete', 'حذف کریں')))),
                    if (!editable) PopupMenuItem(enabled: false, child: Text(appText(context, 'Submitted claims are locked', 'جمع کرائے گئے دعوے مقفل ہیں'))),
                  ],
                ),
              ));
            },
          ));
        },
      ),
    );
  }
}

class _ClaimsScreenEntry extends StatefulWidget {
  const _ClaimsScreenEntry({this.record});
  final Map<String, Object?>? record;
  @override
  State<_ClaimsScreenEntry> createState() => _ClaimsScreenEntryState();
}

class _ClaimsScreenEntryState extends State<_ClaimsScreenEntry> {
  final _service = RightsManagementService();
  List<Map<String, Object?>> _holders = [];
  bool _loading = true;
  bool _saving = false;
  @override
  void initState() {
    super.initState();
    AppRefreshController.revision.addListener(_onAppDataChanged);
    _load();
  }
  void _onAppDataChanged() {
    if (mounted) _load();
  }
  Future<void> _load() async {
    try { final rows = await _service.holders(); if (!mounted) return; setState(() { _holders = rows; _loading = false; }); }
    catch (error) { if (!mounted) return; setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${appText(context, 'Could not load Rights Holders', 'حقوق کے مالکان لوڈ نہیں ہو سکے')}: $error'))); }
  }
  String? _nullable(Object? value) { final text = value?.toString().trim() ?? ''; return text.isEmpty ? null : text; }
  Map<String, Object?> _initialValues() { final r = widget.record ?? const <String, Object?>{}; return {'claimType': r['claim_type'], 'assetType': r['asset_type'], 'assetId': r['asset_id'], 'claimant': r['claimant_name'], 'respondent': r['respondent_name'], 'title': r['title'], 'description': r['description'], 'priority': r['priority']}; }
  Future<void> _save(Map<String, Object?> data) async {
    if (_saving) return;
    setState(() => _saving = true);
    final id = widget.record?['id']?.toString();
    try {
      final claimType = data['claimType'] as String; final assetType = data['assetType'] as String; final assetId = data['assetId'] as String; final claimant = data['claimant'] as String; final respondent = _nullable(data['respondent']); final title = data['title'] as String; final description = data['description'] as String; final priority = data['priority'] as String;
      if (id == null) { await _service.createClaim(claimType: claimType, assetType: assetType, assetId: assetId, claimantName: claimant, respondentName: respondent, title: title, description: description, priority: priority); } else { await _service.updateClaim(claimId: id, claimType: claimType, assetType: assetType, assetId: assetId, claimantName: claimant, respondentName: respondent, title: title, description: description, priority: priority); }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(id == null ? 'Record added successfully.' : 'Changes saved successfully.')));
      Navigator.of(context).pop();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${appText(context, 'Save failed', 'محفوظ نہیں ہو سکا')}: $error')));
    } finally { if (mounted) setState(() => _saving = false); }
  }
  @override
  void dispose() {
    AppRefreshController.revision.removeListener(_onAppDataChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.record != null;
    return Column(children: [
      AppBottomSheet.header(title: '${editing ? 'Edit' : 'Add'} Claim',
        onClose: () => Navigator.of(context).pop(),
        titleStyle: Theme.of(context).textTheme.titleLarge),
      Expanded(child: _loading ? const Center(child: CircularProgressIndicator()) : SafeArea(top: false,
        child: RightsForms(kind: 'Claim', holders: _holders, initialValues: _initialValues(), isEditing: editing, onSave: _save))),
    ]);
  }
}
