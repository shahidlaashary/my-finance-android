import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/screens/agreement_formats_screen.dart';
import 'package:my_finance/modules/space/screens/agreement_templates_screen.dart';
import 'package:my_finance/modules/space/screens/space_tools_screen.dart';
import 'package:my_finance/modules/space/catalog/catalogue_screen.dart';
import 'package:my_finance/modules/space/content_id/presentation/management_screen.dart' as content_id;
import 'package:my_finance/modules/space/content_id/presentation/reports_screen.dart' as content_id_reports;

/// Shared management hub for My Space tools and section-specific administration.
class ManagementScreen extends StatelessWidget {
  const ManagementScreen({super.key, this.catalogueKey, this.onOpenCatalogEntity});

  final GlobalKey<CatalogueScreenState>? catalogueKey;
  final ValueChanged<String>? onOpenCatalogEntity;

  Future<void> _open(BuildContext context, Widget screen) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => screen),
    );
  }

  void _openCatalogEntity(BuildContext context, String entity) {
    Navigator.of(context).pop();
    onOpenCatalogEntity?.call(entity);
  }

  Future<void> _openCatalogImportExport(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  'Import & Export Catalog',
                  style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.file_upload_outlined),
                title: const Text('Import Catalog'),
                subtitle: const Text('Import catalogue records from a CSV file'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  catalogueKey?.currentState?.importCatalogue();
                },
              ),
              ListTile(
                leading: const Icon(Icons.file_download_outlined),
                title: const Text('Export Catalog'),
                subtitle: const Text('Export catalogue records to a CSV file'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  catalogueKey?.currentState?.exportCatalogue();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _entry({
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) =>
      Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Management')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            _entry(
              title: 'Space Tools',
              subtitle: 'Manage book folders and view My Space and device storage',
              onTap: () => _open(context, const SpaceToolsScreen()),
            ),
            const SizedBox(height: 8),
            _entry(
              title: 'Companies',
              subtitle: 'Manage your own companies',
              onTap: () => _openCatalogEntity(context, 'Company'),
            ),
            const SizedBox(height: 8),
            _entry(
              title: 'Publishers',
              subtitle: 'Manage independent publishing companies',
              onTap: () => _openCatalogEntity(context, 'Publisher'),
            ),
            const SizedBox(height: 8),
            _entry(
              title: 'Labels',
              subtitle: 'Manage labels linked to your companies',
              onTap: () => _openCatalogEntity(context, 'Label'),
            ),
            const SizedBox(height: 8),
            _entry(
              title: 'Distributors',
              subtitle: 'Manage external distribution partners',
              onTap: () => _openCatalogEntity(context, 'Distributor'),
            ),
            const SizedBox(height: 8),
            _entry(
              title: 'Rights Management',
              subtitle: 'Manage holders, ownership, licences, claims and reports',
              onTap: () => catalogueKey?.currentState?.openRightsManagement(),
            ),
            const SizedBox(height: 8),
            _entry(
              title: 'Import & Export Catalog',
              subtitle: 'Import catalogue records from CSV or export your catalog',
              onTap: () => _openCatalogImportExport(context),
            ),
            const SizedBox(height: 8),
            _entry(
              title: 'Royalty Report',
              subtitle: 'View royalty reports and analytics',
              onTap: () => catalogueKey?.currentState?.openRoyaltyReports(),
            ),
            const SizedBox(height: 8),
            _entry(
              title: 'Content ID Management',
              subtitle: 'Fingerprint storage health and processing queue',
              onTap: () => _open(context, const content_id.ManagementScreen()),
            ),
            const SizedBox(height: 8),
            _entry(
              title: 'Content ID Reports',
              subtitle: 'View Content ID activity, comparisons and export reports',
              onTap: () => _open(context, const content_id_reports.ReportsScreen()),
            ),
            const SizedBox(height: 8),
            _entry(
              title: 'Work',
              subtitle: 'Manage agreement formats and templates',
              onTap: () => _open(context, const WorkManagementScreen()),
            ),
          ],
        ),
      );
}

/// Work administration hub for agreement formats and reusable templates.
class WorkManagementScreen extends StatelessWidget {
  const WorkManagementScreen({super.key});

  Future<void> _open(BuildContext context, Widget screen) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => screen),
    );
  }

  Widget _entry({
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) =>
      Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Work')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            _entry(
              title: 'Agreement Formats',
              subtitle: 'Manage General Format and E-Stamp Format',
              onTap: () => _open(context, const AgreementFormatsScreen()),
            ),
            const SizedBox(height: 8),
            _entry(
              title: 'Agreement Templates',
              subtitle: 'Manage reason-wise agreement templates',
              onTap: () => _open(context, const AgreementTemplatesScreen()),
            ),
          ],
        ),
      );
}
