import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/space/navigation/space_navigation.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:my_finance/features/settings/services/font_library_service.dart';
import 'package:my_finance/modules/space/work/services/agreement_mode_service.dart';
import 'package:my_finance/modules/space/work/services/agreement_pdf_service.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';

class AgreementModesScreen extends StatelessWidget {
  const AgreementModesScreen({super.key});

  void _open(BuildContext context, String format, String action) {
    pushSpacePage(
      context,
      action == 'edit'
          ? AgreementModeEditorScreen(format: format)
          : AgreementModePreviewScreen(format: format),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: SpaceAppBar(title: Text(appText(context, "Agreement Modes", "Agreement Modes"))),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 12, AppPagePadding.defaultHorizontal, 24),
      children: AgreementModeService.modes.map((format) => Card(
        child: ListTile(
          contentPadding: const EdgeInsets.only(left: 16, right: 2),
          leading: CircleAvatar(child: Icon(format == 'E-Stamp'
              ? Icons.receipt_long_outlined : Icons.description_outlined)),
          title: Text(format),
          subtitle: Text(appText(context, "Document layout and PDF appearance", "Document layout and PDF appearance")),
          onTap: () => _open(context, format, 'preview'),
          trailing: PopupMenuButton<String>(
            position: PopupMenuPosition.under,
            padding: EdgeInsets.zero,
            tooltip: appText(context, 'Format options', 'Format options'),
            onSelected: (value) => _open(context, format, value),
            itemBuilder: (_) => [
              PopupMenuItem(value: 'edit', child: ListTile(
                dense: true, contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.edit_outlined), title: Text(appText(context, "Edit", "Edit")))),
            ],
          ),
        ),
      )).toList(),
    ),
  );
}

class AgreementModeEditorScreen extends StatefulWidget {
  const AgreementModeEditorScreen({super.key, required this.format});
  final String format;

  @override
  State<AgreementModeEditorScreen> createState() => _AgreementModeEditorScreenState();
}

class _AgreementModeEditorScreenState extends State<AgreementModeEditorScreen> {
  final _service = AgreementModeService.instance;
  late Future<void> _loading;
  Map<String, Object?> _config = {};
  bool _saving = false;
  final TextEditingController _enableVendorStampLabelController =
      TextEditingController(text: 'Enable Vendor Stamp');
  final TextEditingController _qrVerificationTextController =
      TextEditingController(text: 'Scan for online verification');
  final TextEditingController _pageNumberLabelController =
      TextEditingController(text: 'Page');
  final Map<String, TextEditingController> _labels = {};
  final Map<String, TextEditingController> _margins = {};
  List<String> _descriptions = [];
  String? _selectedDescription;
  bool _enableDescriptionOnForm = true;
  List<Map<String, Object?>> _eStampVendors = [];
  int? _selectedVendorId;

  Map<String, Object?> get _vendorStampDefaults =>
      Map<String, Object?>.from(_config['defaultVendorStampByVendor'] as Map? ?? const {});
  final TextEditingController _declarationEnglishController =
      TextEditingController();
  final TextEditingController _declarationUrduController =
      TextEditingController();
  String _urduPreviewFontFamily = 'Nafees';
  static const _urduFontOptions = <String, String>{
    'urdu': 'Jameel Noori Nastaleeq',
    'kaneez': 'Kaneez',
    'nafees_naskh': 'Nafees Naskh',
  };

  @override
  void initState() {
    super.initState();
    _loading = _load();
  }

  Future<void> _load() async {
    final loadTasks = <Future<Object?>>[
      _service.getMode(widget.format),
      _service.getScannedPdfEffect(),
      if (widget.format == 'E-Stamp')
        MySpaceService.instance.getEStampVendorCities(),
    ];
    final loaded = await Future.wait(loadTasks);
    _config = Map<String, Object?>.from(loaded[0] as Map);
    _config.addAll(Map<String, Object?>.from(loaded[1] as Map));
    if (widget.format == 'E-Stamp') {
      _eStampVendors =
          List<Map<String, Object?>>.from(loaded[2] as List);
    }
    _pageNumberLabelController.text =
        _config['pageNumberLabel']?.toString().trim().isNotEmpty == true
            ? _config['pageNumberLabel'].toString()
            : 'Page';
    _qrVerificationTextController.text =
        _config['qrVerificationText']?.toString().isNotEmpty == true
            ? _config['qrVerificationText'].toString()
            : 'Scan for online verification';
    _config['qrVerificationTextEnabled'] ??= true;
    final savedLabel = _config['enableVendorStampLabel']?.toString();
    _enableVendorStampLabelController.text =
        savedLabel == null || savedLabel.isEmpty
            ? 'Enable Vendor Stamp'
            : savedLabel;
    if (widget.format == 'E-Stamp') {
      _config['descriptionRequired'] ??= false;
      final savedDefaults = _vendorStampDefaults;
      _selectedVendorId = _eStampVendors
          .map((vendor) => vendor['id'] as int)
          .firstWhere((id) => savedDefaults.containsKey('$id'),
              orElse: () => _eStampVendors.isEmpty ? -1 : _eStampVendors.first['id'] as int);
      if (_selectedVendorId! <= 0) _selectedVendorId = null;
      _config['visible'] ??=
          _config.remove('vendorStampVisible') ??
          _config.remove('vendorStampEnabled') ?? true;
      _config['vendorStampRequired'] ??= false;
      _config['defaultVendorStampByVendor'] ??= <String, Object?>{};
    }
    final declarationType = _config['declarationType']?.toString() ?? 'standard';
    _declarationEnglishController.text = declarationType == 'accuracy'
        ? (_config['declarationAccuracyTextEnglish']?.toString() ??
            AgreementModeService.defaultAccuracyDeclarationEnglish)
        : declarationType == 'transaction'
            ? (_config['declarationTransactionTextEnglish']?.toString() ??
                AgreementModeService.defaultTransactionDeclarationEnglish)
            : (_config['declarationTextEnglish']?.toString() ??
                AgreementModeService.defaultDeclarationEnglish);
    _declarationUrduController.text = declarationType == 'accuracy'
        ? (_config['declarationAccuracyTextUrdu']?.toString() ??
            AgreementModeService.defaultAccuracyDeclarationUrdu)
        : declarationType == 'transaction'
            ? (_config['declarationTransactionTextUrdu']?.toString() ??
                AgreementModeService.defaultTransactionDeclarationUrdu)
            : (_config['declarationTextUrdu']?.toString() ??
                AgreementModeService.defaultDeclarationUrdu);
    _config['declarationLanguage'] ??= 'English';
    final savedUrduFont = _config['declarationUrduFont']?.toString();
    if (savedUrduFont == null || savedUrduFont == 'jameel_noori_nastaleeq') {
      _config['declarationUrduFont'] = 'urdu';
    } else if (!_urduFontOptions.containsKey(savedUrduFont)) {
      _config['declarationUrduFont'] = 'urdu';
    }
    await _loadUrduPreviewFont();
    if (widget.format == 'E-Stamp') {
      _descriptions = await _service.getDescriptions();
      _selectedDescription =
          _descriptions.isEmpty ? null : _descriptions.first;
      _enableDescriptionOnForm =
          await _service.getEnableDescriptionOnForm();
    }
    for (final field in _fields) {
      _labels[field['key'].toString()] =
          TextEditingController(text: field['label']?.toString() ?? '');
    }
    for (final key in ['marginLeft', 'marginTop', 'marginRight', 'marginBottom']) {
      _margins[key] = TextEditingController(
        text: ((_config[key] as num?)?.toDouble() ?? 0).toStringAsFixed(1));
    }
  }

  Future<void> _loadUrduPreviewFont() async {
    final selected = _config['declarationUrduFont']?.toString() ?? 'urdu';
    final family = switch (selected) {
      'urdu' => 'Urdu',
      'nafees_naskh' => 'Nafees',
      'kaneez' => 'Kaneez',
      _ => throw FormatException('Unsupported Urdu declaration font: $selected'),
    };
    final font = FontLibraryService.builtInFonts.firstWhere(
      (item) => item.family == family,
      orElse: () => throw FormatException('Bundled Urdu font is unavailable: $family'),
    );
    await FontLibraryService.registerBuiltInFont(font);
    _urduPreviewFontFamily = family;
  }

  List<Map<String, Object?>> get _fields => (_config['fields'] as List? ?? [])
      .whereType<Map>().map((item) => Map<String, Object?>.from(item)).toList();

  void _setFieldValue(String key, String property, Object? value) {
    final fields = _fields;
    final index = fields.indexWhere((field) => field['key'] == key);
    if (index < 0) return;
    fields[index][property] = value;
    setState(() => _config['fields'] = fields);
  }

  Future<void> _addCustomField() async {
    final labelController = TextEditingController();
    var stage = 'Stage 1';
    try {
      final result = await showDialog<Map<String, String>>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: Text(appText(context, "Add Field", "Add Field")),
            content: SizedBox(
              width: 420,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(
                  controller: labelController,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: appText(context, 'Field Title', 'Field Title'),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: stage,
                  decoration: InputDecoration(
                    labelText: appText(context, 'Stage', 'Stage'),
                    border: OutlineInputBorder(),
                  ),
                  items: const ['Stage 1', 'Stage 2'].map((value) =>
                    DropdownMenuItem(value: value, child: Text(value))).toList(),
                  onChanged: (value) => setDialogState(() => stage = value ?? 'Stage 1'),
                ),
              ]),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(appText(context, "Cancel", "Cancel")),
              ),
              FilledButton(
                onPressed: () {
                  if (labelController.text.trim().isEmpty) return;
                  Navigator.pop(dialogContext, {
                    'label': labelController.text.trim(),
                    'stage': stage,
                  });
                },
                child: Text(appText(context, "Add", "Add")),
              ),
            ],
          ),
        ),
      );
      if (result == null || !mounted) return;
      final key = 'custom_${DateTime.now().microsecondsSinceEpoch}';
      final fields = _fields;
      fields.add({
        'key': key,
        'label': result['label']!,
        'stage': result['stage']!,
        'custom': true,
        'visible': true,
        'required': false,
      });
      _labels[key] = TextEditingController(text: result['label']);
      setState(() => _config['fields'] = fields);
    } finally {
      labelController.dispose();
    }
  }

  Future<void> _deleteCustomField(String key, String label) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(appText(context, "Delete Custom Field?", "Delete Custom Field?")),
        content: Text(
          '“$label” will be permanently removed from this format and will no longer appear in the Agreement Form or PDFs. Saved values in existing agreements will be preserved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(appText(context, "Cancel", "Cancel")),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(appText(context, "Delete", "Delete")),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final fields = _fields;
    final index = fields.indexWhere((item) =>
        item['key'] == key && item['custom'] == true);
    if (index < 0) return;
    fields.removeAt(index);
    _labels.remove(key)?.dispose();
    setState(() => _config['fields'] = fields);
  }

  Future<void> _addDescription() async {
    final controller = TextEditingController();
    try {
      final value = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(appText(context, "Add Description", "Add Description")),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(
              labelText: appText(context, 'Description', 'Description'),
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(appText(context, "Cancel", "Cancel"))),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
              child: Text(appText(context, "Add", "Add")),
            ),
          ],
        ),
      );
      if (value == null || value.trim().isEmpty || !mounted) return;
      await _service.addDescription(value);
      final values = await _service.getDescriptions();
      if (mounted) setState(() {
        _descriptions = values;
        _selectedDescription = value.trim();
      });
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())));
    } finally {
      controller.dispose();
    }
  }

  Future<void> _editDescription(String description) async {
    if (!_descriptions.contains(description)) return;
    final controller = TextEditingController(text: description);
    try {
      final result = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(appText(context, "Edit Description", "Edit Description")),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(
              labelText: appText(context, 'Description', 'Description'),
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(appText(context, "Cancel", "Cancel"))),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
              child: Text(appText(context, "Save", "Save")),
            ),
          ],
        ),
      );
      if (result == null || result.trim().isEmpty || !mounted) return;
      await _service.updateDescription(description, result);
      final values = await _service.getDescriptions();
      if (mounted) setState(() {
        _descriptions = values;
        if (_selectedDescription == description) {
          _selectedDescription = result.trim();
        }
      });
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())));
    } finally {
      controller.dispose();
    }
  }

  Future<void> _deleteDescription(String description) async {
    if (!_descriptions.contains(description)) return;
    final selected = description;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(appText(context, "Delete Description?", "Delete Description?")),
        content: Text('${appText(context, 'Deleting this custom format will not affect existing agreements.', 'Deleting this custom format will not affect existing agreements.')}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(appText(context, "Cancel", "Cancel"))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(appText(context, "Delete", "Delete")),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _service.deleteDescription(selected);
    final values = await _service.getDescriptions();
    if (mounted) setState(() {
      _descriptions = values;
      if (_selectedDescription == selected) {
        _selectedDescription = values.isEmpty ? null : values.first;
      }
    });
  }

  Widget _descriptionDropdownField() {
    final selected = _descriptions.contains(_selectedDescription)
        ? _selectedDescription
        : null;
    return SizedBox(
      height: 36,
      child: DropdownButtonFormField<String>(
          value: selected,
          isExpanded: true,
          isDense: true,
          decoration: InputDecoration(
            border: OutlineInputBorder(),
            isDense: true,
            contentPadding: const EdgeInsets.only(left: 6, right: 6, top: 8, bottom: 8),
          ),
          iconSize: 18,
          style: Theme.of(context).textTheme.bodyMedium,
          selectedItemBuilder: (context) => [
            ..._descriptions.map((value) => Align(
              alignment: Alignment.centerLeft,
              child: Text(value, overflow: TextOverflow.ellipsis),
            )),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(appText(context, "Add Another", "Add Another")),
            ),
          ],
          items: [
            ..._descriptions.map((value) => DropdownMenuItem<String>(
              value: value,
              child: Row(
                children: [
                  Expanded(
                    child: Text(value, overflow: TextOverflow.ellipsis),
                  ),
                  Transform.translate(
                    offset: const Offset(6, 0),
                    child: SizedBox(
                      width: 44,
                      height: 32,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: SizedBox(
                          width: 32,
                          height: 32,
                          child: PopupMenuButton<String>(
                            tooltip: appText(context, 'More options', 'More options'),
                            useRootNavigator: true,
                            position: PopupMenuPosition.under,
                            padding: EdgeInsets.zero,
                            iconSize: 18,
                            onSelected: (action) {
                              if (action == 'edit') {
                                _editDescription(value);
                              } else if (action == 'delete') {
                                _deleteDescription(value);
                              }
                            },
                            itemBuilder: (context) => [
                              PopupMenuItem<String>(
                                value: 'edit',
                                child: Row(children: [
                                  Icon(Icons.edit_outlined, size: 18),
                                  SizedBox(width: 8),
                                  Text(appText(context, "Edit", "Edit")),
                                ]),
                              ),
                              PopupMenuItem<String>(
                                value: 'delete',
                                child: Row(children: [
                                  Icon(Icons.delete_outline, size: 18,
                                    color: Theme.of(context).colorScheme.error),
                                  const SizedBox(width: 8),
                                  Text(appText(context, "Delete", "Delete")),
                                ]),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            )),
            DropdownMenuItem<String>(
              value: '__add_another__',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add_circle_outline, size: 18),
                  SizedBox(width: 8),
                  Text(appText(context, "Add Another", "Add Another")),
                ],
              ),
            ),
          ],
          onChanged: (value) {
            if (value == '__add_another__') {
              _addDescription();
            } else if (value != null) {
              setState(() => _selectedDescription = value);
            }
          },
        ),
    );
  }

  double get _qrOffsetForCurrentPageSize {
    final offsets = Map<String, Object?>.from(
        _config['qrHorizontalOffsetByPageSize'] as Map? ?? const {});
    final pageSize = _config['pageSize']?.toString() ?? 'A4';
    return (offsets[pageSize] as num?)?.toDouble() ?? 0.0;
  }

  double _maxQrOffsetForCurrentPageSize() {
    final pageSize = _config['pageSize']?.toString() ?? 'A4';
    final pageWidth = switch (pageSize) {
      'A3' => PdfPageFormat.a3.width,
      'A5' => PdfPageFormat.a5.width,
      'Legal' => PdfPageFormat.legal.width,
      'Letter' => PdfPageFormat.letter.width,
      'Custom Size' =>
        ((_config['customPageWidthMm'] as num?)?.toDouble() ?? 210) *
            PdfPageFormat.mm,
      _ => PdfPageFormat.a4.width,
    };
    // The PDF renderer applies the exact limit using the actual QR size.
    // This UI limit keeps the stored adjustment within a safe page-width range.
    return (pageWidth / 2 - 61.2 - 40.0)
        .clamp(0.0, double.infinity)
        .toDouble();
  }

  void _setQrOffsetForCurrentPageSize(double value) {
    final offsets = Map<String, Object?>.from(
        _config['qrHorizontalOffsetByPageSize'] as Map? ?? const {});
    final pageSize = _config['pageSize']?.toString() ?? 'A4';
    offsets[pageSize] = value.clamp(0.0, _maxQrOffsetForCurrentPageSize());
    setState(() => _config['qrHorizontalOffsetByPageSize'] = offsets);
  }

  Widget _eStampPdfDisplaySettings() {
    final declarationLanguage =
        _config['declarationLanguage']?.toString() == 'Urdu'
            ? 'Urdu'
            : 'English';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 66,
                          child: SizedBox(
                            height: 50,
                            child: DropdownButtonFormField<String>(
                                value: const {
                                  'standard',
                                  'accuracy',
                                  'transaction',
                                }.contains(_config['declarationType']?.toString())
                                    ? _config['declarationType']?.toString()
                                    : 'standard',
                                isExpanded: true,
                                decoration: InputDecoration(
                                  labelText: appText(context, 'Declaration', 'Declaration'),
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                                items: [
                                  DropdownMenuItem(value: 'standard',
                                    child: Text(appText(context, "Standard Declaration", "Standard Declaration"))),
                                  DropdownMenuItem(value: 'accuracy',
                                    child: Text(appText(context, "Information Accuracy", "Information Accuracy"))),
                                  DropdownMenuItem(value: 'transaction',
                                    child: Text(appText(context, "Transaction & Verification", "Transaction & Verification"))),
                                ],
                                onChanged: (value) {
                                  if (value == null) return;
                                  setState(() {
                                    final current = _config['declarationType']?.toString() ?? 'standard';
                                    void saveCurrent() {
                                      if (current == 'accuracy') {
                                        _config['declarationAccuracyTextEnglish'] =
                                            _declarationEnglishController.text;
                                        _config['declarationAccuracyTextUrdu'] =
                                            _declarationUrduController.text;
                                      } else if (current == 'transaction') {
                                        _config['declarationTransactionTextEnglish'] =
                                            _declarationEnglishController.text;
                                        _config['declarationTransactionTextUrdu'] =
                                            _declarationUrduController.text;
                                      } else {
                                        _config['declarationTextEnglish'] =
                                            _declarationEnglishController.text;
                                        _config['declarationTextUrdu'] =
                                            _declarationUrduController.text;
                                      }
                                    }
                                    saveCurrent();
                                    _config['declarationType'] = value;
                                    final accuracy = value == 'accuracy';
                                    final transaction = value == 'transaction';
                                    _declarationEnglishController.text = accuracy
                                        ? (_config['declarationAccuracyTextEnglish']?.toString() ??
                                            AgreementModeService.defaultAccuracyDeclarationEnglish)
                                        : transaction
                                            ? (_config['declarationTransactionTextEnglish']?.toString() ??
                                                AgreementModeService.defaultTransactionDeclarationEnglish)
                                            : (_config['declarationTextEnglish']?.toString() ??
                                                AgreementModeService.defaultDeclarationEnglish);
                                    _declarationUrduController.text = accuracy
                                        ? (_config['declarationAccuracyTextUrdu']?.toString() ??
                                            AgreementModeService.defaultAccuracyDeclarationUrdu)
                                        : transaction
                                            ? (_config['declarationTransactionTextUrdu']?.toString() ??
                                                AgreementModeService.defaultTransactionDeclarationUrdu)
                                            : (_config['declarationTextUrdu']?.toString() ??
                                                AgreementModeService.defaultDeclarationUrdu);
                                  });
                                },
                              ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 34,
                          child: SizedBox(
                            height: 50,
                            child: DropdownButtonFormField<String>(
                                value: declarationLanguage,
                                isExpanded: true,
                                decoration: InputDecoration(
                                  labelText: appText(context, 'Language', 'Language'),
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                                items: [
                                  DropdownMenuItem(value: 'English', child: Text(appText(context, "English", "English"))),
                                  DropdownMenuItem(value: 'Urdu', child: Text(appText(context, "Urdu", "Urdu"))),
                                ],
                                onChanged: (value) => setState(() =>
                                  _config['declarationLanguage'] = value ?? 'English'),
                              ),
                          ),
                        ),
                      ],
                    ),
                              if (declarationLanguage == 'English') ...[
                                const SizedBox(height: 12),
                                TextField(
                                  controller: _declarationEnglishController,
                                  minLines: 3,
                                  maxLines: 5,
                                  textAlignVertical: TextAlignVertical.top,
                                  decoration: InputDecoration(
                                    labelText: appText(context, 'English Declaration', 'English Declaration'),
                                    alignLabelWithHint: true,
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ],
                              if (declarationLanguage == 'Urdu') ...[
                                const SizedBox(height: 12),
                                DropdownButtonFormField<String>(
                                  value: _urduFontOptions.containsKey(
                                          _config['declarationUrduFont']?.toString())
                                      ? _config['declarationUrduFont']?.toString()
                                      : 'urdu',
                                  isExpanded: true,
                                  decoration: InputDecoration(
                                    labelText: appText(context, 'Urdu Declaration Font', 'Urdu Declaration Font'),
                                    border: OutlineInputBorder(),
                                    isDense: true,
                                  ),
                                  items: _urduFontOptions.entries.map((entry) =>
                                    DropdownMenuItem<String>(
                                      value: entry.key,
                                      child: Text(entry.value),
                                    )).toList(),
                                  onChanged: (value) async {
                                    if (value == null) return;
                                    setState(() => _config['declarationUrduFont'] = value);
                                    try {
                                      await _loadUrduPreviewFont();
                                      if (mounted) setState(() {});
                                    } catch (error) {
                                      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text('Unable to load font: $error')),
                                      );
                                    }
                                  },
                                ),
                                const SizedBox(height: 12),
                                TextField(
                                  controller: _declarationUrduController,
                                  minLines: 3,
                                  maxLines: 5,
                                  textDirection: TextDirection.rtl,
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    fontFamily: _urduPreviewFontFamily,
                                  ),
                                  textAlignVertical: TextAlignVertical.top,
                                  decoration: InputDecoration(
                                    labelText: appText(context, 'Urdu Declaration', 'Urdu Declaration'),
                                    alignLabelWithHint: true,
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ],
                  ],
                ),
              ),
            ),
      ],
    );
  }
  Widget _dragDot() => Container(
        width: 3,
        height: 3,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          shape: BoxShape.circle,
        ),
      );

  Widget _CardField(Map<String, Object?> field, int index, List<Map<String, Object?>> stageFields) {
    final key = field['key'].toString();
    final isVendorStamp = key == '__enable_vendor_stamp__';
    final isQrVerificationText = key == '__qr_verification_text__';
    final isPageNumber = key == '__page_number__';
    final isDescriptionDropdown = key == '__e_stamp_description__';
    final isSystemField = isVendorStamp || isQrVerificationText || isPageNumber || isDescriptionDropdown;
    final controller = isDescriptionDropdown
        ? null
        : isVendorStamp
        ? _enableVendorStampLabelController
        : isQrVerificationText
            ? _qrVerificationTextController
            : isPageNumber
                ? _pageNumberLabelController
                : (_labels[key] ??=
                    TextEditingController(text: field['label']?.toString() ?? ''));
    final visible = isDescriptionDropdown
        ? _enableDescriptionOnForm
        : isVendorStamp
            ? _config['visible'] == true
        : isQrVerificationText
            ? _config['qrVerificationTextEnabled'] != false
                : isPageNumber
                    ? _config['pageNumbersEnabled'] != false
                    : field['visible'] == true;
    final required = isDescriptionDropdown
        ? _config['descriptionRequired'] == true
        : isVendorStamp
            ? _config['vendorStampRequired'] == true
        : isQrVerificationText
            ? _config['qrVerificationTextRequired'] == true
                : isPageNumber
                    ? _config['pageNumberRequired'] == true
                    : field['required'] == true;
    final isCustom = !isSystemField && field['custom'] == true;

    void updateFieldValue(String property, Object? value) {
      if (isDescriptionDropdown) {
        setState(() {
          if (property == 'visible') {
            _enableDescriptionOnForm = value == true;
          } else {
            _config['descriptionRequired'] = value == true;
          }
        });
      } else if (isVendorStamp) {
        setState(() => _config[property == 'visible'
            ? 'visible'
            : 'vendorStampRequired'] = value);
      } else if (isQrVerificationText) {
        setState(() => _config[property == 'visible'
            ? 'qrVerificationTextEnabled'
            : 'qrVerificationTextRequired'] = value);
      } else if (isPageNumber) {
        setState(() => _config[property == 'visible'
            ? 'pageNumbersEnabled'
            : 'pageNumberRequired'] = value);
      } else {
        _setFieldValue(key, property, value);
      }
    }

    return Card(
      key: ValueKey(key),
      margin: const EdgeInsets.only(bottom: 6),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 7, 4, 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ReorderableDelayedDragStartListener(
              index: index,
              child: SizedBox(
                width: 25,
                height: 35,
                child: ColoredBox(
                  color: Colors.transparent,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 2),
                      child: SizedBox(
                        width: 20,
                        height: 26,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(
                            4,
                            (_) => Padding(
                              padding: const EdgeInsets.symmetric(vertical: 1),
                              child: Padding(
                                padding: const EdgeInsets.only(left: 7),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.start,
                                  children: [
                                    _dragDot(),
                                    const SizedBox(width: 3),
                                    _dragDot(),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: SizedBox(
                height: 36,
                child: isDescriptionDropdown
                    ? _descriptionDropdownField()
                    : TextField(
                  controller: controller!,
                  expands: true,
                  minLines: null,
                  maxLines: null,
                  textAlignVertical: TextAlignVertical.center,
                  decoration: InputDecoration(
                    hintText: isVendorStamp
                        ? 'Enable Vendor Stamp'
                        : isQrVerificationText
                            ? 'Scan for online verification'
                            : 'Document label',
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.only(left: 6, right: 5),
                  ),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ),
            Transform.translate(
              offset: const Offset(2, 0),
              child: Container(
                width: 64,
                height: 46,
                decoration: BoxDecoration(
                  border: Border(
                    right: BorderSide(color: Theme.of(context).dividerColor),
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Transform.translate(
                      offset: const Offset(0, -2),
                      child: Text(appText(context, "On / Off", "On / Off"), style: TextStyle(fontSize: 10)),
                    ),
                    SizedBox(
                      height: 24,
                      child: FittedBox(
                        fit: BoxFit.contain,
                        child: Switch.adaptive(
                          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          thumbIcon: MaterialStateProperty.resolveWith<Icon?>((states) =>
                            states.contains(MaterialState.selected)
                                ? const Icon(Icons.check, size: 14)
                                : null),
                          value: visible,
                          onChanged: (value) => updateFieldValue('visible', value),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Transform.translate(
              offset: const Offset(2, 0),
              child: SizedBox(
                width: 60,
                height: 46,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(appText(context, "Required", "Required"), style: TextStyle(fontSize: 10)),
                    SizedBox(
                      height: 30,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 28,
                            height: 28,
                            child: FittedBox(
                              fit: BoxFit.contain,
                              child: Checkbox(
                                visualDensity: VisualDensity.compact,
                                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                value: required,
                                onChanged: visible
                                    ? (value) => updateFieldValue('required', value == true)
                                    : null,
                              ),
                            ),
                          ),
                          if (isCustom) ...[
                            const SizedBox(width: 2),
                            SizedBox(
                              width: 20,
                              height: 28,
                              child: IconButton(
                                tooltip: appText(context, 'Delete custom field', 'Delete custom field'),
                                visualDensity: VisualDensity.compact,
                                constraints: const BoxConstraints.tightFor(width: 20, height: 28),
                                padding: EdgeInsets.zero,
                                icon: const Icon(Icons.delete_outline, size: 20),
                                color: Theme.of(context).colorScheme.error,
                                onPressed: () {
                                  final controllerText = controller?.text.trim() ?? '';
                                  _deleteCustomField(
                                    key,
                                    controllerText.isEmpty
                                        ? field['label']?.toString() ?? 'Custom field'
                                        : controllerText,
                                  );
                                },
                              ),
                            ),
                          ],
                        ],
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

  Widget _barcodeQrControlsCard() {
    final barcodeEnabled = _config['barcodeEnabled'] != false;
    final qrEnabled = _config['qrCodeEnabled'] != false;
    final declarationEnabled = _config['declarationEnabled'] != false;
    final offset = _qrOffsetForCurrentPageSize;
    final maxOffset = _maxQrOffsetForCurrentPageSize();

    Widget toggle(String label, bool value, ValueChanged<bool> onChanged) =>
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                label,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              SizedBox(
                height: 20,
                child: FittedBox(
                  fit: BoxFit.contain,
                  child: Switch.adaptive(
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    thumbIcon: MaterialStateProperty.resolveWith<Icon?>((states) =>
                      states.contains(MaterialState.selected)
                          ? const Icon(Icons.check, size: 14)
                          : null),
                    value: value,
                    onChanged: onChanged,
                  ),
                ),
              ),
            ],
          ),
        );

    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(9, 7, 5, 7),
        child: Row(
          children: [
            toggle('Barcode', barcodeEnabled, (value) =>
                setState(() => _config['barcodeEnabled'] = value)),
            const SizedBox(width: 4),
            toggle('QR Code', qrEnabled, (value) =>
                setState(() => _config['qrCodeEnabled'] = value)),
            const SizedBox(width: 4),
            toggle('Declaration', declarationEnabled, (value) =>
                setState(() => _config['declarationEnabled'] = value)),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(appText(context, "QR Position", "QR Position"),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  SizedBox(
                    height: 20,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          tooltip: appText(context, 'Move QR Code left', 'Move QR Code left'),
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints.tightFor(
                            width: 35,
                            height: 27,
                          ),
                          padding: EdgeInsets.zero,
                          iconSize: 27,
                          onPressed: qrEnabled && offset < maxOffset
                              ? () => _setQrOffsetForCurrentPageSize(offset + 8.0)
                              : null,
                          icon: const Icon(Icons.arrow_left),
                        ),
                        IconButton(
                          tooltip: appText(context, 'Move QR Code right', 'Move QR Code right'),
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints.tightFor(
                            width: 35,
                            height: 27,
                          ),
                          padding: EdgeInsets.zero,
                          iconSize: 27,
                          onPressed: qrEnabled && offset > 0
                              ? () => _setQrOffsetForCurrentPageSize(offset - 8.0)
                              : null,
                          icon: const Icon(Icons.arrow_right),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stageSection(String stage, List<Map<String, Object?>> allFields) {
    final stageFields = allFields.where((field) =>
      field['stage']?.toString() == stage && field['enabled'] != false).toList();
    final includeVendorStampCard =
        widget.format == 'E-Stamp' && stage == 'Stage 1';
    final includePageNumberCard = stage == 'Stage 2';

    // Build the normal/system fields first, then apply the user's saved
    // ordering. Custom fields are placed after the stage's fixed anchor:
    // QR verification in Stage 1 and Page in Stage 2.
    if (includePageNumberCard) {
      stageFields.add(<String, Object?>{
        'key': '__page_number__',
        'stage': 'Stage 2',
        'systemCard': true,
      });
    }

    if (includeVendorStampCard) {
      final descriptionDropdownCard = <String, Object?>{
        'key': '__e_stamp_description__',
        'stage': 'Stage 1',
        'systemCard': true,
      };
      final descriptionIndex = stageFields.indexWhere(
          (field) => field['key']?.toString() == 'description');
      stageFields.insert(
          descriptionIndex < 0 ? stageFields.length : descriptionIndex + 1,
          descriptionDropdownCard);
      final stampCard = <String, Object?>{
        'key': '__enable_vendor_stamp__',
        'stage': 'Stage 1',
        'systemCard': true,
      };
      final qrTextCard = <String, Object?>{
        'key': '__qr_verification_text__',
        'stage': 'Stage 1',
        'systemCard': true,
      };
      final vendorIndex = stageFields.indexWhere(
          (field) => field['key']?.toString() == 'vendor');
      stageFields.insert(
          vendorIndex < 0 ? stageFields.length : vendorIndex + 1,
          stampCard);
      stageFields.add(qrTextCard);
    }

    final savedOrder = (_config[
      includeVendorStampCard ? 'stage1Order' : 'stage2Order'
    ] as List? ?? []).map((key) => key.toString()).toList();
    if (savedOrder.isNotEmpty) {
      final currentKeys =
          stageFields.map((field) => field['key'].toString()).toSet();
      final order = <String>[
        ...savedOrder.where(currentKeys.contains),
        ...stageFields.map((field) => field['key'].toString())
            .where((key) => !savedOrder.contains(key)),
      ];
      stageFields.sort((a, b) =>
          order.indexOf(a['key'].toString()).compareTo(
              order.indexOf(b['key'].toString())));
    }

    // Keep the Description dropdown directly below the existing Description
    // field, even when an older saved order predates this system card.
    if (includeVendorStampCard) {
      final dropdownIndex = stageFields.indexWhere(
          (field) => field['key']?.toString() == '__e_stamp_description__');
      if (dropdownIndex >= 0) {
        final dropdownCard = stageFields.removeAt(dropdownIndex);
        final descriptionIndex = stageFields.indexWhere(
            (field) => field['key']?.toString() == 'description');
        stageFields.insert(
            descriptionIndex < 0 ? 0 : descriptionIndex + 1,
            dropdownCard);
      }
    }

    // Keep custom fields together, in their saved/manual order, after the
    // fixed anchor. This also corrects older saved orders that put them above
    // QR verification or Page. The Stage 1 controls card remains below the
    // complete list and is not part of this reorderable section.
    final customFields = stageFields
        .where((field) => field['custom'] == true)
        .toList();
    stageFields.removeWhere((field) => field['custom'] == true);

    final anchorKey = includeVendorStampCard
        ? '__qr_verification_text__'
        : includePageNumberCard
            ? '__page_number__'
            : null;
    if (anchorKey != null) {
      final anchorIndex = stageFields.indexWhere(
          (field) => field['key']?.toString() == anchorKey);
      if (anchorIndex >= 0) {
        final anchor = stageFields.removeAt(anchorIndex);
        stageFields.add(anchor);
      }
    }
    stageFields.addAll(customFields);
    if (stageFields.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 6),
          child: Row(children: [
            Text(stage, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(width: 8),
            Expanded(child: Divider(color: Theme.of(context).dividerColor)),
            const SizedBox(width: 8),
            Text('${stageFields.length} fields', style: Theme.of(context).textTheme.labelSmall),
          ]),
        ),
        ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          itemCount: stageFields.length,
          onReorder: (oldIndex, newIndex) {
            if (newIndex > oldIndex) newIndex--;
            final reordered = List<Map<String, Object?>>.from(stageFields);
            final moved = reordered.removeAt(oldIndex);
            reordered.insert(newIndex.clamp(0, reordered.length), moved);
            if (includeVendorStampCard) {
              setState(() => _config['stage1Order'] = reordered
                  .map((field) => field['key'].toString()).toList());
              return;
            }
            if (includePageNumberCard) {
              setState(() => _config['stage2Order'] = reordered
                  .map((field) => field['key'].toString()).toList());
              return;
            }
            final stageIndexes = _fields.asMap().entries
                .where((entry) =>
                    entry.value['stage']?.toString() == stage &&
                    entry.value['enabled'] != false)
                .map((entry) => entry.key)
                .toList();
            if (stageIndexes.length != reordered.length) return;
            setState(() {
              for (var i = 0; i < stageIndexes.length; i++) {
                _fields[stageIndexes[i]] = reordered[i];
              }
              _config['fields'] = _fields;
            });
          },
          itemBuilder: (context, index) {
            final field = stageFields[index];
            return _CardField(field, index, stageFields);
          },
        ),
        if (includeVendorStampCard) ...[
          _barcodeQrControlsCard(),
          const SizedBox(height: 8),
          _eStampPdfDisplaySettings(),
        ],
      ],
    );
  }

  Future<void> _resetAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(appText(context, "Reset All Settings?", "Reset All Settings?")),
        content: Text('All ${widget.format} format settings will be restored to their defaults. This will not affect the other format or existing agreements.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(appText(context, "Cancel", "Cancel")),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(appText(context, "Reset All", "Reset All")),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final defaults = _service.defaults(widget.format);
    defaults.addAll(AgreementModeService.scannedPdfEffectDefaults);
    setState(() {
      _config = defaults;
      _pageNumberLabelController.text = 'Page';
      _qrVerificationTextController.text = 'Scan for online verification';
      _enableVendorStampLabelController.text = 'Enable Vendor Stamp';
      _margins['marginLeft']?.text = '57.6';
      _margins['marginTop']?.text = '21.6';
      _margins['marginRight']?.text = '57.6';
      _margins['marginBottom']?.text = '18.0';
      _declarationEnglishController.text =
          AgreementModeService.defaultDeclarationEnglish;
      _declarationUrduController.text =
          AgreementModeService.defaultDeclarationUrdu;
      _urduPreviewFontFamily = 'Urdu';
      _config['defaultVendorStampByVendor'] = <String, Object?>{};
      _config['declarationTransactionTextEnglish'] =
          AgreementModeService.defaultTransactionDeclarationEnglish;
      _config['declarationTransactionTextUrdu'] =
          AgreementModeService.defaultTransactionDeclarationUrdu;
      _enableDescriptionOnForm = true;
      _selectedVendorId = null;
      _selectedDescription =
          _descriptions.isEmpty ? null : _descriptions.first;
      for (final field in _fields) {
        final key = field['key'].toString();
        _labels[key]?.text = field['label']?.toString() ?? '';
      }
    });

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(appText(context, "Settings restored to defaults. Save to apply them.", "Settings restored to defaults. Save to apply them."))),
      );
    }
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      final fields = _fields;
      for (final field in fields) {
        final key = field['key'].toString();
        final label = _labels[key]?.text.trim() ?? '';
        if (label.isNotEmpty) field['label'] = label;
      }
      _config['fields'] = fields;
      final pageNumberLabel = _pageNumberLabelController.text.trim();
      _config['pageNumberLabel'] = pageNumberLabel.isEmpty ? 'Page' : pageNumberLabel;
      if (widget.format == 'E-Stamp') {
        final enableVendorStampLabel =
            _enableVendorStampLabelController.text.trim();
        _config['enableVendorStampLabel'] = enableVendorStampLabel.isEmpty
            ? 'Enable Vendor Stamp'
            : enableVendorStampLabel;
        final qrVerificationText = _qrVerificationTextController.text.trim();
        _config['qrVerificationText'] = qrVerificationText.isEmpty
            ? 'Scan for online verification'
            : qrVerificationText;
        final stage1Order = (_config['stage1Order'] as List? ?? [])
            .map((key) => key.toString())
            .toList();
        if (stage1Order.isNotEmpty) _config['stage1Order'] = stage1Order;
        final stage2Order = (_config['stage2Order'] as List? ?? [])
            .map((key) => key.toString())
            .toList();
        if (stage2Order.isNotEmpty) _config['stage2Order'] = stage2Order;
        _config['pageNumberRequired'] ??= false;
        _config.remove('vendorStampEnabled');
        _config.remove('vendorStampVisible');
        final declarationType = _config['declarationType']?.toString();
        if (declarationType == 'accuracy') {
          _config['declarationAccuracyTextEnglish'] =
              _declarationEnglishController.text.trim();
          _config['declarationAccuracyTextUrdu'] =
              _declarationUrduController.text.trim();
        } else if (declarationType == 'transaction') {
          _config['declarationTransactionTextEnglish'] =
              _declarationEnglishController.text.trim();
          _config['declarationTransactionTextUrdu'] =
              _declarationUrduController.text.trim();
        } else {
          _config['declarationTextEnglish'] =
              _declarationEnglishController.text.trim();
          _config['declarationTextUrdu'] =
              _declarationUrduController.text.trim();
        }
      }
      for (final entry in _margins.entries) {
        final value = double.tryParse(entry.value.text.trim());
        if (value == null || value < 0 || value > 144) {
          throw FormatException(entry.key + ' must be between 0 and 144 points.');
        }
        _config[entry.key] = value;
      }
      final modeConfig = Map<String, Object?>.from(_config);
      for (final key in AgreementModeService.scannedPdfEffectKeys) {
        modeConfig.remove(key);
      }
      await _service.saveMode(widget.format, modeConfig);
      await _service.saveScannedPdfEffect(_config);
      if (widget.format == 'E-Stamp') {
        await _service.setEnableDescriptionOnForm(
          _enableDescriptionOnForm);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(appText(context, "Agreement format saved. Existing and future agreements will use this format.", "Agreement format saved. Existing and future agreements will use this format."))));
      Navigator.pop(context);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(appText(context, "Unable to save format: ", "Unable to save format: ") + error.toString())));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    for (final controller in _labels.values) { controller.dispose(); }
    for (final controller in _margins.values) { controller.dispose(); }
    _declarationEnglishController.dispose();
    _declarationUrduController.dispose();
    _enableVendorStampLabelController.dispose();
    _qrVerificationTextController.dispose();
    _pageNumberLabelController.dispose();
    super.dispose();
  }

  Widget _marginInput(String label, String key) => Expanded(
    child: SizedBox(
      height: 52,
      child: TextField(
        controller: _margins[key],
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textAlignVertical: TextAlignVertical.center,
        decoration: InputDecoration(
          labelText: label,
          suffixText: 'pt',
          border: const OutlineInputBorder(),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        ),
      ),
    ),
  );

  Widget _slider(String label, String key, double min, double max, double step) {
    final value = ((_config[key] as num?)?.toDouble() ?? min).clamp(min, max).toDouble();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [Expanded(child: Text(label)), Text(value.toStringAsFixed(1))]),
      Slider(value: value, min: min, max: max,
        divisions: ((max - min) / step).round(),
        onChanged: (next) => setState(() => _config[key] = next)),
    ]);
  }

  Future<void> _previewScannedPdfEffect() async {
    final scanConfig = <String, Object?>{
      for (final key in AgreementModeService.scannedPdfEffectKeys)
        key: _config[key] ??
            AgreementModeService.scannedPdfEffectDefaults[key],
    };
    try {
      // Open the sample immediately; settings are saved from the preview's
      // Save action, so storage I/O does not delay the first display.
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => AgreementScannedPreviewScreen(
            format: widget.format,
            scanConfig: Map<String, Object?>.from(scanConfig),
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to prepare scanned sample: $error')),
      );
    }
  }

  Widget _scanEffectSlider(String label, String key) {
    final value = ((_config[key] as num?)?.toDouble() ?? 0)
        .clamp(0.0, 100.0)
        .toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Expanded(child: Text(label)),
          Text('${value.round()}%'),
        ]),
        Slider(
          value: value,
          min: 0,
          max: 100,
          divisions: 20,
          onChanged: (next) {
            setState(() => _config[key] = next);
          },
        ),
      ],
    );
  }

  Widget _scannedPdfEffectSettings() {
    final enabled = _config['scannedPdfEffectEnabled'] == true;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(appText(context, "Scanned PDF Effect", "Scanned PDF Effect"),
                      style: TextStyle(fontWeight: FontWeight.w700)),
                    SizedBox(height: 2),
                    Text(appText(context, "Add a scan effect to shared PDFs.", "Add a scan effect to shared PDFs."),
                      style: TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: enabled,
                onChanged: (value) {
                  setState(() {
                    _config['scannedPdfEffectEnabled'] = value;
                  });
                },
              ),
            ]),
            if (enabled) ...[
              const Divider(height: 18),
              _scanEffectSlider('Scan Intensity', 'scannedPdfScanIntensity'),
              _scanEffectSlider('Paper Age', 'scannedPdfPaperAge'),
              _scanEffectSlider('Paper Damage', 'scannedPdfPaperDamage'),
              _scanEffectSlider('Scan Grain', 'scannedPdfGrain'),
              _scanEffectSlider('Edge Shadow', 'scannedPdfEdgeShadow'),
              OutlinedButton.icon(
                onPressed: _previewScannedPdfEffect,
                icon: const Icon(Icons.document_scanner_outlined),
                label: Text(appText(context, "Preview Sample", "Preview Sample")),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(40),
                ),
              ),

            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: SpaceAppBar(
      title: Text(appText(context, "Edit ", "Edit ") + widget.format + ' Format'),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context),
          child: Text(appText(context, "Cancel", "Cancel"))),
        TextButton(onPressed: _saving ? null : _resetAll,
          child: Text(appText(context, "Reset All", "Reset All"))),
        TextButton(onPressed: _saving ? null : _save,
          child: _saving ? const SizedBox(width: 18, height: 18,
            child: CircularProgressIndicator(strokeWidth: 2)) : Text(appText(context, "Save", "Save"))),
        const SizedBox(width: 8),
      ],
    ),
    body: FutureBuilder<void>(
      future: _loading,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return Center(child: Text(appText(context, 'Preparing format…', 'Preparing format…')));
        }
        if (snapshot.hasError) return Center(child: Text(appText(context, "Unable to load format: ", "Unable to load format: ") + snapshot.error.toString()));
        final fields = _fields;
        return ListView(
          padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 12, AppPagePadding.defaultHorizontal, 28),
          children: [
            const SizedBox(height: 8),
            SizedBox(
              height: 52,
              child: DropdownButtonFormField<String>(
                value: const ['A3', 'A4', 'A5', 'Legal', 'Letter', 'Custom Size'].contains(_config['pageSize']?.toString()) ? _config['pageSize']?.toString() : 'A4',
                isDense: true,
                decoration: InputDecoration(
                  labelText: appText(context, 'Page Size', 'Page Size'),
                  border: OutlineInputBorder(),
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                items: const ['A3', 'A4', 'A5', 'Legal', 'Letter', 'Custom Size'].map((value) =>
                  DropdownMenuItem(value: value, child: Text(value))).toList(),
                onChanged: (value) => setState(() => _config['pageSize'] = value ?? 'A4'),
              ),
            ),

            if (_config['pageSize'] == 'Custom Size') ...[
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: TextFormField(
                  initialValue: (_config['customPageWidthMm'] as num? ?? 210).toString(),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: appText(context, 'Custom Width (mm)', 'Custom Width (mm)'), border: OutlineInputBorder(), isDense: true),
                  onChanged: (value) => _config['customPageWidthMm'] = double.tryParse(value) ?? _config['customPageWidthMm'] ?? 210,
                )),
                const SizedBox(width: 8),
                Expanded(child: TextFormField(
                  initialValue: (_config['customPageHeightMm'] as num? ?? 297).toString(),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: appText(context, 'Custom Height (mm)', 'Custom Height (mm)'), border: OutlineInputBorder(), isDense: true),
                  onChanged: (value) => _config['customPageHeightMm'] = double.tryParse(value) ?? _config['customPageHeightMm'] ?? 297,
                )),
              ]),
            ],
            const SizedBox(height: 8),
            Row(children: [_marginInput('Left Margin', 'marginLeft'),
              const SizedBox(width: 8), _marginInput('Top Margin', 'marginTop')]),
            const SizedBox(height: 8),
            Row(children: [_marginInput('Right Margin', 'marginRight'),
              const SizedBox(width: 8), _marginInput('Bottom Margin', 'marginBottom')]),
            const SizedBox(height: 8),
            SizedBox(
              height: 50,
              child: DropdownButtonFormField<String>(
                value: _config['fontFamily']?.toString() ?? 'Helvetica',
                isDense: true,
                decoration: InputDecoration(
                  labelText: appText(context, 'Font Family', 'Font Family'),
                  border: OutlineInputBorder(),
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                items: [
                  DropdownMenuItem(value: 'Helvetica', child: Text(appText(context, "Helvetica", "Helvetica"))),
                  DropdownMenuItem(value: 'Arial', child: Text(appText(context, "Arial", "Arial"))),
                  DropdownMenuItem(value: 'Times', child: Text(appText(context, "Times Roman", "Times Roman"))),
                  DropdownMenuItem(value: 'Courier', child: Text(appText(context, "Courier", "Courier"))),
                ],
                onChanged: (value) => setState(() => _config['fontFamily'] = value ?? 'Helvetica'),
              ),
            ),
            const SizedBox(height: 10),
            _slider('Body Font Size', 'bodyFontSize', 8, 16, .5),
            _slider('Heading Font Size', 'headingFontSize', 10, 24, .5),
            _slider('Line Spacing', 'lineSpacing', 0, 10, .5),
            const SizedBox(height: 8),
            const SizedBox(height: 4),
            Row(children: [
              Expanded(child: Text(appText(context, "Document Fields & Controls", "Document Fields & Controls"), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
              TextButton.icon(onPressed: _addCustomField,
                icon: const Icon(Icons.add), label: Text(appText(context, "Add Field", "Add Field"))),
            ]),
            _stageSection('Stage 1', fields),
            _stageSection('Stage 2', fields),
            const SizedBox(height: 8),
            _scannedPdfEffectSettings(),
          ],
        );
      },
    ),
  );
}

class AgreementScannedPreviewScreen extends StatefulWidget {
  const AgreementScannedPreviewScreen({
    super.key,
    required this.format,
    required this.scanConfig,
  });

  final String format;
  final Map<String, Object?> scanConfig;

  @override
  State<AgreementScannedPreviewScreen> createState() =>
      _AgreementScannedPreviewScreenState();
}

class _AgreementScannedPreviewScreenState
    extends State<AgreementScannedPreviewScreen> {
  late final Future<Uint8List> _scannedPdfFuture;

  @override
  void initState() {
    super.initState();
    _scannedPdfFuture = _buildScannedSample();
  }

  Future<Uint8List> _buildScannedSample() async {
    final sample =
        await AgreementModeService.instance.sampleAgreement(widget.format);
    final config = Map<String, Object?>.from(sample['format_config'] as Map);
    final pageFormat = switch (config['pageSize']) {
      'Legal' => PdfPageFormat.legal,
      'Letter' => PdfPageFormat.letter,
      'A3' => PdfPageFormat.a3,
      'A5' => PdfPageFormat.a5,
      'Custom Size' => PdfPageFormat(
          ((config['customPageWidthMm'] as num?)?.toDouble() ?? 210) *
              PdfPageFormat.mm,
          ((config['customPageHeightMm'] as num?)?.toDouble() ?? 297) *
              PdfPageFormat.mm,
        ),
      _ => PdfPageFormat.a4,
    };
    return AgreementPdfService.instance.buildScanned(
      sample,
      pageFormat: pageFormat,
      scanConfig: widget.scanConfig,
      // A 1x raster is sufficient for an on-screen sample and processes
      // roughly one quarter as many pixels as the full-resolution PDF.
      renderScale: 1.0,
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: SpaceAppBar(
      title: Text(appText(context, "Scanned PDF Sample", "Scanned PDF Sample")),
      actions: const [],
    ),
    body: FutureBuilder<Uint8List>(
      future: _scannedPdfFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return Center(child: Text(appText(context, 'Preparing PDF preview…', 'Preparing PDF preview…')));
        }
        if (snapshot.hasError || !snapshot.hasData) {
          return Center(
            child: Text('Unable to prepare scanned sample: ${snapshot.error}'),
          );
        }
        final scannedBytes = snapshot.data!;
        return PdfPreview(
          key: ValueKey(Object.hashAll([
            widget.format,
            ...AgreementModeService.scannedPdfEffectKeys.map(
              (key) => widget.scanConfig[key],
            ),
          ])),
          build: (_) async => scannedBytes,
          canChangePageFormat: false,
          allowPrinting: false,
          allowSharing: false,
          canDebug: false,
          pdfFileName:
              '${widget.format.replaceAll(' ', '_')}_Scanned_Sample.pdf',
        );
      },
    ),
  );
}

class AgreementModePreviewScreen extends StatefulWidget {
  const AgreementModePreviewScreen({super.key, required this.format});
  final String format;

  @override
  State<AgreementModePreviewScreen> createState() =>
      _AgreementModePreviewScreenState();
}

class _AgreementModePreviewScreenState
    extends State<AgreementModePreviewScreen> {
  late final Future<Map<String, Object?>> _sample;

  @override
  void initState() {
    super.initState();
    _sample = AgreementModeService.instance.sampleAgreement(widget.format);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: SpaceAppBar(title: Text(widget.format + ' Preview')),
    body: FutureBuilder<Map<String, Object?>>(
      future: _sample,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return Center(child: Text(appText(context, 'Preparing preview…', 'Preparing preview…')));
        }
        if (snapshot.hasError) return Center(child: Text(appText(context, "Unable to prepare preview: ", "Unable to prepare preview: ") + snapshot.error.toString()));
        final sample = snapshot.data!;
        final config = Map<String, Object?>.from(sample['format_config'] as Map);
        final PdfPageFormat pageFormat = switch (config['pageSize']) {
          'Legal' => PdfPageFormat.legal,
          'Letter' => PdfPageFormat.letter,
          'A3' => PdfPageFormat.a3,
          'A5' => PdfPageFormat.a5,
          'Custom Size' => PdfPageFormat(
            ((config['customPageWidthMm'] as num?)?.toDouble() ?? 210) * PdfPageFormat.mm,
            ((config['customPageHeightMm'] as num?)?.toDouble() ?? 297) * PdfPageFormat.mm,
          ),
          _ => PdfPageFormat.a4,
        };
        return PdfPreview(
          build: (pageFormat) => AgreementPdfService.instance.build(
            sample,
            pageFormat: pageFormat,
          ),
          initialPageFormat: pageFormat,
          canChangePageFormat: false,
          allowPrinting: false,
          allowSharing: false,
          canDebug: false,
          pdfFileName: widget.format.replaceAll(' ', '_') + '_Preview.pdf',
        );
      },
    ),
  );
}
