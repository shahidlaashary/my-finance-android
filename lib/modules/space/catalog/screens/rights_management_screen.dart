part of 'catalog_data_screen.dart';

extension _RightsManagementPages on CatalogDataScreenState {
  Widget? _rightsManagementPage(String page) {
    return switch (page) {
      'Territories' => _catalogueList(
        _visibleRows(_territories, 'Territories'),
        (row) => _namedEntityListTile(
          row: row, kind: 'Territory',
          title: row['name']?.toString() ?? '',
          subtitle: row['territory_type'] == 'region'
              ? 'Region'
              : 'Country • ${row['parent_region'] ?? '—'}',
          icon: Icons.public_outlined,
          onTap: () {},
          onEdit: () => _openTerritoryEditor(existing: row),
          onDelete: () => _deleteTerritory(row),
        ),
        'No territories yet',
        'Manage the same regions and countries used in Rights Management territory selection.',
        Icons.public_outlined, tabName: 'Territories', listLayout: true,
      ),
      'Rights Holders' => RightsManagementScreen.page('Rights Holder', embedded: true),
      'Ownerships' => RightsManagementScreen.page('Ownership', embedded: true),
      'Licenses' => RightsManagementScreen.page('License', embedded: true),
      'Claims' => RightsManagementScreen.page('Claim', embedded: true),
      _ => null,
    };
  }
}


/// Record page owned by the Rights Management card.
class RightsManagementRecordsScreen extends StatelessWidget {
  const RightsManagementRecordsScreen({
    super.key,
    required this.host,
    required this.pageName,
  });

  final CatalogDataScreenState host;
  final String pageName;

  static const pageNames = <String>{
    'Territories', 'Rights Holders', 'Ownerships', 'Licenses', 'Claims',
  };

  @override
  Widget build(BuildContext context) =>
      host._rightsManagementPage(pageName) ?? const SizedBox.shrink();
}


extension _RightsManagementActions on CatalogDataScreenState {
Future<void> _openTerritoryEditor({Map<String, Object?>? existing, String initialType = 'region'}) async {
    final nameController = TextEditingController(text: existing?['name']?.toString() ?? '');
    String type = existing?['territory_type']?.toString() ?? initialType;
    String? parent = existing?['parent_region']?.toString();
    final regions = _territories
        .where((row) => row['territory_type'] == 'region')
        .map((row) => row['name'].toString()).toList();
    if (type == 'country' && parent == null && regions.isNotEmpty) parent = regions.first;
    final formKey = GlobalKey<FormState>();
    try {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: Text(existing == null ? 'Add Territory' : 'Edit Territory'),
            content: SizedBox(
              width: 360,
              child: Form(
                key: formKey,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextFormField(
                    controller: nameController,
                    autofocus: true,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Name'),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Name is required' : null,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: type,
                    decoration: const InputDecoration(labelText: 'Type'),
                    items: const [
                      DropdownMenuItem(value: 'region', child: Text('Region')),
                      DropdownMenuItem(value: 'country', child: Text('Country')),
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
                      decoration: const InputDecoration(labelText: 'Region'),
                      items: regions.map((region) => DropdownMenuItem(
                        value: region, child: Text(region),
                      )).toList(),
                      onChanged: (value) => setDialogState(() => parent = value),
                      validator: (value) => value == null ? 'Select a region' : null,
                    ),
                  ],
                ]),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel')),
              FilledButton(
                onPressed: () async {
                  if (!formKey.currentState!.validate()) return;
                  try {
                    await _service.saveTerritory(
                      id: existing?['id']?.toString(),
                      name: nameController.text,
                      type: type,
                      parentRegion: parent,
                    );
                    await _refreshRecords();
                    if (dialogContext.mounted) Navigator.pop(dialogContext);
                  } catch (error) {
                    _showMessage('Unable to save territory: $error');
                  }
                },
                child: const Text('Save'),
              ),
            ],
          ),
        ),
      );
    } finally {
      nameController.dispose();
    }
  }

Future<void> _deleteTerritory(Map<String, Object?> row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Territory?'),
        content: Text('Delete ${row['name']}? If it is a region, its country entries will also be deleted.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed != true) return;
    await _service.deleteTerritory(row['id'].toString());
    await _refreshRecords();
  }
}
