import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/work/screens/agreement_modes_screen.dart';
import 'package:my_finance/modules/space/work/screens/agreement_templates_screen.dart';
import 'package:my_finance/modules/space/work/screens/manage_vendors_screen.dart';
import 'package:my_finance/modules/space/documents/screens/import_export_screen.dart';
import 'package:my_finance/modules/space/industry_partners/screens/industry_partners_screen.dart';
import 'package:my_finance/modules/space/screens/reports_center_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/catalog_management_screen.dart';
import 'package:my_finance/modules/space/rights/screens/rights_management_screen.dart';
import 'package:my_finance/modules/space/content_id/presentation/management_screen.dart' as content_id;
import 'package:my_finance/modules/space/content_id/presentation/reports_screen.dart' as content_id_reports;

/// Shared management hub for My Space tools and page-specific administration.
class ManagementScreen extends StatefulWidget {
  const ManagementScreen({
    super.key,
    this.onOpenIndustryPartnerEntity,
    this.onOpenCatalogManagement,
    this.onOpenRightsPage,
    this.onOpenRightsReports,
    this.onOpenRoyaltyReport,
    this.onOpenRoyalties,
    this.onOpenReports,
  });

  final ValueChanged<String>? onOpenIndustryPartnerEntity;
  final ValueChanged<String>? onOpenCatalogManagement;
  final ValueChanged<String>? onOpenRightsPage;
  final VoidCallback? onOpenRightsReports;
  final VoidCallback? onOpenRoyaltyReport;
  final VoidCallback? onOpenRoyalties;
  final VoidCallback? onOpenReports;

  @override
  State<ManagementScreen> createState() => _ManagementScreenState();
}

class _ManagementScreenState extends State<ManagementScreen> {

  Future<void> _open(BuildContext context, Widget screen) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => screen),
    );
  }

  Widget _catalogManagementScreen() => CatalogManagementScreen(
        onOpenPage: (page) => widget.onOpenCatalogManagement?.call(page),
        onOpenRoyaltyReport: () => widget.onOpenRoyaltyReport?.call(),
        onOpenReports: () => widget.onOpenReports?.call(),
      );

  Widget _industryPartnersScreen(BuildContext context) => IndustryPartnersScreen(
        onOpenEntity: (entity) => widget.onOpenIndustryPartnerEntity?.call(entity),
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
              subtitle: 'Manage catalog records and related details.',
              onTap: () => _open(context, _catalogManagementScreen()),
            ),
            const SizedBox(height: 9),
            _entry(
              context,
              icon: Icons.payments_outlined,
              title: 'Royalties Management',
              subtitle: 'Manage royalty records and payments',
              onTap: () => widget.onOpenRoyalties?.call(),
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
                  onOpenPage: (pageKey) => widget.onOpenRightsPage?.call(pageKey),
                  onOpenReports: () => widget.onOpenRightsReports?.call(),
                ),
              ),
            ),
            const SizedBox(height: 9),
            _entry(
              context,
              icon: Icons.assessment_rounded,
              title: 'Reports Center',
              subtitle: 'Open Content ID reports',
              onTap: () => _open(
                context,
                ReportsCenterScreen(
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
              icon: Icons.import_export_rounded,
              title: 'Import & Export',
              subtitle: 'Import or export your data.',
              onTap: () => _open(context, const ImportExportScreen()),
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

/// Work administration hub for agreement modes and reusable templates.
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
              title: 'Agreement Modes',
              subtitle: 'Edit agreement modes',
              onTap: () => _open(context, const AgreementModesScreen()),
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
