part of 'catalog_section_screen.dart';

extension _RightsManagementSections on CatalogSectionScreenState {
  Widget? _rightsManagementSectionPage(String section) {
    return switch (section) {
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
      'Rights Holders' => RightsManagementScreen.sectionPage('Rights Holder', embedded: true),
      'Ownerships' => RightsManagementScreen.sectionPage('Ownership', embedded: true),
      'Licenses' => RightsManagementScreen.sectionPage('License', embedded: true),
      'Claims' => RightsManagementScreen.sectionPage('Claim', embedded: true),
      _ => null,
    };
  }
}
