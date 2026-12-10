import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/screens/agreement_formats_screen.dart';
import 'package:my_finance/modules/space/screens/agreement_templates_screen.dart';
import 'package:my_finance/modules/space/screens/manage_vendors_screen.dart';
import 'package:my_finance/modules/space/screens/space_tools_screen.dart';
import 'package:my_finance/modules/space/screens/import_export_catalog_screen.dart';
import 'package:my_finance/modules/space/screens/industry_partners_screen.dart';
import 'package:my_finance/modules/space/screens/reports_center_screen.dart';
import 'package:my_finance/modules/space/catalog/catalogue_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/rights_management_screen.dart';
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


  Widget _entry({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) =>
      Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          leading: Icon(icon),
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
              icon: Icons.folder_open_rounded,
              title: 'Space Tools',
              subtitle: 'Manage book folders and view My Space and device storage',
              onTap: () => _open(context, const SpaceToolsScreen()),
            ),
            const SizedBox(height: 8),
            _entry(
              icon: Icons.business_center_rounded,
              title: 'Industry Partners',
              subtitle: 'Manage companies, publishers, labels and distributors',
              onTap: () => _open(
                context,
                IndustryPartnersScreen(
                  onOpenEntity: (entity) {
                    Navigator.of(context).pop();
                    Navigator.of(context).pop();
                    onOpenCatalogEntity?.call(entity);
                  },
                ),
              ),
            ),
            const SizedBox(height: 8),
            _entry(
              icon: Icons.gavel_rounded,
              title: 'Rights Management',
              subtitle: 'Manage holders, ownership, licences, claims and reports',
              onTap: () => _open(context, const RightsManagementScreen()),
            ),
            const SizedBox(height: 8),
            _entry(
              icon: Icons.import_export_rounded,
              title: 'Import & Export Catalog',
              subtitle: 'Import catalogue records from CSV or export your catalog',
              onTap: () => _open(
                context,
                ImportExportCatalogScreen(
                  onImport: () => catalogueKey?.currentState?.importCatalogue(),
                  onExport: () => catalogueKey?.currentState?.exportCatalogue(),
                ),
              ),
            ),
            const SizedBox(height: 8),
            _entry(
              icon: Icons.assessment_rounded,
              title: 'Reports Center',
              subtitle: 'Open royalty and Content ID reports',
              onTap: () => _open(
                context,
                ReportsCenterScreen(
                  onOpenRoyaltyReport: () => catalogueKey?.currentState?.openRoyaltyReports(),
                  onOpenContentIdReports: () => _open(
                    context,
                    const content_id_reports.ReportsScreen(),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            _entry(
              icon: Icons.fingerprint_rounded,
              title: 'Content ID Management',
              subtitle: 'Fingerprint storage health and processing queue',
              onTap: () => _open(context, const content_id.ManagementScreen()),
            ),
            const SizedBox(height: 8),
            _entry(
              icon: Icons.handshake_rounded,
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
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) =>
      Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          leading: Icon(icon),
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
              icon: Icons.description_outlined,
              title: 'Agreement Formats',
              subtitle: 'Manage General Format and E-Stamp Format',
              onTap: () => _open(context, const AgreementFormatsScreen()),
            ),
            const SizedBox(height: 8),
            _entry(
              icon: Icons.library_books_outlined,
              title: 'Agreement Templates',
              subtitle: 'Manage reason-wise agreement templates',
              onTap: () => _open(context, const AgreementTemplatesScreen()),
            ),
            const SizedBox(height: 8),
            _entry(
              icon: Icons.storefront_outlined,
              title: 'Manage Vendors',
              subtitle: 'Manage E-Stamp vendors and their associated cities',
              onTap: () => _open(context, const ManageVendorsScreen()),
            ),
          ],
        ),
      );
}
