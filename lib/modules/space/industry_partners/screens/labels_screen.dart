import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/industry_partners/screens/industry_partner_section_state.dart';
import 'package:my_finance/modules/space/catalog/screens/catalog_section_state.dart' show CatalogSectionHost;
import 'package:my_finance/modules/space/industry_partners/widgets/industry_partner_list.dart';
import 'package:my_finance/modules/space/industry_partners/actions/industry_partner_form_actions.dart';

extension LabelsScreenCrud on IndustryPartnersSectionState {
  Map<String, Object?> labelFormValues(Map<String, Object?>? existing) => {
    'name': existing?['name'],
    'notes': existing?['notes'],
    'labelCompanyId': existing?['company_id'],
    'website': existing?['website'],
    'contactPerson': existing?['contact_person'],
    'email': existing?['email'],
    'phone': existing?['phone'],
  };

  Future<void> saveLabelEntry(String kind, Map<String, Object?> data, {Map<String, Object?>? existing}) async {
    final name = data['name'] as String? ?? '';
    final rawNotes = (data['notes'] as String? ?? '').trim();
    final notes = rawNotes.isEmpty ? null : rawNotes;
    final companyId = data['labelCompanyId']?.toString() ?? '';
    final website = (data['website'] as String? ?? '').trim();
    final contactPerson = (data['contactPerson'] as String? ?? '').trim();
    final email = (data['email'] as String? ?? '').trim();
    final phone = (data['phone'] as String? ?? '').trim();
    if (existing != null) {
      await industryPartnersService.updateLabel(existing['id'].toString(), name, companyId: companyId,
        website: website.isEmpty ? null : website,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone, notes: notes);
    } else {
      await industryPartnersService.createLabel(name, companyId: companyId,
        website: website.isEmpty ? null : website,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone, notes: notes);
    }
  }

  Future<void> deleteLabelsRecord(Map<String, Object?> row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Label?'),
        content: Text('Delete "${row['name']}"? This action cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await industryPartnersService.deleteRecord('Label', row['id'].toString());
      await refreshRecords();
      if (mounted) showMessage('Label deleted successfully.');
    } catch (error) {
      if (mounted) showMessage('Could not delete Label. $error');
    }
  }
}


extension LabelDetails on IndustryPartnersSectionState {
  Future<void> showLabel(Map<String, Object?> row) async {
    final linkedReleases = await service.releasesForLabel(row['id'].toString());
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
              Text(row['name']?.toString() ?? 'Label',
                style: Theme.of(sheet).textTheme.titleLarge),
              const SizedBox(height: 14),
              ...< (String, String)>[
                ('Company', 'company_name'),
                ('Contact Person', 'contact_person'),
                ('Email', 'email'),
                ('Phone', 'phone'),
                ('Website', 'website'),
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
              if (linkedReleases.isNotEmpty) ...[
                const Divider(height: 24),
                Text('Linked Releases', style: Theme.of(sheet).textTheme.titleMedium),
                ...linkedReleases.map((release) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(child: Text(release['release_number'].toString())),
                  title: Text(release['title'].toString()),
                  subtitle: Text('${release['release_type']} • ${release['track_count']} tracks'),
                  onTap: () { Navigator.pop(sheet); showLinkedRelease(release); },
                )),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

extension LabelsRead on IndustryPartnersSectionState {
  void showLinkedRelease(Map<String, Object?> release) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(release['title']?.toString() ?? 'Release',
                style: Theme.of(sheet).textTheme.titleLarge),
              const SizedBox(height: 12),
              Text('Release number: ${release['release_number'] ?? '—'}'),
              Text('Type: ${release['release_type'] ?? '—'}'),
              Text('Tracks: ${release['track_count'] ?? '0'}'),
            ],
          ),
        ),
      ),
    );
  }

  Widget labelsPage() => catalogList(
        visibleRows(labels, 'Labels'),
        (row) => namedEntityListTile(
          row: row, kind: 'Label', title: row['name'].toString(),
          subtitle: 'Company: ${row['company_name'] ?? '—'}',
          icon: Icons.label_outline, onTap: () => showLabel(row),
          onEdit: () => openIndustryPartnerForm('Label', existing: row),
          onDelete: () => deleteLabelsRecord(row),
        ),
        'No labels yet', 'Add record labels for your releases.',
        Icons.label_outline, tabName: 'Labels', listLayout: true,
      );
}

class LabelsScreen extends StatefulWidget implements CatalogSectionHost {
  const LabelsScreen({super.key, this.initialAction, this.initialSearchResult});
  final String? initialAction;
  final Map<String, Object?>? initialSearchResult;
  @override
  String get initialPage => 'Labels';
  @override
  bool get showAppBar => true;
  @override
  ValueChanged<String>? get onPageChanged => null;
  @override
  State<LabelsScreen> createState() => _LabelsScreenState();
}
class _LabelsScreenState extends IndustryPartnersSectionState<LabelsScreen> {
  @override
  Widget? industryPartnerPage(String page) => labelsPage();

  @override
  Future<void> openIndustryPartnerSearchResult(String kind, Map<String, Object?> row) async {
    if (kind == 'Label') await showLabel(row);
  }
}
