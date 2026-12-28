import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/space/industry_partners/screens/industry_partner_section_state.dart';
import 'package:my_finance/modules/space/screens/space_section_host.dart';
import 'package:my_finance/modules/space/industry_partners/widgets/industry_partner_list.dart';
import 'package:my_finance/modules/space/industry_partners/actions/industry_partner_form_actions.dart';
import 'package:my_finance/modules/space/industry_partners/actions/industry_partner_record_actions.dart';

extension CompaniesRead on IndustryPartnersSectionState {
  Future<void> showCompany(Map<String, Object?> row) =>
      showIndustryPartnerDetails(
        row,
        fallbackTitle: 'Company',
        fields: const [
          ('Contact Person', 'contact_person'),
          ('Email', 'email'),
          ('Phone', 'phone'),
          ('Website', 'website'),
          ('Address', 'address'),
          ('Country', 'country'),
          ('Notes', 'notes'),
        ],
      );

  Widget companiesPage() => catalogList(
        visibleRows(companies, 'Companies'),
        (row) => namedEntityListTile(
          row: row, kind: 'Company', title: row['name'].toString(),
          subtitle: appText(context, 'Own company', 'Own company'), icon: Icons.business_outlined,
          onTap: () => showCompany(row),
          onEdit: () => openIndustryPartnerForm('Company', existing: row),
          onDelete: () => deleteCompaniesRecord(row),
        ),
        'No companies yet', 'Add your own companies; labels are linked to a company.',
        Icons.business_outlined, tabName: 'Companies', listLayout: true,
      );
}

/// Industry Partners section showing company records and their linked details.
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
class _CompaniesScreenState extends IndustryPartnersSectionState<CompaniesScreen> with IndustryPartnerFormActions<CompaniesScreen> {
  @override
  Widget? industryPartnerPage(String page) => companiesPage();

  @override
  Future<void> openIndustryPartnerSearchResult(String kind, Map<String, Object?> row) async {
    if (kind == 'Company') await showCompany(row);
  }
}
