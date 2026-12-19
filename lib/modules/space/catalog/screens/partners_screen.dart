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

extension PartnersPages on CatalogDataScreenState {
  Widget? partnersPage(String page) {
    return switch (page) {
      'Labels' => labelsPage(),
      'Companies' => companiesPage(),
      'Publishers' => publishersPage(),
      'Distributors' => distributorsPage(),
      _ => null,
    };
  }
}


/// Record page owned by the Partners card.
class PartnersRecordsScreen extends StatelessWidget {
  const PartnersRecordsScreen({
    super.key,
    required this.host,
    required this.pageName,
  });

  final CatalogDataScreenState host;
  final String pageName;

  static const pageNames = <String>{
    'Labels', 'Companies', 'Publishers', 'Distributors',
  };

  @override
  Widget build(BuildContext context) =>
      host.partnersPage(pageName) ?? const SizedBox.shrink();
}


extension PartnerDetails on CatalogDataScreenState {
Future<void> showNamedRecord(
    String kind,
    Map<String, Object?> row, {
    List<Map<String, Object?>> linkedReleases = const [],
  }) async {
    final fields = switch (kind) {
      'Label' => <(String, String)>[
        ('Company', 'company_name'),
        ('Contact Person', 'contact_person'),
        ('Email', 'email'),
        ('Phone', 'phone'),
        ('Website', 'website'),
        ('Notes', 'notes'),
      ],
      'Company' => <(String, String)>[
        ('Contact Person', 'contact_person'),
        ('Email', 'email'),
        ('Phone', 'phone'),
        ('Website', 'website'),
        ('Address', 'address'),        ('Country', 'country'),
        ('Notes', 'notes'),
      ],
      'Publisher' => <(String, String)>[
        ('Contact Person', 'contact_person'),
        ('Email', 'email'),
        ('Phone', 'phone'),
        ('Website', 'website'),
        ('Address', 'address'),
        ('Country', 'country'),
        ('Notes', 'notes'),
      ],
      'Distributor' => <(String, String)>[
        ('Contact Person', 'contact_person'),
        ('Email', 'email'),
        ('Phone', 'phone'),
        ('Website', 'website'),
        ('Distribution Portal', 'portal_url'),
        ('Address', 'address'),
        ('Country', 'country'),
        ('Notes', 'notes'),
      ],
      _ => <(String, String)>[],
    };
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
              Text(
                row['name']?.toString() ?? kind,
                style: Theme.of(sheet).textTheme.titleLarge,
              ),
              const SizedBox(height: 14),
              ...fields.where((field) =>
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
              if (linkedReleases.isNotEmpty) ...[
                const Divider(height: 24),
                Text('Linked Releases',
                  style: Theme.of(sheet).textTheme.titleMedium),
                ...linkedReleases.map((release) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    child: Text(release['release_number'].toString()),
                  ),
                  title: Text(release['title'].toString()),
                  subtitle: Text(
                    '${release['release_type']} • ${release['track_count']} tracks',
                  ),
                  onTap: () {
                    Navigator.pop(sheet);
                    showRelease(release);
                  },
                )),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
