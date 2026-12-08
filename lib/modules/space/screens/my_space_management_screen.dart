import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/catalog/catalogue_screen.dart';
import 'package:my_finance/modules/space/screens/agreement_formats_screen.dart';
import 'package:my_finance/modules/space/screens/agreement_templates_screen.dart';
import 'package:my_finance/modules/space/screens/space_documents_screen.dart';
import 'package:my_finance/modules/space/screens/space_tools_screen.dart';
import 'package:my_finance/modules/studio/presentation/management_screen.dart' as studio;

/// Shared management hub for My Space tools and section-specific administration.
class ManagementScreen extends StatelessWidget {
  const ManagementScreen({super.key});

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
    required IconData icon,
    required VoidCallback onTap,
  }) =>
      Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
          leading: CircleAvatar(
            radius: 19,
            child: Icon(icon, size: 20),
          ),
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
              subtitle: 'Manage folders, collections and storage for all My Space sections',
              icon: Icons.folder_special_outlined,
              onTap: () => _open(context, const SpaceToolsScreen()),
            ),
            _sectionLabel(context, 'Docs'),
            _entry(
              title: 'Documents',
              subtitle: 'Browse and manage saved documents',
              icon: Icons.folder_open_outlined,
              onTap: () => _open(context, const SpaceDocumentsScreen()),
            ),
            _sectionLabel(context, 'Catalog'),
            _entry(
              title: 'Catalog Records',
              subtitle: 'Manage artists, labels, releases and catalog records',
              icon: Icons.album_outlined,
              onTap: () => _open(context, const CatalogueScreen()),
            ),
            _sectionLabel(context, 'Studio'),
            _entry(
              title: 'Studio Administration',
              subtitle: 'System health and processing queue',
              icon: Icons.settings_outlined,
              onTap: () => _open(context, const studio.ManagementScreen()),
            ),
            _sectionLabel(context, 'Work'),
            _entry(
              title: 'Agreement Formats',
              subtitle: 'General Format and E-Stamp Format',
              icon: Icons.description_outlined,
              onTap: () => _open(context, const AgreementFormatsScreen()),
            ),
            const SizedBox(height: 8),
            _entry(
              title: 'Agreement Templates',
              subtitle: 'Manage reusable agreement clauses and content',
              icon: Icons.description_outlined,
              onTap: () => _open(context, const AgreementTemplatesScreen()),
            ),
          ],
        ),
      );
}
