import 'package:flutter/material.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';

class ManageVendorsScreen extends StatefulWidget {
  const ManageVendorsScreen({super.key});

  @override
  State<ManageVendorsScreen> createState() => _ManageVendorsScreenState();
}

class _ManageVendorsScreenState extends State<ManageVendorsScreen> {
  static const Map<String, String> _provinceCodes = {
    'Azad Jammu & Kashmir': 'AJK',
    'Balochistan': 'BL',
    'Gilgit-Baltistan': 'GB',
    'Islamabad Capital Territory': 'ICT',
    'Khyber Pakhtunkhwa': 'KPK',
    'Punjab': 'PB',
    'Saraikistan': 'SRK',
    'Sindh': 'SD',
  };

  List<Map<String, Object?>> _rows = [];
  bool _loading = true;
  bool _searching = false;
  String _searchQuery = '';

  List<Map<String, Object?>> get _filteredRows {
    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) return _rows;
    return _rows.where((row) => [
      row['city'],
      row['province'],
      row['province_code'],
      row['city_code'],
      row['vendor_name'],
    ].any((value) => value?.toString().toLowerCase().contains(query) ?? false)).toList();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await MySpaceService.instance.getEStampVendorCities();
    if (!mounted) return;
    setState(() {
      _rows = rows;
      _loading = false;
    });
  }

  String _cityCode(String city) {
    final words = city.trim().split(RegExp(r'\s+')).where((v) => v.isNotEmpty).toList();
    if (words.length > 1) return words.take(3).map((v) => v[0]).join().toUpperCase();
    return words.isEmpty ? '' : words.first.substring(0, words.first.length < 3 ? words.first.length : 3).toUpperCase();
  }

  Future<void> _edit({Map<String, Object?>? existing}) async {
    final city = TextEditingController(text: existing?['city']?.toString() ?? '');
    final cityCode = TextEditingController(
      text: existing?['city_code']?.toString() ?? _cityCode(existing?['city']?.toString() ?? ''),
    );
    final vendor = TextEditingController(text: existing?['vendor_name']?.toString() ?? '');
    var province = existing?['province']?.toString() ?? 'Punjab';
    final formKey = GlobalKey<FormState>();
    try {
      final saved = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: Text(existing == null ? 'Add Vendor' : 'Edit Vendor'),
            content: SizedBox(
              width: 420,
              child: Form(
                key: formKey,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextFormField(
                    controller: vendor,
                    decoration: const InputDecoration(labelText: 'Vendor Person Name', border: OutlineInputBorder(), isDense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), constraints: const BoxConstraints.tightFor(height: 48)),
                    validator: (v) => v == null || v.trim().isEmpty ? 'Vendor name is required' : null,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: city,
                          onChanged: (_) => setDialogState(() => cityCode.text = _cityCode(city.text)),
                          decoration: const InputDecoration(labelText: 'City', border: OutlineInputBorder(), isDense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), constraints: const BoxConstraints.tightFor(height: 48)),
                          validator: (v) => v == null || v.trim().isEmpty ? 'City is required' : null,
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 112,
                        child: TextFormField(
                          controller: cityCode,
                          textCapitalization: TextCapitalization.characters,
                          decoration: const InputDecoration(labelText: 'City Code', border: OutlineInputBorder(), isDense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), constraints: const BoxConstraints.tightFor(height: 48)),
                          validator: (v) => v == null || v.trim().isEmpty ? 'City code is required' : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: _provinceCodes.containsKey(province) ? province : 'Punjab',
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Province / Territory', border: OutlineInputBorder(), isDense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), constraints: const BoxConstraints.tightFor(height: 48)),
                    items: _provinceCodes.keys.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
                    onChanged: (v) => setDialogState(() => province = v ?? 'Punjab'),
                  ),
                ]),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
              FilledButton(
                onPressed: () async {
                  if (!formKey.currentState!.validate()) return;
                  final values = {
                    'vendorName': vendor.text.trim(),
                    'city': city.text.trim(),
                    'cityCode': cityCode.text.trim().toUpperCase(),
                    'province': province,
                    'provinceCode': _provinceCodes[province]!,
                  };
                  try {
                    if (existing == null) {
                      await MySpaceService.instance.addEStampVendorCity(
                        vendorName: values['vendorName']!,
                        city: values['city']!,
                        cityCode: values['cityCode']!,
                        province: values['province']!,
                        provinceCode: values['provinceCode']!,
                      );
                    } else {
                      await MySpaceService.instance.updateEStampVendorCity(
                        id: existing['id'] as int,
                        vendorName: values['vendorName']!,
                        city: values['city']!,
                        cityCode: values['cityCode']!,
                        province: values['province']!,
                        provinceCode: values['provinceCode']!,
                      );
                    }
                    if (dialogContext.mounted) Navigator.pop(dialogContext, true);
                  } catch (error) {
                    if (!dialogContext.mounted) return;
                    final message = error is FormatException ? error.message.toString() : error.toString();
                    await showDialog<void>(
                      context: dialogContext,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Unable to save vendor'),
                        content: Text(message),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('OK'),
                          ),
                        ],
                      ),
                    );
                  }
                },
                child: const Text('Save'),
              ),
            ],
          ),
        ),
      );
      if (saved == true) await _load();
    } finally {
      city.dispose();
      cityCode.dispose();
      vendor.dispose();
    }
  }

  Future<void> _setVendorActive(Map<String, Object?> row, bool isActive) async {
    await MySpaceService.instance.setEStampVendorActive(
      id: row['id'] as int,
      isActive: isActive,
    );
    await _load();
  }

  Future<void> _delete(Map<String, Object?> row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete vendor?'),
        content: Text('Delete ${row['vendor_name']} and its associated city details from the vendor list?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        await MySpaceService.instance.deleteEStampVendorCity(row['id'] as int);
        await _load();
      } on StateError catch (error) {
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Vendor is in use'),
            content: Text(error.message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: _searching
              ? TextField(
                  autofocus: true,
                  decoration: const InputDecoration(
                    hintText: 'Search vendors',
                    border: InputBorder.none,
                  ),
                  onChanged: (value) => setState(() => _searchQuery = value),
                )
              : const Text('Manage Vendors'),
          actions: [
            IconButton(
              tooltip: _searching ? 'Close search' : 'Search vendors',
              icon: Icon(_searching ? Icons.close : Icons.search),
              onPressed: () => setState(() {
                _searching = !_searching;
                if (!_searching) _searchQuery = '';
              }),
            ),
            IconButton(
              tooltip: 'Add Vendor',
              icon: const Icon(Icons.add),
              onPressed: () => _edit(),
            ),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _rows.isEmpty
                ? const Center(child: Text('No vendors added yet'))
                : _filteredRows.isEmpty
                    ? const Center(child: Text('No matching vendors'))
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                        itemCount: _filteredRows.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 9),
                        itemBuilder: (context, index) {
                          final row = _filteredRows[index];
                          final colors = Theme.of(context).colorScheme;
                          return Card(
                            margin: EdgeInsets.zero,
                            clipBehavior: Clip.antiAlias,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(14, 13, 10, 13),
                              child: Row(
                                children: [
                                  Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(
                                      color: colors.primaryContainer,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(Icons.storefront_outlined, color: colors.primary),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          '${row['vendor_name']} (${(row['is_active'] as int? ?? 1) == 1 ? 'Active' : 'Inactive'})',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${row['province_code']}-${row['city_code']} • ${row['city']}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                                color: colors.onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      SizedBox(
                                        width: 36,
                                        height: 30,
                                        child: Transform.scale(
                                          scale: 0.72,
                                          child: Switch(
                                            value: (row['is_active'] as int? ?? 1) == 1,
                                            onChanged: (value) => _setVendorActive(row, value),
                                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                          ),
                                        ),
                                      ),
                                      SizedBox(
                                        width: 36,
                                        height: 36,
                                        child: PopupMenuButton<String>(
                                          tooltip: 'More options',
                                          padding: EdgeInsets.zero,
                                          iconSize: 22,
                                          icon: const Icon(Icons.more_vert),
                                          onSelected: (value) {
                                            if (value == 'edit') {
                                              _edit(existing: row);
                                            } else if (value == 'delete') {
                                              _delete(row);
                                            }
                                          },
                                          itemBuilder: (context) => [
                                            const PopupMenuItem<String>(
                                              value: 'edit',
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(Icons.edit_outlined, size: 20),
                                                  SizedBox(width: 12),
                                                  Text('Edit'),
                                                ],
                                              ),
                                            ),
                                            const PopupMenuItem<String>(
                                              value: 'delete',
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(Icons.delete_outline, size: 20),
                                                  SizedBox(width: 12),
                                                  Text('Delete'),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
      );
}
