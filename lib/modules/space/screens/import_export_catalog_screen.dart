import 'package:flutter/material.dart';

/// Dedicated screen for importing and exporting the My Space catalog.
class ImportExportCatalogScreen extends StatelessWidget {
  const ImportExportCatalogScreen({
    super.key,
    required this.onImport,
    required this.onExport,
  });

  final VoidCallback onImport;
  final VoidCallback onExport;

  Widget _action({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) =>
      Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          leading: Icon(icon),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(subtitle),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Import & Export Catalog')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            _action(
              context: context,
              icon: Icons.file_upload_outlined,
              title: 'Import Catalog',
              subtitle: 'Import catalogue records from a CSV file',
              onTap: onImport,
            ),
            const SizedBox(height: 8),
            _action(
              context: context,
              icon: Icons.file_download_outlined,
              title: 'Export Catalog',
              subtitle: 'Export catalogue records to a CSV file',
              onTap: onExport,
            ),
          ],
        ),
      );
}
