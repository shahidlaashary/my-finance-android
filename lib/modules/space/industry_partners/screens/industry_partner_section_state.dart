import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/catalog/screens/catalog_section_state.dart';

abstract class IndustryPartnersSectionState<T extends StatefulWidget>
    extends CatalogSectionState<T> {
  @override
  Future<void> performLoadRecords() async {
    updateView(() {
      loading = true;
      error = null;
    });
    try {
      final partners = await industryPartnersData.load();
      if (!mounted) return;
      updateView(() {
        labels = partners['labels'] as List<Map<String, Object?>>;
        companies = partners['companies'] as List<Map<String, Object?>>;
        publishers = partners['publishers'] as List<Map<String, Object?>>;
        distributors = partners['distributors'] as List<Map<String, Object?>>;
        loading = false;
      });
    } catch (exception) {
      if (!mounted) return;
      updateView(() {
        error = exception.toString();
        loading = false;
      });
    }
  }

  @override
  Widget? buildSectionPage(String page) => industryPartnerPage(page);

  Widget? industryPartnerPage(String page);

  @override
  Future<void> handleInitialSearchResult(Map<String, Object?> result) async {
    final row = result['row'] as Map<String, Object?>;
    final kind = result['kind']?.toString() ?? '';
    await openIndustryPartnerSearchResult(kind, row);
  }

  Future<void> openIndustryPartnerSearchResult(
    String kind,
    Map<String, Object?> row,
  );
}
