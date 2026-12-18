part of 'catalog_section_screen.dart';

extension _IndustryPartnersSections on CatalogSectionScreenState {
  Widget? _industryPartnersSectionPage(String section) {
    return switch (section) {
      'Labels' => _catalogueList(
        _visibleRows(_labels, 'Labels'),
        (row) => _namedEntityListTile(
          row: row, kind: 'Label', title: row['name'].toString(),
          subtitle: 'Company: ${row['company_name'] ?? '—'}',
          icon: Icons.label_outline, onTap: () => _showLabel(row),
        ),
        'No labels yet', 'Add record labels for your releases.',
        Icons.label_outline, tabName: 'Labels', listLayout: true,
      ),
      'Companies' => _catalogueList(
        _visibleRows(_companies, 'Companies'),
        (row) => _namedEntityListTile(
          row: row, kind: 'Company', title: row['name'].toString(),
          subtitle: 'Own company', icon: Icons.business_outlined,
          onTap: () => _showNamedRecord('Company', row),
        ),
        'No companies yet', 'Add your own companies; labels are linked to a company.',
        Icons.business_outlined, tabName: 'Companies', listLayout: true,
      ),
      'Publishers' => _catalogueList(
        _visibleRows(_publishers, 'Publishers'),
        (row) => _namedEntityListTile(
          row: row, kind: 'Publisher', title: row['name'].toString(),
          subtitle: 'Publishing company', icon: Icons.account_balance_outlined,
          onTap: () => _showNamedRecord('Publisher', row),
        ),
        'No publishers yet', 'Manage independent publishing companies used by compositions.',
        Icons.account_balance_outlined, tabName: 'Publishers', listLayout: true,
      ),
      'Distributors' => _catalogueList(
        _visibleRows(_distributors, 'Distributors'),
        (row) => _namedEntityListTile(
          row: row, kind: 'Distributor', title: row['name'].toString(),
          subtitle: 'Distribution company', icon: Icons.local_shipping_outlined,
          onTap: () => _showNamedRecord('Distributor', row),
        ),
        'No distributors yet', 'Manage distribution companies for your releases.',
        Icons.local_shipping_outlined, tabName: 'Distributors', listLayout: true,
      ),
      _ => null,
    };
  }
}
