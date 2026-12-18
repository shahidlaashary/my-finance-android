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
