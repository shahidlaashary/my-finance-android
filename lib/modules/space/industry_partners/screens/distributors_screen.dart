import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/space/industry_partners/screens/industry_partner_section_state.dart';
import 'package:my_finance/modules/space/screens/space_section_host.dart';
import 'package:my_finance/modules/space/industry_partners/widgets/industry_partner_list.dart';
import 'package:my_finance/modules/space/industry_partners/actions/industry_partner_form_actions.dart';
import 'package:my_finance/modules/space/industry_partners/actions/industry_partner_record_actions.dart';

extension DistributorsRead on IndustryPartnersSectionState {
  Future<void> showDistributor(Map<String, Object?> row) =>
      showIndustryPartnerDetails(
        row,
        fallbackTitle: 'Distributor',
        fields: const [
          ('Contact Person', 'contact_person'),
          ('Email', 'email'),
          ('Phone', 'phone'),
          ('Website', 'website'),
          ('Distribution Portal', 'portal_url'),
          ('Address', 'address'),
          ('Country', 'country'),
          ('Notes', 'notes'),
        ],
      );

  Widget distributorsPage() => catalogList(
        visibleRows(distributors, 'Distributors'),
        (row) => namedEntityListTile(
          row: row, kind: 'Distributor', title: row['name'].toString(),
          subtitle: appText(context, 'Distribution company', 'Distribution company'), icon: Icons.local_shipping_outlined,
          onTap: () => showDistributor(row),
          onEdit: () => openIndustryPartnerForm('Distributor', existing: row),
          onDelete: () => deleteDistributorsRecord(row),
        ),
        'No distributors yet', 'Manage distribution companies for your releases.',
        Icons.local_shipping_outlined, tabName: 'Distributors', listLayout: true,
      );
}

/// Industry Partners section for distributor records and delivery contacts.
class DistributorsScreen extends StatefulWidget implements SpaceSectionHost {
  const DistributorsScreen({super.key, this.initialAction, this.initialSearchResult});
  final String? initialAction;
  final Map<String, Object?>? initialSearchResult;
  @override
  String get initialPage => 'Distributors';
  @override
  bool get showAppBar => true;
  @override
  ValueChanged<String>? get onPageChanged => null;
  @override
  State<DistributorsScreen> createState() => _DistributorsScreenState();
}
class _DistributorsScreenState extends IndustryPartnersSectionState<DistributorsScreen> with IndustryPartnerFormActions<DistributorsScreen> {
  @override
  Widget? industryPartnerPage(String page) => distributorsPage();

  @override
  Future<void> openIndustryPartnerSearchResult(String kind, Map<String, Object?> row) async {
    if (kind == 'Distributor') await showDistributor(row);
  }
}
