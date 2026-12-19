import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:my_finance/core/widgets/app_form_sheet.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:my_finance/modules/space/catalog/widgets/catalog_plus_sheet.dart';
import 'package:my_finance/modules/space/catalog/widgets/catalog_forms.dart';
import 'package:my_finance/modules/space/catalog/widgets/royalty_forms.dart';
import 'package:my_finance/modules/space/content_id/domain/entities/media_file.dart';
import 'package:my_finance/modules/space/rights/services/rights_management_service.dart';
import 'package:my_finance/modules/space/catalog/services/catalog_service.dart';
import 'package:my_finance/modules/space/catalog/services/catalog_management_data.dart';
import 'package:my_finance/modules/space/industry_partners/services/industry_partners_data.dart';
import 'package:my_finance/modules/space/catalog/services/royalty_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'package:my_finance/modules/space/catalog/screens/distribution_management_screen.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import 'package:my_finance/modules/space/catalog/services/composition_service.dart';
import 'package:my_finance/modules/space/content_id/application/services/media_library_service.dart';
import 'package:my_finance/modules/space/catalog/screens/catalog_data_screen.dart';

extension DistributorsScreenCrud on CatalogDataScreenState {
  Map<String, Object?> distributorFormValues(Map<String, Object?>? existing) => {
    'name': existing?['name'],
    'notes': existing?['notes'],
    'website': existing?['website'],
    'portalUrl': existing?['portal_url'],
    'contactPerson': existing?['contact_person'],
    'email': existing?['email'],
    'phone': existing?['phone'],
    'address': existing?['address'],
    'country': existing?['country'],
  };

  Future<void> saveDistributorEntry(String kind, Map<String, Object?> data, {Map<String, Object?>? existing}) async {
    final name = data['name'] as String? ?? '';
    final rawNotes = (data['notes'] as String? ?? '').trim();
    final notes = rawNotes.isEmpty ? null : rawNotes;
    final website = (data['website'] as String? ?? '').trim();
    final portalUrl = (data['portalUrl'] as String? ?? '').trim();
    final contactPerson = (data['contactPerson'] as String? ?? '').trim();
    final email = (data['email'] as String? ?? '').trim();
    final phone = (data['phone'] as String? ?? '').trim();
    final address = (data['address'] as String? ?? '').trim();
    final country = (data['country'] as String? ?? '').trim();
    if (existing != null) {
      await service.updateDistributor(existing['id'].toString(), name,
        website: website.isEmpty ? null : website, portalUrl: portalUrl.isEmpty ? null : portalUrl,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone,
        address: address.isEmpty ? null : address, country: country.isEmpty ? null : country, notes: notes);
    } else {
      await service.createDistributor(name,
        website: website.isEmpty ? null : website, portalUrl: portalUrl.isEmpty ? null : portalUrl,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone,
        address: address.isEmpty ? null : address, country: country.isEmpty ? null : country, notes: notes);
    }
  }

  Future<void> deleteDistributorsRecord(Map<String, Object?> row) async {
    await service.deleteCatalogRecord('Distributor', row['id'].toString());
  }
}


extension DistributorsRead on CatalogDataScreenState {
  Future<void> showDistributor(Map<String, Object?> row) async {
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
              Text(row['name']?.toString() ?? 'Distributor',
                style: Theme.of(sheet).textTheme.titleLarge),
              const SizedBox(height: 14),
              ...< (String, String)>[
                ('Contact Person', 'contact_person'),
                ('Email', 'email'),
                ('Phone', 'phone'),
                ('Website', 'website'),
                ('Distribution Portal', 'portal_url'),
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

  Widget distributorsPage() => catalogList(
        visibleRows(distributors, 'Distributors'),
        (row) => namedEntityListTile(
          row: row, kind: 'Distributor', title: row['name'].toString(),
          subtitle: 'Distribution company', icon: Icons.local_shipping_outlined,
          onTap: () => showDistributor(row),
        ),
        'No distributors yet', 'Manage distribution companies for your releases.',
        Icons.local_shipping_outlined, tabName: 'Distributors', listLayout: true,
      );
}

class DistributorsScreen extends StatelessWidget {
  const DistributorsScreen({super.key, this.initialAction, this.initialSearchResult});

  final String? initialAction;
  final Map<String, Object?>? initialSearchResult;

  @override
  Widget build(BuildContext context) =>
      CatalogDataScreen(
        initialPage: 'Distributors',
        showAppBar: true,
        initialAction: initialAction,
        initialSearchResult: initialSearchResult,
      );
}
