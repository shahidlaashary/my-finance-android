import 'package:flutter/material.dart';
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/core/localization/app_text.dart';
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
    await AppBottomSheet.show<void>(
      context: context,
      useSharedSurface: true,
      builder: (sheet) => StatefulBuilder(builder: (context, refresh) => Padding(
        padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 20),
        child: Form(key: form, child: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AppBottomSheet.header(
              title: row == null
                  ? (method == 'direct'
                      ? appText(context, 'Store Integration', 'Store Integration')
                      : appText(context, 'Distributor Integration', 'Distributor Integration'))
                  : appText(context, 'Edit Integration', 'Edit Integration'),
              onClose: () => Navigator.pop(sheet),
            ),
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
                    Text(appText(context, capability.label, capability.label), style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: 4),
                    Text(appText(context, capability.description, capability.description), style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 4),
                    Text('${appText(context, 'API status', 'API status')}: ${capability.directApiStatus}',
                        style: Theme.of(context).textTheme.bodySmall),
                  ]),
                );
              }),
            DropdownButtonFormField<String>(
              value: provider.isEmpty ? null : provider,
              decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: method == 'direct' ? appText(context, 'Store / Platform', 'Store / Platform') : appText(context, 'Distributor', 'Distributor'))),
              items: providers.map((p) => DropdownMenuItem(value: p['id'].toString(), child: Text(p['name'].toString()))).toList(),
              onChanged: (v) => refresh(() => provider = v ?? ''),
              validator: (v) => v == null ? appText(context, 'Select a provider', 'Select a provider') : null,
            ),
            if (method == 'distributor') ...[
              const SizedBox(height: AppBottomSheet.fieldVerticalGap),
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
            TextFormField(controller: name, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Integration Name', 'Integration Name'))),
              validator: (v) => (v ?? '').trim().isEmpty ? appText(context, 'Required', 'Required') : null),
            TextFormField(controller: account, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Account / Partner Name', 'Account / Partner Name')))),
            TextFormField(controller: url, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'API Base URL', 'API Base URL'))), keyboardType: TextInputType.url),
            DropdownButtonFormField<String>(
              value: auth, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Authentication Type', 'Authentication Type'))),
              items: [
                DropdownMenuItem(value: 'api_key', child: Text(appText(context, 'API Key', 'API Key'))),
                DropdownMenuItem(value: 'oauth2', child: Text(appText(context, 'OAuth 2.0', 'OAuth 2.0'))),
                DropdownMenuItem(value: 'basic', child: Text(appText(context, 'Basic Authentication', 'Basic Authentication'))),
                DropdownMenuItem(value: 'custom', child: Text(appText(context, 'Provider-specific', 'Provider-specific'))),
              ],
              onChanged: (v) => refresh(() => auth = v ?? 'api_key'),
            ),
            TextFormField(controller: client, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Client ID / Public Key', 'Client ID / Public Key')))),
            TextFormField(controller: scopes, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'OAuth Scopes', 'OAuth Scopes'), hintText: appText(context, 'Separate multiple scopes with spaces', 'Separate multiple scopes with spaces')))),
            const Divider(height: 24),
            Text(appText(context, 'Authorization & API Credentials', 'Authorization & API Credentials'), style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 6),
            if (auth == 'oauth2') ...[
              TextFormField(controller: authorizationUrl, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Authorization URL', 'Authorization URL'))), keyboardType: TextInputType.url),
              TextFormField(controller: tokenUrl, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Token URL', 'Token URL'))), keyboardType: TextInputType.url),
              TextFormField(controller: redirectUri, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Redirect / Callback URI', 'Redirect / Callback URI'))), keyboardType: TextInputType.url),
              TextFormField(controller: clientSecret, obscureText: true, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Client Secret', 'Client Secret'), helperText: appText(context, 'Leave blank to keep the previously saved secret.', 'Leave blank to keep the previously saved secret.')), multiline: true)),
            ],
            if (auth == 'api_key')
              TextFormField(controller: apiKey, obscureText: true, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'API Key / Access Token', 'API Key / Access Token'), helperText: appText(context, 'Stored in encrypted device secure storage; leave blank to keep the saved value.', 'Stored in encrypted device secure storage; leave blank to keep the saved value.')), multiline: true)),
            if (auth == 'basic') ...[
              TextFormField(controller: username, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Username', 'Username'), helperText: appText(context, 'Leave blank to keep the saved value.', 'Leave blank to keep the saved value.')), multiline: true)),
              TextFormField(controller: password, obscureText: true, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Password', 'Password'), helperText: appText(context, 'Leave blank to keep the saved password.', 'Leave blank to keep the saved password.')), multiline: true)),
            ],
            if (auth == 'custom') ...[
              TextFormField(controller: apiKey, obscureText: true, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Provider Secret / Token', 'Provider Secret / Token'), helperText: appText(context, 'Stored in encrypted device secure storage.', 'Stored in encrypted device secure storage.')), multiline: true)),
              TextFormField(controller: authorizationUrl, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Authorization Endpoint (if required)', 'Authorization Endpoint (if required)'))), keyboardType: TextInputType.url),
              TextFormField(controller: tokenUrl, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Token Endpoint (if required)', 'Token Endpoint (if required)'))), keyboardType: TextInputType.url),
              TextFormField(controller: redirectUri, decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Callback URI (if required)', 'Callback URI (if required)'))), keyboardType: TextInputType.url),
            ],
            SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(appText(context, 'Enable connection', 'Enable connection')), value: enabled, onChanged: (v) => refresh(() => enabled = v)),
            Text(appText(context, 'API credentials are stored in device secure storage. Live OAuth browser authorization, token refresh, provider API testing and release submission require the secure backend and provider-specific adapter.', 'API credentials are stored in device secure storage. Live OAuth browser authorization, token refresh, provider API testing and release submission require the secure backend and provider-specific adapter.'), style: TextStyle(fontSize: 12)),
            const SizedBox(height: AppBottomSheet.fieldVerticalGap),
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
      Row(children: [Icon(icon), const SizedBox(width: AppBottomSheet.fieldHorizontalGap), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(appText(context, title, title), style: Theme.of(context).textTheme.titleMedium), Text(appText(context, subtitle, subtitle), style: Theme.of(context).textTheme.bodySmall),
      ])), IconButton(tooltip: appText(context, 'Add Integration', 'Add Integration'), onPressed: () => _edit(method), icon: const Icon(Icons.add))]),
      if (rows.isEmpty) Text(appText(context, 'No integrations added yet.', 'No integrations added yet.')),
      ...rows.map((r) => ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.hub_outlined),
        title: Text(r['name'].toString()),
        subtitle: Text('${appText(context, 'Integration Pending', 'Integration Pending')} • ${r['is_enabled'] == 1 ? appText(context, 'Enabled', 'Enabled') : appText(context, 'Disabled', 'Disabled')}'),
        onTap: () => _edit(method, r),
        trailing: PopupMenuButton<String>(onSelected: (v) async {
          if (v == 'edit') await _edit(method, r);
          if (v == 'delete') { await _service.delete(r['id'].toString()); await _load(); }
        }, itemBuilder: (_) => [
          PopupMenuItem(value: 'edit', child: Text(appText(context, 'Edit', 'Edit'))),
          PopupMenuItem(value: 'delete', child: Text(appText(context, 'Delete', 'Delete'))),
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
    await AppBottomSheet.show<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) => StatefulBuilder(
        builder: (context, refresh) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppBottomSheet.header(
              title: appText(context, 'Distribution Routes', 'Distribution Routes'),
              onClose: () => Navigator.pop(sheet),
            ),
            Flexible(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(release['title']?.toString() ?? appText(context, 'Release', 'Release'),
                        style: Theme.of(context).textTheme.bodyMedium),
                    const SizedBox(height: AppBottomSheet.fieldVerticalGap),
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
                                  subtitle: Text('${appText(context, capability.label, capability.label)} • ${appText(context, 'Not eligible for release delivery routing', 'Not eligible for release delivery routing')}'),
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
                                      decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(
                                        labelText: appText(context, 'Delivery Method', 'Delivery Method'))),
                                      items: [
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
                                      decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(
                                        labelText: appText(context, 'Integration Profile (optional)', 'Integration Profile (optional)'))),
                                      items: available.map((row) =>
                                        DropdownMenuItem(
                                          value: row['id'].toString(),
                                          child: Text(row['name'].toString()),
                                        )).toList(),
                                      onChanged: (value) => refresh(() {
                                        connections[platformId] = value;
                                      }),
                                      hint: Text(available.isEmpty
                                        ? appText(context, 'No enabled matching integration', 'No enabled matching integration')
                                         : appText(context, 'Select integration', 'Select integration')),
                                    ),
                                    const SizedBox(height: 4),
                                    Text('${appText(context, 'Status', 'Status')}: ${appText(context, 'Awaiting Backend', 'Awaiting Backend')}',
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
                        SnackBar(content: Text(appText(context, 'Distribution routes saved. Backend delivery is not connected yet.', 'Distribution routes saved. Backend delivery is not connected yet.'))),
                      );
                    }
                  },
                  child: Text(appText(context, 'Save Distribution Routes', 'Save Distribution Routes')),
                ),
                  ],
                ),
              ),
            ),
          ],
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
            Text(appText(context, 'Release Distribution Routes', 'Release Distribution Routes'),
              style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(appText(context, 'Choose Direct Store Integration or Distributor / Aggregator separately for each selected store. This is outside the Release Form.', 'Choose Direct Store Integration or Distributor / Aggregator separately for each selected store. This is outside the Release Form.'),
              style: Theme.of(context).textTheme.bodySmall),
            const Divider(height: 16),
            if (_releases.isEmpty)
              Text(appText(context, 'No releases available yet.', 'No releases available yet.'))
            else
              ..._releases.map((release) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.album_outlined),
                title: Text(release['title']?.toString() ?? appText(context, 'Untitled Release', 'Untitled Release')),
                subtitle: Text('${appText(context, 'Release', 'Release')} #${release['release_number'] ?? ''}'),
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
              appText(context, 'Track the saved delivery route for each release and store. Status changes require the secure backend.', 'Track the saved delivery route for each release and store. Status changes require the secure backend.'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: AppBottomSheet.fieldVerticalGap),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: statuses.entries.map((entry) => Chip(
                label: Text('${appText(context, entry.value, entry.value)}: ${counts[entry.key]}'),
                visualDensity: VisualDensity.compact,
              )).toList(),
            ),
            const Divider(height: 20),
            if (_deliveryRows.isEmpty)
              Text(appText(context, 'No delivery routes have been configured yet.', 'No delivery routes have been configured yet.'))
            else
              ..._deliveryRows.map((row) {
                final status = statuses[row['delivery_status']] ?? appText(context, 'Unknown', 'Unknown');
                final method = row['delivery_method'] == 'distributor'
                    ? appText(context, 'Distributor', 'Distributor')
                    : appText(context, 'Direct', 'Direct');
                final integration = row['integration_name']?.toString();
                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.outbox_outlined),
                  title: Text(row['platform_name']?.toString() ?? appText(context, 'Store', 'Store')),
                  subtitle: Text(
                    '${row['release_title'] ?? appText(context, 'Release', 'Release')} • $method'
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
            Text(appText(context, 'Delivery History & Attempt Logs', 'Delivery History & Attempt Logs'),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              appText(context, 'Each backend submission attempt will be recorded here with its status and response. No attempt is created until a real submission is made.', 'Each backend submission attempt will be recorded here with its status and response. No attempt is created until a real submission is made.'),
              style: Theme.of(context).textTheme.bodySmall),
            const Divider(height: 20),
            if (_attemptRows.isEmpty)
              Text(appText(context, 'No delivery attempts recorded yet.', 'No delivery attempts recorded yet.'))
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
                    '${appText(context, 'Attempt', 'Attempt')} #${row['attempt_number']} • ${appText(context, row['status'].toString(), row['status'].toString())}'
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
        Text('$eligible ${appText(context, 'release destinations are eligible for delivery routing. Direct API availability is not assumed; each provider must be verified.', 'release destinations are eligible for delivery routing. Direct API availability is not assumed; each provider must be verified.')}',
            style: Theme.of(context).textTheme.bodySmall),
        if (special.isNotEmpty) ...[
          const Divider(height: 20),
          Text(appText(context, 'Special-purpose platforms', 'Special-purpose platforms'),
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
              subtitle: Text('${appText(context, capability.label, capability.label)} • ${appText(context, 'Not a standard release-delivery destination', 'Not a standard release-delivery destination')}'),
            );
          }),
        ],
        const Divider(height: 20),
        ListTile(
          dense: true, contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.local_shipping_outlined),
          title: Text(appText(context, 'Distributor / Aggregator', 'Distributor / Aggregator')),
          subtitle: Text(appText(context, 'One distributor integration can deliver to the stores supported by that distributor.', 'One distributor integration can deliver to the stores supported by that distributor.')),
        ),
      ],
    )));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: SpaceAppBar(title: Text(appText(context, 'Distribution Integrations', 'Distribution Integrations'))),
    body: _loading ? const Center(child: CircularProgressIndicator()) : RefreshIndicator(
      onRefresh: _load, child: ListView(padding: const EdgeInsets.all(12), children: [
        Text(appText(context, 'Set up how releases will be delivered. Both methods remain available for selection.', 'Set up how releases will be delivered. Both methods remain available for selection.')),
        const SizedBox(height: AppBottomSheet.fieldVerticalGap),
        _providerCapabilities(),
        _releaseRoutingSection(),
        _deliveryQueueSection(),
        _deliveryHistorySection(),
        _methodCard(appText(context, 'Store Integration', 'Store Integration'), appText(context, 'Connect a store/platform through its supported API or partner access.', 'Connect a store/platform through its supported API or partner access.'), 'direct', Icons.api_outlined),
        _methodCard(appText(context, 'Distributor Integration', 'Distributor Integration'), appText(context, 'Connect a distributor or aggregator account.', 'Connect a distributor or aggregator account.'), 'distributor', Icons.local_shipping_outlined),
        Card(child: Padding(padding: const EdgeInsets.all(14), child: Text(appText(context, 'Profiles can be saved now. Live connection tests, OAuth authorization, credential linking, release submission and delivery-status updates will activate after the secure backend is connected.', 'Profiles can be saved now. Live connection tests, OAuth authorization, credential linking, release submission and delivery-status updates will activate after the secure backend is connected.')))),
      ]),
    ),
  );
}
