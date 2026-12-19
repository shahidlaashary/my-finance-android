import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/industry_partners/screens/industry_partner_section_state.dart';
import 'package:my_finance/modules/space/screens/space_section_host.dart';
import 'package:my_finance/modules/space/industry_partners/widgets/industry_partner_list.dart';
import 'package:my_finance/modules/space/industry_partners/actions/industry_partner_form_actions.dart';
import 'package:my_finance/modules/space/industry_partners/actions/industry_partner_record_actions.dart';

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

class CompaniesScreen extends StatefulWidget implements SpaceSectionHost {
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
