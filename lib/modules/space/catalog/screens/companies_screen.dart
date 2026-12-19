part of 'catalog_data_screen.dart';

extension _CompaniesScreenCrud on CatalogDataScreenState {
  Map<String, Object?> _companyFormValues(Map<String, Object?>? existing) => {
    'name': existing?['name'],
    'notes': existing?['notes'],
    'website': existing?['website'],
    'contactPerson': existing?['contact_person'],
    'email': existing?['email'],
    'phone': existing?['phone'],
    'address': existing?['address'],
    'country': existing?['country'],
  };

  Future<void> _saveCompanyEntry(String kind, Map<String, Object?> data, {Map<String, Object?>? existing}) async {
    final name = data['name'] as String? ?? '';
    final rawNotes = (data['notes'] as String? ?? '').trim();
    final notes = rawNotes.isEmpty ? null : rawNotes;
    final website = (data['website'] as String? ?? '').trim();
    final contactPerson = (data['contactPerson'] as String? ?? '').trim();
    final email = (data['email'] as String? ?? '').trim();
    final phone = (data['phone'] as String? ?? '').trim();
    final address = (data['address'] as String? ?? '').trim();
    final country = (data['country'] as String? ?? '').trim();
    if (existing != null) {
      await _service.updateCompany(existing['id'].toString(), name,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone,
        website: website.isEmpty ? null : website, address: address.isEmpty ? null : address,
        country: country.isEmpty ? null : country, notes: notes);
    } else {
      await _service.createCompany(name,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone,
        website: website.isEmpty ? null : website, address: address.isEmpty ? null : address,
        country: country.isEmpty ? null : country, notes: notes);
    }
  }

  Future<void> _deleteCompaniesRecord(Map<String, Object?> row) async {
    await _service.deleteCatalogRecord('Company', row['id'].toString());
  }
}


extension _CompaniesRead on CatalogDataScreenState {
  Widget _companiesPage() => _catalogList(
        _visibleRows(_companies, 'Companies'),
        (row) => _namedEntityListTile(
          row: row, kind: 'Company', title: row['name'].toString(),
          subtitle: 'Own company', icon: Icons.business_outlined,
          onTap: () => _showNamedRecord('Company', row),
        ),
        'No companies yet', 'Add your own companies; labels are linked to a company.',
        Icons.business_outlined, tabName: 'Companies', listLayout: true,
      );
}

class CompaniesScreen extends StatelessWidget {
  const CompaniesScreen({super.key, this.initialAction, this.initialSearchResult});

  final String? initialAction;
  final Map<String, Object?>? initialSearchResult;

  @override
  Widget build(BuildContext context) =>
      CatalogDataScreen(
        initialPage: 'Companies',
        showAppBar: true,
        initialAction: initialAction,
        initialSearchResult: initialSearchResult,
      );
}
