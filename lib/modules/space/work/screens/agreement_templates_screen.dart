import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:my_finance/modules/space/work/services/agreement_template_service.dart';
import 'package:my_finance/modules/space/work/services/agreement_template_document_service.dart';
import 'package:my_finance/modules/space/work/screens/template_editor_screen.dart';

/// Manage every agreement template. Each template title is its Agreement Reason.
class AgreementTemplatesScreen extends StatefulWidget {
  const AgreementTemplatesScreen({super.key});

  @override
  State<AgreementTemplatesScreen> createState() => _AgreementTemplatesScreenState();
}

class _AgreementTemplatesScreenState extends State<AgreementTemplatesScreen> {
  late Future<List<Map<String, Object?>>> _templates;
  String _selectedLanguage = 'English';
  final _searchController = TextEditingController();
  bool _searchOpen = false;
  String _searchQuery = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  void _refresh() {
    _templates = AgreementTemplateService.instance.getReasonTemplates(language: _selectedLanguage);
  }

  Future<void> _edit(Map<String, Object?>? item, {bool editTitle = true}) async {
    final isNew = item == null;
    final language = item?['language']?.toString() ?? _selectedLanguage;
    final result = await Navigator.of(context).push<Map<String, String>>(
      MaterialPageRoute(
        builder: (_) => TemplateEditorScreen(
          initialTitle: item?['title']?.toString() ?? '',
          initialBody: item?['body']?.toString() ?? '',
          allowTitleEdit: isNew || editTitle,
        ),
      ),
    );
    if (result == null) return;
    try {
      await AgreementTemplateService.instance.saveTemplate(
        id: item?['id'] as int?,
        title: result['title'] ?? '',
        body: result['body'] ?? '',
        language: language,
      );
      if (mounted) {
        setState(_refresh);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(isNew ? appText(context, 'Agreement template added.', 'Agreement template added.') : appText(context, 'Agreement template updated.', 'Agreement template updated.'))),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
      }
    }
  }

  void _preview(Map<String, Object?> item) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _AgreementTemplatePreviewPage(
          title: item['title']?.toString() ?? appText(context, 'Agreement Template', 'Agreement Template'),
          body: item['body']?.toString() ?? '',
        ),
      ),
    );
  }

  Future<void> _delete(Map<String, Object?> item) async {
    final title = item['title']?.toString() ?? 'this template';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(appText(context, "Delete Agreement Template?", "Delete Agreement Template?")),
        content: Text('“$title” ${appText(context, 'will be removed from Agreement Templates and the Reason list.', 'will be removed from Agreement Templates and the Reason list.')}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(appText(context, "Cancel", "Cancel"))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(dialogContext).colorScheme.error),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(appText(context, "Delete", "Delete")),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await AgreementTemplateService.instance.deleteTemplate(item['id'] as int);
      if (mounted) {
        setState(_refresh);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(appText(context, "Agreement clause deleted.", "Agreement clause deleted."))),
        );
      }
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(length: 2, child: Scaffold(
    appBar: SpaceAppBar(
      title: _searchOpen
          ? TextField(
              controller: _searchController,
              autofocus: true,
              onChanged: (value) => setState(() => _searchQuery = value),
              decoration: InputDecoration(
                hintText: '${appText(context, 'Search', 'Search')} $_selectedLanguage ${appText(context, 'templates', 'templates')}',
                border: InputBorder.none,
                suffixIcon: _searchQuery.isEmpty
                    ? null
                    : IconButton(
                        tooltip: appText(context, 'Clear search', 'Clear search'),
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      ),
              ),
            )
          : Text(appText(context, "Agreement Templates", "Agreement Templates")),
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(48),
        child: TabBar(
          controller: null,
          onTap: (index) {
            setState(() {
              _selectedLanguage = index == 0 ? 'English' : 'Urdu';
              _refresh();
            });
          },
          tabs: const [Tab(text: 'English'), Tab(text: 'Urdu')],
        ),
      ),
      actions: [
        IconButton(
          tooltip: _searchOpen ? appText(context, 'Close search', 'Close search') : '${appText(context, 'Search', 'Search')} $_selectedLanguage ${appText(context, 'templates', 'templates')}',
          icon: Icon(_searchOpen ? Icons.close_rounded : Icons.search_rounded),
          onPressed: () {
            setState(() {
              _searchOpen = !_searchOpen;
              if (!_searchOpen) {
                _searchQuery = '';
                _searchController.clear();
              }
            });
          },
        ),
        IconButton(
          tooltip: appText(context, 'Add Agreement Template', 'Add Agreement Template'),
          icon: const Icon(Icons.add),
          onPressed: () => _edit(null),
        ),
      ],
    ),
    body: FutureBuilder<List<Map<String, Object?>>>(
      future: _templates,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Unable to load agreement templates: ${snapshot.error}'));
        }
        final rows = snapshot.data ?? [];
        final query = _searchQuery.trim().toLowerCase();
        final visibleRows = query.isEmpty
            ? rows
            : rows.where((row) =>
                (row['title']?.toString() ?? '').toLowerCase().contains(query) ||
                (row['body']?.toString() ?? '').toLowerCase().contains(query)).toList();
        if (rows.isEmpty) {
          return Center(child: Text('No $_selectedLanguage templates. Tap + to add one.'));
        }
        if (visibleRows.isEmpty) {
          return Center(child: Text(appText(context, "No matching templates.", "No matching templates.")));
        }
        final grouped = <String, List<Map<String, Object?>>>{};
        for (final row in visibleRows) {
          final title = row['title']?.toString() ?? '';
          final category = AgreementTemplateService.musicCategoryForTitle(title) ??
              appText(context, 'Other Templates', 'دیگر ٹیمپلیٹس');
          grouped.putIfAbsent(category, () => <Map<String, Object?>>[]).add(row);
        }
        const categoryOrder = [
          'Artist & Recording', 'Music Production', 'Copyright & Rights',
          'Distribution & Label', 'Collaboration', 'Music Business',
        ];
        final orderedGroups = grouped.entries.toList()
          ..sort((a, b) {
            final ai = categoryOrder.indexOf(a.key);
            final bi = categoryOrder.indexOf(b.key);
            if (ai < 0 && bi < 0) return a.key.compareTo(b.key);
            if (ai < 0) return 1;
            if (bi < 0) return -1;
            return ai.compareTo(bi);
          });
        return ListView(
          padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 12, AppPagePadding.defaultHorizontal, 20),
          children: [
            for (final group in orderedGroups) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                child: Text(group.key,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.primary,
                  )),
              ),
              for (final row in group.value)
                Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.only(left: 16, right: 2),
                    leading: CircleAvatar(
                      child: Icon((row['body']?.toString() ?? '').trim().isNotEmpty
                          ? Icons.description_outlined : Icons.post_add_outlined),
                    ),
                    title: Text(row['title']?.toString() ?? ''),
                    subtitle: Text((row['body']?.toString() ?? '').trim().isNotEmpty
                        ? appText(context, 'Template content added', 'Template content added')
                        : appText(context, 'No template content added', 'No template content added')),
                    onTap: () => _preview(row),
                    trailing: PopupMenuButton<String>(
                      position: PopupMenuPosition.under,
                      padding: EdgeInsets.zero,
                      tooltip: appText(context, 'Template options', 'Template options'),
                      onSelected: (value) {
                        if (value == 'edit') _edit(row);
                        if (value == 'delete') _delete(row);
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(value: 'edit', child: ListTile(
                          dense: true, contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.edit_outlined), title: Text(appText(context, "Edit", "Edit")),
                        )),
                        PopupMenuItem(value: 'delete', child: ListTile(
                          dense: true, contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.delete_outline), title: Text(appText(context, "Delete", "Delete")),
                        )),
                      ],
                    ),
                  ),
                ),
            ],
          ],
        );
      },
    ),
  ));
}

class _AgreementTemplatePreviewPage extends StatefulWidget {
  const _AgreementTemplatePreviewPage({
    required this.title,
    required this.body,
  });

  final String title;
  final String body;

  @override
  State<_AgreementTemplatePreviewPage> createState() => _AgreementTemplatePreviewPageState();
}

class _AgreementTemplatePreviewPageState extends State<_AgreementTemplatePreviewPage> {
  late final quill.QuillController _controller;

  @override
  void initState() {
    super.initState();
    _controller = quill.QuillController(
      document: AgreementTemplateDocumentService.decode(widget.body),
      selection: const TextSelection.collapsed(offset: 0),
    )..readOnly = true;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: SpaceAppBar(title: Text(widget.title)),
    body: SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: AppPagePadding.defaultHorizontal, vertical: 24),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 760),
          width: double.infinity,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Theme.of(context).dividerColor),
            boxShadow: [
              BoxShadow(
                color: Theme.of(context).shadowColor.withOpacity(0.08),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: widget.body.trim().isEmpty
            ? Text(appText(context, "No template content added.", "No template content added."))
            : quill.QuillEditor.basic(
                controller: _controller,
                config: quill.QuillEditorConfig(
                  padding: EdgeInsets.zero,
                  embedBuilders: [_TemplatePreviewEmbedBuilder()],
                ),
              ),
        ),
      ),
    ),
  );
}

class _TemplatePreviewEmbedBuilder extends quill.EmbedBuilder {
  @override
  String get key => 'agreementTemplate';

  @override
  Widget build(BuildContext context, quill.EmbedContext embedContext) {
    final payload = Map<String, dynamic>.from(
      jsonDecode(embedContext.node.value.data) as Map,
    );
    if (payload['kind'] == 'conditional') {
      final label = payload['label']?.toString() ?? 'Selected field';
      final content = payload['content']?.toString() ?? '';
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Chip(
              avatar: const Icon(Icons.rule_folder_outlined, size: 16),
              label: Text('${appText(context, 'If this field is provided', 'If this field is provided')}'),
              visualDensity: VisualDensity.compact,
            ),
            Padding(
              padding: const EdgeInsets.only(left: 10, bottom: 6),
              child: Text(content),
            ),
          ],
        ),
      );
    }
    if (payload['kind'] == 'field') {
      return Chip(
        avatar: const Icon(Icons.data_object, size: 16),
        label: Text('[${payload['label'] ?? appText(context, 'Field', 'Field')}]'),
        visualDensity: VisualDensity.compact,
      );
    }
    final rows = (payload['rows'] as List? ?? const [])
        .map((row) => (row as List).map((cell) => cell.toString()).toList())
        .toList();
    if (rows.isEmpty) return const SizedBox.shrink();
    final columnWidth = (payload['columnWidth'] as num?)?.toDouble() ?? 120;
    final rowHeight = (payload['rowHeight'] as num?)?.toDouble() ?? 38;
    final cellPadding = (payload['cellPadding'] as num?)?.toDouble() ?? 7;
    final borderWidth = (payload['borderWidth'] as num?)?.toDouble() ?? 1;
    final alignment = switch (payload['alignment']?.toString()) {
      'center' => TextAlign.center,
      'right' => TextAlign.right,
      _ => TextAlign.left,
    };
    final scheme = Theme.of(context).colorScheme;
    final borderColor = switch (payload['borderColor']?.toString()) {
      'black' => Colors.black,
      'blue' => Colors.blue,
      'red' => Colors.red,
      _ => scheme.outlineVariant,
    };
    final headerColor = switch (payload['headerColor']?.toString()) {
      'grey' => Colors.grey.shade200,
      'blue' => Colors.blue.shade50,
      'primary' => scheme.primaryContainer,
      _ => scheme.surfaceContainerHighest,
    };
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Table(
        border: TableBorder.all(
          color: borderColor,
          width: borderWidth,
        ),
        defaultColumnWidth: FixedColumnWidth(columnWidth),
        children: rows.asMap().entries.map((entry) => TableRow(
          decoration: entry.key == 0 ? BoxDecoration(color: headerColor) : null,
          children: entry.value.map((cell) => ConstrainedBox(
            constraints: BoxConstraints(minHeight: rowHeight),
            child: Padding(
              padding: EdgeInsets.all(cellPadding),
              child: Align(
                alignment: Alignment.center,
                child: Text(cell, textAlign: alignment, style: TextStyle(
                  fontSize: 12,
                  fontWeight: entry.key == 0 ? FontWeight.w700 : FontWeight.normal,
                )),
              ),
            ),
          )).toList(),
        )).toList(),
      ),
    );
  }
}
