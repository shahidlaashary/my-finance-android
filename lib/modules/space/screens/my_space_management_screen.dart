import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/screens/agreement_formats_screen.dart';
import 'package:my_finance/modules/space/screens/agreement_templates_screen.dart';
import 'package:my_finance/modules/space/screens/space_tools_screen.dart';
import 'package:my_finance/modules/space/catalog/catalogue_screen.dart';
import 'package:my_finance/modules/studio/presentation/management_screen.dart' as studio;

/// Shared management hub for My Space tools and section-specific administration.
class ManagementScreen extends StatelessWidget {
  const ManagementScreen({super.key, this.catalogueKey});

  final GlobalKey<CatalogueScreenState>? catalogueKey;

  Future<void> _open(BuildContext context, Widget screen) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => screen),
    );
  }

  Widget _sectionLabel(BuildContext context, String title) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
        child: Text(
          title,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
      );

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

  Widget _catalogActionsCard() => Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
              title: const Text(
                'Import Catalog',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('Import catalogue records from a CSV file'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => catalogueKey?.currentState?.importCatalogue(),
            ),
            const Divider(height: 1, indent: 14, endIndent: 14),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
              title: const Text(
                'Export Catalog',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('Export catalogue records to a CSV file'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => catalogueKey?.currentState?.exportCatalogue(),
            ),
            const Divider(height: 1, indent: 14, endIndent: 14),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
              title: const Text(
                'Royalty Report',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('View royalty reports and analytics'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => catalogueKey?.currentState?.openRoyaltyReports(),
            ),
          ],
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
            _sectionLabel(context, 'Catalog'),
            _catalogActionsCard(),
            _sectionLabel(context, 'Studio'),
            _entry(
              title: 'Studio Management',
              subtitle: 'System health and processing queue',
              onTap: () => _open(context, const studio.ManagementScreen()),
            ),
            _sectionLabel(context, 'Work'),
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
              subtitle: 'Manage reusable agreement clauses and content',
              onTap: () => _open(context, const AgreementTemplatesScreen()),
            ),
          ],
        ),
      );
}
