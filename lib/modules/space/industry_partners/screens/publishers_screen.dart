import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/industry_partners/screens/industry_partner_section_state.dart';
import 'package:my_finance/modules/space/catalog/screens/catalog_section_state.dart' show CatalogSectionHost;
import 'package:my_finance/modules/space/industry_partners/widgets/industry_partner_list.dart';
import 'package:my_finance/modules/space/industry_partners/actions/industry_partner_form_actions.dart';

extension PublishersScreenCrud on IndustryPartnersSectionState {
  Map<String, Object?> publisherFormValues(Map<String, Object?>? existing) => {
    'name': existing?['name'],
    'notes': existing?['notes'],
    'website': existing?['website'],
    'contactPerson': existing?['contact_person'],
    'email': existing?['email'],
    'phone': existing?['phone'],
    'address': existing?['address'],
    'country': existing?['country'],
  };

  Future<void> savePublisherEntry(String kind, Map<String, Object?> data, {Map<String, Object?>? existing}) async {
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
      await industryPartnersService.updatePublisher(existing['id'].toString(), name,
        website: website.isEmpty ? null : website, contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone,
        address: address.isEmpty ? null : address, country: country.isEmpty ? null : country, notes: notes);
    } else {
      await industryPartnersService.createPublisher(name,
        website: website.isEmpty ? null : website, contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone,
        address: address.isEmpty ? null : address, country: country.isEmpty ? null : country, notes: notes);
    }
  }

  Future<void> deletePublishersRecord(Map<String, Object?> row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Publisher?'),
        content: Text('Delete "${row['name']}"? This action cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await industryPartnersService.deleteRecord('Publisher', row['id'].toString());
      await refreshRecords();
      if (mounted) showMessage('Publisher deleted successfully.');
    } catch (error) {
      if (mounted) showMessage('Could not delete Publisher. $error');
    }
  }
}


extension PublishersRead on IndustryPartnersSectionState {
  Future<void> showPublisher(Map<String, Object?> row) async {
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
              Text(row['name']?.toString() ?? 'Publisher',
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

  Widget publishersPage() => catalogList(
        visibleRows(publishers, 'Publishers'),
        (row) => namedEntityListTile(
          row: row, kind: 'Publisher', title: row['name'].toString(),
          subtitle: 'Publishing company', icon: Icons.account_balance_outlined,
          onTap: () => showPublisher(row),
          onEdit: () => openIndustryPartnerForm('Publisher', existing: row),
          onDelete: () => deletePublishersRecord(row),
        ),
        'No publishers yet', 'Manage independent publishing companies used by compositions.',
        Icons.account_balance_outlined, tabName: 'Publishers', listLayout: true,
      );
}

class PublishersScreen extends StatefulWidget implements CatalogSectionHost {
  const PublishersScreen({super.key, this.initialAction, this.initialSearchResult});
  final String? initialAction;
  final Map<String, Object?>? initialSearchResult;
  @override
  String get initialPage => 'Publishers';
  @override
  bool get showAppBar => true;
  @override
  ValueChanged<String>? get onPageChanged => null;
  @override
  State<PublishersScreen> createState() => _PublishersScreenState();
}
class _PublishersScreenState extends IndustryPartnersSectionState<PublishersScreen> {
  @override
  Widget? industryPartnerPage(String page) => publishersPage();

  @override
  Future<void> openIndustryPartnerSearchResult(String kind, Map<String, Object?> row) async {
    if (kind == 'Publisher') await showPublisher(row);
  }
}
