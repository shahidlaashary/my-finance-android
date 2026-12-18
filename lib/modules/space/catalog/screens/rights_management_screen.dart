import 'package:flutter/material.dart';
import 'package:my_finance/core/widgets/app_form_sheet.dart';
import 'catalog_section_screen.dart';
import '../widgets/rights_forms.dart';
import '../services/rights_management_service.dart';
import 'rights_reports_screen.dart';

/// Separate administration entry for maintaining rights records.
class RightsManagementScreen extends StatelessWidget {
  const RightsManagementScreen({super.key, this.onOpenSection});

  final ValueChanged<String>? onOpenSection;

  static const _sections = <({String title, String kind, IconData icon})>[
    (title: 'Rights Holders', kind: 'Rights Holder', icon: Icons.people_outline_rounded),
    (title: 'Ownerships', kind: 'Ownership', icon: Icons.verified_user_outlined),
    (title: 'Licenses', kind: 'License', icon: Icons.description_outlined),
    (title: 'Claims', kind: 'Claim', icon: Icons.gavel_rounded),
    (title: 'Territories', kind: 'Territory', icon: Icons.public_outlined),
  ];

  static const _sectionKindsByKey = <String, String>{
    'rights_holders': 'Rights Holder',
    'ownerships': 'Ownership',
    'licenses': 'License',
    'claims': 'Claim',
  };

  static Widget? sectionPageForKey(String sectionKey, {bool embedded = false}) {
    final kind = _sectionKindsByKey[sectionKey];
    if (kind == null) return null;
    return _RightsSectionScreen(kind: kind, embedded: embedded);
  }

  static Widget sectionPage(String kind, {bool embedded = false}) =>
      _RightsSectionScreen(kind: kind, embedded: embedded);

  static Future<void> openSectionEntry(BuildContext context, String kind) async {
    await AppFormSheet.show<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Colors.transparent,
      manageKeyboardInsets: true,
      builder: (_) => _RightsEntryScreen(kind: kind),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Rights Management')),
      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        itemCount: _sections.length + 1,
        separatorBuilder: (_, __) => const SizedBox(height: 9),
        itemBuilder: (context, index) {
          if (index == _sections.length) {
            return Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: const Icon(Icons.analytics_outlined),
                title: const Text('Reports'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const RightsReportsScreen()),
                ),
              ),
            );
          }
          final section = _sections[index];
          return Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              leading: Icon(section.icon, color: Theme.of(context).colorScheme.primary),
              title: Text(section.title),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () {
                final callback = onOpenSection;
                if (callback != null) {
                  callback(section.kind);
                } else {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => section.kind == 'Territory'
                          ? CatalogSectionScreen.sectionPageForKey('territories')!
                          : sectionPage(section.kind),
                    ),
                  );
                }
              },
            ),
          );
        },
      ),
    );
  }
}

class _RightsSectionScreen extends StatefulWidget {
  const _RightsSectionScreen({required this.kind, this.embedded = false});
  final String kind;
  final bool embedded;

  @override
  State<_RightsSectionScreen> createState() => _RightsSectionScreenState();
}

class _RightsSectionScreenState extends State<_RightsSectionScreen> {
  final _service = RightsManagementService();
  late Future<List<Map<String, Object?>>> _records;
  final _searchController = TextEditingController();
  bool _searchOpen = false;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _records = _loadRecords();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<List<Map<String, Object?>>> _loadRecords() {
    switch (widget.kind) {
      case 'Rights Holder': return _service.holders();
      case 'Ownership': return _service.ownerships();
      case 'License': return _service.licenses();
      default: return _service.claims();
    }
  }

  Future<void> _refresh() async {
    final next = _loadRecords();
    setState(() => _records = next);
    await next;
  }

  Future<void> _openForm({Map<String, Object?>? record}) async {
    await AppFormSheet.show<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Colors.transparent,
      manageKeyboardInsets: true,
      builder: (sheetContext) {
        return _RightsEntryScreen(kind: widget.kind, record: record);
      },
    );
    if (mounted) await _refresh();
  }

  Future<void> _delete(Map<String, Object?> row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete record?'),
        content: Text('Are you sure you want to delete this ${widget.kind.toLowerCase()} record? This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton.tonal(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final id = row['id'].toString();
      switch (widget.kind) {
        case 'Rights Holder': await _service.deleteHolder(id); break;
        case 'Ownership': await _service.deleteOwnership(id); break;
        case 'License': await _service.deleteLicense(id); break;
        case 'Claim': await _service.deleteClaim(id); break;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Record deleted.')));
      await _refresh();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not delete record: $error')));
    }
  }

  String _title(Map<String, Object?> row) {
    switch (widget.kind) {
      case 'Rights Holder': return row['name']?.toString() ?? 'Rights Holder';
      case 'Ownership': return row['holder_name']?.toString() ?? 'Ownership record';
      case 'License': return row['licensee']?.toString() ?? 'License record';
      default: return row['title']?.toString() ?? 'Rights claim';
    }
  }

  String _subtitle(Map<String, Object?> row) {
    switch (widget.kind) {
      case 'Rights Holder': return row['holder_type']?.toString() ?? 'Rights Holder';
      case 'Ownership': return '${row['asset_type'] ?? 'Asset'} • ${row['share_percent'] ?? 0}% • ${row['territory'] ?? 'Worldwide'}';
      case 'License': return '${row['licensor'] ?? ''} → ${row['licensee'] ?? ''} • ${row['status'] ?? 'active'}';
      default: return '${row['claim_type'] ?? 'Claim'} • ${row['status'] ?? 'draft'} • ${row['evidence_count'] ?? 0} evidence';
    }
  }

  IconData get _icon => switch (widget.kind) {
    'Rights Holder' => Icons.person_outline_rounded,
    'Ownership' => Icons.verified_user_outlined,
    'License' => Icons.description_outlined,
    _ => Icons.gavel_rounded,
  };

  bool _claimEditable(Map<String, Object?> row) => widget.kind != 'Claim' || row['status'] == 'draft';

  @override
  Widget build(BuildContext context) {
    final content = FutureBuilder<List<Map<String, Object?>>>(
      future: _records,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) {
          return Center(child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('Records could not be loaded.'),
              const SizedBox(height: 8),
              Text(snapshot.error.toString(), textAlign: TextAlign.center),
              TextButton.icon(onPressed: _refresh, icon: const Icon(Icons.refresh), label: const Text('Retry')),
            ]),
          ));
        }
        final rows = snapshot.data ?? const <Map<String, Object?>>[];
        final query = _searchQuery.trim().toLowerCase();
        final visibleRows = query.isEmpty
            ? rows
            : rows.where((row) {
                final searchable = [
                  _title(row),
                  _subtitle(row),
                  ...row.values.map((value) => value?.toString() ?? ''),
                ].join(' ').toLowerCase();
                return searchable.contains(query);
              }).toList();
        if (rows.isEmpty) {
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(24, 100, 24, 120),
              children: [
                Icon(_icon, size: 42, color: Theme.of(context).colorScheme.primary),
                const SizedBox(height: 12),
                Text('No ${widget.kind.toLowerCase()} records yet', textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Text('Tap Add ${widget.kind} to create your first record.', textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                const SizedBox(height: 18),
                Center(
                  child: FilledButton.icon(
                    onPressed: () => _openForm(),
                    icon: const Icon(Icons.add),
                    label: Text('Add ${widget.kind}'),
                  ),
                ),
              ],
            ),
          );
        }
        if (visibleRows.isEmpty) {
          return Center(child: Text('No matching ${widget.kind.toLowerCase()} records.'));
        }
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            itemCount: visibleRows.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final row = visibleRows[index];
              final editable = _claimEditable(row);
              return Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: CircleAvatar(child: Icon(_icon)),
                  title: Text(_title(row), maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(_subtitle(row), maxLines: 2, overflow: TextOverflow.ellipsis),
                  trailing: PopupMenuButton<String>(
                    tooltip: 'Record actions',
                    onSelected: (action) {
                      if (action == 'edit') _openForm(record: row);
                      if (action == 'delete') _delete(row);
                    },
                    itemBuilder: (_) => [
                      if (editable) const PopupMenuItem(value: 'edit', child: ListTile(
                        dense: true, leading: Icon(Icons.edit_outlined), title: Text('Edit'),
                      )),
                      if (editable) const PopupMenuItem(value: 'delete', child: ListTile(
                        dense: true, leading: Icon(Icons.delete_outline), title: Text('Delete'),
                      )),
                      if (!editable) const PopupMenuItem(enabled: false, child: Text('Submitted claims are locked')),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
    if (!widget.embedded) {
      return Scaffold(
        appBar: AppBar(
          title: _searchOpen
              ? TextField(
                  controller: _searchController,
                  autofocus: true,
                  onChanged: (value) => setState(() => _searchQuery = value),
                  decoration: InputDecoration(
                    hintText: 'Search ${widget.kind}',
                    border: InputBorder.none,
                    suffixIcon: _searchQuery.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          ),
                  ),
                )
              : Text(widget.kind),
          actions: [
            IconButton(
              tooltip: _searchOpen ? 'Close search' : 'Search ${widget.kind}',
              icon: Icon(_searchOpen ? Icons.close_rounded : Icons.search_rounded),
              onPressed: () {
                setState(() {
                  _searchOpen = !_searchOpen;
                  if (!_searchOpen) {
                    _searchQuery = '';
                    _searchController.clear();
                  }
                });
              },
            ),
            IconButton(
              tooltip: 'Add ${widget.kind}',
              icon: const Icon(Icons.add),
              onPressed: () => _openForm(),
            ),
          ],
        ),
        body: content,
      );
    }

    return content;
  }
}

class _RightsEntryScreen extends StatefulWidget {
  const _RightsEntryScreen({required this.kind, this.record});
  final String kind;
  final Map<String, Object?>? record;

  @override
  State<_RightsEntryScreen> createState() => _RightsEntryScreenState();
}

class _RightsEntryScreenState extends State<_RightsEntryScreen> {
  final _service = RightsManagementService();
  List<Map<String, Object?>> _holders = [];
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final holders = await _service.holders();
      if (!mounted) return;
      setState(() { _holders = holders; _loading = false; });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not load Rights Holders: $error')));
    }
  }

  String? _nullable(Object? value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }

  Map<String, Object?> _initialValues() {
    final r = widget.record ?? const <String, Object?>{};
    switch (widget.kind) {
      case 'Rights Holder':
        return {'name': r['name'], 'holderType': r['holder_type'], 'contact': r['contact'], 'notes': r['notes']};
      case 'Ownership':
        return {'holderId': r['holder_id'], 'assetType': r['asset_type'], 'assetId': r['asset_id'],
          'share': r['share_percent'], 'territory': r['territory'], 'startDate': r['start_date'],
          'endDate': r['end_date'], 'notes': r['notes']};
      case 'License':
        return {'assetType': r['asset_type'], 'assetId': r['asset_id'], 'licensor': r['licensor'],
          'licensee': r['licensee'], 'usage': r['usage_type'], 'territory': r['territory'],
          'startDate': r['start_date'], 'endDate': r['end_date'], 'exclusive': r['exclusive'],
          'licenseStatus': r['status'], 'notes': r['notes']};
      default:
        return {'claimType': r['claim_type'], 'assetType': r['asset_type'], 'assetId': r['asset_id'],
          'claimant': r['claimant_name'], 'respondent': r['respondent_name'], 'title': r['title'],
          'description': r['description'], 'priority': r['priority']};
    }
  }

  Future<void> _save(Map<String, Object?> data) async {
    if (_saving) return;
    setState(() => _saving = true);
    final id = widget.record?['id']?.toString();
    try {
      final notes = _nullable(data['notes']);
      final start = _nullable(data['startDate']);
      final end = _nullable(data['endDate']);
      if (widget.kind == 'Rights Holder') {
        if (id == null) {
          await _service.createHolder(name: data['name'] as String, type: data['holderType'] as String,
            contact: _nullable(data['contact']), notes: notes);
        } else {
          await _service.updateHolder(id: id, name: data['name'] as String, type: data['holderType'] as String,
            contact: _nullable(data['contact']), notes: notes);
        }
      } else if (widget.kind == 'Ownership') {
        final share = double.tryParse(data['share'].toString());
        if (share == null) throw ArgumentError('Enter a valid ownership percentage.');
        final args = {
          'holderId': data['holderId'] as String, 'assetType': data['assetType'] as String,
          'assetId': data['assetId'] as String, 'share': share, 'territory': data['territory'] as String,
          'startDate': start, 'endDate': end, 'notes': notes,
        };
        if (id == null) {
          await _service.createOwnership(holderId: args['holderId'] as String, assetType: args['assetType'] as String,
            assetId: args['assetId'] as String, share: share, territory: args['territory'] as String,
            startDate: start, endDate: end, notes: notes);
        } else {
          await _service.updateOwnership(id: id, holderId: args['holderId'] as String, assetType: args['assetType'] as String,
            assetId: args['assetId'] as String, share: share, territory: args['territory'] as String,
            startDate: start, endDate: end, notes: notes);
        }
      } else if (widget.kind == 'License') {
        final args = {
          'assetType': data['assetType'] as String, 'assetId': data['assetId'] as String,
          'licensor': data['licensor'] as String, 'licensee': data['licensee'] as String,
          'usage': data['usage'] as String, 'territory': data['territory'] as String,
          'startDate': start, 'endDate': end, 'exclusive': data['exclusive'] as bool,
          'notes': notes, 'status': data['licenseStatus'] as String,
        };
        if (id == null) {
          await _service.createLicense(assetType: args['assetType'] as String, assetId: args['assetId'] as String,
            licensor: args['licensor'] as String, licensee: args['licensee'] as String, usage: args['usage'] as String,
            territory: args['territory'] as String, startDate: start, endDate: end,
            exclusive: args['exclusive'] as bool, notes: notes, status: args['status'] as String);
        } else {
          await _service.updateLicense(id: id, assetType: args['assetType'] as String, assetId: args['assetId'] as String,
            licensor: args['licensor'] as String, licensee: args['licensee'] as String, usage: args['usage'] as String,
            territory: args['territory'] as String, startDate: start, endDate: end,
            exclusive: args['exclusive'] as bool, notes: notes, status: args['status'] as String);
        }
      } else {
        if (id == null) {
          await _service.createClaim(claimType: data['claimType'] as String, assetType: data['assetType'] as String,
            assetId: data['assetId'] as String, claimantName: data['claimant'] as String,
            respondentName: _nullable(data['respondent']), title: data['title'] as String,
            description: data['description'] as String, priority: data['priority'] as String);
        } else {
          await _service.updateClaim(claimId: id, claimType: data['claimType'] as String,
            assetType: data['assetType'] as String, assetId: data['assetId'] as String,
            claimantName: data['claimant'] as String, respondentName: _nullable(data['respondent']),
            title: data['title'] as String, description: data['description'] as String,
            priority: data['priority'] as String);
        }
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(id == null ? 'Record added successfully.' : 'Changes saved successfully.')));
      Navigator.of(context).pop();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Save failed: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.record != null;
    return Column(
      children: [
        AppFormSheetHeader(
          title: '${editing ? 'Edit' : 'Add'} ${widget.kind}',
          onClose: () => Navigator.of(context).pop(),
          padding: const EdgeInsets.fromLTRB(20, 0, 8, 0),
          titleStyle: Theme.of(context).textTheme.titleLarge,
        ),
        const Divider(height: 1),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : SafeArea(
                  top: false,
                  child: RightsForms(
                    kind: widget.kind,
                    holders: _holders,
                    initialValues: _initialValues(),
                    isEditing: editing,
                    onSave: _save,
                  ),
                ),
        ),
      ],
    );
  }
}
