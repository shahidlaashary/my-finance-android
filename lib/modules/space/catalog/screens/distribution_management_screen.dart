import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import '../services/distribution_management_service.dart';
import '../services/distribution_routing_service.dart';
import '../models/distribution_provider_capability.dart';

/// Manages delivery destinations, distributor connections and per-release routing.
class DistributionManagementScreen extends StatefulWidget {
  const DistributionManagementScreen({super.key, required this.platforms, required this.distributors});
  final List<Map<String, Object?>> platforms;
  final List<Map<String, Object?>> distributors;
  @override
  State<DistributionManagementScreen> createState() => _DistributionManagementScreenState();
}

class _DistributionManagementScreenState extends State<DistributionManagementScreen> {
  final _service = DistributionManagementService();
  final _routingService = DistributionRoutingService();
  List<Map<String, Object?>> _releases = [];
  List<Map<String, Object?>> _rows = [];
  List<Map<String, Object?>> _deliveryRows = [];
  List<Map<String, Object?>> _attemptRows = [];
  bool _loading = true;
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    final results = await Future.wait([
      _service.connections(),
      _routingService.releases(),
      _routingService.deliveryOverview(),
      _routingService.deliveryAttempts(),
    ]);
    if (mounted) setState(() {
      _rows = results[0] as List<Map<String, Object?>>;
      _releases = results[1] as List<Map<String, Object?>>;
      _deliveryRows = results[2] as List<Map<String, Object?>>;
      _attemptRows = results[3] as List<Map<String, Object?>>;
      _loading = false;
    });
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
    final supportedPlatformIds = <String>{};
    if (method == 'distributor' && row != null) {
      supportedPlatformIds.addAll(await _service.supportedPlatformIds(row['id'].toString()));
    }
    final name = TextEditingController(text: row?['name']?.toString() ?? '');
    final account = TextEditingController(text: row?['account_label']?.toString() ?? '');
    final url = TextEditingController(text: row?['endpoint_url']?.toString() ?? '');
    final client = TextEditingController(text: row?['client_id']?.toString() ?? '');
    final scopes = TextEditingController(text: row?['scopes']?.toString() ?? '');
    final authorizationUrl = TextEditingController(text: row?['authorization_url']?.toString() ?? '');
    final tokenUrl = TextEditingController(text: row?['token_url']?.toString() ?? '');
    final redirectUri = TextEditingController(text: row?['redirect_uri']?.toString() ?? '');
    final apiKey = TextEditingController();
    final clientSecret = TextEditingController();
    final username = TextEditingController();
    final password = TextEditingController();
    final form = GlobalKey<FormState>();
    await showModalBottomSheet<void>(
      context: context, isScrollControlled: true, useSafeArea: true, showDragHandle: true,
      builder: (sheet) => StatefulBuilder(builder: (context, refresh) => Padding(
        padding: EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, MediaQuery.viewInsetsOf(context).bottom + 20),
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
                  padding: EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 12, AppPagePadding.defaultHorizontal, 12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(capability.label, style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: 4),
                    Text(capability.description, style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 4),
                    Text('API status: ${capability.directApiStatus}',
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
            if (method == 'distributor') ...[
              const SizedBox(height: 12),
              Text(appText(context, 'Stores Supported by This Distributor', 'Stores Supported by This Distributor')),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: widget.platforms.where((p) =>
                  DistributionProviderCapability.store(
                    name: p['name'].toString(),
                    platformType: p['platform_type']?.toString() ?? '',
                  ).canReceiveReleaseDelivery).map((platform) {
                    final platformId = platform['id'].toString();
                    return FilterChip(
                      label: Text(platform['name'].toString()),
                      selected: supportedPlatformIds.contains(platformId),
                      onSelected: (selected) => refresh(() {
                        if (selected) {
                          supportedPlatformIds.add(platformId);
                        } else {
                          supportedPlatformIds.remove(platformId);
                        }
                      }),
                    );
                  }).toList(),
              ),
            ],
            TextFormField(controller: name, decoration: const InputDecoration(labelText: appText(context, 'Integration Name', 'Integration Name')),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Required' : null),
            TextFormField(controller: account, decoration: const InputDecoration(labelText: appText(context, 'Account / Partner Name', 'Account / Partner Name'))),
            TextFormField(controller: url, decoration: const InputDecoration(labelText: appText(context, 'API Base URL', 'API Base URL')), keyboardType: TextInputType.url),
            DropdownButtonFormField<String>(
              value: auth, decoration: const InputDecoration(labelText: appText(context, 'Authentication Type', 'Authentication Type')),
              items: const [
                DropdownMenuItem(value: 'api_key', child: Text(appText(context, 'API Key', 'API Key'))),
                DropdownMenuItem(value: 'oauth2', child: Text(appText(context, 'OAuth 2.0', 'OAuth 2.0'))),
                DropdownMenuItem(value: 'basic', child: Text(appText(context, 'Basic Authentication', 'Basic Authentication'))),
                DropdownMenuItem(value: 'custom', child: Text(appText(context, 'Provider-specific', 'Provider-specific'))),
              ],
              onChanged: (v) => refresh(() => auth = v ?? 'api_key'),
            ),
            TextFormField(controller: client, decoration: const InputDecoration(labelText: 'Client ID / Public Key')),
            TextFormField(controller: scopes, decoration: const InputDecoration(labelText: 'OAuth Scopes', hintText: 'Separate multiple scopes with spaces')),
            const Divider(height: 24),
            Text(appText(context, 'Authorization & API Credentials', 'Authorization & API Credentials'), style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 6),
            if (auth == 'oauth2') ...[
              TextFormField(controller: authorizationUrl, decoration: const InputDecoration(labelText: 'Authorization URL'), keyboardType: TextInputType.url),
              TextFormField(controller: tokenUrl, decoration: const InputDecoration(labelText: 'Token URL'), keyboardType: TextInputType.url),
              TextFormField(controller: redirectUri, decoration: const InputDecoration(labelText: 'Redirect / Callback URI'), keyboardType: TextInputType.url),
              TextFormField(controller: clientSecret, obscureText: true, decoration: const InputDecoration(labelText: 'Client Secret', helperText: 'Leave blank to keep the previously saved secret.')),
            ],
            if (auth == 'api_key')
              TextFormField(controller: apiKey, obscureText: true, decoration: const InputDecoration(labelText: 'API Key / Access Token', helperText: 'Stored in encrypted device secure storage; leave blank to keep the saved value.')),
            if (auth == 'basic') ...[
              TextFormField(controller: username, decoration: const InputDecoration(labelText: 'Username', helperText: 'Leave blank to keep the saved value.')),
              TextFormField(controller: password, obscureText: true, decoration: const InputDecoration(labelText: 'Password', helperText: 'Leave blank to keep the saved password.')),
            ],
            if (auth == 'custom') ...[
              TextFormField(controller: apiKey, obscureText: true, decoration: const InputDecoration(labelText: 'Provider Secret / Token', helperText: 'Stored in encrypted device secure storage.')),
              TextFormField(controller: authorizationUrl, decoration: const InputDecoration(labelText: 'Authorization Endpoint (if required)'), keyboardType: TextInputType.url),
              TextFormField(controller: tokenUrl, decoration: const InputDecoration(labelText: 'Token Endpoint (if required)'), keyboardType: TextInputType.url),
              TextFormField(controller: redirectUri, decoration: const InputDecoration(labelText: 'Callback URI (if required)'), keyboardType: TextInputType.url),
            ],
            SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(appText(context, 'Enable connection', 'Enable connection')), value: enabled, onChanged: (v) => refresh(() => enabled = v)),
            const Text('API credentials are stored in device secure storage. Live OAuth browser authorization, token refresh, provider API testing and release submission require the secure backend and provider-specific adapter.', style: TextStyle(fontSize: 12)),
            const SizedBox(height: 12),
            FilledButton(onPressed: providers.isEmpty ? null : () async {
              if (!form.currentState!.validate()) return;
              await _service.save(id: row?['id']?.toString(), method: method, name: name.text,
                providerId: provider, accountLabel: account.text, endpointUrl: url.text,
                authType: auth, clientId: client.text, scopes: scopes.text, enabled: enabled,
                authorizationUrl: authorizationUrl.text, tokenUrl: tokenUrl.text,
                redirectUri: redirectUri.text, apiKey: apiKey.text,
                clientSecret: clientSecret.text, username: username.text, password: password.text,
                supportedPlatformIds: supportedPlatformIds.toList());
              if (sheet.mounted) Navigator.pop(sheet);
              await _load();
            }, child: Text(appText(context, 'Save Integration', 'Save Integration'))),
          ],
        ))),
      )),
    );
    name.dispose(); account.dispose(); url.dispose(); client.dispose(); scopes.dispose();
    authorizationUrl.dispose(); tokenUrl.dispose(); redirectUri.dispose();
    apiKey.dispose(); clientSecret.dispose(); username.dispose(); password.dispose();
  }

  Widget _methodCard(String title, String subtitle, String method, IconData icon) {
    final rows = _rows.where((r) => r['method'] == method).toList();
    return Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [Icon(icon), const SizedBox(width: 10), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium), Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
      ])), IconButton(tooltip: appText(context, 'Add Integration', 'Add Integration'), onPressed: () => _edit(method), icon: const Icon(Icons.add))]),
      if (rows.isEmpty) Text(appText(context, 'No integrations added yet.', 'No integrations added yet.')),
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


  Future<void> _configureReleaseRoutes(Map<String, Object?> release) async {
    final releaseId = release['id'].toString();
    final platformIds = await _routingService.releasePlatformIds(releaseId);
    final routes = await _routingService.routes(releaseId);
    final distributorSupport = <String, Set<String>>{};
    for (final row in _rows.where((item) => item['method'] == 'distributor')) {
      final connectionId = row['id'].toString();
      distributorSupport[connectionId] =
          (await _service.supportedPlatformIds(connectionId)).toSet();
    }
    final routeByPlatform = {
      for (final route in routes) route['platform_id'].toString(): route,
    };
    final methods = <String, String>{
      for (final id in platformIds)
        id: routeByPlatform[id]?['delivery_method']?.toString() ?? 'direct',
    };
    final connections = <String, String?>{
      for (final id in platformIds)
        id: routeByPlatform[id]?['connection_id']?.toString(),
    };
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheet) => StatefulBuilder(
        builder: (context, refresh) => Padding(
          padding: EdgeInsets.fromLTRB(
            16, 8, 16, MediaQuery.viewInsetsOf(context).bottom + 20),
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * .72,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(appText(context, 'Distribution Routes', 'Distribution Routes'),
                    style: Theme.of(context).textTheme.titleLarge),
                Text(release['title']?.toString() ?? 'Release',
                    style: Theme.of(context).textTheme.bodyMedium),
                const SizedBox(height: 12),
                Expanded(
                  child: platformIds.isEmpty
                      ? Center(child: Text(appText(context, 'No stores/platforms selected for this release.', 'No stores/platforms selected for this release.')))
                      : ListView(
                          children: platformIds.map((platformId) {
                            final platformMatches = widget.platforms
                                .where((p) => p['id'].toString() == platformId)
                                .toList();
                            if (platformMatches.isEmpty) return const SizedBox.shrink();
                            final platform = platformMatches.first;
                            final capability = DistributionProviderCapability.store(
                              name: platform['name'].toString(),
                              platformType: platform['platform_type']?.toString() ?? '',
                            );
                            if (!capability.canReceiveReleaseDelivery) {
                              return Card(
                                child: ListTile(
                                  leading: const Icon(Icons.info_outline),
                                  title: Text(platform['name'].toString()),
                                  subtitle: Text(capability.label + ' • Not eligible for release delivery routing'),
                                ),
                              );
                            }
                            final method = methods[platformId] ?? 'direct';
                            final available = _rows.where((row) =>
                              row['method'] == method &&
                              row['is_enabled'] == 1 &&
                              (method == 'distributor'
                                ? (distributorSupport[row['id'].toString()]?.contains(platformId) ?? false)
                                : row['provider_id'].toString() == platformId)).toList();
                            final selected = connections[platformId];
                            final selectedExists = available.any((row) => row['id'].toString() == selected);
                            return Card(
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(platform['name'].toString(),
                                      style: Theme.of(context).textTheme.titleSmall),
                                    const SizedBox(height: 8),
                                    DropdownButtonFormField<String>(
                                      value: method,
                                      decoration: const InputDecoration(
                                        labelText: appText(context, 'Delivery Method', 'Delivery Method')),
                                      items: const [
                                        DropdownMenuItem(value: 'direct', child: Text(appText(context, 'Direct Store Integration', 'Direct Store Integration'))),
                                        DropdownMenuItem(value: 'distributor', child: Text(appText(context, 'Distributor / Aggregator', 'Distributor / Aggregator'))),
                                      ],
                                      onChanged: (value) => refresh(() {
                                        methods[platformId] = value ?? 'direct';
                                        connections[platformId] = null;
                                      }),
                                    ),
                                    const SizedBox(height: 8),
                                    DropdownButtonFormField<String>(
                                      value: selectedExists ? selected : null,
                                      decoration: const InputDecoration(
                                        labelText: 'Integration Profile (optional)'),
                                      items: available.map((row) =>
                                        DropdownMenuItem(
                                          value: row['id'].toString(),
                                          child: Text(row['name'].toString()),
                                        )).toList(),
                                      onChanged: (value) => refresh(() {
                                        connections[platformId] = value;
                                      }),
                                      hint: Text(available.isEmpty
                                        ? 'No enabled matching integration'
                                        : 'Select integration'),
                                    ),
                                    const SizedBox(height: 4),
                                    Text('Status: Awaiting Backend',
                                      style: Theme.of(context).textTheme.bodySmall),
                                  ],
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                ),
                FilledButton(
                  onPressed: platformIds.isEmpty ? null : () async {
                    for (final platformId in platformIds) {
                      final matching = widget.platforms.where(
                        (p) => p['id'].toString() == platformId).toList();
                      if (matching.isEmpty) continue;
                      final capability = DistributionProviderCapability.store(
                        name: matching.first['name'].toString(),
                        platformType: matching.first['platform_type']?.toString() ?? '',
                      );
                      if (!capability.canReceiveReleaseDelivery) continue;
                      await _routingService.saveRoute(
                        releaseId: releaseId,
                        platformId: platformId,
                        method: methods[platformId] ?? 'direct',
                        connectionId: connections[platformId],
                      );
                    }
                    if (sheet.mounted) Navigator.pop(sheet);
                    if (mounted) {
                      ScaffoldMessenger.of(this.context).showSnackBar(
                        const SnackBar(content: Text('Distribution routes saved. Backend delivery is not connected yet.')),
                      );
                    }
                  },
                  child: const Text('Save Distribution Routes'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _releaseRoutingSection() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Release Distribution Routes',
              style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text('Choose Direct Store Integration or Distributor / Aggregator separately for each selected store. This is outside the Release Form.',
              style: Theme.of(context).textTheme.bodySmall),
            const Divider(height: 16),
            if (_releases.isEmpty)
              const Text('No releases available yet.')
            else
              ..._releases.map((release) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.album_outlined),
                title: Text(release['title']?.toString() ?? 'Untitled Release'),
                subtitle: Text('Release #${release['release_number'] ?? ''}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _configureReleaseRoutes(release),
              )),
          ],
        ),
      ),
    );
  }

  Widget _deliveryQueueSection() {
    const statuses = <String, String>{
      'awaiting_backend': 'Awaiting Backend',
      'queued': 'Queued',
      'submitted': 'Submitted',
      'delivered': 'Delivered',
      'failed': 'Failed',
    };
    final counts = <String, int>{
      for (final status in statuses.keys)
        status: _deliveryRows.where((row) => row['delivery_status'] == status).length,
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(appText(context, 'Delivery Queue & Status', 'Delivery Queue & Status'),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Track the saved delivery route for each release and store. Status changes require the secure backend.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: statuses.entries.map((entry) => Chip(
                label: Text('${entry.value}: ${counts[entry.key]}'),
                visualDensity: VisualDensity.compact,
              )).toList(),
            ),
            const Divider(height: 20),
            if (_deliveryRows.isEmpty)
              Text(appText(context, 'No delivery routes have been configured yet.', 'No delivery routes have been configured yet.'))
            else
              ..._deliveryRows.map((row) {
                final status = statuses[row['delivery_status']] ?? 'Unknown';
                final method = row['delivery_method'] == 'distributor'
                    ? 'Distributor'
                    : 'Direct';
                final integration = row['integration_name']?.toString();
                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.outbox_outlined),
                  title: Text(row['platform_name']?.toString() ?? 'Store'),
                  subtitle: Text(
                    '${row['release_title'] ?? 'Release'} • $method'
                    '${integration == null ? '' : ' • $integration'}'
                    ' • $status',
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _deliveryHistorySection() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Delivery History & Attempt Logs',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Each backend submission attempt will be recorded here with its status and response. No attempt is created until a real submission is made.',
              style: Theme.of(context).textTheme.bodySmall),
            const Divider(height: 20),
            if (_attemptRows.isEmpty)
              const Text('No delivery attempts recorded yet.')
            else
              ..._attemptRows.map((row) {
                final failed = row['status'] == 'failed';
                final detail = row['error_message']?.toString().trim();
                final response = row['response_summary']?.toString().trim();
                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(failed ? Icons.error_outline : Icons.history),
                  title: Text('${row['platform_name']} • ${row['release_title']}'),
                  subtitle: Text(
                    'Attempt #${row['attempt_number']} • ${row['status']}'
                    '${detail != null && detail.isNotEmpty ? ' • $detail' : ''}'
                    '${response != null && response.isNotEmpty ? ' • $response' : ''}',
                  ),
                );
              }),
          ],
        ),
      ),
    );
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
        Text(appText(context, 'Provider Types & Capabilities', 'Provider Types & Capabilities'),
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        Text('$eligible release destinations are eligible for delivery routing. Direct API availability is not assumed; each provider must be verified.',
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
              subtitle: Text('${capability.label} • Not a standard release-delivery destination'),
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
    appBar: SpaceAppBar(title: Text(appText(context, 'Distribution Integrations', 'Distribution Integrations'))),
    body: _loading ? const Center(child: CircularProgressIndicator()) : RefreshIndicator(
      onRefresh: _load, child: ListView(padding: const EdgeInsets.all(12), children: [
        const Text('Set up how releases will be delivered. Both methods remain available for selection.'),
        const SizedBox(height: 12),
        _providerCapabilities(),
        _releaseRoutingSection(),
        _deliveryQueueSection(),
        _deliveryHistorySection(),
        _methodCard('Store Integration', 'Connect a store/platform through its supported API or partner access.', 'direct', Icons.api_outlined),
        _methodCard('Distributor Integration', 'Connect a distributor or aggregator account.', 'distributor', Icons.local_shipping_outlined),
        const Card(child: Padding(padding: EdgeInsets.all(14), child: Text('Profiles can be saved now. Live connection tests, OAuth authorization, credential linking, release submission and delivery-status updates will activate after the secure backend is connected.'))),
      ]),
    ),
  );
}
