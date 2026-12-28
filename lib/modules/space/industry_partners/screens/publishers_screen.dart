import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/space/industry_partners/screens/industry_partner_section_state.dart';
import 'package:my_finance/modules/space/screens/space_section_host.dart';
import 'package:my_finance/modules/space/industry_partners/widgets/industry_partner_list.dart';
import 'package:my_finance/modules/space/industry_partners/actions/industry_partner_form_actions.dart';
import 'package:my_finance/modules/space/industry_partners/actions/industry_partner_record_actions.dart';

extension PublishersRead on IndustryPartnersSectionState {
  Future<void> showPublisher(Map<String, Object?> row) =>
      showIndustryPartnerDetails(
        row,
        fallbackTitle: 'Publisher',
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

  Widget publishersPage() => catalogList(
        visibleRows(publishers, 'Publishers'),
        (row) => namedEntityListTile(
          row: row, kind: 'Publisher', title: row['name'].toString(),
          subtitle: appText(context, 'Publishing company', 'Publishing company'), icon: Icons.account_balance_outlined,
          onTap: () => showPublisher(row),
          onEdit: () => openIndustryPartnerForm('Publisher', existing: row),
          onDelete: () => deletePublishersRecord(row),
        ),
        'No publishers yet', 'Manage independent publishing companies used by compositions.',
        Icons.account_balance_outlined, tabName: 'Publishers', listLayout: true,
      );
}

/// Industry Partners section for publisher records and their contact details.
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
class _PublishersScreenState extends IndustryPartnersSectionState<PublishersScreen> with IndustryPartnerFormActions<PublishersScreen> {
  @override
  Widget? industryPartnerPage(String page) => publishersPage();

  @override
  Future<void> openIndustryPartnerSearchResult(String kind, Map<String, Object?> row) async {
    if (kind == 'Publisher') await showPublisher(row);
  }
}
