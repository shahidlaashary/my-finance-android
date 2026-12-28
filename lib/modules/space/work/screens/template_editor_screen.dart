import 'dart:convert';

import 'package:file_picker/file_picker.dart';

import 'package:flutter/material.dart';
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';
import 'package:flutter_quill/flutter_quill.dart' as quill;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:my_finance/features/settings/services/font_library_service.dart';
import 'package:my_finance/modules/space/work/services/agreement_template_document_service.dart';
import 'package:my_finance/modules/space/work/services/agreement_template_service.dart';
import 'package:my_finance/modules/space/work/services/inpage_import_service.dart';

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
  final FocusNode _titleFocus = FocusNode();
  final FocusNode _editorFocus = FocusNode();
  bool _previewMode = false;
  bool _rawCodeMode = false;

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
    '{{first_party_role}}': 'First Party Role',
    '{{second_party_role}}': 'Second Party Role',
    '{{witness_name}}': 'Witness Name',
    '{{first_party_sign}}': 'First Party Sign',
    '{{second_party_sign}}': 'Second Party Sign',
    '{{first_party_signed}}': 'First Party Signed',
    '{{second_party_signed}}': 'Second Party Signed',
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
    _titleFocus.addListener(() {
      if (mounted) setState(() {});
    });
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
    _titleFocus.dispose();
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

  Future<void> _chooseManagedFont() async {
    final fonts = await FontLibraryService.loadForCategory('Template Editor');
    if (!mounted) return;
    if (fonts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(appText(context, "No fonts assigned to the Template Editor category. Add fonts in Font Manager.", "No fonts assigned to the Template Editor category. Add fonts in Font Manager."))),
      );
      return;
    }
    final selected = await AppBottomSheet.show<ManagedFontOption>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(title: Text(appText(context, "Font Library", "Font Library"), style: TextStyle(fontWeight: FontWeight.bold))),
            ...fonts.map((font) => ListTile(
              title: Text(font.name, style: TextStyle(fontFamily: font.family)),
              subtitle: Text(font.path.startsWith('assets/') ? 'Built-in font' : 'Imported font'),
              onTap: () => Navigator.pop(context, font),
            )),
          ],
        ),
      ),
    );
    if (selected == null || !mounted) return;
    _document.formatSelection(quill.Attribute.fromKeyValue('font', selected.family));
    _editorFocus.requestFocus();
  }

  Future<void> _chooseField() async {
    final field = await AppBottomSheet.show<MapEntry<String, String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Text(appText(context, "Insert Field", "Insert Field"),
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

  void _insertClauseAtCursor(String value) {
    final selection = _document.selection;
    final start = selection.start.clamp(0, _document.document.length - 1).toInt();
    final length = selection.end - selection.start;
    _document.replaceText(
      start,
      length < 0 ? 0 : length,
      value,
      TextSelection.collapsed(offset: start + value.length),
    );
    var cursor = start + value.length;
    final replacements = <Map<String, dynamic>>[];
    for (final match in RegExp(r'\{\{[^{}]+\}\}').allMatches(value)) {
      final code = match.group(0)!;
      final label = _fieldLabels[code];
      if (label == null) continue;
      replacements.add({
        'start': match.start,
        'length': code.length,
        'embed': AgreementTemplateEmbed.field(code, label),
      });
    }
    final embedPattern = RegExp(r'\[\[AGREEMENT_EMBED:([A-Za-z0-9+/=]+)\]\]');
    for (final match in embedPattern.allMatches(value)) {
      try {
        final decoded = jsonDecode(utf8.decode(base64Decode(match.group(1)!)));
        if (decoded is! Map ||
            !const {'field', 'conditional', 'table'}.contains(decoded['kind'])) {
          continue;
        }
        replacements.add({
          'start': match.start,
          'length': match.end - match.start,
          'embed': AgreementTemplateEmbed(jsonEncode(
            Map<String, dynamic>.from(decoded),
          )),
        });
      } catch (_) {}
    }
    replacements.sort((a, b) => (b['start'] as int).compareTo(a['start'] as int));
    for (final replacement in replacements) {
      final offset = start + (replacement['start'] as int);
      final replacedLength = replacement['length'] as int;
      _document.replaceText(
        offset,
        replacedLength,
        quill.BlockEmbed.custom(replacement['embed'] as AgreementTemplateEmbed),
        null,
      );
      cursor -= replacedLength - 1;
    }
    _document.updateSelection(
      TextSelection.collapsed(offset: cursor.clamp(0, _document.document.length - 1).toInt()),
      quill.ChangeSource.local,
    );
    _editorFocus.requestFocus();
  }

  String _clausePreviewText(String value) {
    return value.replaceAllMapped(
      RegExp(r'\[\[AGREEMENT_EMBED:([A-Za-z0-9+/=]+)\]\]'),
      (match) {
        try {
          final decoded = jsonDecode(utf8.decode(base64Decode(match.group(1)!)));
          if (decoded is Map && decoded['kind'] == 'table') {
            final rows = decoded['rows'] as List? ?? const [];
            final columns = rows.isEmpty || rows.first is! List
                ? 0
                : (rows.first as List).length;
            return '[Table · ' + rows.length.toString() + ' rows × ' +
                columns.toString() + ' columns]';
          }
          if (decoded is Map && decoded['kind'] == 'conditional') {
            return '[Conditional · ' + (decoded['label']?.toString() ?? 'Field') + ']';
          }
          return '[Embedded field]';
        } catch (_) {
          return '[Embedded content]';
        }
      },
    );
  }

  Future<void> _openClauseLibrary() async {
    final clauses = <String>{};
    void collect(String source) {
      for (final part in source.split(RegExp(r'(?=^\d+\.\s)', multiLine: true))) {
        final value = part.trim();
        if (value.isNotEmpty) clauses.add(value);
      }
    }
    collect(AgreementTemplateService.builtInClauses);
    for (final value in AgreementTemplateService.defaultTemplates.values) {
      collect(value);
    }
    final prefs = await SharedPreferences.getInstance();
    final savedClauses = <Map<String, String>>[];
    for (final saved in prefs.getStringList('space_agreement_template_clauses_v1') ?? const <String>[]) {
      try {
        final item = Map<String, dynamic>.from(jsonDecode(saved) as Map);
        final body = item['body']?.toString().trim() ?? '';
        if (body.isNotEmpty) {
          savedClauses.add(<String, String>{
            'title': item['title']?.toString().trim().isNotEmpty == true
                ? item['title'].toString().trim()
                : _clausePreviewText(body).split('\n').first.trim(),
            'body': body,
          });
        }
      } catch (_) {}
    }
    final selected = await AppBottomSheet.show<String>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: Text(appText(context, "Clause Library", "Clause Library"),
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              ),
              ...clauses.map((clause) {
                final lines = clause.split('\n');
                final heading = lines.first.trim();
                return ListTile(
                  leading: const Icon(Icons.library_books_outlined),
                  title: Text(heading, maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text(lines.skip(1).join(' ').trim(),
                    maxLines: 2, overflow: TextOverflow.ellipsis),
                  onTap: () => Navigator.pop(sheetContext, clause),
                );
              }),
              if (savedClauses.isNotEmpty) ...[
                const Divider(height: 24),
                Padding(
                  padding: EdgeInsets.fromLTRB(8, 0, 8, 4),
                  child: Text(appText(context, "My Reusable Clauses", "My Reusable Clauses"),
                    style: TextStyle(fontWeight: FontWeight.w700)),
                ),
                ...savedClauses.map((clause) {
                  final body = clause['body']!;
                  final title = clause['title']!;
                  return ListTile(
                    leading: const Icon(Icons.bookmark_outline),
                    title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(_clausePreviewText(body), maxLines: 2, overflow: TextOverflow.ellipsis),
                    onTap: () => Navigator.pop(sheetContext, body),
                    trailing: PopupMenuButton<String>(
                      tooltip: 'Manage clause',
                      onSelected: (action) async {
                        final current = prefs.getStringList('space_agreement_template_clauses_v1') ?? <String>[];
                        final index = current.indexWhere((value) {
                          try {
                            final item = Map<String, dynamic>.from(jsonDecode(value) as Map);
                            final storedTitle = item['title']?.toString().trim();
                            return item['body']?.toString().trim() == body &&
                                (storedTitle?.isNotEmpty == true
                                    ? storedTitle
                                    : body.split('\n').first.trim()) == title;
                          } catch (_) {
                            return false;
                          }
                        });
                        if (index < 0) return;
                        if (action == 'rename') {
                          final controller = TextEditingController(text: title);
                          final nextTitle = await showDialog<String>(
                            context: sheetContext,
                            builder: (dialogContext) => AlertDialog(
                              title: Text(appText(context, "Rename Clause", "Rename Clause")),
                              content: TextField(
                                controller: controller,
                                autofocus: true,
                                decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(
                                  labelText: 'Clause name',
                                  border: OutlineInputBorder(),
                                )),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(dialogContext),
                                  child: Text(appText(context, "Cancel", "Cancel")),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
                                  child: Text(appText(context, "Save", "Save")),
                                ),
                              ],
                            ),
                          );
                          controller.dispose();
                          if (nextTitle == null || nextTitle.trim().isEmpty) return;
                          final item = Map<String, dynamic>.from(jsonDecode(current[index]) as Map);
                          item['title'] = nextTitle.trim();
                          current[index] = jsonEncode(item);
                          await prefs.setStringList('space_agreement_template_clauses_v1', current);
                          setSheetState(() {
                            final savedIndex = savedClauses.indexOf(clause);
                            if (savedIndex >= 0) {
                              savedClauses[savedIndex] = <String, String>{
                                'title': nextTitle.trim(),
                                'body': body,
                              };
                            }
                          });
                        } else if (action == 'delete') {
                          final confirm = await showDialog<bool>(
                            context: sheetContext,
                            builder: (dialogContext) => AlertDialog(
                              title: Text(appText(context, "Delete Clause?", "Delete Clause?")),
                              content: Text('Delete "$title" from your reusable clauses?'),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(dialogContext, false),
                                  child: Text(appText(context, "Cancel", "Cancel")),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(dialogContext, true),
                                  child: Text(appText(context, "Delete", "Delete")),
                                ),
                              ],
                            ),
                          );
                          if (confirm != true) return;
                          current.removeAt(index);
                          await prefs.setStringList('space_agreement_template_clauses_v1', current);
                          setSheetState(() => savedClauses.remove(clause));
                        }
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(value: 'rename', child: Text(appText(context, "Rename", "Rename"))),
                        PopupMenuItem(value: 'delete', child: Text(appText(context, "Delete", "Delete"))),
                      ],
                    ),
                  );
                }),
              ],
            ],
          ),
        ),
      ),
    );
    if (selected != null) _insertClauseAtCursor('\n$selected\n');
  }

  String _selectedClauseText() {
    final selection = _document.selection;
    final start = selection.start;
    final end = selection.end;
    if (end <= start) return '';
    final output = StringBuffer();
    var offset = 0;
    for (final operation in _document.document.toDelta().toJson()) {
      if (operation is! Map || !operation.containsKey('insert')) continue;
      final insert = operation['insert'];
      final operationLength = insert is String ? insert.length : 1;
      final overlapStart = start > offset ? start : offset;
      final operationEnd = offset + operationLength;
      final overlapEnd = end < operationEnd ? end : operationEnd;
      if (overlapStart < overlapEnd) {
        if (insert is String) {
          output.write(insert.substring(overlapStart - offset, overlapEnd - offset));
        } else if (insert is Map && insert['agreementTemplate'] != null) {
          try {
            final payload = jsonDecode(insert['agreementTemplate'].toString());
            if (payload is Map) {
              switch (payload['kind']) {
                case 'field':
                  output.write(payload['code']?.toString() ?? '');
                  break;
                case 'conditional':
                case 'table':
                  output.write(
                    '[[AGREEMENT_EMBED:' +
                    base64Encode(utf8.encode(jsonEncode(payload))) +
                    ']]',
                  );
                  break;
              }
            }
          } catch (_) {}
        }
      }
      offset = operationEnd;
      if (offset >= end) break;
    }
    return output.toString().trim();
  }

  Future<void> _saveSelectedClause() async {
    final body = _selectedClauseText();
    if (body.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(appText(context, "Select some text in the document first.", "Select some text in the document first."))),
      );
      return;
    }
    final nameController = TextEditingController(
      text: _clausePreviewText(body).split('\n').first.trim().replaceFirst(RegExp(r'^\d+\.\s*'), ''),
    );
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(appText(context, "Save Reusable Clause", "Save Reusable Clause")),
        content: TextField(
          controller: nameController,
          autofocus: true,
          decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: 'Clause name', border: OutlineInputBorder())),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(appText(context, "Cancel", "Cancel"))),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, nameController.text.trim()), child: Text(appText(context, "Save", "Save"))),
        ],
      ),
    );
    nameController.dispose();
    if (name == null || name.trim().isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final values = prefs.getStringList('space_agreement_template_clauses_v1') ?? <String>[];
    values.add(jsonEncode(<String, String>{'title': name.trim(), 'body': body}));
    await prefs.setStringList('space_agreement_template_clauses_v1', values);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(appText(context, "Reusable clause saved to Clause Library.", "Reusable clause saved to Clause Library."))),
      );
    }
  }

  void _insertSignatureBlock() {
    _insertTextAtCursor('\nFIRST PARTY\nName: ');
    _insertField('{{first_party}}', 'First Party');
    _insertTextAtCursor('\nDesignation: ');
    _insertField('{{first_party_role}}', 'First Party Role');
    _insertTextAtCursor('\nSignature: ');
    _insertField('{{first_party_sign}}', 'First Party Sign');
    _insertTextAtCursor('\nDate: ');
    _insertField('{{first_party_signed}}', 'First Party Signed');

    _insertTextAtCursor('\n\nSECOND PARTY\nName: ');
    _insertField('{{second_party}}', 'Second Party');
    _insertTextAtCursor('\nDesignation: ');
    _insertField('{{second_party_role}}', 'Second Party Role');
    _insertTextAtCursor('\nSignature: ');
    _insertField('{{second_party_sign}}', 'Second Party Sign');
    _insertTextAtCursor('\nDate: ');
    _insertField('{{second_party_signed}}', 'Second Party Signed');

    _insertTextAtCursor('\n\nWITNESS\nName: ');
    _insertField('{{witness_name}}', 'Witness Name');
    _insertTextAtCursor('\n');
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
        .replaceAll('\uFFFC', ' ')
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .length;
    return '$words words  •  $fields fields  •  $tables tables';
  }

  Future<void> _findReplace() async {
    final findController = TextEditingController();
    final replaceController = TextEditingController();
    var replaceAll = true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(appText(context, "Find & Replace", "Find & Replace")),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: findController, autofocus: true,
              decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: 'Find text', isDense: true))),
            const SizedBox(height: 10),
            TextField(controller: replaceController,
              decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: 'Replace with', isDense: true))),
            const SizedBox(height: 8),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(appText(context, "Replace all occurrences", "Replace all occurrences")),
              value: replaceAll,
              onChanged: (value) => setDialogState(() => replaceAll = value),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(appText(context, "Cancel", "Cancel"))),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(appText(context, "Replace", "Replace"))),
          ],
        ),
      ),
    );
    if (confirmed == true && findController.text.isNotEmpty) {
      final source = _document.document.toPlainText();
      final needle = findController.text;
      final matches = <int>[];
      var offset = 0;
      while (offset <= source.length - needle.length) {
        final found = source.indexOf(needle, offset);
        if (found < 0) break;
        matches.add(found);
        offset = found + needle.length;
        if (!replaceAll) break;
      }
      for (final index in matches.reversed) {
        _document.replaceText(index, needle.length, replaceController.text, null);
      }
      if (matches.isNotEmpty) {
        final last = matches.last;
        _document.updateSelection(
          TextSelection.collapsed(offset: (last + replaceController.text.length)
              .clamp(0, _document.document.length - 1).toInt()),
          quill.ChangeSource.local,
        );
      }
      if (mounted) {
        final message = matches.isEmpty ? 'No matches found.' : matches.length.toString() + ' replacement(s) made.';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      }
    }
    findController.dispose();
    replaceController.dispose();
    _editorFocus.requestFocus();
  }

  List<String> get _documentWarnings {
    final warnings = <String>[];
    final plain = _document.document.toPlainText();
    final tokens = <String>{};
    void collectTokens(String value) {
      tokens.addAll(RegExp(r'\{\{[^{}]+\}\}')
          .allMatches(value)
          .map((match) => match.group(0)!));
    }
    collectTokens(plain);
    var emptyTables = 0;
    for (final operation in _document.document.toDelta().toJson()) {
      if (operation is! Map) continue;
      final insert = operation['insert'];
      if (insert is! Map || insert['agreementTemplate'] == null) continue;
      try {
        final payload = jsonDecode(insert['agreementTemplate'].toString());
        if (payload is! Map) continue;
        if (payload['kind'] == 'field') {
          collectTokens(payload['code']?.toString() ?? '');
        } else if (payload['kind'] == 'conditional') {
          collectTokens(payload['content']?.toString() ?? '');
        } else if (payload['kind'] == 'table') {
          final rows = (payload['rows'] as List? ?? const []);
          for (final row in rows) {
            if (row is List) {
              for (final cell in row) {
                collectTokens(cell.toString());
              }
            }
          }
          if (rows.isEmpty || rows.every((row) =>
              row is List && row.every((cell) => cell.toString().trim().isEmpty))) {
            emptyTables++;
          }
        }
      } catch (_) {
        warnings.add('A table or field element could not be read.');
      }
    }
    final unknownTokens = tokens
        .where((token) => !_fieldLabels.containsKey(token))
        .toList();
    if (unknownTokens.isNotEmpty) {
      warnings.add('Unrecognized field token(s): ' + unknownTokens.join(', '));
    }
    if (emptyTables > 0) {
      warnings.add(emptyTables.toString() + ' empty table(s) have no cell content.');
    }
    if (plain.trim().isEmpty) warnings.add('The document has no text content.');
    return warnings;
  }

  Future<void> _insertRepeatingSection() async {
    const presets = <String, List<String>>{
      'Tracks': ['Track Title', 'Artist', 'Lyricist', 'Composer'],
      'Parties': ['Party Name', 'Role', 'Address'],
      'Payment Schedule': ['Payment', 'Due Date', 'Amount', 'Status'],
      'Properties': ['Property', 'Location', 'Monthly Rent', 'Term'],
    };
    final selected = await AppBottomSheet.show<String>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(title: Text(appText(context, "Repeating Section", "Repeating Section"),
            style: TextStyle(fontWeight: FontWeight.w700))),
          ...presets.keys.map((name) => ListTile(
            leading: const Icon(Icons.view_list_outlined),
            title: Text(name),
            subtitle: Text(presets[name]!.join(' · ')),
            onTap: () => Navigator.pop(sheetContext, name),
          )),
        ]),
      ),
    );
    if (selected == null) return;
    final headers = presets[selected]!;
    final rows = <List<String>>[
      List<String>.from(headers),
      List<String>.filled(headers.length, ''),
    ];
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

  Future<void> _insertConditionalSection() async {
    const fields = <String, String>{
      'First Party': 'party_one',
      'Second Party': 'party_two',
      'Address': 'address',
      'Label Name': 'label_name',
      'Territory': 'territory',
      'Agreement Term': 'term_years',
      'Witness Name': 'witness_name',
      'First Party Role': 'first_party_role',
      'Second Party Role': 'second_party_role',
    };
    var selectedLabel = fields.keys.first;
    final contentController = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(appText(context, "Conditional Section", "Conditional Section")),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              value: selectedLabel,
              decoration: const AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: 'Show section when', isDense: true)),
              items: fields.keys.map((label) =>
                DropdownMenuItem(value: label, child: Text(label))).toList(),
              onChanged: (value) => setDialogState(() => selectedLabel = value ?? selectedLabel),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: contentController,
              minLines: 3,
              maxLines: 6,
              decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(
                labelText: 'Conditional content',
                hintText: 'This clause appears only when the selected field has a value.',
                border: OutlineInputBorder(),
              ), multiline: true),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(appText(context, "Cancel", "Cancel"))),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(appText(context, "Insert", "Insert"))),
          ],
        ),
      ),
    );
    if (saved == true && contentController.text.trim().isNotEmpty) {
      final selection = _document.selection;
      final start = selection.start.clamp(0, _document.document.length - 1).toInt();
      _document.replaceText(
        start,
        selection.end - selection.start,
        quill.BlockEmbed.custom(AgreementTemplateEmbed.conditional(
          field: fields[selectedLabel]!,
          label: selectedLabel,
          content: contentController.text.trim(),
        )),
        TextSelection.collapsed(offset: start + 1),
      );
      _editorFocus.requestFocus();
    }
    contentController.dispose();
  }

  Future<void> _insertTable() async {
    final dimensions = await showDialog<List<int>>(
      context: context,
      builder: (dialogContext) {
        var rows = 3;
        var columns = 3;
        return StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
          title: Text(appText(context, "Insert Table", "Insert Table")),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            _dimension('Rows', rows, 1, 20, (value) => setDialogState(() => rows = value)),
            _dimension('Columns', columns, 1, 8, (value) => setDialogState(() => columns = value)),
            Text(appText(context, "Cells remain editable after insertion. You can add or remove rows and columns later.", "Cells remain editable after insertion. You can add or remove rows and columns later."),
              style: TextStyle(fontSize: 12)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(appText(context, "Cancel", "Cancel"))),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, [rows, columns]), child: Text(appText(context, "Insert", "Insert"))),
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

  Future<void> _showVersionHistory() async {
    final versions = AgreementTemplateDocumentService.versionHistory(widget.initialBody);
    if (versions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(appText(context, "No saved versions are available yet.", "No saved versions are available yet."))),
      );
      return;
    }
    final selected = await AppBottomSheet.show<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 20),
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Text(appText(context, "Version History", "Version History"),
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ),
            ...versions.map((version) {
              final savedAt = DateTime.tryParse(version['savedAt']?.toString() ?? '');
              final label = savedAt == null
                  ? 'Previous version'
                  : savedAt.toLocal().toString().split('.').first;
              return ListTile(
                leading: const Icon(Icons.history),
                title: Text(label),
                subtitle: Text(appText(context, "Restore this saved document version", "Restore this saved document version")),
                trailing: TextButton(
                  onPressed: () => Navigator.pop(
                    sheetContext,
                    <String, dynamic>{'_compare': version},
                  ),
                  child: Text(appText(context, "Compare", "Compare")),
                ),
                onTap: () => Navigator.pop(sheetContext, version),
              );
            }),
          ],
        ),
      ),
    );
    if (selected == null) return;
    if (selected['_compare'] is Map) {
      final version = Map<String, dynamic>.from(selected['_compare'] as Map);
      final previousText = AgreementTemplateDocumentService.toPlainTextFromDelta(
        List<dynamic>.from(version['document'] as List),
      );
      final currentText = AgreementTemplateDocumentService.toPlainText(widget.initialBody);
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(appText(context, "Compare Versions", "Compare Versions")),
          content: SizedBox(
            width: double.maxFinite,
            height: 420,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(appText(context, "Saved version", "Saved version"), style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  SelectableText(previousText),
                  const Divider(height: 24),
                  Text(appText(context, "Current saved version", "Current saved version"), style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  SelectableText(currentText),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(appText(context, "Close", "Close"))),
          ],
        ),
      );
      return;
    }
    if (selected['document'] is! List) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(appText(context, "Restore version?", "Restore version?")),
        content: Text(appText(context, "The current unsaved editor content will be replaced. Save after restoring to keep this version.", "The current unsaved editor content will be replaced. Save after restoring to keep this version.")),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(appText(context, "Cancel", "Cancel"))),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(appText(context, "Restore", "Restore"))),
        ],
      ),
    );
    if (confirm == true) {
      _document.document = quill.Document.fromJson(
        List<dynamic>.from(selected['document'] as List),
      );
      _document.updateSelection(
        const TextSelection.collapsed(offset: 0),
        quill.ChangeSource.local,
      );
      setState(() {});
    }
  }

  Future<void> _importInPageDocument() async {
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['inp'],
        withData: true,
      );
      if (picked == null || picked.files.isEmpty) return;
      final file = picked.files.single;
      final bytes = file.bytes;
      if (bytes == null) {
        throw const FormatException('The selected file could not be read. Please select it again.');
      }
      final importedText = InPageImportService.importBytes(bytes);
      if (!mounted) return;
      final replace = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(appText(context, "Import InPage Document", "Import InPage Document")),
          content: Text(appText(context, "Imported text will replace the current editor content. Continue?", "Imported text will replace the current editor content. Continue?")),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(appText(context, "Cancel", "Cancel")),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(appText(context, "Replace Content", "Replace Content")),
            ),
          ],
        ),
      );
      if (replace != true || !mounted) return;
      final insert = importedText.endsWith('\n') ? importedText : '$importedText\n';
      _document.replaceText(
        0,
        _document.document.length - 1,
        insert,
        TextSelection.collapsed(offset: insert.length),
      );
      _document.readOnly = false;
      setState(() => _previewMode = false);
      _editorFocus.requestFocus();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Imported text from ${file.name}. Please review formatting before saving.')),
      );
    } catch (error) {
      if (!mounted) return;
      final message = error is FormatException
          ? error.message
          : 'Could not import this InPage file: $error';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message.toString())),
      );
    }
  }

  Future<void> _save() async {
    final body = AgreementTemplateDocumentService.encode(
      _document.document,
      previousBody: widget.initialBody,
    );
    if (_title.text.trim().isEmpty ||
        AgreementTemplateDocumentService.toPlainText(body).trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(appText(context, "Template title and content are required.", "Template title and content are required."))),
      );
      return;
    }
    final warnings = _documentWarnings;
    if (warnings.isNotEmpty) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(appText(context, "Review template", "Review template")),
          content: Text(warnings.join('\n\n')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(appText(context, "Continue editing", "Continue editing"))),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(appText(context, "Save anyway", "Save anyway"))),
          ],
        ),
      );
      if (proceed != true) return;
    }
    if (!mounted) return;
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
      appBar: SpaceAppBar(
        title: Text(appText(context, "Template Editor", "Template Editor")),
        actions: [
          PopupMenuButton<bool>(
            tooltip: 'Template display mode',
            icon: const Icon(Icons.code),
            onSelected: (value) => setState(() => _rawCodeMode = value),
            itemBuilder: (_) => [
              PopupMenuItem<bool>(value: false, child: Row(children: [
                Icon(_rawCodeMode ? Icons.menu : Icons.check, size: 18),
                const SizedBox(width: 10), Text(appText(context, "Readability", "Readability")),
              ])),
              PopupMenuItem<bool>(value: true, child: Row(children: [
                Icon(_rawCodeMode ? Icons.check : Icons.menu, size: 18),
                const SizedBox(width: 10), Text(appText(context, "Raw Code", "Raw Code")),
              ])),
            ],
          ),
          IconButton(
            tooltip: 'Import InPage (.inp)',
            onPressed: _importInPageDocument,
            icon: const Icon(Icons.file_open_outlined),
          ),
          IconButton(
            tooltip: 'Version History',
            onPressed: _showVersionHistory,
            icon: const Icon(Icons.history),
          ),
          IconButton(
            tooltip: _previewMode ? 'Edit document' : 'Preview document',
            onPressed: () => _setPreview(!_previewMode),
            icon: Icon(_previewMode ? Icons.edit_outlined : Icons.visibility_outlined),
          ),
          TextButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.save_outlined, size: 18),
            label: Text(appText(context, "Save", "Save")),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppPagePadding.defaultHorizontal),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
          if (MediaQuery.of(context).viewInsets.bottom == 0 || _titleFocus.hasFocus)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: TextField(
                controller: _title,
                focusNode: _titleFocus,
                readOnly: !widget.allowTitleEdit,
                textCapitalization: TextCapitalization.sentences,
                decoration: const AppBottomSheet.fieldDecoration(context, InputDecoration(
                  labelText: 'Template Name',
                  isDense: true,
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.description_outlined),
                )),
              ),
            ),
          if (!_previewMode) _buildToolbar(colors),
          Expanded(
            child: Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: colors.surface,
                border: Border.all(color: colors.outlineVariant),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                    child: quill.QuillEditor.basic(
                      controller: _document,
                      focusNode: _editorFocus,
                      config: quill.QuillEditorConfig(
                        placeholder: 'Write your agreement clauses here…',
                        padding: const EdgeInsets.fromLTRB(4, 4, 4, 24),
                        embedBuilders: [
                          AgreementTemplateEmbedBuilder(rawCodeMode: _rawCodeMode),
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
        // Upper row: frequently used formatting controls plus all document
        // actions. Quill keeps this row on one line and scrollable on mobile.
        AnimatedBuilder(
          animation: _document,
          builder: (context, _) => quill.QuillSimpleToolbar(
            controller: _document,
            config: quill.QuillSimpleToolbarConfig(
              buttonOptions: quill.QuillSimpleToolbarButtonOptions(
                base: quill.QuillToolbarBaseButtonOptions(
                  iconTheme: quill.QuillIconTheme(
                    iconButtonSelectedData: quill.IconButtonData(
                      color: colors.onPrimaryContainer,
                      style: ButtonStyle(
                        backgroundColor: WidgetStatePropertyAll<Color>(

                          colors.primaryContainer,

                        ),
                        padding: const WidgetStatePropertyAll<EdgeInsets>(
                          EdgeInsets.zero,
                        ),
                        minimumSize: const WidgetStatePropertyAll<Size>(
                          Size(32, 32),
                        ),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                    iconButtonUnselectedData: quill.IconButtonData(
                      color: colors.onSurface,
                      style: ButtonStyle(
                        padding: const WidgetStatePropertyAll<EdgeInsets>(
                          EdgeInsets.zero,
                        ),
                        minimumSize: const WidgetStatePropertyAll<Size>(
                          Size(32, 32),
                        ),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ),
                ),
              ),
              showFontFamily: false,
              showFontSize: false,
              showColorButton: true,
              showHeaderStyle: true,
              showLineHeightButton: true,
              showSearchButton: true,
              showBoldButton: false,
              showItalicButton: false,
              showUnderLineButton: false,
              showSmallButton: false,
              showStrikeThrough: false,
              showInlineCode: false,
              showBackgroundColorButton: false,
              showClearFormat: false,
              showAlignmentButtons: true,
              showLeftAlignment: true,
              showCenterAlignment: true,
              showRightAlignment: true,
              showJustifyAlignment: true,
              showListNumbers: false,
              showListBullets: false,
              showListCheck: false,
              showCodeBlock: false,
              showQuote: false,
              showIndent: false,
              showLink: false,
              showUndo: false,
              showRedo: false,
              showDirection: true,
              showSuperscript: false,
              showSubscript: false,
              multiRowsDisplay: false,
              toolbarIconAlignment: WrapAlignment.start,
              toolbarIconCrossAlignment: WrapCrossAlignment.center,
              showDividers: false,
              toolbarSectionSpacing: 0,
              toolbarRunSpacing: 0,
              customButtons: [
                quill.QuillToolbarCustomButtonOptions(
                  tooltip: 'Font Library',
                  icon: const Icon(Icons.font_download_outlined),
                  onPressed: _chooseManagedFont,
                ),
                quill.QuillToolbarCustomButtonOptions(
                  tooltip: 'Insert Field',
                  icon: const Icon(Icons.data_object),
                  onPressed: _chooseField,
                ),
                quill.QuillToolbarCustomButtonOptions(
                  tooltip: 'Clause Library',
                  icon: const Icon(Icons.library_books_outlined),
                  onPressed: _openClauseLibrary,
                ),
                quill.QuillToolbarCustomButtonOptions(
                  tooltip: 'Save Reusable Clause',
                  icon: const Icon(Icons.bookmark_add_outlined),
                  onPressed: _saveSelectedClause,
                ),
                quill.QuillToolbarCustomButtonOptions(
                  tooltip: 'Signature Block',
                  icon: const Icon(Icons.draw_outlined),
                  onPressed: _insertSignatureBlock,
                ),
                quill.QuillToolbarCustomButtonOptions(
                  tooltip: 'Insert Table',
                  icon: const Icon(Icons.table_chart_outlined),
                  onPressed: _insertTable,
                ),
                quill.QuillToolbarCustomButtonOptions(
                  tooltip: 'Undo',
                  icon: const Icon(Icons.undo),
                  onPressed: _document.hasUndo ? _document.undo : null,
                ),
                quill.QuillToolbarCustomButtonOptions(
                  tooltip: 'Redo',
                  icon: const Icon(Icons.redo),
                  onPressed: _document.hasRedo ? _document.redo : null,
                ),
                quill.QuillToolbarCustomButtonOptions(
                  tooltip: 'Find & Replace',
                  icon: const Icon(Icons.find_replace),
                  onPressed: _findReplace,
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Divider(
            height: 1,
            thickness: 0.6,
            color: colors.outlineVariant,
          ),
        ),
        // Lower row: text styling, font controls, paragraph alignment, lists and direction.
        quill.QuillSimpleToolbar(
          controller: _document,
          config: quill.QuillSimpleToolbarConfig(
            buttonOptions: quill.QuillSimpleToolbarButtonOptions(
              base: quill.QuillToolbarBaseButtonOptions(
                iconTheme: quill.QuillIconTheme(
                  iconButtonSelectedData: quill.IconButtonData(
                    color: colors.onPrimaryContainer,
                    style: ButtonStyle(
                      backgroundColor: WidgetStatePropertyAll<Color>(

                        colors.primaryContainer,

                      ),
                      padding: const WidgetStatePropertyAll<EdgeInsets>(
                        EdgeInsets.zero,
                      ),
                      minimumSize: const WidgetStatePropertyAll<Size>(
                        Size(32, 32),
                      ),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                  iconButtonUnselectedData: quill.IconButtonData(
                    color: colors.onSurface,
                    style: ButtonStyle(
                      padding: const WidgetStatePropertyAll<EdgeInsets>(
                        EdgeInsets.zero,
                      ),
                      minimumSize: const WidgetStatePropertyAll<Size>(
                        Size(32, 32),
                      ),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                ),
              ),
            ),
            showFontFamily: true,
            showFontSize: true,
            showBoldButton: true,
            showItalicButton: true,
            showUnderLineButton: true,
            showSmallButton: false,
            showStrikeThrough: false,
            showInlineCode: false,
            showColorButton: false,
            showBackgroundColorButton: false,
            showClearFormat: true,
            showAlignmentButtons: true,
            showLeftAlignment: true,
            showCenterAlignment: true,
            showRightAlignment: true,
            showJustifyAlignment: true,
            showHeaderStyle: false,
            showListNumbers: true,
            showListBullets: true,
            showListCheck: false,
            showCodeBlock: false,
            showQuote: false,
            showIndent: false,
            showLink: false,
            showUndo: false,
            showRedo: false,
            showDirection: true,
            showSearchButton: false,
            showLineHeightButton: false,
            showSuperscript: false,
            showSubscript: false,
            multiRowsDisplay: false,
            toolbarIconAlignment: WrapAlignment.start,
            toolbarIconCrossAlignment: WrapCrossAlignment.center,
            showDividers: false,
            toolbarSectionSpacing: 0,
            toolbarRunSpacing: 0,
          ),
        ),
      ],
    ),
  );

}

class AgreementTemplateEmbedBuilder extends quill.EmbedBuilder {
  AgreementTemplateEmbedBuilder({this.rawCodeMode = false});

  final bool rawCodeMode;

  @override
  String get key => 'agreementTemplate';

  @override
  Widget build(BuildContext context, quill.EmbedContext embedContext) {
    final embed = embedContext.node.value.data;
    final payload = Map<String, dynamic>.from(jsonDecode(embed) as Map);
    if (payload['kind'] == 'conditional') {
      final label = payload['label']?.toString() ?? 'Selected field';
      final field = payload['field']?.toString() ?? '';
      final content = payload['content']?.toString() ?? '';
      if (embedContext.readOnly) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Chip(
                avatar: const Icon(Icons.rule_folder_outlined, size: 16),
                label: Text(rawCodeMode ? '[[IF: $field]]' : 'If $label is provided'),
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
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: InputChip(
          avatar: const Icon(Icons.rule_folder_outlined, size: 16),
          label: Text(rawCodeMode ? '[[IF: $field]]' : 'If $label is provided'),
          visualDensity: VisualDensity.compact,
          onPressed: () async {
            final controller = TextEditingController(text: content);
            final action = await showDialog<String>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: Text('Conditional: $label'),
                content: TextField(
                  controller: controller,
                  minLines: 3,
                  maxLines: 7,
                  decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(
                    labelText: 'Content',
                    border: OutlineInputBorder(),
                  ), multiline: true),
                ),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(dialogContext, 'cancel'), child: Text(appText(context, "Cancel", "Cancel"))),
                  TextButton(onPressed: () => Navigator.pop(dialogContext, 'delete'), child: Text(appText(context, "Delete", "Delete"))),
                  FilledButton(onPressed: () => Navigator.pop(dialogContext, 'save'), child: Text(appText(context, "Save", "Save"))),
                ],
              ),
            );
            final offset = embedContext.node.documentOffset;
            if (action == 'delete') {
              embedContext.controller.replaceText(
                offset, 1, '', TextSelection.collapsed(offset: offset),
              );
            } else if (action == 'save' && controller.text.trim().isNotEmpty) {
              embedContext.controller.replaceText(
                offset,
                1,
                quill.BlockEmbed.custom(AgreementTemplateEmbed.conditional(
                  field: field,
                  label: label,
                  content: controller.text.trim(),
                )),
                TextSelection.collapsed(offset: offset + 1),
              );
            }
            controller.dispose();
          },
        ),
      );
    }
    if (payload['kind'] == 'field') {
      final label = payload['label']?.toString() ?? 'Field';
      final code = payload['code']?.toString() ?? '';
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: InputChip(
          avatar: const Icon(Icons.data_object, size: 16),
          label: Text(rawCodeMode ? code : '[$label]'),
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          onPressed: embedContext.readOnly ? null : () async {
            final action = await AppBottomSheet.show<String>(
              context: context,
      useRootNavigator: true,
              showDragHandle: true,
              builder: (sheetContext) => SafeArea(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  ListTile(
                    leading: const Icon(Icons.data_object),
                    title: Text(label),
                    subtitle: Text(code),
                  ),
                  ListTile(
                    leading: const Icon(Icons.delete_outline),
                    title: Text(appText(context, "Remove field", "Remove field")),
                    onTap: () => Navigator.pop(sheetContext, 'remove'),
                  ),
                  ListTile(
                    leading: const Icon(Icons.close),
                    title: Text(appText(context, "Keep field", "Keep field")),
                    onTap: () => Navigator.pop(sheetContext, 'keep'),
                  ),
                ]),
              ),
            );
            if (action == 'remove') {
              final offset = embedContext.node.documentOffset;
              embedContext.controller.replaceText(
                offset, 1, '', TextSelection.collapsed(offset: offset),
              );
            }
          },
        ),
      );
    }
    final rows = (payload['rows'] as List? ?? const [])
        .map((row) => (row as List).map((cell) => cell.toString()).toList())
        .toList();
    final columnWidth = (payload['columnWidth'] as num?)?.toDouble() ?? 120;
    final rowHeight = (payload['rowHeight'] as num?)?.toDouble() ?? 38;
    final cellPadding = (payload['cellPadding'] as num?)?.toDouble() ?? 7;
    final borderWidth = (payload['borderWidth'] as num?)?.toDouble() ?? 1;
    final alignment = payload['alignment']?.toString() ?? 'left';
    return _AgreementTableEmbed(
      rows: rows,
      rawCodeMode: rawCodeMode,
      columnWidth: columnWidth,
      rowHeight: rowHeight,
      cellPadding: cellPadding,
      borderWidth: borderWidth,
      alignment: alignment,
      borderColor: payload['borderColor']?.toString() ?? 'outline',
      headerColor: payload['headerColor']?.toString() ?? 'surface',
      readOnly: embedContext.readOnly,
      onSave: (nextRows, style) {
        final offset = embedContext.node.documentOffset;
        embedContext.controller.replaceText(
          offset,
          1,
          quill.BlockEmbed.custom(AgreementTemplateEmbed.table(
            nextRows,
            columnWidth: style['columnWidth'] as double,
            rowHeight: style['rowHeight'] as double,
            cellPadding: style['cellPadding'] as double,
            borderWidth: style['borderWidth'] as double,
            alignment: style['alignment'] as String,
            borderColor: style['borderColor'] as String,
            headerColor: style['headerColor'] as String,
          )),
          TextSelection.collapsed(offset: offset + 1),
        );
      },
    );
  }
}

class _AgreementTableEmbed extends StatelessWidget {
  const _AgreementTableEmbed({
    required this.rows,
    required this.rawCodeMode,
    required this.columnWidth,
    required this.rowHeight,
    required this.cellPadding,
    required this.borderWidth,
    required this.alignment,
    required this.borderColor,
    required this.headerColor,
    required this.readOnly,
    required this.onSave,
  });

  final List<List<String>> rows;
  final bool rawCodeMode;
  final double columnWidth;
  final double rowHeight;
  final double cellPadding;
  final double borderWidth;
  final String alignment;
  final String borderColor;
  final String headerColor;
  final bool readOnly;
  final void Function(List<List<String>>, Map<String, dynamic>) onSave;

  static const _tableFieldTokens = <String, String>{
    'First Party': '{{first_party}}',
    'Second Party': '{{second_party}}',
    'Father Name': '{{father_name}}',
    'Address': '{{address}}',
    'Label Name': '{{label_name}}',
    'Territory': '{{territory}}',
    'Agreement Term': '{{term_years}}',
    'Agreement Date': '{{agreement_date}}',
    'First Party Role': '{{first_party_role}}',
    'Second Party Role': '{{second_party_role}}',
    'Witness Name': '{{witness_name}}',
    'First Party Sign': '{{first_party_sign}}',
     'Second Party Sign': '{{second_party_sign}}',
     'First Party Signed': '{{first_party_signed}}',
    'Second Party Signed': '{{second_party_signed}}',
  };

  Future<void> _edit(BuildContext context) async {
    if (readOnly) return;
    final cells = rows.map((row) => row.map((cell) => TextEditingController(text: cell)).toList()).toList();
    var nextColumnWidth = columnWidth;
    var nextRowHeight = rowHeight;
    var nextCellPadding = cellPadding;
    var nextBorderWidth = borderWidth;
    var nextAlignment = alignment;
    var nextBorderColor = borderColor;
    var nextHeaderColor = headerColor;
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(appText(context, "Table Properties", "Table Properties")),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                for (var r = 0; r < cells.length; r++)
                  Row(children: [
                    for (var col = 0; col < cells[r].length; col++)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(3),
                          child: TextField(
                            controller: cells[r][col],
                            decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(
                              isDense: true,
                              labelText: r == 0 ? 'Header ${col + 1}' : 'Cell',
                              border: const OutlineInputBorder(),
                              suffixIcon: PopupMenuButton<String>(
                                tooltip: 'Insert field',
                                icon: const Icon(Icons.data_object, size: 18),
                                onSelected: (token) {
                                  final selection = cells[r][col].selection;
                                  final start = selection.start.clamp(0, cells[r][col].text.length).toInt();
                                  final end = selection.end.clamp(start, cells[r][col].text.length).toInt();
                                  final next = cells[r][col].text.replaceRange(start, end, token);
                                  cells[r][col].value = TextEditingValue(
                                    text: next,
                                    selection: TextSelection.collapsed(offset: start + token.length),
                                  );
                                  setDialogState(() {});
                                },
                                itemBuilder: (_) => _tableFieldTokens.entries.map((entry) =>
                                  PopupMenuItem<String>(
                                    value: entry.value,
                                    child: Text(entry.key),
                                  )).toList(),
                              ),
                            )),
                          ),
                        ),
                      ),
                  ]),
                const SizedBox(height: 10),
                _tableSlider('Overall table width', nextColumnWidth * cells.first.length,
                  cells.first.length * 76, cells.first.length * 240,
                  (value) => setDialogState(() => nextColumnWidth = value / cells.first.length)),
                _tableSlider('Column width', nextColumnWidth, 76, 240,
                  (value) => setDialogState(() => nextColumnWidth = value)),
                _tableSlider('Row height', nextRowHeight, 30, 90,
                  (value) => setDialogState(() => nextRowHeight = value)),
                _tableSlider('Cell padding', nextCellPadding, 2, 18,
                  (value) => setDialogState(() => nextCellPadding = value)),
                _tableSlider('Border thickness', nextBorderWidth, 0.5, 3,
                  (value) => setDialogState(() => nextBorderWidth = value)),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: nextAlignment,
                  decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: 'Cell text alignment', isDense: true)),
                  items: [
                    DropdownMenuItem(value: 'left', child: Text(appText(context, "Left", "Left"))),
                    DropdownMenuItem(value: 'center', child: Text(appText(context, "Center", "Center"))),
                    DropdownMenuItem(value: 'right', child: Text(appText(context, "Right", "Right"))),
                  ],
                  onChanged: (value) => setDialogState(() => nextAlignment = value ?? 'left'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: nextBorderColor,
                  decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: 'Border color', isDense: true)),
                  items: [
                    DropdownMenuItem(value: 'outline', child: Text(appText(context, "Theme outline", "Theme outline"))),
                    DropdownMenuItem(value: 'black', child: Text(appText(context, "Black", "Black"))),
                    DropdownMenuItem(value: 'blue', child: Text(appText(context, "Blue", "Blue"))),
                    DropdownMenuItem(value: 'red', child: Text(appText(context, "Red", "Red"))),
                  ],
                  onChanged: (value) => setDialogState(() => nextBorderColor = value ?? 'outline'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: nextHeaderColor,
                  decoration: AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: 'Header background', isDense: true)),
                  items: [
                    DropdownMenuItem(value: 'surface', child: Text(appText(context, "Theme surface", "Theme surface"))),
                    DropdownMenuItem(value: 'grey', child: Text(appText(context, "Grey", "Grey"))),
                    DropdownMenuItem(value: 'blue', child: Text(appText(context, "Light blue", "Light blue"))),
                    DropdownMenuItem(value: 'primary', child: Text(appText(context, "Primary tint", "Primary tint"))),
                  ],
                  onChanged: (value) => setDialogState(() => nextHeaderColor = value ?? 'surface'),
                ),
                const SizedBox(height: 10),
                Wrap(spacing: 6, children: [
                  OutlinedButton.icon(
                    onPressed: cells.length >= 20 ? null : () => setDialogState(() =>
                      cells.add(List.generate(cells.first.length, (_) => TextEditingController()))),
                    icon: const Icon(Icons.add, size: 16),
                    label: Text(appText(context, "Add row", "Add row")),
                  ),
                  OutlinedButton.icon(
                    onPressed: cells.length <= 1 ? null : () => setDialogState(() {
                      for (final controller in cells.removeLast()) { controller.dispose(); }
                    }),
                    icon: const Icon(Icons.remove, size: 16),
                    label: Text(appText(context, "Remove row", "Remove row")),
                  ),
                  OutlinedButton.icon(
                    onPressed: cells.first.length >= 8 ? null : () => setDialogState(() {
                      for (final row in cells) { row.add(TextEditingController()); }
                    }),
                    icon: const Icon(Icons.view_column_outlined, size: 16),
                    label: Text(appText(context, "Add column", "Add column")),
                  ),
                  OutlinedButton.icon(
                    onPressed: cells.first.length <= 1 ? null : () => setDialogState(() {
                      for (final row in cells) { row.removeLast().dispose(); }
                    }),
                    icon: const Icon(Icons.view_column, size: 16),
                    label: Text(appText(context, "Remove column", "Remove column")),
                  ),
                ]),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(appText(context, "Cancel", "Cancel"))),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, <String, dynamic>{
                'rows': cells.map((row) => row.map((controller) => controller.text).toList()).toList(),
                'columnWidth': nextColumnWidth,
                'rowHeight': nextRowHeight,
                'cellPadding': nextCellPadding,
                'borderWidth': nextBorderWidth,
                'alignment': nextAlignment,
                'borderColor': nextBorderColor,
                'headerColor': nextHeaderColor,
              }),
              child: Text(appText(context, "Apply", "Apply")),
            ),
          ],
        ),
      ),
    );
    for (final row in cells) { for (final controller in row) { controller.dispose(); } }
    if (result != null) {
      onSave(result['rows'] as List<List<String>>, result);
    }
  }

  Widget _tableSlider(String label, double value, double min, double max, ValueChanged<double> changed) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 12))),
          Text(value.toStringAsFixed(1), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        ]),
        Slider(value: value.clamp(min, max).toDouble(), min: min, max: max, onChanged: changed),
      ]);

  String _displayTableFields(String value) {
    if (rawCodeMode) return value;
    var result = value;
    for (final entry in _tableFieldTokens.entries) {
      result = result.replaceAll(entry.value, '[${entry.key}]');
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = switch (borderColor) {
      'black' => Colors.black,
      'blue' => Colors.blue,
      'red' => Colors.red,
      _ => scheme.outlineVariant,
    };
    final header = switch (headerColor) {
      'grey' => Colors.grey.shade200,
      'blue' => Colors.blue.shade50,
      'primary' => scheme.primaryContainer,
      _ => scheme.surfaceContainerHighest,
    };
    final textAlign = switch (alignment) {
      'center' => TextAlign.center,
      'right' => TextAlign.right,
      _ => TextAlign.left,
    };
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
            icon: const Icon(Icons.tune, size: 15),
            label: Text(appText(context, "Edit", "Edit")),
          ),
        ]),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(
            defaultColumnWidth: FixedColumnWidth(columnWidth),
            border: TableBorder.all(color: color, width: borderWidth),
            children: rows.asMap().entries.map((entry) => TableRow(
              decoration: entry.key == 0 ? BoxDecoration(color: header) : null,
              children: entry.value.map((cell) => ConstrainedBox(
                constraints: BoxConstraints(minHeight: rowHeight),
                child: Padding(
                  padding: EdgeInsets.all(cellPadding),
                  child: Align(
                    alignment: Alignment.center,
                    child: Text(_displayTableFields(cell), textAlign: textAlign, style: TextStyle(
                      fontSize: 12,
                      fontWeight: entry.key == 0 ? FontWeight.w700 : FontWeight.normal,
                    )),
                  ),
                ),
              )).toList(),
            )).toList(),
          ),
        ),
        if (!readOnly)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(appText(context, "Edit cells, dimensions, padding, alignment, border and header styling.", "Edit cells, dimensions, padding, alignment, border and header styling."),
              style: Theme.of(context).textTheme.bodySmall),
          ),
      ]),
    );
  }
}
