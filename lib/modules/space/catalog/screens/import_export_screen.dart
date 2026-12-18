import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/catalog/services/catalog_import_export_service.dart';

/// Catalog-owned import and export workspace.
class ImportExportScreen extends StatefulWidget {
  const ImportExportScreen({super.key});

  @override
  State<ImportExportScreen> createState() => _ImportExportScreenState();
}

class _ImportExportScreenState extends State<ImportExportScreen> {
  final _service = CatalogImportExportService();
  bool _working = false;

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> _exportCatalog() async {
    if (_working) return;
    setState(() => _working = true);
    try {
      final content = await _service.exportJson();
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'Export Catalog',
        fileName: 'my_finance_catalog.json',
        type: FileType.custom,
        allowedExtensions: ['json'],
        bytes: Uint8List.fromList(utf8.encode(content)),
      );
      if (path == null) return;
      // On platforms that return a destination path, write the selected file.
      if (path.isNotEmpty) {
        final file = File(path);
        if (!await file.exists()) {
          await file.writeAsString(content, flush: true);
        }
      }
      _message('Catalog export completed.');
    } catch (error) {
      _message('Catalog export failed: $error');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _importCatalog() async {
    if (_working) return;
    setState(() => _working = true);
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
        withData: true,
      );
      if (picked == null || picked.files.isEmpty) return;
      final file = picked.files.single;
      final bytes = file.bytes;
      final path = file.path;
      final content = bytes != null
          ? utf8.decode(bytes)
          : (path == null ? '' : await File(path).readAsString());
      if (content.isEmpty) {
        throw const FormatException('The selected Catalog file is empty.');
      }
      final inserted = await _service.importJson(content);
      _message('Catalog import completed: $inserted new records added. Existing records were kept.');
    } catch (error) {
      _message('Catalog import failed: $error');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Widget _action({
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
        onTap: _working ? null : onTap,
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
                    Text(title, style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    )),
                    const SizedBox(height: 2),
                    Text(subtitle, style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    )),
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
        ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            _action(
              icon: Icons.file_upload_outlined,
              title: 'Import Catalog',
              subtitle: 'Import Catalog records and linked relationships from a JSON backup',
              onTap: _importCatalog,
            ),
            const SizedBox(height: 9),
            _action(
              icon: Icons.file_download_outlined,
              title: 'Export Catalog',
              subtitle: 'Export all Catalog records and linked relationships to a JSON backup',
              onTap: _exportCatalog,
            ),
          ],
        ),
        if (_working)
          Container(
            color: Theme.of(context).colorScheme.scrim.withValues(alpha: .12),
            alignment: Alignment.center,
            child: const CircularProgressIndicator(),
          ),
      ],
    ),
  );
}
