import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import 'package:my_finance/modules/space/widgets/space_app_bar.dart';

class WorkspaceWorkControlsScreen extends StatefulWidget {
  const WorkspaceWorkControlsScreen({super.key});
  @override
  State<WorkspaceWorkControlsScreen> createState() => _WorkspaceWorkControlsScreenState();
}

class _WorkspaceWorkControlsScreenState extends State<WorkspaceWorkControlsScreen> {
  List<Map<String, Object?>> _vendors = [];
  final Map<int, TextEditingController> _serialControllers = {};
  final Map<int, TextEditingController> _prefixControllers = {};
  final Map<int, TextEditingController> _idPrefixControllers = {};
  final Set<int> _savingIds = {};
  bool _loading = true;
  bool _barcodeEnabled = true;
  bool _qrEnabled = true;

  @override
  void initState() { super.initState(); _load(); }

  @override
  void dispose() {
    for (final controller in _serialControllers.values) { controller.dispose(); }
    for (final controller in _prefixControllers.values) { controller.dispose(); }
    for (final controller in _idPrefixControllers.values) { controller.dispose(); }
    super.dispose();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    _barcodeEnabled = prefs.getBool('workspace_work_barcode_enabled') ?? true;
    _qrEnabled = prefs.getBool('workspace_work_qr_enabled') ?? true;
    final rows = await MySpaceService.instance.getEStampVendorCities();
    if (!mounted) return;
    for (final row in rows) {
      final id = row['id'] as int;
      final value = row['next_serial']?.toString() ?? '1';
      final prefix = row['barcode_prefix']?.toString() ?? '${row['province_code']}-${row['city_code']}';
      final prefixController = _prefixControllers.putIfAbsent(id, () => TextEditingController(text: prefix));
      if (!_savingIds.contains(id)) prefixController.text = prefix;
      final idPrefix = row['id_prefix']?.toString() ?? '';
      final idPrefixController = _idPrefixControllers.putIfAbsent(id, () => TextEditingController(text: idPrefix));
      if (!_savingIds.contains(id)) idPrefixController.text = idPrefix;
      final controller = _serialControllers.putIfAbsent(id, () => TextEditingController(text: value));
      if (!_savingIds.contains(id)) controller.text = value;
    }
    setState(() { _vendors = rows; _loading = false; });
  }

  Future<void> _saveDisplayControls({bool? barcode, bool? qr}) async {
    final prefs = await SharedPreferences.getInstance();
    if (barcode != null) await prefs.setBool('workspace_work_barcode_enabled', barcode);
    if (qr != null) await prefs.setBool('workspace_work_qr_enabled', qr);
    if (!mounted) return;
    setState(() {
      if (barcode != null) _barcodeEnabled = barcode;
      if (qr != null) _qrEnabled = qr;
    });
  }

  Future<void> _saveSerial(Map<String, Object?> vendor) async {
    final id = vendor['id'] as int;
    final value = int.tryParse(_serialControllers[id]?.text.trim() ?? '');
    final prefix = _prefixControllers[id]?.text.trim() ?? '';
    final idPrefix = _idPrefixControllers[id]?.text.trim() ?? '';
    if (value == null || value < 1 || (idPrefix.isNotEmpty && !RegExp(r'^[A-Fa-f0-9]{4}(r'^[A-Za-z0-9]+(?:-[A-Za-z0-9]+)*
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Check the next serial, barcode prefix and optional 4-character hexadecimal Agreement ID prefix.')));
      return;
    }
    setState(() => _savingIds.add(id));
    try {
      await MySpaceService.instance.setEStampVendorBarcodePrefix(id: id, prefix: prefix);
      await MySpaceService.instance.setEStampVendorIdPrefix(id: id, prefix: idPrefix);
      await MySpaceService.instance.setEStampVendorNextSerial(id: id, nextSerial: value);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Vendor serial updated.')));
      await _load();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not update vendor serial: $error')));
    } finally {
      if (mounted) setState(() => _savingIds.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const SpaceAppBar(title: Text('Work Controls')),
    body: _loading ? const Center(child: CircularProgressIndicator()) : ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Vendor Identifier Controls', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 5),
              Text(
                'Set separate Agreement ID and barcode prefixes plus each vendor next serial. Duplicate barcode values are skipped automatically. Changes apply only to future E-Stamps; issued identifiers remain unchanged.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Column(children: [
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Barcode Generation'),
                subtitle: const Text('Show the existing E-Stamp barcode in future previews and PDFs.'),
                value: _barcodeEnabled,
                onChanged: (value) => _saveDisplayControls(barcode: value),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('QR Code Generation'),
                subtitle: const Text('Show the existing E-Stamp QR code in future previews and PDFs.'),
                value: _qrEnabled,
                onChanged: (value) => _saveDisplayControls(qr: value),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 10),
        for (final vendor in _vendors) ...[
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(vendor['vendor_name']?.toString() ?? '', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 3),
                Text('${vendor['city']}, ${vendor['province']} • ${vendor['province_code']}-${vendor['city_code']}', style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 10),
                TextField(
                  controller: _idPrefixControllers[vendor['id'] as int],
                  textCapitalization: TextCapitalization.characters,
                  maxLength: 4,
                  decoration: const InputDecoration(labelText: 'Agreement ID Prefix', helperText: 'Optional 4-character hexadecimal prefix; blank keeps the existing random ID format.', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 9),
                TextField(
                  controller: _prefixControllers[vendor['id'] as int],
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'Barcode Prefix', helperText: 'Future barcode values use PREFIX-SERIAL.', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 9),
                Row(children: [
                  Expanded(child: TextField(
                    controller: _serialControllers[vendor['id'] as int],
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Next Vendor Serial', border: OutlineInputBorder(), isDense: true),
                  )),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'Save next serial',
                    onPressed: _savingIds.contains(vendor['id']) ? null : () => _saveSerial(vendor),
                    icon: _savingIds.contains(vendor['id'])
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.save_outlined),
                  ),
                ]),
              ]),
            ),
          ),
          const SizedBox(height: 9),
        ],
      ],
    ),
  );
}
).hasMatch(prefix) || prefix.length > 24) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a valid positive next serial.')));
      return;
    }
    setState(() => _savingIds.add(id));
    try {
      await MySpaceService.instance.setEStampVendorNextSerial(id: id, nextSerial: value);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Vendor serial updated.')));
      await _load();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not update vendor serial: $error')));
    } finally {
      if (mounted) setState(() => _savingIds.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const SpaceAppBar(title: Text('Work Controls')),
    body: _loading ? const Center(child: CircularProgressIndicator()) : ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Vendor Serial Numbers', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 5),
              Text(
                'Set the next serial separately for each vendor. Changes apply only to future E-Stamp barcodes; issued identifiers remain unchanged.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 10),
        for (final vendor in _vendors) ...[
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(vendor['vendor_name']?.toString() ?? '', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 3),
                Text('${vendor['city']}, ${vendor['province']} • ${vendor['province_code']}-${vendor['city_code']}', style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: TextField(
                    controller: _serialControllers[vendor['id'] as int],
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Next Vendor Serial', border: OutlineInputBorder(), isDense: true),
                  )),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'Save next serial',
                    onPressed: _savingIds.contains(vendor['id']) ? null : () => _saveSerial(vendor),
                    icon: _savingIds.contains(vendor['id'])
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.save_outlined),
                  ),
                ]),
              ]),
            ),
          ),
          const SizedBox(height: 9),
        ],
      ],
    ),
  );
}
).hasMatch(idPrefix)) || !RegExp(r'^[A-Za-z0-9]+(?:-[A-Za-z0-9]+)*
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a valid positive next serial.')));
      return;
    }
    setState(() => _savingIds.add(id));
    try {
      await MySpaceService.instance.setEStampVendorBarcodePrefix(id: id, prefix: prefix);
      await MySpaceService.instance.setEStampVendorNextSerial(id: id, nextSerial: value);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Vendor serial updated.')));
      await _load();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not update vendor serial: $error')));
    } finally {
      if (mounted) setState(() => _savingIds.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const SpaceAppBar(title: Text('Work Controls')),
    body: _loading ? const Center(child: CircularProgressIndicator()) : ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Vendor Serial Numbers', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 5),
              Text(
                'Set the next serial separately for each vendor. Changes apply only to future E-Stamp barcodes; issued identifiers remain unchanged.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Column(children: [
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Barcode Generation'),
                subtitle: const Text('Show the existing E-Stamp barcode in future previews and PDFs.'),
                value: _barcodeEnabled,
                onChanged: (value) => _saveDisplayControls(barcode: value),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('QR Code Generation'),
                subtitle: const Text('Show the existing E-Stamp QR code in future previews and PDFs.'),
                value: _qrEnabled,
                onChanged: (value) => _saveDisplayControls(qr: value),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 10),
        for (final vendor in _vendors) ...[
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(vendor['vendor_name']?.toString() ?? '', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 3),
                Text('${vendor['city']}, ${vendor['province']} • ${vendor['province_code']}-${vendor['city_code']}', style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 10),
                TextField(
                  controller: _prefixControllers[vendor['id'] as int],
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'Barcode Prefix', helperText: 'Future barcode values use PREFIX-SERIAL.', border: OutlineInputBorder(), isDense: true),
                ),
                const SizedBox(height: 9),
                Row(children: [
                  Expanded(child: TextField(
                    controller: _serialControllers[vendor['id'] as int],
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Next Vendor Serial', border: OutlineInputBorder(), isDense: true),
                  )),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'Save next serial',
                    onPressed: _savingIds.contains(vendor['id']) ? null : () => _saveSerial(vendor),
                    icon: _savingIds.contains(vendor['id'])
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.save_outlined),
                  ),
                ]),
              ]),
            ),
          ),
          const SizedBox(height: 9),
        ],
      ],
    ),
  );
}
).hasMatch(prefix) || prefix.length > 24) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter a valid positive next serial.')));
      return;
    }
    setState(() => _savingIds.add(id));
    try {
      await MySpaceService.instance.setEStampVendorNextSerial(id: id, nextSerial: value);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Vendor serial updated.')));
      await _load();
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not update vendor serial: $error')));
    } finally {
      if (mounted) setState(() => _savingIds.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const SpaceAppBar(title: Text('Work Controls')),
    body: _loading ? const Center(child: CircularProgressIndicator()) : ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Vendor Serial Numbers', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 5),
              Text(
                'Set the next serial separately for each vendor. Changes apply only to future E-Stamp barcodes; issued identifiers remain unchanged.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 10),
        for (final vendor in _vendors) ...[
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(vendor['vendor_name']?.toString() ?? '', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 3),
                Text('${vendor['city']}, ${vendor['province']} • ${vendor['province_code']}-${vendor['city_code']}', style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: TextField(
                    controller: _serialControllers[vendor['id'] as int],
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Next Vendor Serial', border: OutlineInputBorder(), isDense: true),
                  )),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'Save next serial',
                    onPressed: _savingIds.contains(vendor['id']) ? null : () => _saveSerial(vendor),
                    icon: _savingIds.contains(vendor['id'])
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.save_outlined),
                  ),
                ]),
              ]),
            ),
          ),
          const SizedBox(height: 9),
        ],
      ],
    ),
  );
}
