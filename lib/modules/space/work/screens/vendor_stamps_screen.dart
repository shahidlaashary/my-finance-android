import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';
import 'package:image_picker/image_picker.dart';
import 'package:my_finance/modules/space/work/services/vendor_stamp_service.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:my_finance/modules/space/work/services/agreement_mode_service.dart';

/// Stamp library opened from Workspace > Work > Agreement Mode Settings.
class VendorStampsScreen extends StatefulWidget {
  const VendorStampsScreen({super.key});
  @override
  State<VendorStampsScreen> createState() => _VendorStampsScreenState();
}

class _VendorStampsScreenState extends State<VendorStampsScreen> {
  Future<List<Map<String, Object?>>>? _vendorStamps;
  List<Map<String, Object?>> _vendors = [];
  bool _loadingVendors = true;
  int? _selectedVendorId;
  int? _selectedDefaultStampId;
  Map<String, Object?> _modeConfig = {};
  final _vendorStampService = VendorStampService.instance;
  bool _refreshingInBackground = false;

  @override
  void initState() {
    super.initState();
    AppRefreshController.revision.addListener(_onAppDataChanged);
    _load();
  }

  void _onAppDataChanged() {
    if (!mounted || _refreshingInBackground) return;
    _refreshingInBackground = true;
    Future.wait([
      MySpaceService.instance.getEStampVendorCities(),
      _vendorStampService.getVendorStamps(),
    ]).then((results) {
      if (!mounted) return;
      final vendors = results[0] as List<Map<String, Object?>>;
      final stamps = results[1] as List<Map<String, Object?>>;
      final selectedStillExists =
          vendors.any((vendor) => vendor['id'] == _selectedVendorId);
      setState(() {
        _vendors = vendors;
        if (!selectedStillExists) {
          _selectedVendorId = vendors.isEmpty ? null : vendors.first['id'] as int;
          final defaults = Map<String, Object?>.from(
            _modeConfig['defaultVendorStampByVendor'] as Map? ?? const {},
          );
          _selectedDefaultStampId =
              (defaults['$_selectedVendorId'] as num?)?.toInt();
        }
        _vendorStamps = Future.value(stamps);
      });
    }).catchError((_) {
      // Keep the currently visible vendor and stamp data if a silent refresh fails.
    }).whenComplete(() {
      _refreshingInBackground = false;
    });
  }

  @override
  void dispose() {
    AppRefreshController.revision.removeListener(_onAppDataChanged);
    super.dispose();
  }

  Future<void> _load() async {
    _vendors = await MySpaceService.instance.getEStampVendorCities();
    _modeConfig = await AgreementModeService.instance.getMode('E-Stamp');
    final defaults = Map<String, Object?>.from(
      _modeConfig['defaultVendorStampByVendor'] as Map? ?? const {},
    );
    _selectedVendorId = _vendors
        .map((vendor) => vendor['id'] as int)
        .firstWhere(
          (id) => defaults.containsKey('$id'),
          orElse: () => _vendors.isEmpty ? -1 : _vendors.first['id'] as int,
        );
    if (_selectedVendorId! <= 0) _selectedVendorId = null;
    _selectedDefaultStampId =
        (defaults['$_selectedVendorId'] as num?)?.toInt();
    _refreshVendorStamps();
    _loadingVendors = false;
    if (mounted) setState(() {});
  }

  void _refreshVendorStamps() =>
      _vendorStamps = _vendorStampService.getVendorStamps();

  Future<void> _selectVendor(int? id) async {
    if (id == null) return;
    final defaults = Map<String, Object?>.from(
      _modeConfig['defaultVendorStampByVendor'] as Map? ?? const {},
    );
    setState(() {
      _selectedVendorId = id;
      _selectedDefaultStampId = (defaults['$id'] as num?)?.toInt();
    });
  }

  Future<void> _saveDefaultStamp(int? stampId) async {
    final defaults = Map<String, Object?>.from(
      _modeConfig['defaultVendorStampByVendor'] as Map? ?? const {},
    );
    if (_selectedVendorId == null) return;
    if (stampId == null) {
      defaults.remove('$_selectedVendorId');
    } else {
      defaults['$_selectedVendorId'] = stampId;
    }
    final updated = <String, Object?>{
      ..._modeConfig,
      'defaultVendorStampByVendor': defaults,
    };
    await AgreementModeService.instance.saveMode('E-Stamp', updated);
    if (!mounted) return;
    setState(() {
      _modeConfig = updated;
      _selectedDefaultStampId = stampId;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(appText(context, 'Default stamp saved.', 'ڈیفالٹ اسٹیمپ محفوظ ہو گیا۔'))),
    );
  }

  Future<void> _saveStampOffset(String key, double value) async {
    final updated = <String, Object?>{
      ..._modeConfig,
      key: value,
    };
    await AgreementModeService.instance.saveMode('E-Stamp', updated);
    if (!mounted) return;
    setState(() => _modeConfig = updated);
  }

  Widget _stampSettings(List<Map<String, Object?>> stamps) {
    final vendorStamps = stamps.where(
      (stamp) => stamp['vendor_id'] == _selectedVendorId,
    ).toList();
    final defaultExists = vendorStamps.any(
      (stamp) => stamp['id'] == _selectedDefaultStampId,
    );
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            DropdownButtonFormField<int>(
              value: _vendors.any((vendor) => vendor['id'] == _selectedVendorId)
                  ? _selectedVendorId
                  : null,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: appText(context, "Vendor", "Vendor"),
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: _vendors.map((vendor) => DropdownMenuItem<int>(
                value: vendor['id'] as int,
                child: Text('${vendor['vendor_name']} • ${vendor['city']}',
                  overflow: TextOverflow.ellipsis,
                ),
              )).toList(),
              onChanged: _selectVendor,
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<int?>(
              value: defaultExists ? _selectedDefaultStampId : null,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: appText(context, "Default Stamp", "Default Stamp"),
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                DropdownMenuItem<int?>(
                  value: null,
                  child: Text(appText(context, 'No default stamp', 'کوئی ڈیفالٹ اسٹیمپ نہیں')),
                ),
                ...vendorStamps.map((stamp) => DropdownMenuItem<int?>(
                  value: stamp['id'] as int,
                  child: Text(
                    stamp['name']?.toString() ?? 'Stamp',
                    overflow: TextOverflow.ellipsis,
                  ),
                )),
              ],
              onChanged: _selectedVendorId == null ? null : _saveDefaultStamp,
            ),
            const SizedBox(height: 8),
            _compactStampSlider(
              context,
              'Left / Right',
              '${((_modeConfig['vendorStampHorizontalOffset'] as num?)?.toDouble() ?? 0).round()} pt',
              ((_modeConfig['vendorStampHorizontalOffset'] as num?)?.toDouble() ?? 0).clamp(-40.0, 40.0),
              -40,
              40,
              (value) => setState(() {
                _modeConfig = {..._modeConfig, 'vendorStampHorizontalOffset': value};
              }),
              onChangeEnd: (value) => _saveStampOffset('vendorStampHorizontalOffset', value),
            ),
            _compactStampSlider(
              context,
              'Up / Down',
              '${((_modeConfig['vendorStampVerticalOffset'] as num?)?.toDouble() ?? 0).round()} pt',
              ((_modeConfig['vendorStampVerticalOffset'] as num?)?.toDouble() ?? 0).clamp(-40.0, 40.0),
              -40,
              40,
              (value) => setState(() {
                _modeConfig = {..._modeConfig, 'vendorStampVerticalOffset': value};
              }),
              onChangeEnd: (value) => _saveStampOffset('vendorStampVerticalOffset', value),
            ),
          ],
        ),
      ),
    );
  }

  String _vendorLabel(Object? id) {
    for (final vendor in _vendors) {
      if (vendor['id'] == id) return '${vendor['vendor_name']} • ${vendor['city']}';
    }
    return 'Vendor unavailable';
  }

  Color _color(String value) {
    try { return Color(int.parse(value.replaceFirst('#', '0xFF'))); }
    catch (_) { return Theme.of(context).colorScheme.error; }
  }

  Future<void> _editVendorStamp([Map<String, Object?>? stamp]) async {
    final name = TextEditingController(text: stamp?['name']?.toString() ?? '');
    final storedText = stamp?['text_value']?.toString() ?? '';
    Map<String, dynamic> textDesign = {};
    try {
      final decoded = jsonDecode(storedText);
      if (decoded is Map) textDesign = Map<String, dynamic>.from(decoded);
    } catch (_) {}
    final legacyCenter = textDesign['center']?.toString() ?? storedText;
    final textBlocks = <Map<String, dynamic>>[];
    final savedBlocks = textDesign['textBlocks'];
    if (savedBlocks is List && savedBlocks.isNotEmpty) {
      for (final item in savedBlocks.whereType<Map>()) {
        textBlocks.add({
          'controller': TextEditingController(text: item['text']?.toString() ?? ''),
          'fontSize': (item['fontSize'] as num?)?.toDouble() ?? 10.0,
          'bold': item['bold'] != false,
          'italic': item['italic'] == true,
          'fontFamily': item['fontFamily']?.toString() ?? 'Sans Serif',
          'align': item['align']?.toString() ?? 'Center',
        });
      }
    } else {
      textBlocks.add({
        'controller': TextEditingController(text: legacyCenter),
        'fontSize': 10.0, 'bold': true, 'italic': false,
        'fontFamily': 'Sans Serif', 'align': 'Center',
      });
    }
    final topArc = TextEditingController(text: textDesign['topArc']?.toString() ?? '');
    final bottomArc = TextEditingController(text: textDesign['bottomArc']?.toString() ?? '');
    String blocksText() => textBlocks.map((b) => (b['controller'] as TextEditingController).text)
        .where((v) => v.trim().isNotEmpty).join('\n');
    var type = stamp?['stamp_type']?.toString() ?? 'Rubber Stamp';
    var shape = stamp?['shape']?.toString() ?? 'Round';
    var color = stamp?['ink_color']?.toString() ?? '#B3261E';
    var rotation = (stamp?['rotation'] as num?)?.toDouble() ?? 0;
    var opacity = (stamp?['opacity'] as num?)?.toDouble() ?? 1;
    var sizeScale = (stamp?['size_scale'] as num?)?.toDouble() ?? 1;
    var imageData = stamp?['image_data']?.toString() ?? '';
    var vendorId = (stamp?['vendor_id'] as num?)?.toInt();
    if (!_vendors.any((vendor) => vendor['id'] == vendorId)) vendorId = null;
    final picker = ImagePicker();
    final stampCounts = <int, int>{};
    for (final vendor in _vendors) {
      final id = (vendor['id'] as num).toInt();
      stampCounts[id] = await _vendorStampService.getVendorStampCount(id);
    }
    try {
      final saved = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(builder: (ctx, setDialogState) => AlertDialog(
          insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          titlePadding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          contentPadding: const EdgeInsets.fromLTRB(14, 2, 14, 6),
          actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
          title: Text(stamp == null ? 'Add Vendor Stamp' : 'Edit Vendor Stamp'),
          content: SizedBox(width: 420, child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * .84),
            child: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: name,
                decoration: InputDecoration(
                  labelText: appText(context, "Stamp Name", "Stamp Name"), border: OutlineInputBorder(), isDense: true,
                  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
              ),
              const SizedBox(height: 7),
              DropdownButtonFormField<int>(
                value: vendorId,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: appText(context, "E-Stamp Vendor", "E-Stamp Vendor"), border: OutlineInputBorder(), isDense: true,
                  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
                items: _vendors.map((vendor) => DropdownMenuItem<int>(
                  value: vendor['id'] as int,
                  child: Text('${vendor['vendor_name']} • ${vendor['city']}', overflow: TextOverflow.ellipsis),
                )).toList(),
                onChanged: (value) => setDialogState(() => vendorId = value),
              ),
              if (vendorId != null) ...[
                const SizedBox(height: 6),
                Text('${stampCounts[vendorId] ?? 0} of ${VendorStampService.maxStampsPerVendor} stamps used for this vendor',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                if (stamp == null && (stampCounts[vendorId] ?? 0) >= VendorStampService.maxStampsPerVendor)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(appText(context, "This vendor has reached the 5-stamp limit.", "This vendor has reached the 5-stamp limit."), style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                  ),
              ],
              const SizedBox(height: 7),
              Row(
                children: [
                  Expanded(child: DropdownButtonFormField<String>(
                    value: type, isExpanded: true,
                    decoration: InputDecoration(
                      labelText: appText(context, "Stamp Type", "Stamp Type"), border: OutlineInputBorder(), isDense: true,
                      contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                    ),
                    items: const ['Rubber Stamp','Digital Stamp'].map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),
                    onChanged:(v)=>setDialogState(()=>type=v??type),
                  )),
                  const SizedBox(width: 8),
                  Expanded(child: DropdownButtonFormField<String>(
                    value: shape, isExpanded: true,
                    decoration: InputDecoration(
                      labelText: appText(context, "Shape", "Shape"), border: OutlineInputBorder(), isDense: true,
                      contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                    ),
                    items: const ['Round','Rectangle'].map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),
                    onChanged:(v)=>setDialogState(()=>shape=v??shape),
                  )),
                ],
              ),
              const SizedBox(height: 7),
              Row(
                children: [
                  Expanded(child: TextField(
                    controller: topArc, onChanged: (_) => setDialogState(() {}),
                    decoration: InputDecoration(
                      labelText: appText(context, "Top Circular Text", "Top Circular Text"), hintText: appText(context, "Company / Vendor", "Company / Vendor"),
                      border: OutlineInputBorder(), isDense: true,
                      contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                    ),
                  )),
                  const SizedBox(width: 8),
                  Expanded(child: TextField(
                    controller: bottomArc, onChanged: (_) => setDialogState(() {}),
                    decoration: InputDecoration(
                      labelText: appText(context, "Bottom Circular Text", "Bottom Circular Text"), hintText: appText(context, "City / Registration", "City / Registration"),
                      border: OutlineInputBorder(), isDense: true,
                      contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                    ),
                  )),
                ],
              ),
              const SizedBox(height: 5),
              Row(children: [
                Expanded(child: Text(appText(context, "Text Areas", "Text Areas"), style: TextStyle(fontWeight: FontWeight.w600))),
                TextButton.icon(
                  onPressed: () => setDialogState(() => textBlocks.add({
                    'controller': TextEditingController(),
                    'fontSize': 10.0, 'bold': true, 'italic': false,
                    'fontFamily': 'Sans Serif', 'align': 'Center',
                  })),
                  icon: const Icon(Icons.add, size: 18), label: Text(appText(context, 'Add Text', 'متن شامل کریں')),
                ),
              ]),
              ...List.generate(textBlocks.length, (index) {
                final block = textBlocks[index];
                final controller = block['controller'] as TextEditingController;
                return Card(
                  margin: const EdgeInsets.only(bottom: 7),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Column(children: [
                      Row(children: [
                        Expanded(child: Text('Text ${index + 1}', style: Theme.of(ctx).textTheme.labelLarge)),
                        if (textBlocks.length > 1)
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                            onPressed: () => setDialogState(() {
                              controller.dispose();
                              textBlocks.removeAt(index);
                            }),
                            icon: const Icon(Icons.delete_outline, size: 18),
                          ),
                      ]),
                      TextField(
                        controller: controller, minLines: 1, maxLines: 2,
                        onChanged: (_) => setDialogState(() {}),
                        decoration: InputDecoration(
                          hintText: appText(context, "Enter stamp text", "Enter stamp text"),
                          isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        DropdownButton<double>(
                          value: (block['fontSize'] as num).toDouble(),
                          isDense: true, underline: const SizedBox(),
                          items: [8.0, 9.0, 10.0, 11.0, 12.0, 14.0, 16.0]
                            .map((v) => DropdownMenuItem(value: v, child: Text('${v.toInt()} px'))).toList(),
                          onChanged: (v) => setDialogState(() => block['fontSize'] = v ?? 10.0),
                        ),
                        FilterChip(
                          label: Text('B'), selected: block['bold'] == true,
                          visualDensity: VisualDensity.compact,
                          onSelected: (v) => setDialogState(() => block['bold'] = v),
                        ),
                        FilterChip(
                          label: Text('I', style: TextStyle(fontStyle: FontStyle.italic)),
                          selected: block['italic'] == true, visualDensity: VisualDensity.compact,
                          onSelected: (v) => setDialogState(() => block['italic'] = v),
                        ),
                        DropdownButton<String>(
                          value: (block['fontFamily'] as String?) ?? 'Sans Serif',
                          isDense: true, underline: const SizedBox(),
                          items: const ['Sans Serif', 'Serif', 'Typewriter', 'Elegant Serif', 'Classic Serif', 'Book Serif', 'Slab Serif', 'Signature', 'Bold Display', 'Narrow Sans', 'Rounded Sans', 'Technical Mono']
                            .map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
                          onChanged: (v) => setDialogState(() => block['fontFamily'] = v ?? 'Sans Serif'),
                        ),
                        DropdownButton<String>(
                          value: block['align'] as String,
                          isDense: true, underline: const SizedBox(),
                          items: const ['Left','Center','Right'].map((v) =>
                            DropdownMenuItem(value: v, child: Text(v))).toList(),
                          onChanged: (v) => setDialogState(() => block['align'] = v ?? 'Center'),
                        ),
                      ]),
                    ]),
                  ),
                );
              }),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(child: DropdownButtonFormField<String>(
                    value: color, isExpanded: true,
                    decoration: InputDecoration(
                      labelText: appText(context, "Ink Color", "Ink Color"), border: OutlineInputBorder(), isDense: true,
                      contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                    ),
                    items: const {'#B3261E':'Red','#174EA6':'Blue','#188038':'Green','#202124':'Black'}
                      .entries.map((e)=>DropdownMenuItem(value:e.key,child:Text(e.value))).toList(),
                    onChanged:(v)=>setDialogState(()=>color=v??color),
                  )),
                  const SizedBox(width: 8),
                  Expanded(child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 42), padding: const EdgeInsets.symmetric(horizontal: 8),
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () async {
                      final image = await picker.pickImage(source: ImageSource.gallery, imageQuality: 82, maxWidth: 1200);
                      if (image == null) return;
                      final bytes = await File(image.path).readAsBytes();
                      setDialogState(()=>imageData=base64Encode(bytes));
                    },
                    icon: const Icon(Icons.image_outlined, size: 18),
                    label: Text(imageData.isEmpty ? 'Upload Image' : 'Change Image', overflow: TextOverflow.ellipsis),
                  )),
                ],
              ),
              if (imageData.isNotEmpty)
                Padding(padding: const EdgeInsets.only(top:3), child: Text(appText(context, "Stamp image attached", "Stamp image attached"), style: Theme.of(ctx).textTheme.bodySmall)),
              const SizedBox(height: 3),
              _compactStampSlider(ctx, 'Rotation', '${rotation.round()}°', rotation, -45, 45,
                (v) => setDialogState(()=>rotation=v)),
              _compactStampSlider(ctx, 'Size', '${(sizeScale*100).round()}%', sizeScale, .6, 1.6,
                (v) => setDialogState(()=>sizeScale=v)),
              _compactStampSlider(ctx, 'Opacity', '${(opacity*100).round()}%', opacity, .2, 1,
                (v) => setDialogState(()=>opacity=v)),
              const SizedBox(height: 4),
              Center(child: Opacity(opacity:opacity, child: Transform.rotate(angle:rotation*3.14159/180, child: Container(
                width: (shape=='Round'?96:140)*sizeScale, height: (shape=='Round'?96:62)*sizeScale,
                decoration: BoxDecoration(color: Colors.transparent, shape: shape=='Round'?BoxShape.circle:BoxShape.rectangle,
                  border: Border.all(color:_color(color),width:3), borderRadius: shape=='Round'?null:BorderRadius.circular(8)),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (imageData.isNotEmpty)
                      Image.memory(base64Decode(imageData), fit: BoxFit.contain),
                    if (shape == 'Round')
                      _CircularStampPreview(
                        topText: topArc.text,
                        bottomText: bottomArc.text,
                        centerText: blocksText().isEmpty ? 'STAMP' : blocksText(),
                        textBlocks: textBlocks.map((block) => {
                          'text': (block['controller'] as TextEditingController).text,
                          'fontSize': block['fontSize'], 'bold': block['bold'],
                          'italic': block['italic'], 'fontFamily': block['fontFamily'],
                          'align': block['align'],
                        }).toList(),
                        color: _color(color),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (topArc.text.isNotEmpty) Text(topArc.text, textAlign: TextAlign.center,
                              style: TextStyle(color: _color(color), fontSize: 8, fontWeight: FontWeight.bold)),
                            _StampTextContent(
                              blocks: textBlocks.map((block) => {
                                'text': (block['controller'] as TextEditingController).text,
                                'fontSize': block['fontSize'], 'bold': block['bold'],
                                'italic': block['italic'], 'fontFamily': block['fontFamily'],
                                'align': block['align'],
                              }).toList(),
                              fallback: blocksText(),
                              color: _color(color),
                            ),
                            if (bottomArc.text.isNotEmpty) Text(bottomArc.text, textAlign: TextAlign.center,
                              style: TextStyle(color: _color(color), fontSize: 8, fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                  ],
                ),
              )))),
            ],
          )))),
          actions: [
            TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(appText(context, 'Cancel', 'منسوخ کریں'))),
            FilledButton(
              onPressed: vendorId == null ||
                      (stamp == null && (stampCounts[vendorId] ?? 0) >= VendorStampService.maxStampsPerVendor)
                  ? null
                  : () => Navigator.pop(ctx, true),
              child: Text(appText(context, 'Save', 'محفوظ کریں')),
            ),
          ],
        )),
      );
      if (saved != true || !mounted) return;
      try {
        await _vendorStampService.saveVendorStamp({
          if (stamp?['id'] != null) 'id': stamp!['id'],
          'name': name.text, 'vendor_id': vendorId, 'stamp_type': type, 'shape': shape,
          'text_value': jsonEncode({
            'version': 1,
            'topArc': topArc.text.trim(),
            'bottomArc': bottomArc.text.trim(),
            'center': blocksText(),
            'textBlocks': textBlocks.map((block) => {
              'text': (block['controller'] as TextEditingController).text,
              'fontSize': block['fontSize'], 'bold': block['bold'],
              'italic': block['italic'], 'fontFamily': block['fontFamily'],
              'align': block['align'],
            }).toList(),
          }), 'image_data': imageData,
          'ink_color': color, 'rotation': rotation, 'opacity': opacity, 'size_scale': sizeScale,
        });
        if (mounted) setState(_refreshVendorStamps);
      } on FormatException catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
    } finally { name.dispose(); for (final block in textBlocks) { (block['controller'] as TextEditingController).dispose(); } topArc.dispose(); bottomArc.dispose(); }
  }

  Widget _compactStampSlider(
    BuildContext context,
    String label,
    String valueText,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged, {
    ValueChanged<double>? onChangeEnd,
  }) {
    return SizedBox(
      height: 30,
      child: Row(
        children: [
          SizedBox(
            width: 76,
            child: Text('$label: $valueText', style: Theme.of(context).textTheme.bodySmall),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 2,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 11),
              ),
              child: Slider(
                value: value, min: min, max: max, onChanged: onChanged, onChangeEnd: onChangeEnd,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _viewVendorStamp(Map<String, Object?> stamp) async {
    final imageData = stamp['image_data']?.toString() ?? '';
    final rawText = stamp['text_value']?.toString() ?? '';
    Map<String, dynamic> design = {};
    try {
      final decoded = jsonDecode(rawText);
      if (decoded is Map) design = Map<String, dynamic>.from(decoded);
    } catch (_) {}
    final centerText = design['center']?.toString() ?? rawText;
    final textBlocks = (design['textBlocks'] is List)
        ? (design['textBlocks'] as List).whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item)).toList()
        : <Map<String, dynamic>>[];
    final topText = design['topArc']?.toString() ?? '';
    final bottomText = design['bottomArc']?.toString() ?? '';
    final ink = _color(stamp['ink_color']?.toString() ?? '#B3261E');
    await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: Text(stamp['name']?.toString() ?? 'Stamp'),
      content: SizedBox(width: 320, child: Center(child: Opacity(
        opacity: ((stamp['opacity'] as num?)?.toDouble() ?? 1).clamp(.1, 1).toDouble(),
        child: Transform.rotate(
          angle: ((stamp['rotation'] as num?)?.toDouble() ?? 0) * 3.14159 / 180,
          child: Container(
            width: (stamp['shape'] == 'Round' ? 150 : 220) * ((stamp['size_scale'] as num?)?.toDouble() ?? 1),
            height: (stamp['shape'] == 'Round' ? 150 : 90) * ((stamp['size_scale'] as num?)?.toDouble() ?? 1),
            decoration: BoxDecoration(
              shape: stamp['shape'] == 'Round' ? BoxShape.circle : BoxShape.rectangle,
              border: Border.all(color: _color(stamp['ink_color']?.toString() ?? '#B3261E'), width: 3),
              borderRadius: stamp['shape'] == 'Round' ? null : BorderRadius.circular(8),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (imageData.isNotEmpty)
                  Image.memory(base64Decode(imageData), fit: BoxFit.contain),
                if (stamp['shape'] == 'Round')
                  _CircularStampPreview(
                    topText: topText,
                    bottomText: bottomText,
                    centerText: centerText.isEmpty ? 'STAMP' : centerText,
                    textBlocks: textBlocks,
                    color: ink,
                  )
                else
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (topText.isNotEmpty) Text(topText, textAlign: TextAlign.center,
                          style: TextStyle(color: ink, fontWeight: FontWeight.bold, fontSize: 8)),
                        _StampTextContent(blocks: textBlocks, fallback: centerText, color: ink),
                        if (bottomText.isNotEmpty) Text(bottomText, textAlign: TextAlign.center,
                          style: TextStyle(color: ink, fontWeight: FontWeight.bold, fontSize: 8)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ))),
      actions: [TextButton(onPressed:()=>Navigator.pop(ctx),child:Text(appText(context, 'Close', 'بند کریں')))],
    ));
  }

  Future<void> _deleteVendorStamp(Map<String,Object?> stamp) async {
    final yes = await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:Text(appText(context, 'Delete Vendor Stamp?', 'وینڈر اسٹیمپ حذف کریں؟')), content:Text('Delete "${stamp['name']}" from Vendor Stamps?'),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(appText(context, 'Cancel', 'منسوخ کریں'))),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(appText(context, 'Delete', 'حذف کریں')))],
    ));
    if (yes==true) { await _vendorStampService.deleteVendorStamp(stamp['id'] as int); if(mounted)setState(_refreshVendorStamps); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: SpaceAppBar(title: Text(appText(context, 'Manage Stamps', 'اسٹیمپس کا انتظام')), actions:[IconButton(tooltip: appText(context, "Add Stamp", "Add Stamp"), onPressed:()=>_editVendorStamp(),icon:const Icon(Icons.add))]),
    body: _loadingVendors
        ? Center(child: CircularProgressIndicator())
        : _vendors.isEmpty
            ? Center(child: Text(appText(context, 'Add an E-Stamp vendor before creating vendor stamps.', 'وینڈر اسٹیمپس بنانے سے پہلے ای اسٹیمپ وینڈر شامل کریں۔')))
            : FutureBuilder<List<Map<String,Object?>>>(
                future: _vendorStamps,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(child: Text('Unable to load stamps: ${snapshot.error}'));
                  }
                  final rows = snapshot.data ?? [];
                  final vendorRows = rows.where(
                    (row) => row['vendor_id'] == _selectedVendorId,
                  ).toList();
                  return Column(
                    children: [
                      Padding(padding: const EdgeInsets.symmetric(horizontal: AppPagePadding.defaultHorizontal), child: _stampSettings(rows)),
                      Expanded(
                        child: vendorRows.isEmpty
                            ? Center(child: Text(appText(context, 'No stamps added for this vendor yet.', 'اس وینڈر کے لیے ابھی کوئی اسٹیمپ شامل نہیں کیا گیا۔')))
                            : ListView.separated(
                                padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 4, AppPagePadding.defaultHorizontal, 16),
                                itemCount: vendorRows.length,
                                separatorBuilder: (_, __) => const SizedBox(height: 8),
                                itemBuilder: (context, index) {
                                  final row = vendorRows[index];
                                  final stampColor = _color(row['ink_color']?.toString() ?? '#B3261E');
                                  return Card(
                                    margin: EdgeInsets.zero,
                                    clipBehavior: Clip.antiAlias,
                                    child: InkWell(
                                      onTap: () => _viewVendorStamp(row),
                                      child: Padding(
                                        padding: const EdgeInsets.fromLTRB(14, 13, 10, 13),
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 42,
                                              height: 42,
                                              decoration: BoxDecoration(
                                                color: stampColor.withValues(alpha: .12),
                                                borderRadius: BorderRadius.circular(12),
                                              ),
                                              child: Icon(Icons.verified_outlined, color: stampColor),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    row['name']?.toString() ?? '',
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: const TextStyle(fontWeight: FontWeight.w600),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text('${row['stamp_type']} • ${row['shape']}',
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ],
                                              ),
                                            ),
                                            SizedBox(
                                              width: 36,
                                              height: 36,
                                              child: PopupMenuButton<String>(
                                                padding: EdgeInsets.zero,
                                                tooltip: appText(context, "More options", "More options"),
                                                onSelected: (value) {
                                                  if (value == 'edit') _editVendorStamp(row);
                                                  if (value == 'delete') _deleteVendorStamp(row);
                                                },
                                                itemBuilder: (_) => [
                                                  PopupMenuItem(value: 'edit', child: Text(appText(context, 'Edit', 'ترمیم کریں'))),
                                                  PopupMenuItem(value: 'delete', child: Text(appText(context, 'Delete', 'حذف کریں'))),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  );
                },
              ),
  );
}

class _CircularStampPreview extends StatelessWidget {
  const _CircularStampPreview({
    required this.topText,
    required this.bottomText,
    required this.centerText,
    this.textBlocks = const [],
    required this.color,
  });

  final String topText;
  final String bottomText;
  final String centerText;
  final List<Map<String, dynamic>> textBlocks;
  final Color color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _CircularStampPainter(
      topText: topText,
      bottomText: bottomText,
      color: color,
    ),
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: _StampTextContent(
          blocks: textBlocks,
          fallback: centerText,
          color: color,
        ),
      ),
    ),
  );
}


class _StampTextContent extends StatelessWidget {
  const _StampTextContent({
    required this.blocks,
    required this.fallback,
    required this.color,
  });

  final List<Map<String, dynamic>> blocks;
  final String fallback;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final visible = blocks.where((block) =>
      (block['text']?.toString() ?? '').trim().isNotEmpty).toList();
    if (visible.isEmpty) {
      return Text(fallback, textAlign: TextAlign.center, maxLines: 4,
        overflow: TextOverflow.clip,
        style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 10));
    }
    return Column(mainAxisSize: MainAxisSize.min, children: visible.map((block) {
      final align = block['align'] == 'Left' ? TextAlign.left
          : block['align'] == 'Right' ? TextAlign.right : TextAlign.center;
      return SizedBox(width: double.infinity, child: Text(
        block['text']?.toString() ?? '',
        textAlign: align,
        maxLines: 3,
        overflow: TextOverflow.clip,
        style: TextStyle(
          color: color,
          fontSize: (block['fontSize'] as num?)?.toDouble() ?? 10,
          fontWeight: block['bold'] == true ? FontWeight.bold : FontWeight.normal,
          fontStyle: block['italic'] == true || block['fontFamily'] == 'Elegant Serif' ? FontStyle.italic : FontStyle.normal,
          fontFamily: const {
            'Serif': 'serif',
            'Elegant Serif': 'serif',
            'Classic Serif': 'serif',
            'Book Serif': 'serif',
            'Slab Serif': 'serif',
            'Typewriter': 'monospace',
            'Technical Mono': 'monospace',
            'Signature': 'cursive',
            'Bold Display': 'sans-serif',
            'Narrow Sans': 'sans-serif-condensed',
            'Rounded Sans': 'sans-serif',
          }[block['fontFamily']?.toString()] ?? 'sans-serif',
        ),
      ));
    }).toList());
  }
}

class _CircularStampPainter extends CustomPainter {
  const _CircularStampPainter({
    required this.topText,
    required this.bottomText,
    required this.color,
  });

  final String topText;
  final String bottomText;
  final Color color;

  void _drawArcText(Canvas canvas, Size size, String value, double startAngle,
      double endAngle, double radius) {
    final chars = value.runes.map(String.fromCharCode).toList();
    if (chars.isEmpty) return;
    final step = (endAngle - startAngle) / (chars.length > 1 ? chars.length - 1 : 1);
    for (var i = 0; i < chars.length; i++) {
      final angle = startAngle + step * i;
      final painter = TextPainter(
        text: TextSpan(text: chars[i], style: TextStyle(
          color: color, fontSize: 8, fontWeight: FontWeight.bold)),
        textDirection: TextDirection.ltr,
      )..layout();
      canvas.save();
      canvas.translate(size.width / 2 + radius * math.cos(angle),
          size.height / 2 + radius * math.sin(angle));
      canvas.rotate(angle + (startAngle > endAngle ? -math.pi / 2 : math.pi / 2));
      painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
      canvas.restore();
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    _drawArcText(canvas, size, topText, math.pi * 1.12, math.pi * 1.88,
        size.width * .39);
    _drawArcText(canvas, size, bottomText, math.pi * .88, math.pi * .12,
        size.width * .39);
  }

  @override
  bool shouldRepaint(covariant _CircularStampPainter oldDelegate) =>
      oldDelegate.topText != topText ||
      oldDelegate.bottomText != bottomText ||
      oldDelegate.color != color;
}
