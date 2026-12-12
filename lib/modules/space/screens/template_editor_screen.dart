import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/services/agreement_template_service.dart';

/// Mobile-first editor used by both Add Template and Edit Template.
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
  late final TextEditingController _body;
  final FocusNode _bodyFocus = FocusNode();
  bool _rawMode = false;
  double _fontSize = 15;
  bool _showFormatting = false;
  final List<String> _undoStack = <String>[];
  final List<String> _redoStack = <String>[];
  String _lastBodyText = '';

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

  // Use the same canonical placeholder list consumed by agreement templates
  // and agreement generation, rather than maintaining a second field schema.
  static List<MapEntry<String, String>> get _fields =>
      AgreementTemplateService.placeholders
          .where(_fieldLabels.containsKey)
          .map((code) => MapEntry(_fieldLabels[code]!, code))
          .toList(growable: false);

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.initialTitle);
    _body = TextEditingController(text: widget.initialBody);
    _lastBodyText = _body.text;
  }

  String _readable(String raw) {
    var value = raw;
    for (final entry in _fields) {
      value = value.replaceAll(entry.value, '[${entry.key}]');
    }
    return value;
  }

  String _raw(String readable) {
    var value = readable;
    for (final entry in _fields) {
      value = value.replaceAll('[${entry.key}]', entry.value);
    }
    return value;
  }

  void _setMode(bool raw) {
    if (_rawMode == raw) return;
    final old = _body.value;
    final nextText = raw ? _raw(old.text) : _readable(old.text);
    setState(() {
      _rawMode = raw;
      _body.value = TextEditingValue(
        text: nextText,
        selection: TextSelection.collapsed(
          offset: old.selection.baseOffset.clamp(0, nextText.length).toInt(),
        ),
      );
    });
  }

  void _recordEdit(String nextText, TextSelection selection) {
    if (nextText == _body.text) return;
    _undoStack.add(_body.text);
    if (_undoStack.length > 100) _undoStack.removeAt(0);
    _redoStack.clear();
    _body.value = TextEditingValue(text: nextText, selection: selection);
    _lastBodyText = nextText;
  }

  void _onBodyChanged(String value) {
    if (value == _lastBodyText) return;
    _undoStack.add(_lastBodyText);
    if (_undoStack.length > 100) _undoStack.removeAt(0);
    _redoStack.clear();
    _lastBodyText = value;
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    _redoStack.add(_body.text);
    final previous = _undoStack.removeLast();
    _body.value = TextEditingValue(text: previous, selection: TextSelection.collapsed(offset: previous.length));
    _lastBodyText = previous;
    _bodyFocus.requestFocus();
  }

  void _redo() {
    if (_redoStack.isEmpty) return;
    _undoStack.add(_body.text);
    final next = _redoStack.removeLast();
    _body.value = TextEditingValue(text: next, selection: TextSelection.collapsed(offset: next.length));
    _lastBodyText = next;
    _bodyFocus.requestFocus();
  }

  void _insertAtCursor(String value) {
    final selection = _body.selection;
    final start = selection.isValid ? selection.start : _body.text.length;
    final end = selection.isValid ? selection.end : _body.text.length;
    final replacement = _rawMode ? value : _readable(value);
    final text = _body.text.replaceRange(start, end, replacement);
    _recordEdit(text, TextSelection.collapsed(offset: start + replacement.length));
    _bodyFocus.requestFocus();
  }

  Future<void> _insertField() async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: Text('Insert Field', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            ),
            ..._fields.map((entry) => ListTile(
              dense: true,
              leading: const Icon(Icons.data_object),
              title: Text(entry.key),
              subtitle: Text(entry.value, style: const TextStyle(fontSize: 11)),
              onTap: () => Navigator.pop(context, entry.value),
            )),
          ],
        ),
      ),
    );
    if (selected != null) _insertAtCursor(selected);
  }

  Future<void> _insertTable() async {
    final dimensions = await showDialog<List<int>>(
      context: context,
      builder: (dialogContext) {
        int rows = 3;
        int columns = 3;
        return StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: const Text('Insert Table'),
            content: Column(mainAxisSize: MainAxisSize.min, children: [
              _dimensionControl('Rows', rows, 1, 20, (v) => setDialogState(() => rows = v)),
              _dimensionControl('Columns', columns, 1, 8, (v) => setDialogState(() => columns = v)),
              const Text('A text-based table will be inserted at the current cursor position.', style: TextStyle(fontSize: 12)),
            ]),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(dialogContext, [rows, columns]), child: const Text('Insert')),
            ],
          ),
        );
      },
    );
    if (dimensions == null) return;
    final rows = dimensions[0];
    final columns = dimensions[1];
    final lines = <String>[];
    for (var row = 0; row < rows; row++) {
      lines.add(List.generate(columns, (column) => row == 0 ? 'Header ${column + 1}' : 'Cell').join(' | '));
      if (row == 0) lines.add(List.filled(columns, '---').join(' | '));
    }
    _insertAtCursor('\\n${lines.join('\\n')}\\n');
  }

  Widget _dimensionControl(String label, int value, int min, int max, ValueChanged<int> onChanged) =>
      Row(children: [
        Expanded(child: Text(label)),
        IconButton(onPressed: value > min ? () => onChanged(value - 1) : null, icon: const Icon(Icons.remove_circle_outline)),
        Text('$value', style: const TextStyle(fontWeight: FontWeight.w600)),
        IconButton(onPressed: value < max ? () => onChanged(value + 1) : null, icon: const Icon(Icons.add_circle_outline)),
      ]);

  Future<void> _findReplace() async {
    final find = TextEditingController();
    final replace = TextEditingController();
    final result = await showDialog<List<String>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Find & Replace'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: find, autofocus: true, decoration: const InputDecoration(labelText: 'Find text')),
          const SizedBox(height: 8),
          TextField(controller: replace, decoration: const InputDecoration(labelText: 'Replace with')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, [find.text, replace.text]), child: const Text('Replace all')),
        ],
      ),
    );
    if (result == null || result[0].isEmpty) return;
    final next = _body.text.replaceAll(result[0], result[1]);
    _recordEdit(next, TextSelection.collapsed(offset: next.length));
    _bodyFocus.requestFocus();
  }

  void _save() {
    final body = _rawMode ? _body.text : _raw(_body.text);
    if (_title.text.trim().isEmpty || body.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Template title and content are required.')),
      );
      return;
    }
    Navigator.of(context).pop(<String, String>{
      'title': _title.text.trim(),
      'body': body.trim(),
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _bodyFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Template Editor'),
        actions: [
          TextButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.save_outlined, size: 19),
            label: const Text('Save'),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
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
            _toolbar(colors),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: Row(
                children: [
                  const Text('Field Display', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  const Spacer(),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('Readable', style: TextStyle(fontSize: 11))),
                      ButtonSegment(value: true, label: Text('Raw Code', style: TextStyle(fontSize: 11))),
                    ],
                    selected: {_rawMode},
                    showSelectedIcon: false,
                    onSelectionChanged: (value) => _setMode(value.first),
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 9, vertical: 7)),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Container(
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                decoration: BoxDecoration(
                  color: colors.surface,
                  border: Border.all(color: colors.outlineVariant),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHighest.withOpacity(.55),
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.article_outlined, size: 16),
                          const SizedBox(width: 7),
                          const Text('Document Content', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                          const Spacer(),
                          Text('Live editing', style: TextStyle(fontSize: 11, color: colors.onSurfaceVariant)),
                        ],
                      ),
                    ),
                    Expanded(
                      child: TextField(
                        controller: _body,
                        onChanged: _onBodyChanged,
                        focusNode: _bodyFocus,
                        expands: true,
                        minLines: null,
                        maxLines: null,
                        keyboardType: TextInputType.multiline,
                        textAlignVertical: TextAlignVertical.top,
                        style: TextStyle(fontSize: _fontSize, height: 1.55),
                        decoration: const InputDecoration(
                          hintText: 'Write your agreement clauses here…',
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.fromLTRB(16, 16, 16, 24),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _toolbar(ColorScheme colors) {
    Widget tool(IconData icon, String label, VoidCallback onTap) => IconButton(
      tooltip: label,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
      padding: EdgeInsets.zero,
      onPressed: onTap,
      icon: Icon(icon, size: 20),
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        border: Border.symmetric(
          horizontal: BorderSide(color: colors.outlineVariant),
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      tool(Icons.undo, 'Undo', _undo),
                      tool(Icons.redo, 'Redo', _redo),
                      tool(Icons.data_object, 'Insert Field', _insertField),
                      tool(Icons.table_chart_outlined, 'Insert Table', _insertTable),
                      tool(Icons.format_size, 'Font Size', () => setState(() => _showFormatting = !_showFormatting)),
                      tool(Icons.format_list_bulleted, 'Bulleted list', () => _insertAtCursor('\n• ')),
                      tool(Icons.format_list_numbered, 'Numbered list', () => _insertAtCursor('\n1. ')),
                      tool(Icons.horizontal_rule, 'Divider', () => _insertAtCursor('\n____________________________\n')),
                    ],
                  ),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 34, minHeight: 38),
                padding: EdgeInsets.zero,
                tooltip: 'More formatting',
                onPressed: () => setState(() => _showFormatting = !_showFormatting),
                icon: Icon(_showFormatting ? Icons.expand_less : Icons.tune, size: 20),
              ),
            ],
          ),
          if (_showFormatting)
            Row(
              children: [
                const Text('Text size', style: TextStyle(fontSize: 12)),
                Expanded(
                  child: Slider(
                    value: _fontSize,
                    min: 11,
                    max: 24,
                    divisions: 13,
                    label: _fontSize.toStringAsFixed(0),
                    onChanged: (value) => setState(() => _fontSize = value),
                  ),
                ),
                SizedBox(
                  width: 28,
                  child: Text(_fontSize.toStringAsFixed(0), textAlign: TextAlign.end, style: const TextStyle(fontSize: 12)),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
