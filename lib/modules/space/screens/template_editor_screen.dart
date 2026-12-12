import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:my_finance/modules/space/services/agreement_template_document_service.dart';
import 'package:my_finance/modules/space/services/agreement_template_service.dart';

/// Reusable mobile-first rich document editor for Add and Edit Agreement
/// Template. Document structure is persisted as Quill Delta JSON in the
/// existing agreement_templates.body TEXT column.
class TemplateEditorScreen extends StatefulWidget {
  const TemplateEditorScreen({
    super.key,
    required this.initialTitle,
    required this.initialBody,
    this.allowTitleEdit = true,
  });

  final String initialTitle;
  final String initialBody;
  final bool allowTitleEdit;

  @override
  State<TemplateEditorScreen> createState() => _TemplateEditorScreenState();
}

class _TemplateEditorScreenState extends State<TemplateEditorScreen> {
  late final TextEditingController _title;
  late final quill.QuillController _document;
  final FocusNode _editorFocus = FocusNode();
  bool _rawMode = false;
  bool _previewMode = false;

  static const Map<String, String> _fieldLabels = {
    '{{first_party}}': 'First Party',
    '{{second_party}}': 'Second Party',
    '{{father_name}}': 'Father Name',
    '{{address}}': 'Address',
    '{{label_name}}': 'Label Name',
    '{{territory}}': 'Territory',
    '{{term_years}}': 'Agreement Term',
    '{{agreement_date}}': 'Agreement Date',
    '{{track_details_table}}': 'Track Details Table',
  };

  static List<MapEntry<String, String>> get _fields =>
      AgreementTemplateService.placeholders
          .where(_fieldLabels.containsKey)
          .map((code) => MapEntry(_fieldLabels[code]!, code))
          .toList(growable: false);

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.initialTitle);
    final document = AgreementTemplateDocumentService.decode(widget.initialBody);
    _document = quill.QuillController(
      document: document,
      selection: const TextSelection.collapsed(offset: 0),
    );
  }

  @override
  void dispose() {
    _title.dispose();
    _document.dispose();
    _editorFocus.dispose();
    super.dispose();
  }

  void _insertField(String code, String label) {
    final selection = _document.selection;
    final start = selection.start.clamp(0, _document.document.length - 1).toInt();
    final length = selection.end - selection.start;
    _document.replaceText(
      start,
      length < 0 ? 0 : length,
      quill.BlockEmbed.custom(AgreementTemplateEmbed.field(code, label)),
      TextSelection.collapsed(offset: start + 1),
    );
    _editorFocus.requestFocus();
  }

  Future<void> _chooseField() async {
    final field = await showModalBottomSheet<MapEntry<String, String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Text('Insert Field',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ),
            ..._fields.map((entry) => ListTile(
              dense: true,
              leading: const Icon(Icons.data_object),
              title: Text(entry.key),
              subtitle: Text(entry.value),
              onTap: () => Navigator.pop(context, entry),
            )),
          ],
        ),
      ),
    );
    if (field != null) _insertField(field.value, field.key);
  }

  void _insertTextAtCursor(String value) {
    final selection = _document.selection;
    final start = selection.start.clamp(0, _document.document.length - 1).toInt();
    final length = selection.end - selection.start;
    _document.replaceText(
      start,
      length < 0 ? 0 : length,
      value,
      TextSelection.collapsed(offset: start + value.length),
    );
    _editorFocus.requestFocus();
  }

  Future<void> _openClauseLibrary() async {
    final clauses = <String>{};
    void collect(String source) {
      for (final part in source.split(RegExp(r'(?=^\\d+\\.\\s)', multiLine: true))) {
        final value = part.trim();
        if (value.isNotEmpty) clauses.add(value);
      }
    }
    collect(AgreementTemplateService.builtInClauses);
    for (final value in AgreementTemplateService.defaultTemplates.values) {
      collect(value);
    }
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Text('Clause Library',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ),
            ...clauses.map((clause) {
              final lines = clause.split('\\n');
              final heading = lines.first.trim();
              return ListTile(
                leading: const Icon(Icons.library_books_outlined),
                title: Text(heading, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text(lines.skip(1).join(' ').trim(),
                  maxLines: 2, overflow: TextOverflow.ellipsis),
                onTap: () => Navigator.pop(context, clause),
              );
            }),
          ],
        ),
      ),
    );
    if (selected != null) _insertTextAtCursor('\\n$selected\\n');
  }

  void _insertSignatureBlock() {
    _insertTextAtCursor('\\nFIRST PARTY\\nName: ');
    _insertField('{{first_party}}', 'First Party');
    _insertTextAtCursor('\\nSignature: __________________________\\nDate: _______________________________\\n\\nSECOND PARTY\\nName: ');
    _insertField('{{second_party}}', 'Second Party');
    _insertTextAtCursor('\\nSignature: __________________________\\nDate: _______________________________\\n');
  }

  String get _documentSummary {
    var fields = 0;
    var tables = 0;
    for (final operation in _document.document.toDelta().toJson()) {
      if (operation is! Map) continue;
      final insert = operation['insert'];
      if (insert is! Map || insert['agreementTemplate'] == null) continue;
      try {
        final payload = jsonDecode(insert['agreementTemplate'].toString());
        if (payload is Map && payload['kind'] == 'field') fields++;
        if (payload is Map && payload['kind'] == 'table') tables++;
      } catch (_) {}
    }
    final words = _document.document.toPlainText()
        .replaceAll('\\uFFFC', ' ')
        .trim()
        .split(RegExp(r'\\s+'))
        .where((word) => word.isNotEmpty)
        .length;
    return '$words words  •  $fields fields  •  $tables tables';
  }

  Future<void> _insertTable() async {
    final dimensions = await showDialog<List<int>>(
      context: context,
      builder: (dialogContext) {
        var rows = 3;
        var columns = 3;
        return StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
          title: const Text('Insert Table'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            _dimension('Rows', rows, 1, 20, (value) => setDialogState(() => rows = value)),
            _dimension('Columns', columns, 1, 8, (value) => setDialogState(() => columns = value)),
            const Text('Cells remain editable after insertion. You can add or remove rows and columns later.',
              style: TextStyle(fontSize: 12)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, [rows, columns]), child: const Text('Insert')),
          ],
        ));
      },
    );
    if (dimensions == null) return;
    final rows = List.generate(
      dimensions[0],
      (row) => List.generate(dimensions[1], (column) =>
        row == 0 ? 'Header ${column + 1}' : ''),
    );
    final selection = _document.selection;
    final start = selection.start.clamp(0, _document.document.length - 1).toInt();
    _document.replaceText(
      start,
      selection.end - selection.start,
      quill.BlockEmbed.custom(AgreementTemplateEmbed.table(rows)),
      TextSelection.collapsed(offset: start + 1),
    );
    _editorFocus.requestFocus();
  }

  Widget _dimension(String label, int value, int min, int max, ValueChanged<int> changed) =>
      Row(children: [
        Expanded(child: Text(label)),
        IconButton(
          visualDensity: VisualDensity.compact,
          onPressed: value > min ? () => changed(value - 1) : null,
          icon: const Icon(Icons.remove_circle_outline)),
        Text('$value', style: const TextStyle(fontWeight: FontWeight.w700)),
        IconButton(
          visualDensity: VisualDensity.compact,
          onPressed: value < max ? () => changed(value + 1) : null,
          icon: const Icon(Icons.add_circle_outline)),
      ]);

  Future<void> _save() async {
    final body = AgreementTemplateDocumentService.encode(_document.document);
    if (_title.text.trim().isEmpty ||
        AgreementTemplateDocumentService.toPlainText(body).trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Template title and content are required.')),
      );
      return;
    }
    Navigator.of(context).pop(<String, String>{
      'title': _title.text.trim(),
      'body': body,
    });
  }

  void _setPreview(bool value) {
    setState(() {
      _previewMode = value;
      _document.readOnly = value;
    });
    if (!value) _editorFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        title: const Text('Template Editor'),
        actions: [
          IconButton(
            tooltip: _previewMode ? 'Edit document' : 'Preview document',
            onPressed: () => _setPreview(!_previewMode),
            icon: Icon(_previewMode ? Icons.edit_outlined : Icons.visibility_outlined),
          ),
          TextButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.save_outlined, size: 18),
            label: const Text('Save'),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: TextField(
              controller: _title,
              readOnly: !widget.allowTitleEdit,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Template Name',
                isDense: true,
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.description_outlined),
              ),
            ),
          ),
          if (!_previewMode) _buildToolbar(colors),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 7, 12, 7),
            child: Row(children: [
              const Text('Field Display',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              const Spacer(),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Readable')),
                  ButtonSegment(value: true, label: Text('Raw Code')),
                ],
                selected: {_rawMode},
                showSelectedIcon: false,
                onSelectionChanged: (values) => setState(() => _rawMode = values.first),
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: WidgetStatePropertyAll(TextStyle(fontSize: 11)),
                  padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 9, vertical: 7)),
                ),
              ),
            ]),
          ),
          Expanded(
            child: Container(
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              decoration: BoxDecoration(
                color: colors.surface,
                border: Border.all(color: colors.outlineVariant),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest.withOpacity(.55),
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
                  ),
                  child: Row(children: [
                    Icon(_previewMode ? Icons.visibility_outlined : Icons.article_outlined, size: 16),
                    const SizedBox(width: 7),
                    Text(_previewMode ? 'Live Preview' : 'Document Content',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    const Spacer(),
                    Text(_previewMode ? 'Read only' : 'Rich text',
                      style: TextStyle(fontSize: 11, color: colors.onSurfaceVariant)),
                  ]),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                    child: quill.QuillEditor.basic(
                      controller: _document,
                      config: quill.QuillEditorConfig(
                        placeholder: 'Write your agreement clauses here…',
                        padding: const EdgeInsets.fromLTRB(4, 4, 4, 24),
                        embedBuilders: [
                          _AgreementTemplateEmbedBuilder(rawMode: _rawMode),
                        ],
                      ),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _buildToolbar(ColorScheme colors) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    decoration: BoxDecoration(
      border: Border.symmetric(horizontal: BorderSide(color: colors.outlineVariant)),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(children: [
          IconButton(
            tooltip: 'Insert Field',
            visualDensity: VisualDensity.compact,
            onPressed: _chooseField,
            icon: const Icon(Icons.data_object),
          ),
          IconButton(
            tooltip: 'Insert Table',
            visualDensity: VisualDensity.compact,
            onPressed: _insertTable,
            icon: const Icon(Icons.table_chart_outlined),
          ),
          const Spacer(),
          const Text('Formatting tools', style: TextStyle(fontSize: 11)),
        ]),
        quill.QuillSimpleToolbar(
          controller: _document,
          config: const quill.QuillSimpleToolbarConfig(),
        ),
      ],
    ),
  );

}

class _AgreementTemplateEmbedBuilder extends quill.EmbedBuilder {
  _AgreementTemplateEmbedBuilder({required this.rawMode});
  final bool rawMode;

  @override
  String get key => 'agreementTemplate';

  @override
  Widget build(BuildContext context, quill.EmbedContext embedContext) {
    final embed = embedContext.node.value.data;
    final payload = Map<String, dynamic>.from(jsonDecode(embed) as Map);
    if (payload['kind'] == 'field') {
      final label = payload['label']?.toString() ?? 'Field';
      final code = payload['code']?.toString() ?? '';
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: InputChip(
          avatar: const Icon(Icons.data_object, size: 16),
          label: Text(rawMode ? code : '[$label]'),
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          onPressed: embedContext.readOnly ? null : () {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('$label field — use Delete to remove this field.')),
            );
          },
        ),
      );
    }
    final rows = (payload['rows'] as List? ?? const [])
        .map((row) => (row as List).map((cell) => cell.toString()).toList())
        .toList();
    return _AgreementTableEmbed(
      rows: rows,
      readOnly: embedContext.readOnly,
      onSave: (nextRows) {
        final offset = embedContext.node.documentOffset;
        embedContext.controller.replaceText(
          offset,
          1,
          quill.BlockEmbed.custom(AgreementTemplateEmbed.table(nextRows)),
          TextSelection.collapsed(offset: offset + 1),
        );
      },
    );
  }
}

class _AgreementTableEmbed extends StatelessWidget {
  const _AgreementTableEmbed({
    required this.rows,
    required this.readOnly,
    required this.onSave,
  });

  final List<List<String>> rows;
  final bool readOnly;
  final ValueChanged<List<List<String>>> onSave;

  Future<void> _edit(BuildContext context) async {
    if (readOnly) return;
    final cells = rows.map((row) => row.map(TextEditingController.new).toList()).toList();
    final result = await showDialog<List<List<String>>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Edit Table'),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                for (var r = 0; r < cells.length; r++)
                  Row(children: [
                    for (var c = 0; c < cells[r].length; c++)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(3),
                          child: TextField(
                            controller: cells[r][c],
                            decoration: InputDecoration(
                              isDense: true,
                              labelText: r == 0 ? 'Header ${c + 1}' : 'Cell',
                              border: const OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ),
                  ]),
                const SizedBox(height: 8),
                Wrap(spacing: 6, children: [
                  OutlinedButton.icon(
                    onPressed: cells.length >= 20 ? null : () => setDialogState(() =>
                      cells.add(List.generate(cells.first.length, (_) => TextEditingController()))),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Add row'),
                  ),
                  OutlinedButton.icon(
                    onPressed: cells.length <= 1 ? null : () => setDialogState(() {
                      for (final controller in cells.removeLast()) { controller.dispose(); }
                    }),
                    icon: const Icon(Icons.remove, size: 16),
                    label: const Text('Remove row'),
                  ),
                  OutlinedButton.icon(
                    onPressed: cells.first.length >= 8 ? null : () => setDialogState(() {
                      for (final row in cells) { row.add(TextEditingController()); }
                    }),
                    icon: const Icon(Icons.view_column_outlined, size: 16),
                    label: const Text('Add column'),
                  ),
                  OutlinedButton.icon(
                    onPressed: cells.first.length <= 1 ? null : () => setDialogState(() {
                      for (final row in cells) { row.removeLast().dispose(); }
                    }),
                    icon: const Icon(Icons.view_column, size: 16),
                    label: const Text('Remove column'),
                  ),
                ]),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext,
                cells.map((row) => row.map((controller) => controller.text).toList()).toList()),
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
    for (final row in cells) { for (final controller in row) { controller.dispose(); } }
    if (result != null) onSave(result);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(Icons.table_chart_outlined, size: 16),
          const SizedBox(width: 6),
          Text('Table · ${rows.length} rows × ${rows.isEmpty ? 0 : rows.first.length} columns',
            style: Theme.of(context).textTheme.labelSmall),
          const Spacer(),
          if (!readOnly) TextButton.icon(
            onPressed: () => _edit(context),
            icon: const Icon(Icons.edit_outlined, size: 15),
            label: const Text('Edit'),
          ),
        ]),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(
            defaultColumnWidth: const IntrinsicColumnWidth(),
            border: TableBorder.all(color: Theme.of(context).colorScheme.outlineVariant),
            children: rows.asMap().entries.map((entry) => TableRow(
              decoration: entry.key == 0
                ? BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest)
                : null,
              children: entry.value.map((cell) => Container(
                constraints: const BoxConstraints(minWidth: 76, minHeight: 34),
                padding: const EdgeInsets.all(7),
                child: Text(cell, style: TextStyle(
                  fontSize: 12,
                  fontWeight: entry.key == 0 ? FontWeight.w700 : FontWeight.normal,
                )),
              )).toList(),
            )).toList(),
          ),
        ),
        if (!readOnly)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('Tap Edit to change cell content or table dimensions.',
              style: Theme.of(context).textTheme.bodySmall),
          ),
      ]),
    );
  }
}
