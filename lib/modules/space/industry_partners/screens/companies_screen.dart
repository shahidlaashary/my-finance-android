import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/industry_partners/screens/industry_partner_section_state.dart';
import 'package:my_finance/modules/space/catalog/screens/catalog_section_state.dart' show CatalogSectionHost;
import 'package:my_finance/modules/space/industry_partners/widgets/industry_partner_list.dart';
import 'package:my_finance/modules/space/industry_partners/actions/industry_partner_form_actions.dart';

extension CompaniesScreenCrud on IndustryPartnersSectionState {
  Map<String, Object?> companyFormValues(Map<String, Object?>? existing) => {
    'name': existing?['name'],
    'notes': existing?['notes'],
    'website': existing?['website'],
    'contactPerson': existing?['contact_person'],
    'email': existing?['email'],
    'phone': existing?['phone'],
    'address': existing?['address'],
    'country': existing?['country'],
  };

  Future<void> saveCompanyEntry(String kind, Map<String, Object?> data, {Map<String, Object?>? existing}) async {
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
      await industryPartnersService.updateCompany(existing['id'].toString(), name,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone,
        website: website.isEmpty ? null : website, address: address.isEmpty ? null : address,
        country: country.isEmpty ? null : country, notes: notes);
    } else {
      await industryPartnersService.createCompany(name,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone,
        website: website.isEmpty ? null : website, address: address.isEmpty ? null : address,
        country: country.isEmpty ? null : country, notes: notes);
    }
  }

  Future<void> deleteCompaniesRecord(Map<String, Object?> row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Company?'),
        content: Text('Delete "${row['name']}"? This action cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await industryPartnersService.deleteRecord('Company', row['id'].toString());
      await refreshRecords();
      if (mounted) showMessage('Company deleted successfully.');
    } catch (error) {
      if (mounted) showMessage('Could not delete Company. $error');
    }
  }
}


extension CompaniesRead on IndustryPartnersSectionState {
  Future<void> showCompany(Map<String, Object?> row) async {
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
              Text(row['name']?.toString() ?? 'Company',
                style: Theme.of(sheet).textTheme.titleLarge),
              const SizedBox(height: 14),
              ...< (String, String)>[
                ('Contact Person', 'contact_person'),
                ('Email', 'email'),
                ('Phone', 'phone'),
                ('Website', 'website'),
                ('Address', 'address'),
                ('Country', 'country'),
                ('Notes', 'notes'),
              ].where((field) =>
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
            ],
          ),
        ),
      ),
    );
  }

  Widget companiesPage() => catalogList(
        visibleRows(companies, 'Companies'),
        (row) => namedEntityListTile(
          row: row, kind: 'Company', title: row['name'].toString(),
          subtitle: 'Own company', icon: Icons.business_outlined,
          onTap: () => showCompany(row),
          onEdit: () => openIndustryPartnerForm('Company', existing: row),
          onDelete: () => deleteCompaniesRecord(row),
        ),
        'No companies yet', 'Add your own companies; labels are linked to a company.',
        Icons.business_outlined, tabName: 'Companies', listLayout: true,
      );
}

class CompaniesScreen extends StatefulWidget implements CatalogSectionHost {
  const CompaniesScreen({super.key, this.initialAction, this.initialSearchResult});
  final String? initialAction;
  final Map<String, Object?>? initialSearchResult;
  @override
  String get initialPage => 'Companies';
  @override
  bool get showAppBar => true;
  @override
  ValueChanged<String>? get onPageChanged => null;
  @override
  State<CompaniesScreen> createState() => _CompaniesScreenState();
}
class _CompaniesScreenState extends IndustryPartnersSectionState<CompaniesScreen> {
  @override
  Widget? industryPartnerPage(String page) => companiesPage();

  @override
  Future<void> openIndustryPartnerSearchResult(String kind, Map<String, Object?> row) async {
    if (kind == 'Company') await showCompany(row);
  }
}
