import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/industry_partners/screens/industry_partner_section_state.dart';
import 'package:my_finance/modules/space/screens/space_section_host.dart';
import 'package:my_finance/modules/space/industry_partners/widgets/industry_partner_list.dart';
import 'package:my_finance/modules/space/industry_partners/actions/industry_partner_form_actions.dart';
import 'package:my_finance/modules/space/industry_partners/actions/industry_partner_record_actions.dart';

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

class PublishersScreen extends StatefulWidget implements SpaceSectionHost {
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
