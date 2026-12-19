part of 'catalog_data_screen.dart';

extension _PartnersPages on CatalogDataScreenState {
  Widget? _partnersPage(String page) {
    return switch (page) {
      'Labels' => _catalogList(
        _visibleRows(_labels, 'Labels'),
        (row) => _namedEntityListTile(
          row: row, kind: 'Label', title: row['name'].toString(),
          subtitle: 'Company: ${row['company_name'] ?? '—'}',
          icon: Icons.label_outline, onTap: () => _showLabel(row),
        ),
        'No labels yet', 'Add record labels for your releases.',
        Icons.label_outline, tabName: 'Labels', listLayout: true,
      ),
      'Companies' => _catalogList(
        _visibleRows(_companies, 'Companies'),
        (row) => _namedEntityListTile(
          row: row, kind: 'Company', title: row['name'].toString(),
          subtitle: 'Own company', icon: Icons.business_outlined,
          onTap: () => _showNamedRecord('Company', row),
        ),
        'No companies yet', 'Add your own companies; labels are linked to a company.',
        Icons.business_outlined, tabName: 'Companies', listLayout: true,
      ),
      'Publishers' => _catalogList(
        _visibleRows(_publishers, 'Publishers'),
        (row) => _namedEntityListTile(
          row: row, kind: 'Publisher', title: row['name'].toString(),
          subtitle: 'Publishing company', icon: Icons.account_balance_outlined,
          onTap: () => _showNamedRecord('Publisher', row),
        ),
        'No publishers yet', 'Manage independent publishing companies used by compositions.',
        Icons.account_balance_outlined, tabName: 'Publishers', listLayout: true,
      ),
      'Distributors' => _catalogList(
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


/// Record page owned by the Partners card.
class PartnersRecordsScreen extends StatelessWidget {
  const PartnersRecordsScreen({
    super.key,
    required this.host,
    required this.pageName,
  });

  final CatalogDataScreenState host;
  final String pageName;

  static const pageNames = <String>{
    'Labels', 'Companies', 'Publishers', 'Distributors',
  };

  @override
  Widget build(BuildContext context) =>
      host._partnersPage(pageName) ?? const SizedBox.shrink();
}


extension _PartnerSaveActions on CatalogDataScreenState {
  Future<void> _saveIndustryPartnerEntry(
    String kind,
    Map<String, Object?> data, {
    Map<String, Object?>? existing,
  }) async {
    final name = data['name'] as String? ?? '';
    final rawNotes = (data['notes'] as String? ?? '').trim();
    final notes = rawNotes.isEmpty ? null : rawNotes;
    final editing = existing != null;
    if (kind == 'Label') {
      final companyId = data['labelCompanyId']?.toString() ?? '';
      final website = (data['website'] as String? ?? '').trim();
      final contactPerson = (data['contactPerson'] as String? ?? '').trim();
      final email = (data['email'] as String? ?? '').trim();
      final phone = (data['phone'] as String? ?? '').trim();
      if (editing) await _service.updateLabel(existing['id'].toString(), name,
        companyId: companyId, website: website.isEmpty ? null : website,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone, notes: notes);
      else await _service.createLabel(name, companyId: companyId,
        website: website.isEmpty ? null : website,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone, notes: notes);
    } else if (kind == 'Publisher') {
      final website = (data['website'] as String? ?? '').trim();
      final contactPerson = (data['contactPerson'] as String? ?? '').trim();
      final email = (data['email'] as String? ?? '').trim();
      final phone = (data['phone'] as String? ?? '').trim();
      final address = (data['address'] as String? ?? '').trim();
      final country = (data['country'] as String? ?? '').trim();
      if (editing) await _service.updatePublisher(existing['id'].toString(), name,
        website: website.isEmpty ? null : website, contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone,
        address: address.isEmpty ? null : address, country: country.isEmpty ? null : country, notes: notes);
      else await _service.createPublisher(name,
        website: website.isEmpty ? null : website, contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone,
        address: address.isEmpty ? null : address, country: country.isEmpty ? null : country, notes: notes);
    } else if (kind == 'Distributor') {
      final website = (data['website'] as String? ?? '').trim();
      final portalUrl = (data['portalUrl'] as String? ?? '').trim();
      final contactPerson = (data['contactPerson'] as String? ?? '').trim();
      final email = (data['email'] as String? ?? '').trim();
      final phone = (data['phone'] as String? ?? '').trim();
      final address = (data['address'] as String? ?? '').trim();
      final country = (data['country'] as String? ?? '').trim();
      if (editing) await _service.updateDistributor(existing['id'].toString(), name,
        website: website.isEmpty ? null : website, portalUrl: portalUrl.isEmpty ? null : portalUrl,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone,
        address: address.isEmpty ? null : address, country: country.isEmpty ? null : country, notes: notes);
      else await _service.createDistributor(name,
        website: website.isEmpty ? null : website, portalUrl: portalUrl.isEmpty ? null : portalUrl,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone,
        address: address.isEmpty ? null : address, country: country.isEmpty ? null : country, notes: notes);
    } else if (kind == 'Company') {
      final website = (data['website'] as String? ?? '').trim();
      final contactPerson = (data['contactPerson'] as String? ?? '').trim();
      final email = (data['email'] as String? ?? '').trim();
      final phone = (data['phone'] as String? ?? '').trim();
      final address = (data['address'] as String? ?? '').trim();
      final country = (data['country'] as String? ?? '').trim();
      if (editing) await _service.updateCompany(existing['id'].toString(), name,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone,
        website: website.isEmpty ? null : website, address: address.isEmpty ? null : address,
        country: country.isEmpty ? null : country, notes: notes);
      else await _service.createCompany(name,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone,
        website: website.isEmpty ? null : website, address: address.isEmpty ? null : address,
        country: country.isEmpty ? null : country, notes: notes);
    }
  }
}


extension _PartnerDetails on CatalogDataScreenState {
Future<void> _showLabel(Map<String,Object?> label) async {
    final releases = await _service.releasesForLabel(label['id'].toString());
    if (!mounted) return;
    _showNamedRecord('Label', label, linkedReleases: releases);
  }

Future<void> _showNamedRecord(
    String kind,
    Map<String, Object?> row, {
    List<Map<String, Object?>> linkedReleases = const [],
  }) async {
    final fields = switch (kind) {
      'Label' => <(String, String)>[
        ('Company', 'company_name'),
        ('Contact Person', 'contact_person'),
        ('Email', 'email'),
        ('Phone', 'phone'),
        ('Website', 'website'),
        ('Notes', 'notes'),
      ],
      'Company' => <(String, String)>[
        ('Contact Person', 'contact_person'),
        ('Email', 'email'),
        ('Phone', 'phone'),
        ('Website', 'website'),
        ('Address', 'address'),        ('Country', 'country'),
        ('Notes', 'notes'),
      ],
      'Publisher' => <(String, String)>[
        ('Contact Person', 'contact_person'),
        ('Email', 'email'),
        ('Phone', 'phone'),
        ('Website', 'website'),
        ('Address', 'address'),
        ('Country', 'country'),
        ('Notes', 'notes'),
      ],
      'Distributor' => <(String, String)>[
        ('Contact Person', 'contact_person'),
        ('Email', 'email'),
        ('Phone', 'phone'),
        ('Website', 'website'),
        ('Distribution Portal', 'portal_url'),
        ('Address', 'address'),
        ('Country', 'country'),
        ('Notes', 'notes'),
      ],
      _ => <(String, String)>[],
    };
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(sheet).height * .72,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              Text(
                row['name']?.toString() ?? kind,
                style: Theme.of(sheet).textTheme.titleLarge,
              ),
              const SizedBox(height: 14),
              ...fields.where((field) =>
                (row[field.$2]?.toString().trim() ?? '').isNotEmpty
              ).map((field) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(field.$1,
                      style: Theme.of(sheet).textTheme.labelMedium?.copyWith(
                        color: Theme.of(sheet).colorScheme.onSurfaceVariant,
                      )),
                    const SizedBox(height: 3),
                    SelectableText(row[field.$2].toString(),
                      style: Theme.of(sheet).textTheme.bodyLarge),
                  ],
                ),
              )),
              if (linkedReleases.isNotEmpty) ...[
                const Divider(height: 24),
                Text('Linked Releases',
                  style: Theme.of(sheet).textTheme.titleMedium),
                ...linkedReleases.map((release) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    child: Text(release['release_number'].toString()),
                  ),
                  title: Text(release['title'].toString()),
                  subtitle: Text(
                    '${release['release_type']} • ${release['track_count']} tracks',
                  ),
                  onTap: () {
                    Navigator.pop(sheet);
                    _showRelease(release);
                  },
                )),
              ],
            ],
          ),
        ),
      ),
    );
  }
  Future<void> _deleteIndustryPartnerRecord(String kind, Map<String, Object?> row) async {
    await _service.deleteCatalogRecord(kind, row['id'].toString());
  }
}
