import 'package:flutter/material.dart';
import '../services/distribution_management_service.dart';
import '../models/distribution_provider_capability.dart';

class DistributionManagementScreen extends StatefulWidget {
  const DistributionManagementScreen({super.key, required this.platforms, required this.distributors});
  final List<Map<String, Object?>> platforms;
  final List<Map<String, Object?>> distributors;
  @override
  State<DistributionManagementScreen> createState() => _DistributionManagementScreenState();
}

class _DistributionManagementScreenState extends State<DistributionManagementScreen> {
  final _service = DistributionManagementService();
  List<Map<String, Object?>> _rows = [];
  bool _loading = true;
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    final rows = await _service.connections();
    if (mounted) setState(() { _rows = rows; _loading = false; });
  }

  DistributionProviderCapability _capability(String method, Map<String, Object?> provider) =>
      method == 'direct'
          ? DistributionProviderCapability.store(
              name: provider['name'].toString(),
              platformType: provider['platform_type']?.toString() ?? '',
            )
          : DistributionProviderCapability.distributor;

  Future<void> _edit(String method, [Map<String, Object?>? row]) async {
    final providers = method == 'direct' ? widget.platforms : widget.distributors;
    String provider = row?['provider_id']?.toString() ?? (providers.isEmpty ? '' : providers.first['id'].toString());
    String auth = row?['auth_type']?.toString() ?? 'api_key';
    bool enabled = (row?['is_enabled'] as num?)?.toInt() != 0;
    final name = TextEditingController(text: row?['name']?.toString() ?? '');
    final account = TextEditingController(text: row?['account_label']?.toString() ?? '');
    final url = TextEditingController(text: row?['endpoint_url']?.toString() ?? '');
    final client = TextEditingController(text: row?['client_id']?.toString() ?? '');
    final scopes = TextEditingController(text: row?['scopes']?.toString() ?? '');
    final form = GlobalKey<FormState>();
    await showModalBottomSheet<void>(
      context: context, isScrollControlled: true, useSafeArea: true, showDragHandle: true,
      builder: (sheet) => StatefulBuilder(builder: (context, refresh) => Padding(
        padding: EdgeInsets.fromLTRB(16, 8, 16, MediaQuery.viewInsetsOf(context).bottom + 20),
        child: Form(key: form, child: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(row == null ? (method == 'direct' ? 'Store Integration' : 'Distributor Integration') : 'Edit Integration',
              style: Theme.of(context).textTheme.titleLarge),
            if (providers.isNotEmpty)
              Builder(builder: (context) {
                final matches = providers.where((p) => p['id'].toString() == provider).toList();
                if (matches.isEmpty) return const SizedBox.shrink();
                final capability = _capability(method, matches.first);
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(capability.label, style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: 4),
                    Text(capability.description, style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 4),
                    Text('API status: \${capability.directApiStatus}',
                        style: Theme.of(context).textTheme.bodySmall),
                  ]),
                );
              }),
            DropdownButtonFormField<String>(
              value: provider.isEmpty ? null : provider,
              decoration: InputDecoration(labelText: method == 'direct' ? 'Store / Platform' : 'Distributor'),
              items: providers.map((p) => DropdownMenuItem(value: p['id'].toString(), child: Text(p['name'].toString()))).toList(),
              onChanged: (v) => refresh(() => provider = v ?? ''),
              validator: (v) => v == null ? 'Select a provider' : null,
            ),
            TextFormField(controller: name, decoration: const InputDecoration(labelText: 'Integration Name'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Required' : null),
            TextFormField(controller: account, decoration: const InputDecoration(labelText: 'Account / Partner Name')),
            TextFormField(controller: url, decoration: const InputDecoration(labelText: 'API Base URL'), keyboardType: TextInputType.url),
            DropdownButtonFormField<String>(
              value: auth, decoration: const InputDecoration(labelText: 'Authentication Type'),
              items: const [
                DropdownMenuItem(value: 'api_key', child: Text('API Key')),
                DropdownMenuItem(value: 'oauth2', child: Text('OAuth 2.0')),
                DropdownMenuItem(value: 'basic', child: Text('Basic Authentication')),
                DropdownMenuItem(value: 'custom', child: Text('Provider-specific')),
              ],
              onChanged: (v) => refresh(() => auth = v ?? 'api_key'),
            ),
            TextFormField(controller: client, decoration: const InputDecoration(labelText: 'Client ID / Public Key')),
            TextFormField(controller: scopes, decoration: const InputDecoration(labelText: 'OAuth Scopes')),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Enable connection'), value: enabled, onChanged: (v) => refresh(() => enabled = v)),
            const Text('API secrets/passwords, live testing and OAuth linking will be connected through the secure backend phase.', style: TextStyle(fontSize: 12)),
            const SizedBox(height: 12),
            FilledButton(onPressed: providers.isEmpty ? null : () async {
              if (!form.currentState!.validate()) return;
              await _service.save(id: row?['id']?.toString(), method: method, name: name.text,
                providerId: provider, accountLabel: account.text, endpointUrl: url.text,
                authType: auth, clientId: client.text, scopes: scopes.text, enabled: enabled);
              if (sheet.mounted) Navigator.pop(sheet);
              await _load();
            }, child: const Text('Save Integration')),
          ],
        ))),
      )),
    );
    name.dispose(); account.dispose(); url.dispose(); client.dispose(); scopes.dispose();
  }

  Widget _methodCard(String title, String subtitle, String method, IconData icon) {
    final rows = _rows.where((r) => r['method'] == method).toList();
    return Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [Icon(icon), const SizedBox(width: 10), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium), Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
      ])), IconButton(tooltip: 'Add Integration', onPressed: () => _edit(method), icon: const Icon(Icons.add))]),
      if (rows.isEmpty) const Text('No integrations added yet.'),
      ...rows.map((r) => ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.hub_outlined),
        title: Text(r['name'].toString()),
        subtitle: Text('Integration Pending • ${r['is_enabled'] == 1 ? 'Enabled' : 'Disabled'}'),
        onTap: () => _edit(method, r),
        trailing: PopupMenuButton<String>(onSelected: (v) async {
          if (v == 'edit') await _edit(method, r);
          if (v == 'delete') { await _service.delete(r['id'].toString()); await _load(); }
        }, itemBuilder: (_) => const [
          PopupMenuItem(value: 'edit', child: Text('Edit')),
          PopupMenuItem(value: 'delete', child: Text('Delete')),
        ]),
      )),
    ])));
  }

  Widget _providerCapabilities() {
    final eligible = widget.platforms.where((p) =>
        DistributionProviderCapability.store(
          name: p['name'].toString(),
          platformType: p['platform_type']?.toString() ?? '',
        ).canReceiveReleaseDelivery).length;
    final special = widget.platforms.where((p) =>
        !DistributionProviderCapability.store(
          name: p['name'].toString(),
          platformType: p['platform_type']?.toString() ?? '',
        ).canReceiveReleaseDelivery).toList();
    return Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Provider Types & Capabilities',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        Text('\$eligible release destinations are eligible for delivery routing. Direct API availability is not assumed; each provider must be verified.',
            style: Theme.of(context).textTheme.bodySmall),
        if (special.isNotEmpty) ...[
          const Divider(height: 20),
          Text('Special-purpose platforms',
              style: Theme.of(context).textTheme.titleSmall),
          ...special.map((p) {
            final capability = DistributionProviderCapability.store(
              name: p['name'].toString(),
              platformType: p['platform_type']?.toString() ?? '',
            );
            return ListTile(
              dense: true, contentPadding: EdgeInsets.zero,
              leading: Icon(capability.role == DistributionProviderRole.discovery
                  ? Icons.manage_search_outlined : Icons.graphic_eq_outlined),
              title: Text(p['name'].toString()),
              subtitle: Text('\${capability.label} • Not a standard release-delivery destination'),
            );
          }),
        ],
        const Divider(height: 20),
        const ListTile(
          dense: true, contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.local_shipping_outlined),
          title: Text('Distributor / Aggregator'),
          subtitle: Text('One distributor integration can deliver to the stores supported by that distributor.'),
        ),
      ],
    )));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Distribution Integrations')),
    body: _loading ? const Center(child: CircularProgressIndicator()) : RefreshIndicator(
      onRefresh: _load, child: ListView(padding: const EdgeInsets.all(12), children: [
        const Text('Set up how releases will be delivered. Both methods remain available for selection.'),
        const SizedBox(height: 12),
        _providerCapabilities(),
        _methodCard('Store Integration', 'Connect a store/platform through its supported API or partner access.', 'direct', Icons.api_outlined),
        _methodCard('Distributor Integration', 'Connect a distributor or aggregator account.', 'distributor', Icons.local_shipping_outlined),
        const Card(child: Padding(padding: EdgeInsets.all(14), child: Text('Profiles can be saved now. Live connection tests, OAuth authorization, credential linking, release submission and delivery-status updates will activate after the secure backend is connected.'))),
      ]),
    ),
  );
}
