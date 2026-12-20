import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';
import 'package:my_finance/modules/space/navigation/space_navigation.dart';
import 'package:my_finance/modules/space/catalog/screens/catalog_identifier_controls_screen.dart';
import 'package:my_finance/modules/space/industry_partners/screens/industry_partners_screen.dart';
import 'package:my_finance/modules/space/rights/screens/rights_screen.dart';
import 'package:my_finance/modules/space/screens/workspace_module_controls_screen.dart';
import 'package:my_finance/modules/space/work/screens/manage_vendors_screen.dart';
import 'package:my_finance/modules/space/widgets/space_management_card.dart';

/// Central entry point for Workspace configuration areas.
class WorkspaceControlsScreen extends StatelessWidget {
  const WorkspaceControlsScreen({super.key});

  static const _sections = <({String title, String subtitle, IconData icon})>[
    (
      title: 'Catalog',
      subtitle: 'ISRC, metadata and catalog automation',
      icon: Icons.library_music_outlined,
    ),
    (
      title: 'Partners',
      subtitle: 'Partner types, duplicate checks and company links',
      icon: Icons.handshake_outlined,
    ),
    (
      title: 'Rights',
      subtitle: 'Ownership limits, territories and license conflicts',
      icon: Icons.gavel_outlined,
    ),
    (
      title: 'Royalties',
      subtitle: 'Gross/net calculations, payouts and reporting',
      icon: Icons.payments_outlined,
    ),
    (
      title: 'Work',
      subtitle: 'Vendor codes, E-Stamp IDs and serial counters',
      icon: Icons.description_outlined,
    ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const SpaceAppBar(title: Text('Workspace Controls')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            for (final section in _sections) ...[
              SpaceManagementCard(
                icon: section.icon,
                title: section.title,
                subtitle: section.subtitle,
                onTap: () => _openSection(context, section.title),
              ),
              const SizedBox(height: 9),
            ],
          ],
        ),
      );

  void _openSection(BuildContext context, String section) {
    final page = switch (section) {
      'Catalog' => const CatalogIdentifierControlsScreen(),
      'Partners' => const WorkspaceModuleControlsScreen(section: 'Partners'),
      'Rights' => const WorkspaceModuleControlsScreen(section: 'Rights'),
      'Royalties' => const WorkspaceModuleControlsScreen(section: 'Royalties'),
      'Work' => const ManageVendorsScreen(),
      _ => null,
    };
    if (page != null) pushSpacePage(context, page);
  }
}
