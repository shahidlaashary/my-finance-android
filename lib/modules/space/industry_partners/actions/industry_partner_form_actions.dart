import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/catalog/screens/catalog_section_state.dart';
import 'package:my_finance/modules/space/industry_partners/screens/companies_screen.dart';
import 'package:my_finance/modules/space/industry_partners/screens/labels_screen.dart';
import 'package:my_finance/modules/space/industry_partners/screens/publishers_screen.dart';
import 'package:my_finance/modules/space/industry_partners/screens/distributors_screen.dart';

extension IndustryPartnerFormActions on CatalogSectionState {
  Map<String, Object?> industryPartnerFormInitialValues(
    String kind,
    Map<String, Object?>? existing,
  ) => switch (kind) {
    'Company' => companyFormValues(existing),
    'Label' => labelFormValues(existing),
    'Publisher' => publisherFormValues(existing),
    'Distributor' => distributorFormValues(existing),
    _ => throw StateError('Unsupported Industry Partner form: $kind'),
  };

  Future<void> saveIndustryPartnerEntry(
    String kind,
    Map<String, Object?> data, {
    Map<String, Object?>? existing,
  }) async {
    switch (kind) {
      case 'Company':
        await saveCompanyEntry(kind, data, existing: existing);
        break;
      case 'Label':
        await saveLabelEntry(kind, data, existing: existing);
        break;
      case 'Publisher':
        await savePublisherEntry(kind, data, existing: existing);
        break;
      case 'Distributor':
        await saveDistributorEntry(kind, data, existing: existing);
        break;
      default:
        throw StateError('Unsupported Industry Partner form: $kind');
    }
  }

  Future<List<Map<String, Object?>>> createCompanyReference(String name) async {
    await industryPartnersService.createCompany(name);
    final updated = await industryPartnersService.companies();
    if (mounted) updateView(() => companies = updated);
    return updated;
  }

  Future<List<Map<String, Object?>>> createPublisherReference(String name) async {
    await industryPartnersService.createPublisher(name);
    final updated = await industryPartnersService.publishers();
    if (mounted) updateView(() => publishers = updated);
    return updated;
  }
}
