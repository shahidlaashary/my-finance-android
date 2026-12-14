import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:my_finance/modules/space/services/agreement_format_service.dart';
import 'package:my_finance/modules/space/services/agreement_pdf_service.dart';
import 'package:my_finance/modules/space/services/vendor_stamp_service.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import 'vendor_stamps_screen.dart';

class AgreementFormatsScreen extends StatelessWidget {
  const AgreementFormatsScreen({super.key});

  Future<void> _open(BuildContext context, String format, String action) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => action == 'edit'
          ? AgreementFormatEditorScreen(format: format)
          : AgreementFormatPreviewScreen(format: format),
    ));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Agreement Formats')),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: AgreementFormatService.formats.map((format) => Card(
        child: ListTile(
          contentPadding: const EdgeInsets.only(left: 16, right: 2),
          leading: CircleAvatar(child: Icon(format == 'E-Stamp'
              ? Icons.receipt_long_outlined : Icons.description_outlined)),
          title: Text(format),
          subtitle: const Text('Document layout and PDF appearance'),
          onTap: () => _open(context, format, 'preview'),
          trailing: PopupMenuButton<String>(
            position: PopupMenuPosition.under,
            padding: EdgeInsets.zero,
            tooltip: 'Format options',
            onSelected: (value) => _open(context, format, value),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: ListTile(
                dense: true, contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.edit_outlined), title: Text('Edit'))),
            ],
          ),
        ),
      )).toList(),
    ),
  );
}

class AgreementFormatEditorScreen extends StatefulWidget {
  const AgreementFormatEditorScreen({super.key, required this.format});
  final String format;

  @override
  State<AgreementFormatEditorScreen> createState() => _AgreementFormatEditorScreenState();
}

class _AgreementFormatEditorScreenState extends State<AgreementFormatEditorScreen> {
  final _service = AgreementFormatService.instance;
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
  List<Map<String, Object?>> _availableVendorStamps = [];
  List<Map<String, Object?>> _eStampVendors = [];
  int? _selectedVendorId;

  Map<String, Object?> get _vendorStampDefaults =>
      Map<String, Object?>.from(_config['defaultVendorStampByVendor'] as Map? ?? const {});
  final TextEditingController _declarationEnglishController =
      TextEditingController();
  final TextEditingController _declarationUrduController =
      TextEditingController();
  String _urduPreviewFontFamily = 'JameelNooriNastaleeq';
  static const _urduFontOptions = <String, String>{
    'jameel_noori_nastaleeq': 'Jameel Noori Nastaleeq',
    'nafees_naskh': 'Nafees Naskh',
    'kaneez': 'Kaneez',
  };
  static const _urduFontAssets = <String, String>{
    'nafees_naskh': 'assets/fonts/Nafees Regular.ttf',
    'kaneez': 'assets/fonts/Kaneez.ttf',
  };

  @override
  void initState() {
    super.initState();
    _loading = _load();
  }

  Future<void> _load() async {
    _config = await _service.getFormat(widget.format);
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
      _eStampVendors = await MySpaceService.instance.getEStampVendorCities();
      final savedDefaults = _vendorStampDefaults;
      _selectedVendorId = _eStampVendors
          .map((vendor) => vendor['id'] as int)
          .firstWhere((id) => savedDefaults.containsKey('$id'),
              orElse: () => _eStampVendors.isEmpty ? -1 : _eStampVendors.first['id'] as int);
      if (_selectedVendorId! <= 0) _selectedVendorId = null;
      _availableVendorStamps = _selectedVendorId == null
          ? []
          : await VendorStampService.instance.getVendorStamps(vendorId: _selectedVendorId);
      _config['visible'] ??=
          _config.remove('vendorStampVisible') ??
          _config.remove('vendorStampEnabled') ?? true;
      _config['vendorStampRequired'] ??= false;
      _config['defaultVendorStampByVendor'] ??= <String, Object?>{};
    }
    final declarationType = _config['declarationType']?.toString() ?? 'standard';
    _declarationEnglishController.text = declarationType == 'accuracy'
        ? (_config['declarationAccuracyTextEnglish']?.toString() ??
            AgreementFormatService.defaultAccuracyDeclarationEnglish)
        : declarationType == 'transaction'
            ? (_config['declarationTransactionTextEnglish']?.toString() ??
                AgreementFormatService.defaultTransactionDeclarationEnglish)
            : (_config['declarationTextEnglish']?.toString() ??
                AgreementFormatService.defaultDeclarationEnglish);
    _declarationUrduController.text = declarationType == 'accuracy'
        ? (_config['declarationAccuracyTextUrdu']?.toString() ??
            AgreementFormatService.defaultAccuracyDeclarationUrdu)
        : declarationType == 'transaction'
            ? (_config['declarationTransactionTextUrdu']?.toString() ??
                AgreementFormatService.defaultTransactionDeclarationUrdu)
            : (_config['declarationTextUrdu']?.toString() ??
                AgreementFormatService.defaultDeclarationUrdu);
    _config['declarationLanguage'] ??= 'English';
    _config['declarationUrduFont'] ??= 'jameel_noori_nastaleeq';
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
    final selected = _config['declarationUrduFont']?.toString() ??
        'jameel_noori_nastaleeq';
    if (selected == 'jameel_noori_nastaleeq') {
      _urduPreviewFontFamily = 'JameelNooriNastaleeq';
      return;
    }
    final asset = _urduFontAssets[selected];
    if (asset == null) {
      throw FormatException('Unsupported Urdu declaration font: $selected');
    }
    final family = switch (selected) {
      'nafees_naskh' => 'NafeesNaskh',
      'kaneez' => 'Kaneez',
      _ => throw FormatException('Unsupported Urdu declaration font: $selected'),
    };
    final fontData = await rootBundle.load(asset);
    final loader = FontLoader(family)..addFont(Future<ByteData>.value(fontData));
    await loader.load();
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
            title: const Text('Add Field'),
            content: SizedBox(
              width: 420,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(
                  controller: labelController,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Field Title',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: stage,
                  decoration: const InputDecoration(
                    labelText: 'Stage',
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
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  if (labelController.text.trim().isEmpty) return;
                  Navigator.pop(dialogContext, {
                    'label': labelController.text.trim(),
                    'stage': stage,
                  });
                },
                child: const Text('Add'),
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
        title: const Text('Delete Custom Field?'),
        content: Text(
          '“$label” will be permanently removed from this format and will no longer appear in the Agreement Form or PDFs. Saved values in existing agreements will be preserved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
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
          title: const Text('Add Description'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Description',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
              child: const Text('Add'),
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
          title: const Text('Edit Description'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Description',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
              child: const Text('Save'),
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
        title: const Text('Delete Description?'),
        content: Text('Deleting “$selected” will not affect existing agreements.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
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

  Widget _eStampSettingsSection() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: SizedBox(
              height: 52,
              child: DropdownButtonFormField<String>(
                value: _selectedDescription,
                isExpanded: true,
                isDense: true,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  border: OutlineInputBorder(),
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                selectedItemBuilder: (context) => [
                  ..._descriptions.map((value) => Align(
                    alignment: Alignment.centerLeft,
                    child: Text(value, overflow: TextOverflow.ellipsis),
                  )),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Add Another'),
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
                                  tooltip: 'More options',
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
                                    const PopupMenuItem<String>(
                                      value: 'edit',
                                      child: Row(children: [
                                        Icon(Icons.edit_outlined, size: 18),
                                        SizedBox(width: 8),
                                        Text('Edit'),
                                      ]),
                                    ),
                                    PopupMenuItem<String>(
                                      value: 'delete',
                                      child: Row(children: [
                                        Icon(Icons.delete_outline, size: 18,
                                          color: Theme.of(context).colorScheme.error),
                                        const SizedBox(width: 8),
                                        const Text('Delete'),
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
                  const DropdownMenuItem<String>(
                    value: '__add_another__',
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.add_circle_outline, size: 18),
                        SizedBox(width: 8),
                        Text('Add Another'),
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
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: ShapeDecoration(
                shape: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(4),
                  borderSide: BorderSide(
                    color: Theme.of(context).colorScheme.outline,
                  ),
                ),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Enable on Form',
                      textAlign: TextAlign.left,
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                  Transform.scale(
                    scale: 0.78,
                    child: Switch(
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      thumbIcon: MaterialStateProperty.resolveWith<Icon?>((states) =>
                        states.contains(MaterialState.selected)
                            ? const Icon(Icons.check, size: 14)
                            : null),
                      value: _enableDescriptionOnForm,
                      onChanged: (value) => setState(
                        () => _enableDescriptionOnForm = value,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

        ],
      ),
      const SizedBox(height: 16),
    ],
  );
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
        _config['declarationLanguage']?.toString() ?? 'English';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
            _barcodeQrControlsCard(),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 10, 2, 0),
              child: DropdownButtonFormField<String>(
                value: const {
                  'belowQrCode',
                  'belowDetails',
                  'belowDeclaration',
                  'afterAgreement',
                }.contains(_config['vendorStampPosition'])
                    ? _config['vendorStampPosition'] as String
                    : 'belowQrCode',
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Vendor Stamp Position',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: const [
                  DropdownMenuItem(value: 'belowQrCode', child: Text('Below QR Code')),
                  DropdownMenuItem(value: 'belowDetails', child: Text('Below E-Stamp Details')),
                  DropdownMenuItem(value: 'belowDeclaration', child: Text('Below Declaration')),
                  DropdownMenuItem(value: 'afterAgreement', child: Text('After Agreement Section')),
                ],
                onChanged: (value) => setState(
                  () => _config['vendorStampPosition'] = value ?? 'belowQrCode',
                ),
              ),
            ),
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('Declaration',
                          style: Theme.of(context).textTheme.bodyMedium),
                        const SizedBox(width: 6),
                        SizedBox(
                          height: 24,
                          child: FittedBox(
                            fit: BoxFit.contain,
                            child: Switch.adaptive(
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              value: _config['declarationEnabled'] != false,
                              onChanged: (value) => setState(
                                () => _config['declarationEnabled'] = value),
                            ),
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          tooltip: 'Reset declaration',
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(
                            minWidth: 32, minHeight: 32),
                          padding: EdgeInsets.zero,
                          onPressed: () => setState(() {
                            _config['declarationLanguage'] = 'English';
                            final accuracy =
                                _config['declarationType']?.toString() == 'accuracy';
                            final transaction =
                                _config['declarationType']?.toString() == 'transaction';
                            _declarationEnglishController.text = accuracy
                                ? AgreementFormatService.defaultAccuracyDeclarationEnglish
                                : transaction
                                    ? AgreementFormatService.defaultTransactionDeclarationEnglish
                                    : AgreementFormatService.defaultDeclarationEnglish;
                            _declarationUrduController.text = accuracy
                                ? AgreementFormatService.defaultAccuracyDeclarationUrdu
                                : transaction
                                    ? AgreementFormatService.defaultTransactionDeclarationUrdu
                                    : AgreementFormatService.defaultDeclarationUrdu;
                          }),
                          icon: const Icon(Icons.restart_alt, size: 20),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 4,
                          child: DropdownButtonFormField<String>(
                                value: const {
                                  'standard',
                                  'accuracy',
                                  'transaction',
                                }.contains(_config['declarationType']?.toString())
                                    ? _config['declarationType']?.toString()
                                    : 'standard',
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'Declaration',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                                items: const [
                                  DropdownMenuItem(value: 'standard',
                                    child: Text('Standard Declaration')),
                                  DropdownMenuItem(value: 'accuracy',
                                    child: Text('Information Accuracy Declaration')),
                                  DropdownMenuItem(value: 'transaction',
                                    child: Text('Transaction Validity & Verification Note')),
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
                                            AgreementFormatService.defaultAccuracyDeclarationEnglish)
                                        : transaction
                                            ? (_config['declarationTransactionTextEnglish']?.toString() ??
                                                AgreementFormatService.defaultTransactionDeclarationEnglish)
                                            : (_config['declarationTextEnglish']?.toString() ??
                                                AgreementFormatService.defaultDeclarationEnglish);
                                    _declarationUrduController.text = accuracy
                                        ? (_config['declarationAccuracyTextUrdu']?.toString() ??
                                            AgreementFormatService.defaultAccuracyDeclarationUrdu)
                                        : transaction
                                            ? (_config['declarationTransactionTextUrdu']?.toString() ??
                                                AgreementFormatService.defaultTransactionDeclarationUrdu)
                                            : (_config['declarationTextUrdu']?.toString() ??
                                                AgreementFormatService.defaultDeclarationUrdu);
                                  });
                                },
                              ),,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 1,
                          child: DropdownButtonFormField<String>(
                                value: declarationLanguage,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'Language',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                                items: const [
                                  DropdownMenuItem(value: 'English', child: Text('English')),
                                  DropdownMenuItem(value: 'Urdu', child: Text('Urdu')),
                                  DropdownMenuItem(value: 'Both', child: Text('Both')),
                                ],
                                onChanged: (value) => setState(() =>
                                  _config['declarationLanguage'] = value ?? 'English'),
                              ),,
                        ),
                      ],
                    ),
                              if (declarationLanguage == 'English' ||
                                  declarationLanguage == 'Both') ...[
                                const SizedBox(height: 12),
                                TextField(
                                  controller: _declarationEnglishController,
                                  minLines: 3,
                                  maxLines: 5,
                                  textAlignVertical: TextAlignVertical.top,
                                  decoration: const InputDecoration(
                                    labelText: 'English Declaration',
                                    alignLabelWithHint: true,
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ],
                              if (declarationLanguage == 'Urdu' ||
                                  declarationLanguage == 'Both') ...[
                                const SizedBox(height: 12),
                                DropdownButtonFormField<String>(
                                  value: _urduFontOptions.containsKey(
                                          _config['declarationUrduFont']?.toString())
                                      ? _config['declarationUrduFont']?.toString()
                                      : 'jameel_noori_nastaleeq',
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                    labelText: 'Urdu Declaration Font',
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
                                  decoration: const InputDecoration(
                                    labelText: 'Urdu Declaration',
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

  Widget _fieldCard(Map<String, Object?> field, int index, List<Map<String, Object?>> stageFields) {
    final key = field['key'].toString();
    final controller = _labels[key] ??=
        TextEditingController(text: field['label']?.toString() ?? '');
    final visible = field['visible'] == true;
    final isCustom = field['custom'] == true;
    return Card(
      key: ValueKey(key),
      margin: const EdgeInsets.only(bottom: 6),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(9, 5, 4, 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ReorderableDelayedDragStartListener(
              index: index,
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: SizedBox(
                  width: 20,
                  height: 26,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(4, (_) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 1),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _dragDot(),
                          const SizedBox(width: 3),
                          _dragDot(),
                        ],
                      ),
                    )),
                  ),
                ),
              ),
            ),
            Expanded(
              child: SizedBox(
                height: 40,
                child: TextField(
                  controller: controller,
                  expands: true,
                  minLines: null,
                  maxLines: null,
                  textAlignVertical: TextAlignVertical.center,
                  decoration: const InputDecoration(
                    hintText: 'Document label',
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(horizontal: 8),
                  ),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ),
            // Keep the control groups compact so the document-label field
            // gets more width while both groups stay aligned at the card's right.
            Transform.translate(
              offset: const Offset(2, 0),
              child: Container(
                width: 68,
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
                    child: const Text('On / Off', style: TextStyle(fontSize: 10)),
                  ),
                  SizedBox(
                    height: 24,
                    child: FittedBox(
                      fit: BoxFit.contain,
                      child: Switch.adaptive(
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        value: visible,
                        onChanged: (value) => _setFieldValue(key, 'visible', value),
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
                width: 72,
                height: 46,
                child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('Required', style: TextStyle(fontSize: 10)),
                  SizedBox(
                    height: 30,
                    child: Row(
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
                              value: field['required'] == true,
                              onChanged: visible
                                  ? (value) => _setFieldValue(key, 'required', value == true)
                                  : null,
                            ),
                          ),
                        ),
                        const SizedBox(width: 2),
                        SizedBox(
                          width: 24,
                          height: 28,
                          child: isCustom
                              ? IconButton(
                                  tooltip: 'Delete custom field',
                                  visualDensity: VisualDensity.compact,
                                  constraints: const BoxConstraints.tightFor(width: 24, height: 28),
                                  padding: EdgeInsets.zero,
                                  icon: const Icon(Icons.delete_outline, size: 20),
                                  color: Theme.of(context).colorScheme.error,
                                  onPressed: () => _deleteCustomField(
                                    key,
                                    controller.text.trim().isEmpty
                                        ? field['label']?.toString() ?? 'Custom field'
                                        : controller.text.trim(),
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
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



  Widget _enableVendorStampCard(int index) {
    return Card(
      key: const ValueKey('enable-vendor-stamp'),
      margin: const EdgeInsets.only(bottom: 6),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(9, 5, 4, 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ReorderableDelayedDragStartListener(
              index: index,
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: SizedBox(
                  width: 20,
                  height: 26,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(4, (_) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 1),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _dragDot(),
                          const SizedBox(width: 3),
                          _dragDot(),
                        ],
                      ),
                    )),
                  ),
                ),
              ),
            ),
            Expanded(
              child: SizedBox(
                height: 40,
                child: TextField(
                  controller: _enableVendorStampLabelController,
                  expands: true,
                  minLines: null,
                  maxLines: null,
                  textAlignVertical: TextAlignVertical.center,
                  decoration: const InputDecoration(
                    hintText: 'Enable Vendor Stamp',
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(horizontal: 8),
                  ),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ),
            Transform.translate(
              offset: const Offset(2, 0),
              child: Container(
                width: 68,
                height: 46,
                decoration: BoxDecoration(
                  border: Border(
                    right: BorderSide(
                      color: Theme.of(context).dividerColor,
                    ),
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Transform.translate(
                      offset: const Offset(0, -2),
                      child: const Text(
                        'On / Off',
                        style: TextStyle(fontSize: 10),
                      ),
                    ),
                    SizedBox(
                      height: 24,
                      child: FittedBox(
                        fit: BoxFit.contain,
                        child: Switch.adaptive(
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          value: _config['visible'] == true,
                          onChanged: (value) => setState(() {
                            _config['visible'] = value;
                          }),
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
                width: 72,
                height: 46,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text(
                      'Required',
                      style: TextStyle(fontSize: 10),
                    ),
                    SizedBox(
                      height: 30,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 28,
                            height: 28,
                            child: FittedBox(
                              fit: BoxFit.contain,
                              child: Checkbox(
                                visualDensity: VisualDensity.compact,
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                                value: _config['vendorStampRequired'] == true,
                                onChanged: _config['visible'] == true
                                    ? (value) => setState(() =>
                                        _config['vendorStampRequired'] =
                                            value == true)
                                    : null,
                              ),
                            ),
                          ),
                          const SizedBox(width: 2),
                          const SizedBox(width: 24, height: 28),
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

  Widget _qrVerificationTextCard(int index) {
    final enabled = _config['qrVerificationTextEnabled'] != false;
    final required = _config['qrVerificationTextRequired'] == true;
    return Card(
      key: const ValueKey('qr-verification-text'),
      margin: const EdgeInsets.only(bottom: 6),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(9, 5, 4, 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ReorderableDelayedDragStartListener(
              index: index,
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: SizedBox(
                  width: 20,
                  height: 26,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(4, (_) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 1),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _dragDot(),
                          const SizedBox(width: 3),
                          _dragDot(),
                        ],
                      ),
                    )),
                  ),
                ),
              ),
            ),
            Expanded(
              child: SizedBox(
                height: 40,
                child: TextField(
                  controller: _qrVerificationTextController,
                  expands: true,
                  minLines: null,
                  maxLines: null,
                  textAlignVertical: TextAlignVertical.center,
                  decoration: const InputDecoration(
                    hintText: 'Scan for online verification',
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(horizontal: 8),
                  ),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ),
            Transform.translate(
              offset: const Offset(2, 0),
              child: Container(
                width: 68,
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
                      child: const Text('On / Off', style: TextStyle(fontSize: 10)),
                    ),
                    SizedBox(
                      height: 24,
                      child: FittedBox(
                        fit: BoxFit.contain,
                        child: Switch.adaptive(
                          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          value: enabled,
                          onChanged: (value) => setState(() {
                            _config['qrVerificationTextEnabled'] = value;
                          }),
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
                width: 72,
                height: 46,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text('Required', style: TextStyle(fontSize: 10)),
                    SizedBox(
                      height: 30,
                      child: Row(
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
                                onChanged: (value) => setState(() {
                                  _config['qrVerificationTextRequired'] = value == true;
                                }),
                              ),
                            ),
                          ),
                          const SizedBox(width: 2),
                          const SizedBox(width: 24, height: 28),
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
    final offset = _qrOffsetForCurrentPageSize;
    final maxOffset = _maxQrOffsetForCurrentPageSize();

    Widget toggle(String label, bool value, ValueChanged<bool> onChanged) =>
        Expanded(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(label,
                  style: Theme.of(context).textTheme.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(width: 2),
              SizedBox(
                height: 24,
                child: FittedBox(
                  fit: BoxFit.contain,
                  child: Switch.adaptive(
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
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
        padding: const EdgeInsets.fromLTRB(9, 5, 5, 5),
        child: Row(
          children: [
            toggle('Barcode', barcodeEnabled, (value) =>
                setState(() => _config['barcodeEnabled'] = value)),
            const SizedBox(width: 4),
            toggle('QR Code', qrEnabled, (value) =>
                setState(() => _config['qrCodeEnabled'] = value)),
            const SizedBox(width: 4),
            Text('QR Position', style: Theme.of(context).textTheme.labelSmall),
            IconButton(
              tooltip: 'Move QR Code left',
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints.tightFor(width: 28, height: 30),
              padding: EdgeInsets.zero,
              iconSize: 18,
              onPressed: qrEnabled && offset < maxOffset
                  ? () => _setQrOffsetForCurrentPageSize(offset + 2.0)
                  : null,
              icon: const Icon(Icons.arrow_left),
            ),
            IconButton(
              tooltip: 'Move QR Code right',
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints.tightFor(width: 28, height: 30),
              padding: EdgeInsets.zero,
              iconSize: 18,
              onPressed: qrEnabled && offset > 0
                  ? () => _setQrOffsetForCurrentPageSize(offset - 2.0)
                  : null,
              icon: const Icon(Icons.arrow_right),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pageNumberCard(int index) {
    final visible = _config['pageNumbersEnabled'] != false;
    final required = _config['pageNumberRequired'] == true;
    return Card(
      key: const ValueKey('__page_number__'),
      margin: const EdgeInsets.only(bottom: 6),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(9, 5, 4, 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ReorderableDelayedDragStartListener(
              index: index,
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: SizedBox(
                  width: 20,
                  height: 26,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(4, (_) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 1),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _dragDot(),
                          const SizedBox(width: 3),
                          _dragDot(),
                        ],
                      ),
                    )),
                  ),
                ),
              ),
            ),
            Expanded(
              child: SizedBox(
                height: 40,
                child: TextField(
                  controller: _pageNumberLabelController,
                  expands: true,
                  minLines: null,
                  maxLines: null,
                  textAlignVertical: TextAlignVertical.center,
                  decoration: const InputDecoration(
                    hintText: 'Document label',
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(horizontal: 8),
                  ),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ),
            Transform.translate(
              offset: const Offset(2, 0),
              child: Container(
                width: 68,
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
                      child: const Text('On / Off', style: TextStyle(fontSize: 10)),
                    ),
                    SizedBox(
                      height: 24,
                      child: FittedBox(
                        fit: BoxFit.contain,
                        child: Switch.adaptive(
                          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          value: visible,
                          onChanged: (value) => setState(() =>
                            _config['pageNumbersEnabled'] = value),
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
                width: 72,
                height: 46,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text('Required', style: TextStyle(fontSize: 10)),
                    SizedBox(
                      height: 30,
                      child: Center(
                        child: SizedBox(
                          width: 28,
                          height: 28,
                          child: FittedBox(
                            fit: BoxFit.contain,
                            child: Checkbox(
                              visualDensity: VisualDensity.compact,
                              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              value: required,
                              onChanged: visible
                                  ? (value) => setState(() =>
                                      _config['pageNumberRequired'] = value == true)
                                  : null,
                            ),
                          ),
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

  Widget _stageSection(String stage, List<Map<String, Object?>> allFields) {
    final stageFields = allFields.where((field) =>
      field['stage']?.toString() == stage && field['enabled'] != false).toList();
    final includeVendorStampCard =
        widget.format == 'E-Stamp' && stage == 'Stage 1';
    final includePageNumberCard = stage == 'Stage 2';
    if (includePageNumberCard) {
      final pageNumberCard = <String, Object?>{
        'key': '__page_number__',
        'stage': 'Stage 2',
        'systemCard': true,
      };
      final savedOrder = (_config['stage2Order'] as List? ?? [])
          .map((key) => key.toString()).toList();
      stageFields.add(pageNumberCard);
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
    }
    if (includeVendorStampCard) {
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
      final savedOrder = (_config['stage1Order'] as List? ?? [])
          .map((key) => key.toString()).toList();
      if (savedOrder.isEmpty) {
        final vendorIndex = stageFields.indexWhere(
            (field) => field['key']?.toString() == 'vendor');
        stageFields.insert(
            vendorIndex < 0 ? stageFields.length : vendorIndex + 1,
            stampCard);
        stageFields.add(qrTextCard);
      } else {
        stageFields.add(stampCard);
        stageFields.add(barcodeQrCard);
        stageFields.add(qrTextCard);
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
    }
    if (stageFields.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 6),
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
            if (field['key'] == '__enable_vendor_stamp__') {
              return _enableVendorStampCard(index);
            }
            if (field['key'] == '__qr_verification_text__') {
              return _qrVerificationTextCard(index);
            }
            if (field['key'] == '__page_number__') {
              return _pageNumberCard(index);
            }
            return _fieldCard(field, index, stageFields);
          },
        ),
      ],
    );
  }

  Future<void> _resetAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Reset All Settings?'),
        content: Text(
          'All ${widget.format} format settings will be restored to their defaults. This will not affect the other format or existing agreements.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Reset All'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final defaults = _service.defaults(widget.format);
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
          AgreementFormatService.defaultDeclarationEnglish;
      _declarationUrduController.text =
          AgreementFormatService.defaultDeclarationUrdu;
      _urduPreviewFontFamily = 'JameelNooriNastaleeq';
      _config['defaultVendorStampByVendor'] = <String, Object?>{};
      _config['declarationTransactionTextEnglish'] =
          AgreementFormatService.defaultTransactionDeclarationEnglish;
      _config['declarationTransactionTextUrdu'] =
          AgreementFormatService.defaultTransactionDeclarationUrdu;
      _enableDescriptionOnForm = true;
      _selectedVendorId = null;
      _availableVendorStamps = [];
      _selectedDescription =
          _descriptions.isEmpty ? null : _descriptions.first;
      for (final field in _fields) {
        final key = field['key'].toString();
        _labels[key]?.text = field['label']?.toString() ?? '';
      }
    });

    if (widget.format == 'E-Stamp' && _eStampVendors.isNotEmpty) {
      final vendorId = _eStampVendors.first['id'] as int;
      final stamps = await VendorStampService.instance
          .getVendorStamps(vendorId: vendorId);
      if (!mounted) return;
      setState(() {
        _selectedVendorId = vendorId;
        _availableVendorStamps = stamps;
      });
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Settings restored to defaults. Save to apply them.')),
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
        final selectedUrduFont = _config['declarationUrduFont']?.toString() ??
            'jameel_noori_nastaleeq';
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
      await _service.saveFormat(widget.format, _config);
      if (widget.format == 'E-Stamp') {
        await _service.setEnableDescriptionOnForm(
          _enableDescriptionOnForm);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Agreement format saved. Existing and future agreements will use this format.')));
      Navigator.pop(context);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to save format: ' + error.toString())));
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

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text('Edit ' + widget.format + ' Format'),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel')),
        TextButton(onPressed: _saving ? null : _resetAll,
          child: const Text('Reset All')),
        TextButton(onPressed: _saving ? null : _save,
          child: _saving ? const SizedBox(width: 18, height: 18,
            child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Save')),
        const SizedBox(width: 8),
      ],
    ),
    body: FutureBuilder<void>(
      future: _loading,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) return Center(child: Text('Unable to load format: ' + snapshot.error.toString()));
        final fields = _fields;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            if (widget.format == 'E-Stamp') Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  DropdownButtonFormField<int>(
                    value: _eStampVendors.any((vendor) => vendor['id'] == _selectedVendorId)
                        ? _selectedVendorId : null,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Vendor', border: OutlineInputBorder(), isDense: true),
                    items: _eStampVendors.map((vendor) => DropdownMenuItem<int>(
                      value: vendor['id'] as int,
                      child: Text('${vendor['vendor_name']} • ${vendor['city']}', overflow: TextOverflow.ellipsis),
                    )).toList(),
                    onChanged: (id) async {
                      if (id == null) return;
                      final stamps = await VendorStampService.instance.getVendorStamps(vendorId: id);
                      if (!mounted) return;
                      setState(() { _selectedVendorId = id; _availableVendorStamps = stamps; });
                    },
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<int?>(
                    value: _availableVendorStamps.any((stamp) => stamp['id'] == _vendorStampDefaults['$_selectedVendorId'])
                        ? _vendorStampDefaults['$_selectedVendorId'] as int
                        : null,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Default Stamp', border: OutlineInputBorder(), isDense: true),
                    hint: const Text('No default stamp'),
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('No default stamp')),
                      ..._availableVendorStamps.map((stamp) => DropdownMenuItem<int?>(
                        value: stamp['id'] as int,
                        child: Text(stamp['name']?.toString() ?? 'Stamp', overflow: TextOverflow.ellipsis),
                      )),
                    ],
                    onChanged: (value) => setState(() {
                      final defaults = _vendorStampDefaults;
                      if (_selectedVendorId != null) {
                        if (value == null) defaults.remove('$_selectedVendorId');
                        else defaults['$_selectedVendorId'] = value;
                      }
                      _config['defaultVendorStampByVendor'] = defaults;
                    }),
                  ),
                  const SizedBox(height: 4),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () async {
                      await Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => const VendorStampsScreen(),
                      ));
                      final stamps = _selectedVendorId == null
                          ? <Map<String, Object?>>[]
                          : await VendorStampService.instance.getVendorStamps(vendorId: _selectedVendorId);
                      if (mounted) setState(() => _availableVendorStamps = stamps);
                    },
                    icon: const Icon(Icons.verified_outlined),
                    label: const Text('Manage Vendor Stamps'),
                  ),
                ]),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 52,
              child: DropdownButtonFormField<String>(
                value: const ['A3', 'A4', 'A5', 'Legal', 'Letter', 'Custom Size'].contains(_config['pageSize']?.toString()) ? _config['pageSize']?.toString() : 'A4',
                isDense: true,
                decoration: const InputDecoration(
                  labelText: 'Page Size',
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
                  decoration: const InputDecoration(labelText: 'Custom Width (mm)', border: OutlineInputBorder(), isDense: true),
                  onChanged: (value) => _config['customPageWidthMm'] = double.tryParse(value) ?? _config['customPageWidthMm'] ?? 210,
                )),
                const SizedBox(width: 8),
                Expanded(child: TextFormField(
                  initialValue: (_config['customPageHeightMm'] as num? ?? 297).toString(),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Custom Height (mm)', border: OutlineInputBorder(), isDense: true),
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
            if (widget.format == 'E-Stamp') _eStampSettingsSection(),
            SizedBox(
              height: 50,
              child: DropdownButtonFormField<String>(
                value: _config['fontFamily']?.toString() ?? 'Helvetica',
                isDense: true,
                decoration: const InputDecoration(
                  labelText: 'Font Family',
                  border: OutlineInputBorder(),
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                items: const [
                  DropdownMenuItem(value: 'Helvetica', child: Text('Helvetica')),
                  DropdownMenuItem(value: 'Arial', child: Text('Arial')),
                  DropdownMenuItem(value: 'Times', child: Text('Times Roman')),
                  DropdownMenuItem(value: 'Courier', child: Text('Courier')),
                ],
                onChanged: (value) => setState(() => _config['fontFamily'] = value ?? 'Helvetica'),
              ),
            ),
            const SizedBox(height: 10),
            _slider('Body Font Size', 'bodyFontSize', 8, 16, .5),
            _slider('Heading Font Size', 'headingFontSize', 10, 24, .5),
            _slider('Line Spacing', 'lineSpacing', 0, 10, .5),
            if (widget.format == 'E-Stamp') ...[
              const SizedBox(height: 8),
              _eStampPdfDisplaySettings(),
            ],
            const SizedBox(height: 20),
            Row(children: [
              Expanded(child: Text('Document Fields', style: Theme.of(context).textTheme.titleMedium)),
              TextButton.icon(onPressed: _addCustomField,
                icon: const Icon(Icons.add), label: const Text('Add Field')),
            ]),
            const SizedBox(height: 4),
            _stageSection('Stage 1', fields),
            _stageSection('Stage 2', fields),
          ],
        );
      },
    ),
  );
}

class AgreementFormatPreviewScreen extends StatelessWidget {
  const AgreementFormatPreviewScreen({super.key, required this.format});
  final String format;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(format + ' Preview')),
    body: FutureBuilder<Map<String, Object?>>(
      future: AgreementFormatService.instance.sampleAgreement(format),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) return Center(child: Text('Unable to prepare preview: ' + snapshot.error.toString()));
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
          pdfFileName: format.replaceAll(' ', '_') + '_Preview.pdf',
        );
      },
    ),
  );
}