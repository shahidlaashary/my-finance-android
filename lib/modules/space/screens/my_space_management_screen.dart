import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/screens/agreement_formats_screen.dart';
import 'package:my_finance/modules/space/screens/agreement_templates_screen.dart';
import 'package:my_finance/modules/space/screens/manage_vendors_screen.dart';
import 'package:my_finance/modules/space/screens/space_tools_screen.dart';
import 'package:my_finance/modules/space/screens/import_export_catalog_screen.dart';
import 'package:my_finance/modules/space/screens/industry_partners_screen.dart';
import 'package:my_finance/modules/space/screens/reports_center_screen.dart';
import 'package:my_finance/modules/space/catalog/catalogue_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/catalog_management_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/rights_management_screen.dart';
import 'package:my_finance/modules/space/content_id/presentation/management_screen.dart' as content_id;
import 'package:my_finance/modules/space/content_id/presentation/reports_screen.dart' as content_id_reports;

/// Shared management hub for My Space tools and section-specific administration.
class ManagementScreen extends StatefulWidget {
  const ManagementScreen({
    super.key,
    this.catalogueKey,
    this.onOpenCatalogEntity,
    this.onOpenCatalogManagement,
    this.onOpenRightsSection,
    this.onOpenRoyaltyReport,
  });

  final GlobalKey<CatalogueScreenState>? catalogueKey;
  final ValueChanged<String>? onOpenCatalogEntity;
  final ValueChanged<String>? onOpenCatalogManagement;
  final ValueChanged<String>? onOpenRightsSection;
  final VoidCallback? onOpenRoyaltyReport;

  @override
  State<ManagementScreen> createState() => _ManagementScreenState();
}

class _ManagementScreenState extends State<ManagementScreen> {

  Future<void> _open(BuildContext context, Widget screen) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => screen),
    );
  }

  Widget _catalogManagementScreen(BuildContext context) => CatalogManagementScreen(
        onOpenSection: (section) => widget.onOpenCatalogManagement?.call(section),
      );

  Widget _industryPartnersScreen(BuildContext context) => IndustryPartnersScreen(
        onOpenEntity: (entity) => widget.onOpenCatalogEntity?.call(entity),
      );


  Widget _entry(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) =>
      Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: Theme.of(context).colorScheme.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Management')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            _entry(
              context,
              icon: Icons.folder_open_rounded,
              title: 'Space Tools',
              subtitle: 'Manage folders and storage',
              onTap: () => _open(context, const SpaceToolsScreen()),
            ),
            const SizedBox(height: 9),
            _entry(
              context,
              icon: Icons.business_center_rounded,
              title: 'Industry Partners',
              subtitle: 'Manage companies and labels',
              onTap: () => _open(
                context,
                _industryPartnersScreen(context),
              ),
            ),
            const SizedBox(height: 9),
            _entry(
              context,
              icon: Icons.library_music_rounded,
              title: 'Catalog Management',
              subtitle: 'Manage artists, compositions, contributors, releases, tracks and territories',
              onTap: () => _open(context, _catalogManagementScreen(context)),
            ),
            const SizedBox(height: 9),
            _entry(
              context,
              icon: Icons.gavel_rounded,
              title: 'Rights Management',
              subtitle: 'Manage rights and licences',
              onTap: () => _open(
                context,
                RightsManagementScreen(
                  onOpenSection: (kind) {
                    widget.onOpenRightsSection?.call(kind);
                  },
                ),
              ),
            ),
            const SizedBox(height: 9),
            _entry(
              context,
              icon: Icons.import_export_rounded,
              title: 'Import & Export Catalog',
              subtitle: 'Import or export catalog CSV',
              onTap: () => _open(
                context,
                ImportExportCatalogScreen(
                  onImport: () => widget.catalogueKey?.currentState?.importCatalogue(),
                  onExport: () => widget.catalogueKey?.currentState?.exportCatalogue(),
                ),
              ),
            ),
            const SizedBox(height: 9),
            _entry(
              context,
              icon: Icons.assessment_rounded,
              title: 'Reports Center',
              subtitle: 'Open royalty and Content ID reports',
              onTap: () => _open(
                context,
                ReportsCenterScreen(
                  onOpenRoyaltyReport: () => widget.onOpenRoyaltyReport?.call(),
                  onOpenContentIdReports: () => _open(
                    context,
                    const content_id_reports.ReportsScreen(),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 9),
            _entry(
              context,
              icon: Icons.fingerprint_rounded,
              title: 'Content ID Management',
              subtitle: 'Manage fingerprints and queue',
              onTap: () => _open(context, const content_id.ManagementScreen()),
            ),
            const SizedBox(height: 9),
            _entry(
              context,
              icon: Icons.handshake_rounded,
              title: 'Work',
              subtitle: 'Manage formats and templates',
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

  Widget _entry(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) =>
      Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: Theme.of(context).colorScheme.primary),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded),
              ],
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Work')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            _entry(
              context,
              icon: Icons.description_outlined,
              title: 'Agreement Formats',
              subtitle: 'Edit agreement formats',
              onTap: () => _open(context, const AgreementFormatsScreen()),
            ),
            const SizedBox(height: 9),
            _entry(
              context,
              icon: Icons.library_books_outlined,
              title: 'Agreement Templates',
              subtitle: 'Manage agreement templates',
              onTap: () => _open(context, const AgreementTemplatesScreen()),
            ),
            const SizedBox(height: 9),
            _entry(
              context,
              icon: Icons.storefront_outlined,
              title: 'Manage Vendors',
              subtitle: 'Manage E-Stamp vendors',
              onTap: () => _open(context, const ManageVendorsScreen()),
            ),
          ],
        ),
      );
}
