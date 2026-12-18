import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/catalog/screens/catalog_section_screen.dart';

/// Dedicated screen for importing and exporting the My Space catalog.
class ImportExportScreen extends StatefulWidget {
  const ImportExportScreen({super.key});

  @override
  State<ImportExportScreen> createState() => _ImportExportScreenState();
}

class _ImportExportScreenState extends State<ImportExportScreen> {
  final GlobalKey<CatalogSectionScreenState> _catalogKey =
      GlobalKey<CatalogSectionScreenState>();

  Widget _action({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Card(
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
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: colors.primary),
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
                            color: colors.onSurfaceVariant,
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
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Import & Export')),
        body: Stack(
          children: [
            Offstage(
              offstage: true,
              child: CatalogSectionScreen(
                key: _catalogKey,
                showAppBar: false,
                actionsOnly: true,
              ),
            ),
            ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                _action(
                  context: context,
                  icon: Icons.file_upload_outlined,
                  title: 'Import Catalog',
                  subtitle: 'Import catalogue records from a CSV file',
                  onTap: () => _catalogKey.currentState?.importCatalogue(),
                ),
                const SizedBox(height: 9),
                _action(
                  context: context,
                  icon: Icons.file_download_outlined,
                  title: 'Export Catalog',
                  subtitle: 'Export catalogue records to a CSV file',
                  onTap: () => _catalogKey.currentState?.exportCatalogue(),
                ),
              ],
            ),
          ],
        ),
      );
}
