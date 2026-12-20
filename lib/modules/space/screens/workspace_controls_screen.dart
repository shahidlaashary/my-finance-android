import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';
import 'package:my_finance/modules/space/widgets/space_management_card.dart';

/// Central entry point for Workspace configuration areas.
class WorkspaceControlsScreen extends StatelessWidget {
  const WorkspaceControlsScreen({super.key});

  static const _sections = <({String title, String subtitle, IconData icon, List<String> controls})>[
    (
      title: 'Catalog',
      subtitle: 'Identifiers · Metadata · Automation',
      icon: Icons.library_music_outlined,
      controls: ['Identifiers', 'Metadata', 'Automation'],
    ),
    (
      title: 'Partners',
      subtitle: 'Partner Types · Validation · Relationships',
      icon: Icons.handshake_outlined,
      controls: ['Partner Types', 'Validation', 'Relationships'],
    ),
    (
      title: 'Rights',
      subtitle: 'Ownership · Territories · Licensing · Conflicts',
      icon: Icons.gavel_outlined,
      controls: ['Ownership', 'Territories', 'Licensing', 'Conflict Detection'],
    ),
    (
      title: 'Royalties',
      subtitle: 'Calculation · Payments · Reporting',
      icon: Icons.payments_outlined,
      controls: ['Calculation', 'Payments', 'Reporting'],
    ),
    (
      title: 'Work',
      subtitle: 'Barcode · QR Code · Agreement ID · Serial Numbers',
      icon: Icons.description_outlined,
      controls: ['Barcode', 'QR Code', 'Agreement ID', 'Serial Number', 'Vendor Serial'],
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
                onTap: () => _showSection(context, section.title, section.controls),
              ),
              const SizedBox(height: 9),
            ],
          ],
        ),
      );

  void _showSection(BuildContext context, String title, List<String> controls) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final control in controls)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(control),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(dialogContext).pop(),
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Close',
            onPressed: () => Navigator.of(dialogContext).pop(),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }
}
