import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';
import 'package:my_finance/modules/space/documents/services/space_import_export_service.dart';

/// Shared My Space import and export workspace.
class ImportExportScreen extends StatefulWidget {
  const ImportExportScreen({super.key});

  @override
  State<ImportExportScreen> createState() => _ImportExportScreenState();
}

class _ImportExportScreenState extends State<ImportExportScreen> {
  final _service = SpaceImportExportService();
  final Set<String> _selectedCategories = <String>{};
  bool _working = false;
  bool _showExportOptions = false;

  static const _categoryGroups = <String, List<String>>{
    'Catalog': [
      'Artists',
      'Releases',
      'Tracks',
      'Compositions',
      'Contributors',
      'Territories',
      'Stores / Platforms',
      'Distribution Setup',
    ],
    'Industry Partners': [
      'Labels',
      'Companies',
      'Publishers',
      'Distributors',
    ],
    'Rights Management': [
      'Rights Holders',
      'Ownerships',
      'Licenses',
      'Claims',
      'Royalties',
    ],
  };

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> _exportCatalog() async {
    if (_working) return;
    if (_selectedCategories.isEmpty) {
      _message('Select at least one Catalog category to export.');
      return;
    }
    setState(() => _working = true);
    try {
      final content = await _service.exportJson(
        selectedCategories: Set<String>.of(_selectedCategories),
      );
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'Export Catalog',
        fileName: 'my_finance_catalog.json',
        type: FileType.custom,
        allowedExtensions: ['json'],
        bytes: Uint8List.fromList(utf8.encode(content)),
      );
      if (path == null) return;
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
    Widget? trailing,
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
              trailing ?? const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }

  Widget _exportOptions() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final categories = SpaceImportExportService.categories.keys.toList();
    final selectedTotal = _selectedCategories.length;

    final groupDetails = <String, ({IconData icon, String subtitle})>{
      'Catalog': (
        icon: Icons.library_music_outlined,
        subtitle: 'Artists, releases and catalog records',
      ),
      'Industry Partners': (
        icon: Icons.business_outlined,
        subtitle: 'Labels and business partners',
      ),
      'Rights Management': (
        icon: Icons.gavel_outlined,
        subtitle: 'Ownership, licenses, claims and royalties',
      ),
    };

    Widget categoryCheckbox(String category) {
      return InkWell(
        onTap: _working
            ? null
            : () => setState(() {
                  if (!_selectedCategories.add(category)) {
                    _selectedCategories.remove(category);
                  }
                }),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 1, horizontal: 2),
          child: Row(
            children: [
              SizedBox(
                width: 30,
                height: 30,
                child: Checkbox(
                  value: _selectedCategories.contains(category),
                  onChanged: _working
                      ? null
                      : (checked) => setState(() {
                            if (checked == true) {
                              _selectedCategories.add(category);
                            } else {
                              _selectedCategories.remove(category);
                            }
                          }),
                  visualDensity: VisualDensity.compact,
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  category,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(12, 9, 12, 7),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'SELECTED CATEGORIES',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  letterSpacing: .4,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '$selectedTotal / ${categories.length}',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 0),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Select all categories',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _working
                        ? null
                        : () => setState(() {
                              _selectedCategories
                                ..clear()
                                ..addAll(categories);
                            }),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      minimumSize: const Size(0, 30),
                    ),
                    child: const Text('All'),
                  ),
                  TextButton(
                    onPressed: _working
                        ? null
                        : () => setState(_selectedCategories.clear),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      minimumSize: const Size(0, 30),
                    ),
                    child: const Text('None'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        ..._categoryGroups.entries.map((group) {
          final groupCategories = group.value;
          final selectedCount = groupCategories
              .where(_selectedCategories.contains)
              .length;
          final allSelected = selectedCount == groupCategories.length;
          final noneSelected = selectedCount == 0;
          final details = groupDetails[group.key]!;

          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: colors.surface,
              border: Border.all(color: colors.outlineVariant),
              borderRadius: BorderRadius.circular(18),
            ),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(details.icon, size: 28, color: colors.onSurface),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              group.key,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              details.subtitle,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '$selectedCount/${groupCategories.length}',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Divider(height: 1, color: colors.outlineVariant),
                  CheckboxListTile(
                    dense: true,
                    visualDensity: VisualDensity.compact,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(
                      'Select entire group',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    value: allSelected ? true : (noneSelected ? false : null),
                    tristate: true,
                    onChanged: _working
                        ? null
                        : (checked) => setState(() {
                              if (checked == true) {
                                _selectedCategories.addAll(groupCategories);
                              } else {
                                _selectedCategories.removeAll(groupCategories);
                              }
                            }),
                  ),
                  Divider(height: 1, color: colors.outlineVariant),
                  const SizedBox(height: 2),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final half = (constraints.maxWidth - 12) / 2;
                      final rows = <Widget>[];
                      for (var i = 0; i < groupCategories.length; i += 2) {
                        rows.add(
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: half,
                                child: categoryCheckbox(groupCategories[i]),
                              ),
                              const SizedBox(width: 12),
                              SizedBox(
                                width: half,
                                child: i + 1 < groupCategories.length
                                    ? categoryCheckbox(groupCategories[i + 1])
                                    : const SizedBox.shrink(),
                              ),
                            ],
                          ),
                        );
                      }
                      return Column(children: rows);
                    },
                  ),
                ],
              ),
            ),
          );
        }),
        const SizedBox(height: 2),
        Text(
          'Required linked categories may be included automatically to preserve Catalog relationships. Catalog ID and setup metadata is always included.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _working || _selectedCategories.isEmpty
                ? null
                : _exportCatalog,
            icon: const Icon(Icons.file_download_outlined),
            label: Text('Export Selected ($selectedTotal)'),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 13),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: SpaceAppBar(title: const Text('Import & Export')),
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
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  _action(
                    icon: Icons.file_download_outlined,
                    title: 'Export Catalog',
                    subtitle: 'Choose exactly which Catalog categories to include',
                    onTap: () => setState(() => _showExportOptions = !_showExportOptions),
                    trailing: Icon(
                      _showExportOptions ? Icons.expand_less : Icons.expand_more,
                    ),
                  ),
                  if (_showExportOptions)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                      child: _exportOptions(),
                    ),
                ],
              ),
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
