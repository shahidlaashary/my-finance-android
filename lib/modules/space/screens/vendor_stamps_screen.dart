import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../services/vendor_stamp_service.dart';
import '../services/my_space_service.dart';

/// Stamp library opened from My Space > Work > Agreement Format Settings.
class VendorStampsScreen extends StatefulWidget {
  const VendorStampsScreen({super.key});
  @override
  State<VendorStampsScreen> createState() => _VendorStampsScreenState();
}

class _VendorStampsScreenState extends State<VendorStampsScreen> {
  Future<List<Map<String, Object?>>>? _vendorStamps;
  List<Map<String, Object?>> _vendors = [];
  bool _loadingVendors = true;
  final _vendorStampService = VendorStampService.instance;
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    _vendors = await MySpaceService.instance.getEStampVendorCities();
    _refreshVendorStamps();
    _loadingVendors = false;
    if (mounted) setState(() {});
  }
  void _refreshVendorStamps() => _vendorStamps = _vendorStampService.getVendorStamps();

  String _vendorLabel(Object? id) {
    for (final vendor in _vendors) {
      if (vendor['id'] == id) return '${vendor['vendor_name']} • ${vendor['city']}';
    }
    return 'Vendor unavailable';
  }

  Color _color(String value) {
    try { return Color(int.parse(value.replaceFirst('#', '0xFF'))); }
    catch (_) { return Colors.red.shade800; }
  }

  Future<void> _editVendorStamp([Map<String, Object?>? stamp]) async {
    final name = TextEditingController(text: stamp?['name']?.toString() ?? '');
    final storedText = stamp?['text_value']?.toString() ?? '';
    Map<String, dynamic> textDesign = {};
    try {
      final decoded = jsonDecode(storedText);
      if (decoded is Map) textDesign = Map<String, dynamic>.from(decoded);
    } catch (_) {}
    final text = TextEditingController(
      text: textDesign['center']?.toString() ?? storedText,
    );
    final topArc = TextEditingController(text: textDesign['topArc']?.toString() ?? '');
    final bottomArc = TextEditingController(text: textDesign['bottomArc']?.toString() ?? '');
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
          title: Text(stamp == null ? 'Add Vendor Stamp' : 'Edit Vendor Stamp'),
          content: SizedBox(width: 420, child: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'Stamp Name', border: OutlineInputBorder())),
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                value: vendorId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'E-Stamp Vendor', border: OutlineInputBorder()),
                items: _vendors.map((vendor) => DropdownMenuItem<int>(
                  value: vendor['id'] as int,
                  child: Text('${vendor['vendor_name']} • ${vendor['city']}', overflow: TextOverflow.ellipsis),
                )).toList(),
                onChanged: (value) => setDialogState(() => vendorId = value),
              ),
              if (vendorId != null) ...[
                const SizedBox(height: 6),
                Text(
                  '${stampCounts[vendorId] ?? 0} of ${VendorStampService.maxStampsPerVendor} stamps used for this vendor',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                if (stamp == null && (stampCounts[vendorId] ?? 0) >= VendorStampService.maxStampsPerVendor)
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text('This vendor has reached the 3-stamp limit.', style: TextStyle(color: Colors.red)),
                  ),
              ],
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(value: type, decoration: const InputDecoration(labelText: 'Stamp Type', border: OutlineInputBorder()),
                items: const ['Rubber Stamp','Digital Stamp'].map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(), onChanged:(v)=>setDialogState(()=>type=v??type)),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(value: shape, decoration: const InputDecoration(labelText: 'Shape', border: OutlineInputBorder()),
                items: const ['Round','Rectangle'].map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(), onChanged:(v)=>setDialogState(()=>shape=v??shape)),
              const SizedBox(height: 10),
              TextField(controller: topArc, onChanged: (_) => setDialogState(() {}), decoration: const InputDecoration(
                labelText: 'Top Circular Text', hintText: 'Company / Vendor Name',
                border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: bottomArc, onChanged: (_) => setDialogState(() {}), decoration: const InputDecoration(
                labelText: 'Bottom Circular Text', hintText: 'City / Registration / Pakistan',
                border: OutlineInputBorder())),
              const SizedBox(height: 10),
              TextField(controller: text, maxLines: 3, onChanged: (_) => setDialogState(() {}), decoration: const InputDecoration(
                labelText: 'Center Text (multiple lines)',
                hintText: 'Authorized\\nOfficial Stamp',
                border: OutlineInputBorder())),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(value: color, decoration: const InputDecoration(labelText: 'Ink Color', border: OutlineInputBorder()),
                items: const {'#B3261E':'Red','#174EA6':'Blue','#188038':'Green','#202124':'Black'}.entries.map((e)=>DropdownMenuItem(value:e.key,child:Text(e.value))).toList(), onChanged:(v)=>setDialogState(()=>color=v??color)),
              const SizedBox(height: 10),
              OutlinedButton.icon(onPressed: () async {
                final image = await picker.pickImage(source: ImageSource.gallery, imageQuality: 82, maxWidth: 1200);
                if (image == null) return;
                final bytes = await File(image.path).readAsBytes();
                setDialogState(()=>imageData=base64Encode(bytes));
              }, icon: const Icon(Icons.image_outlined), label: Text(imageData.isEmpty ? 'Upload Stamp Image' : 'Change Stamp Image')),
              if (imageData.isNotEmpty) Padding(padding: const EdgeInsets.only(top:8), child: Text('Stamp image attached', style: Theme.of(ctx).textTheme.bodySmall)),
              const SizedBox(height: 8),
              Text('Rotation: ${rotation.round()}°'),
              Slider(value: rotation, min: -45, max: 45, onChanged:(v)=>setDialogState(()=>rotation=v)),
              Text('Size: ${(sizeScale*100).round()}%'),
              Slider(value: sizeScale, min: .6, max: 1.6, onChanged:(v)=>setDialogState(()=>sizeScale=v)),
              Text('Opacity: ${(opacity*100).round()}%'),
              Slider(value: opacity, min: .2, max: 1, onChanged:(v)=>setDialogState(()=>opacity=v)),
              const SizedBox(height: 8),
              Center(child: Opacity(opacity:opacity, child: Transform.rotate(angle:rotation*3.14159/180, child: Container(
                width: (shape=='Round'?124:180)*sizeScale, height: (shape=='Round'?124:78)*sizeScale,
                decoration: BoxDecoration(color: Colors.transparent, shape: shape=='Round'?BoxShape.circle:BoxShape.rectangle,
                  border: Border.all(color:_color(color),width:3), borderRadius: shape=='Round'?null:BorderRadius.circular(8)),
                child: shape == 'Round'
                    ? _CircularStampPreview(
                        topText: topArc.text,
                        bottomText: bottomArc.text,
                        centerText: text.text.isEmpty ? 'STAMP' : text.text,
                        color: _color(color),
                      )
                    : Center(child: Text(
                        [topArc.text, text.text, bottomArc.text]
                            .where((value) => value.trim().isNotEmpty).join('\\n'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: _color(color), fontWeight: FontWeight.bold))),
              )))),
            ],
          ))),
          actions: [
            TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),
            FilledButton(
              onPressed: vendorId == null ||
                      (stamp == null && (stampCounts[vendorId] ?? 0) >= VendorStampService.maxStampsPerVendor)
                  ? null
                  : () => Navigator.pop(ctx, true),
              child: const Text('Save'),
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
            'center': text.text,
          }), 'image_data': imageData,
          'ink_color': color, 'rotation': rotation, 'opacity': opacity, 'size_scale': sizeScale,
        });
        if (mounted) setState(_refreshVendorStamps);
      } on FormatException catch (error) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
    } finally { name.dispose(); text.dispose(); topArc.dispose(); bottomArc.dispose(); }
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
    final topText = design['topArc']?.toString() ?? '';
    final bottomText = design['bottomArc']?.toString() ?? '';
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
            child: imageData.isNotEmpty
                ? Image.memory(base64Decode(imageData), fit: BoxFit.contain)
                : stamp['shape'] == 'Round'
                    ? _CircularStampPreview(
                        topText: topText,
                        bottomText: bottomText,
                        centerText: centerText.isEmpty ? 'STAMP' : centerText,
                        color: _color(stamp['ink_color']?.toString() ?? '#B3261E'),
                      )
                    : Center(child: Padding(padding: const EdgeInsets.all(8), child: Text(
                        [topText, centerText, bottomText].where((v) => v.trim().isNotEmpty).join('\\n'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: _color(stamp['ink_color']?.toString() ?? '#B3261E'), fontWeight: FontWeight.bold)))),
          ),
        ),
      ))),
      actions: [TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Close'))],
    ));
  }

  Future<void> _deleteVendorStamp(Map<String,Object?> stamp) async {
    final yes = await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('Delete Vendor Stamp?'), content:Text('Delete "${stamp['name']}" from Vendor Stamps?'),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Delete'))],
    ));
    if (yes==true) { await _vendorStampService.deleteVendorStamp(stamp['id'] as int); if(mounted)setState(_refreshVendorStamps); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Vendor Stamps'), actions:[IconButton(onPressed:()=>_editVendorStamp(),icon:const Icon(Icons.add))]),
    floatingActionButton: FloatingActionButton.extended(onPressed:()=>_editVendorStamp(),icon:const Icon(Icons.add),label:const Text('Add Vendor Stamp')),
    body: FutureBuilder<List<Map<String,Object?>>>(future:_vendorStamps,builder:(context,snapshot){
      if (_loadingVendors) return const Center(child:CircularProgressIndicator());
      if (_vendors.isEmpty) return const Center(child:Text('Add an E-Stamp vendor before creating vendor stamps.'));
      if(snapshot.connectionState!=ConnectionState.done)return const Center(child:CircularProgressIndicator());
      if(snapshot.hasError)return Center(child:Text('Unable to load stamps: ${snapshot.error}'));
      final rows=snapshot.data??[];
      if(rows.isEmpty)return const Center(child:Text('No stamps added yet.'));
      return ListView.separated(padding:const EdgeInsets.all(16),itemCount:rows.length,
        separatorBuilder:(_,__)=>const SizedBox(height:8),
        itemBuilder:(context,index){final row=rows[index];return Card(child:ListTile(
          leading:CircleAvatar(backgroundColor:_color(row['ink_color']?.toString()??'#B3261E').withValues(alpha:.12),
            child:Icon(Icons.verified_outlined,color:_color(row['ink_color']?.toString()??'#B3261E'))),
          title:Text(row['name']?.toString()??''), subtitle:Text('${row['stamp_type']} • ${row['shape']} • ${_vendorLabel(row['vendor_id'])}'),
          trailing:PopupMenuButton<String>(onSelected:(v){if(v=='view')_viewVendorStamp(row);if(v=='edit')_editVendorStamp(row);if(v=='delete')_deleteVendorStamp(row);},
            itemBuilder:(_)=>const [PopupMenuItem(value:'view',child:Text('View')),PopupMenuItem(value:'edit',child:Text('Edit')),PopupMenuItem(value:'delete',child:Text('Delete'))]),
        ));});
    }),
  );
}

class _CircularStampPreview extends StatelessWidget {
  const _CircularStampPreview({
    required this.topText,
    required this.bottomText,
    required this.centerText,
    required this.color,
  });

  final String topText;
  final String bottomText;
  final String centerText;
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
        child: Text(
          centerText,
          textAlign: TextAlign.center,
          maxLines: 4,
          overflow: TextOverflow.clip,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.bold,
            fontSize: 10,
          ),
        ),
      ),
    ),
  );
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
      double endAngle, double radius, {bool reverse = false}) {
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
    _drawArcText(canvas, size, bottomText, math.pi * .12, math.pi * .88,
        size.width * .39);
  }

  @override
  bool shouldRepaint(covariant _CircularStampPainter oldDelegate) =>
      oldDelegate.topText != topText ||
      oldDelegate.bottomText != bottomText ||
      oldDelegate.color != color;
}
