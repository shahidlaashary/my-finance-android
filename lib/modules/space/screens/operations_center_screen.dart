import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';
import 'package:my_finance/modules/space/widgets/space_management_card.dart';
import 'package:my_finance/modules/space/catalog/screens/catalog_screen.dart';
import 'package:my_finance/modules/space/work/screens/agreement_modes_screen.dart';
import 'package:my_finance/modules/space/work/screens/agreement_templates_screen.dart';
import 'package:my_finance/modules/space/work/screens/manage_vendors_screen.dart';
import 'package:my_finance/modules/space/documents/screens/import_export_screen.dart';
import 'package:my_finance/modules/space/industry_partners/screens/industry_partners_screen.dart';
import 'package:my_finance/modules/space/catalog/screens/royalties_screen.dart';
import 'package:my_finance/modules/space/rights/screens/rights_screen.dart';

Future<void> _openSpaceScreen(BuildContext context, Widget screen) async {
  await Navigator.of(context, rootNavigator: true).push<void>(
    MaterialPageRoute<void>(builder: (_) => screen),
  );
}

/// Main entry point for My Space operational tools.
class OperationsCenterScreen extends StatelessWidget {
  const OperationsCenterScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: SpaceAppBar(title: const Text('Operations Center')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            SpaceManagementCard(
              icon: Icons.business_center_rounded,
              title: 'Industry Partners',
              subtitle: 'Manage companies and labels',
              onTap: () => _openSpaceScreen(context, const IndustryPartnersScreen()),
            ),
            const SizedBox(height: 9),
            SpaceManagementCard(
              icon: Icons.library_music_rounded,
              title: 'Catalog',
              subtitle: 'Manage catalog records and related details.',
              onTap: () => _openSpaceScreen(context, const CatalogScreen()),
            ),
            const SizedBox(height: 9),
            SpaceManagementCard(
              icon: Icons.payments_outlined,
              title: 'Royalties',
              subtitle: 'Manage royalty records and payments',
              onTap: () => _openSpaceScreen(context, const RoyaltiesScreen()),
            ),
            const SizedBox(height: 9),
            SpaceManagementCard(
              icon: Icons.gavel_rounded,
              title: 'Rights',
              subtitle: 'Manage rights and licences',
              onTap: () => _openSpaceScreen(context, const RightsScreen()),
            ),
            const SizedBox(height: 9),
            SpaceManagementCard(
              icon: Icons.import_export_rounded,
              title: 'Import & Export',
              subtitle: 'Import or export your data.',
              onTap: () => _openSpaceScreen(context, const ImportExportScreen()),
            ),
            const SizedBox(height: 9),
            SpaceManagementCard(
              icon: Icons.handshake_rounded,
              title: 'Work',
              subtitle: 'Manage formats and templates',
              onTap: () => _openSpaceScreen(context, const WorkSectionScreen()),
            ),
          ],
        ),
      );
}

/// Work section entry point for agreement modes and reusable templates.
class WorkSectionScreen extends StatelessWidget {
  const WorkSectionScreen({super.key});

  Future<void> _open(BuildContext context, Widget screen) async {
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(builder: (_) => screen),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: SpaceAppBar(title: const Text('Work')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            SpaceManagementCard(
              icon: Icons.description_outlined,
              title: 'Agreement Modes',
              subtitle: 'Edit agreement modes',
              onTap: () => _openSpaceScreen(context, const AgreementModesScreen()),
            ),
            const SizedBox(height: 9),
            SpaceManagementCard(
              icon: Icons.library_books_outlined,
              title: 'Agreement Templates',
              subtitle: 'Manage agreement templates',
              onTap: () => _openSpaceScreen(context, const AgreementTemplatesScreen()),
            ),
            const SizedBox(height: 9),
            SpaceManagementCard(
              icon: Icons.storefront_outlined,
              title: 'Manage Vendors',
              subtitle: 'Manage E-Stamp vendors',
              onTap: () => _openSpaceScreen(context, const ManageVendorsScreen()),
            ),
          ],
        ),
      );
}
