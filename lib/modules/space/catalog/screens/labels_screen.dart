import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:my_finance/core/widgets/app_form_sheet.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../widgets/catalog_plus_sheet.dart';
import '../widgets/catalog_forms.dart';
import '../widgets/royalty_forms.dart';
import 'package:my_finance/modules/space/content_id/domain/entities/media_file.dart';
import 'package:my_finance/modules/space/rights/services/rights_management_service.dart';
import '../services/catalog_service.dart';
import '../services/catalog_management_data.dart';
import '../services/industry_partners_data.dart';
import '../services/royalty_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'distribution_management_screen.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import '../services/composition_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';
import 'catalog_screen.dart';
import 'catalog_list.dart';
import 'partners_screen.dart';
import 'catalog_form_actions.dart';
import 'artists_screen.dart';
import 'stores_platforms_screen.dart';
import 'releases_screen.dart';
import 'compositions_screen.dart';
import 'tracks_screen.dart';
import 'contributors_screen.dart';
import 'royalties_screen.dart';
import 'labels_screen.dart';
import 'companies_screen.dart';
import 'publishers_screen.dart';
import 'distributors_screen.dart';
import 'catalog_data_screen.dart';

extension LabelsScreenCrud on CatalogDataScreenState {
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
      await service.updateLabel(existing['id'].toString(), name, companyId: companyId,
        website: website.isEmpty ? null : website,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone, notes: notes);
    } else {
      await service.createLabel(name, companyId: companyId,
        website: website.isEmpty ? null : website,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone, notes: notes);
    }
  }

  Future<void> deleteLabelsRecord(Map<String, Object?> row) async {
    await service.deleteCatalogRecord('Label', row['id'].toString());
  }
}


extension LabelDetails on CatalogDataScreenState {
Future<void> showLabel(Map<String,Object?> label) async {
    final releases = await service.releasesForLabel(label['id'].toString());
    if (!mounted) return;
    showNamedRecord('Label', label, linkedReleases: releases);
  }
}


extension LabelsRead on CatalogDataScreenState {
  Widget labelsPage() => catalogList(
        visibleRows(labels, 'Labels'),
        (row) => namedEntityListTile(
          row: row, kind: 'Label', title: row['name'].toString(),
          subtitle: 'Company: ${row['company_name'] ?? '—'}',
          icon: Icons.label_outline, onTap: () => showLabel(row),
        ),
        'No labels yet', 'Add record labels for your releases.',
        Icons.label_outline, tabName: 'Labels', listLayout: true,
      );
}

class LabelsScreen extends StatelessWidget {
  const LabelsScreen({super.key, this.initialAction, this.initialSearchResult});

  final String? initialAction;
  final Map<String, Object?>? initialSearchResult;

  @override
  Widget build(BuildContext context) =>
      CatalogDataScreen(
        initialPage: 'Labels',
        showAppBar: true,
        initialAction: initialAction,
        initialSearchResult: initialSearchResult,
      );
}
