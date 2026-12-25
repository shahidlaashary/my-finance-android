import 'package:flutter/material.dart';
import 'package:my_finance/core/widgets/app_form_sheet.dart';
import 'package:my_finance/modules/space/industry_partners/widgets/industry_partner_forms.dart';
import 'package:my_finance/modules/space/industry_partners/screens/industry_partner_section_state.dart';
import 'package:my_finance/modules/space/industry_partners/actions/industry_partner_record_actions.dart';
import 'package:my_finance/modules/space/services/workspace_data_notifier.dart';

/// Shared add/edit form flow for companies, labels, publishers and distributors.
mixin IndustryPartnerFormActions<T extends StatefulWidget> on IndustryPartnersSectionState<T> {
  Map<String, Object?> industryPartnerFormInitialValues(String kind, Map<String, Object?>? existing) => switch (kind) {
    'Company' => companyFormValues(existing),
    'Label' => labelFormValues(existing),
    'Publisher' => publisherFormValues(existing),
    'Distributor' => distributorFormValues(existing),
    _ => throw StateError('Unsupported Industry Partner form: $kind'),
  };

  Future<void> openIndustryPartnerForm(String kind, {Map<String, Object?>? existing}) async {
    final initialValues = industryPartnerFormInitialValues(kind, existing);
    await AppFormSheet.show<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Colors.transparent,
      maxHeightFactor: .80,
      manageKeyboardInsets: true,
      builder: (sheet) => Column(children: [
        AppFormSheetHeader(
          title: '${existing == null ? 'Add' : 'Edit'} $kind',
          onClose: () => Navigator.pop(sheet),
          padding: const EdgeInsets.fromLTRB(20, 0, 8, 0),
          titleStyle: Theme.of(sheet).textTheme.titleLarge,
        ),
        Expanded(child: IndustryPartnerForms(
          kind: kind,
          companies: companies,
          initialValues: initialValues,
          onRefreshCompanies: () => industryPartnersService.companies(),
          onSave: (values) async {
            await saveIndustryPartnerEntry(kind, values, existing: existing);
            WorkspaceDataNotifier.notifyChanged();
            await refreshRecords();
            if (mounted) showMessage('$kind ${existing == null ? 'added' : 'updated'} successfully.');
            if (sheet.mounted) Navigator.pop(sheet);
          },
        )),
      ]),
    );
  }

  Future<void> saveIndustryPartnerEntry(String kind, Map<String, Object?> data, {Map<String, Object?>? existing}) async {
    switch (kind) {
      case 'Company': await saveCompanyEntry(kind, data, existing: existing); break;
      case 'Label': await saveLabelEntry(kind, data, existing: existing); break;
      case 'Publisher': await savePublisherEntry(kind, data, existing: existing); break;
      case 'Distributor': await saveDistributorEntry(kind, data, existing: existing); break;
      default: throw StateError('Unsupported Industry Partner form: $kind');
    }
  }
}
