import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/catalog/catalogue_screen.dart';
import 'package:my_finance/modules/space/screens/agreement_formats_screen.dart';
import 'package:my_finance/modules/space/screens/agreement_templates_screen.dart';
import 'package:my_finance/modules/space/screens/space_documents_screen.dart';
import 'package:my_finance/modules/space/screens/space_tools_screen.dart';
import 'package:my_finance/modules/studio/presentation/management_screen.dart' as studio;

/// One shared management hub for Books, Docs, Catalog, Studio and Work.
class ManagementScreen extends StatelessWidget {
  const ManagementScreen({super.key});

  Future<void> _open(BuildContext context, Widget screen) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => screen),
    );
  }

  Widget _section({
    required BuildContext context,
    required String title,
    required String subtitle,
    required IconData icon,
    required List<Widget> children,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 19,
                  backgroundColor: colors.primaryContainer,
                  child: Icon(icon, size: 20, color: colors.onPrimaryContainer),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(subtitle, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          ...children,
        ],
      ),
    );
  }

  Widget _entry({
    required String title,
    required String subtitle,
    required IconData icon,
    required VoidCallback onTap,
    bool showDivider = true,
  }) => Column(
    children: [
      ListTile(
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        leading: Icon(icon, size: 21),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
      if (showDivider) const Divider(height: 1, indent: 16),
    ],
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Management')),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        _section(
          context: context,
          title: 'Books',
          subtitle: 'Organize book folders and storage',
          icon: Icons.menu_book_outlined,
          children: [
            _entry(
              title: 'Space Tools',
              subtitle: 'Manage folders, storage and space utilities',
              icon: Icons.folder_outlined,
              showDivider: false,
              onTap: () => _open(context, const SpaceToolsScreen()),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _section(
          context: context,
          title: 'Docs',
          subtitle: 'Manage your saved documents',
          icon: Icons.description_outlined,
          children: [
            _entry(
              title: 'Documents',
              subtitle: 'Browse and manage document records',
              icon: Icons.folder_open_outlined,
              showDivider: false,
              onTap: () => _open(context, const SpaceDocumentsScreen()),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _section(
          context: context,
          title: 'Catalog',
          subtitle: 'Manage artists, labels, releases and catalog records',
          icon: Icons.library_music_outlined,
          children: [
            _entry(
              title: 'Catalog Records',
              subtitle: 'Open the catalog workspace',
              icon: Icons.album_outlined,
              showDivider: false,
              onTap: () => _open(context, const CatalogueScreen()),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _section(
          context: context,
          title: 'Studio',
          subtitle: 'Studio administration and system controls',
          icon: Icons.graphic_eq_rounded,
          children: [
            _entry(
              title: 'Studio Administration',
              subtitle: 'System health and processing queue',
              icon: Icons.settings_outlined,
              showDivider: false,
              onTap: () => _open(context, const studio.ManagementScreen()),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _section(
          context: context,
          title: 'Work',
          subtitle: 'Manage agreement document formats and reusable templates',
          icon: Icons.work_outline_rounded,
          children: [
            _entry(
              title: 'Agreement Formats',
              subtitle: 'General Format and E-Stamp Format',
              icon: Icons.description_outlined,
              onTap: () => _open(context, const AgreementFormatsScreen()),
            ),
            _entry(
              title: 'Agreement Templates',
              subtitle: 'Manage reusable agreement clauses and content',
              icon: Icons.description_outlined,
              showDivider: false,
              onTap: () => _open(context, const AgreementTemplatesScreen()),
            ),
          ],
        ),
      ],
    ),
  );
}
