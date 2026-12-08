import 'package:flutter/material.dart';
import '../services/rights_management_service.dart';
import '../widgets/catalogue_rights_form.dart';
import 'rights_reports_screen.dart';

class RightsManagementScreen extends StatelessWidget {
  const RightsManagementScreen({super.key});

  static const _sections = <({String title, String subtitle, String kind, IconData icon})>[
    (title: 'Holder', subtitle: 'Manage rights holders', kind: 'Holder', icon: Icons.people_outline_rounded),
    (title: 'Ownership', subtitle: 'Manage asset ownership shares', kind: 'Ownership', icon: Icons.verified_user_outlined),
    (title: 'License', subtitle: 'Manage licences and permissions', kind: 'License', icon: Icons.description_outlined),
    (title: 'Claim', subtitle: 'Manage rights claims and evidence', kind: 'Claim', icon: Icons.gavel_rounded),
  ];

  Future<void> _open(BuildContext context, String kind) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => _RightsSectionScreen(kind: kind),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget card(String title, String subtitle, IconData icon, VoidCallback onTap) => Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(children: [
            Container(
              width: 42, height: 42,
              decoration: BoxDecoration(color: colors.primaryContainer, borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: colors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(subtitle, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
            ])),
            const Icon(Icons.chevron_right_rounded),
          ]),
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Rights Management')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          for (final section in _sections) ...[
            card(section.title, section.subtitle, section.icon, () => _open(context, section.kind)),
            const SizedBox(height: 9),
          ],
          card('Reports', 'Rights overview, claim status and evidence history',
            Icons.analytics_outlined, () {
              Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const RightsReportsScreen(),
              ));
            }),
        ],
      ),
    );
  }
}

class _RightsSectionScreen extends StatefulWidget {
  const _RightsSectionScreen({required this.kind});
  final String kind;

  @override
  State<_RightsSectionScreen> createState() => _RightsSectionScreenState();
}

class _RightsSectionScreenState extends State<_RightsSectionScreen> {
  final _service = RightsManagementService();
  late Future<List<Map<String, Object?>>> _records;

  @override
  void initState() {
    super.initState();
    _records = _loadRecords();
  }

  Future<List<Map<String, Object?>>> _loadRecords() {
    switch (widget.kind) {
      case 'Holder':
        return _service.holders();
      case 'Ownership':
        return _service.ownerships();
      case 'License':
        return _service.licenses();
      default:
        return _service.claims();
    }
  }

  Future<void> _refresh() async {
    final next = _loadRecords();
    setState(() => _records = next);
    await next;
  }

  Future<void> _addRecord() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => _RightsEntryScreen(kind: widget.kind),
    ));
    if (mounted) await _refresh();
  }

  String _title(Map<String, Object?> row) {
    switch (widget.kind) {
      case 'Holder':
        return row['name']?.toString() ?? 'Rights holder';
      case 'Ownership':
        return row['holder_name']?.toString() ?? 'Ownership record';
      case 'License':
        return row['licensee']?.toString() ?? 'License record';
      default:
        return row['title']?.toString() ?? 'Rights claim';
    }
  }

  String _subtitle(Map<String, Object?> row) {
    switch (widget.kind) {
      case 'Holder':
        return row['holder_type']?.toString() ?? 'Rights holder';
      case 'Ownership':
        return '${row['asset_type'] ?? 'Asset'} • ${row['share_percent'] ?? 0}% • ${row['territory'] ?? 'Worldwide'}';
      case 'License':
        return '${row['licensor'] ?? ''} → ${row['licensee'] ?? ''} • ${row['status'] ?? 'active'}';
      default:
        return '${row['claim_type'] ?? 'Claim'} • ${row['status'] ?? 'draft'} • ${row['evidence_count'] ?? 0} evidence';
    }
  }

  IconData get _icon => switch (widget.kind) {
    'Holder' => Icons.person_outline_rounded,
    'Ownership' => Icons.verified_user_outlined,
    'License' => Icons.description_outlined,
    _ => Icons.gavel_rounded,
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('${widget.kind} Records')),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _addRecord,
      icon: const Icon(Icons.add),
      label: Text('Add ${widget.kind}'),
    ),
    body: FutureBuilder<List<Map<String, Object?>>>(
      future: _records,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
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
        if (rows.isEmpty) {
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(24, 100, 24, 120),
              children: [
                Icon(_icon, size: 42, color: Theme.of(context).colorScheme.primary),
                const SizedBox(height: 12),
                Text('No ${widget.kind.toLowerCase()} records yet',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Text('Tap Add ${widget.kind} to create your first record.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ],
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            itemCount: rows.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final row = rows[index];
              return Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: CircleAvatar(child: Icon(_icon)),
                  title: Text(_title(row), maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(_subtitle(row), maxLines: 2, overflow: TextOverflow.ellipsis),
                ),
              );
            },
          ),
        );
      },
    ),
  );
}

class _RightsEntryScreen extends StatelessWidget {
  const _RightsEntryScreen({required this.kind});
  final String kind;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('Add $kind')),
    body: SafeArea(child: CatalogueRightsForm(initialKind: kind)),
  );
}
