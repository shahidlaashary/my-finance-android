import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import 'package:my_finance/modules/finance/services/category_service.dart';
import 'package:my_finance/modules/space/rights/services/rights_management_service.dart';
import 'package:my_finance/core/database/database_manager.dart';

class RoyaltyCategoryLinkScreen extends StatefulWidget {
  const RoyaltyCategoryLinkScreen({
    super.key,
    required this.distributors,
    required this.publishers,
    required this.labels,
    required this.companies,
    required this.artists,
  });

  final List<Map<String, Object?>> distributors;
  final List<Map<String, Object?>> publishers;
  final List<Map<String, Object?>> labels;
  final List<Map<String, Object?>> companies;
  final List<Map<String, Object?>> artists;

  @override
  State<RoyaltyCategoryLinkScreen> createState() => _RoyaltyCategoryLinkScreenState();
}

class _RoyaltyCategoryLinkScreenState extends State<RoyaltyCategoryLinkScreen> {
  static const _settingKey = 'royalty_category_links';
  final _rights = RightsManagementService();
  bool _loading = true;
  bool _saving = false;
  List<Map<String, dynamic>> _income = [];
  List<Map<String, dynamic>> _expense = [];
  List<Map<String, Object?>> _companies = [];
  List<Map<String, Object?>> _recipients = [];
  Map<String, dynamic> _receivedLinks = {};
  Map<String, dynamic> _paidLinks = {};
  String? _company;
  String? _incomeCategory;
  String? _recipient;
  String? _expenseCategory;

  String _name(Map<String, Object?> row) =>
      (row['name'] ?? row['company_name'] ?? row['title'] ?? '').toString();

  String _id(Map<String, Object?> row) =>
      (row['id'] ?? row['uuid'] ?? _name(row)).toString();

  List<Map<String, Object?>> _combine(
    String type, List<Map<String, Object?>> records,
  ) => records.where((r) => _name(r).trim().isNotEmpty).map((r) => <String, Object?>{
    ...r,
    'link_key': '$type:${_id(r)}',
    'link_name': _name(r),
  }).toList();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final income = await CategoryService.getCategoryMaps('Income');
      final expense = await CategoryService.getCategoryMaps('Expense');
      final holders = await _rights.holders();
      final db = DatabaseManager.instance.database;
      final rows = await db.query('app_settings', columns: ['setting_value'],
        where: 'setting_key = ?', whereArgs: [_settingKey], limit: 1);
      final saved = rows.isEmpty
          ? <String, dynamic>{}
          : Map<String, dynamic>.from(jsonDecode(rows.first['setting_value']?.toString() ?? '{}') as Map);
      final companies = [
        ..._combine('distributor', widget.distributors),
        ..._combine('publisher', widget.publishers),
        ..._combine('company', widget.companies),
        ..._combine('label', widget.labels),
      ]..sort((a, b) => (a['link_name'] as String).compareTo(b['link_name'] as String));
      final recipients = [
        ..._combine('artist', widget.artists),
        ..._combine('label', widget.labels),
        ..._combine('rights_holder', holders),
      ]..sort((a, b) => (a['link_name'] as String).compareTo(b['link_name'] as String));
      if (!mounted) return;
      setState(() {
        _income = income;
        _expense = expense;
        _companies = companies;
        _recipients = recipients;
        _receivedLinks = Map<String, dynamic>.from(saved['received'] as Map? ?? {});
        _paidLinks = Map<String, dynamic>.from(saved['paid'] as Map? ?? {});
        _company = _receivedLinks.keys.isEmpty ? null : _receivedLinks.keys.first.toString();
        _recipient = _paidLinks.keys.isEmpty ? null : _paidLinks.keys.first.toString();
        _incomeCategory = _company == null ? null : _receivedLinks[_company]?.toString();
        _expenseCategory = _recipient == null ? null : _paidLinks[_recipient]?.toString();
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not load category links: $error')));
    }
  }

  Future<void> _persist() async {
    final db = DatabaseManager.instance.database;
    await db.insert('app_settings', {
      'setting_key': _settingKey,
      'setting_value': jsonEncode({'received': _receivedLinks, 'paid': _paidLinks}),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> _save(bool received) async {
    final key = received ? _company : _recipient;
    final category = received ? _incomeCategory : _expenseCategory;
    if (key == null || category == null || category.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Select both fields first.')));
      return;
    }
    setState(() => _saving = true);
    try {
      (received ? _receivedLinks : _paidLinks)[key] = category;
      await _persist();
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Category link saved.')));
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save link: $error')));
    }
  }

  void _change(bool received) {
    final key = received ? _company : _recipient;
    final links = received ? _receivedLinks : _paidLinks;
    if (key == null || !links.containsKey(key)) return;
    setState(() {
      if (received) { _incomeCategory = null; } else { _expenseCategory = null; }
    });
  }

  Future<void> _unlink(bool received) async {
    final key = received ? _company : _recipient;
    final links = received ? _receivedLinks : _paidLinks;
    if (key == null || !links.containsKey(key)) return;
    setState(() => _saving = true);
    try {
      links.remove(key);
      await _persist();
      if (!mounted) return;
      setState(() {
        if (received) { _incomeCategory = null; } else { _expenseCategory = null; }
        _saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Category link removed.')));
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not unlink category: $error')));
    }
  }

  Widget _selector({
    required String label,
    required String? value,
    required List<DropdownMenuItem<String>> items,
    required ValueChanged<String?> onChanged,
  }) => Expanded(child: DropdownButtonFormField<String>(
    value: value,
    isExpanded: true,
    decoration: InputDecoration(
      labelText: label,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 9, vertical: 10),
      border: const OutlineInputBorder(),
    ),
    items: items,
    onChanged: _saving ? null : onChanged,
  ));

  List<DropdownMenuItem<String>> _entityItems(List<Map<String, Object?>> rows) =>
      rows.map((r) => DropdownMenuItem<String>(
        value: r['link_key'] as String,
        child: Text(r['link_name'] as String, maxLines: 1, overflow: TextOverflow.ellipsis),
      )).toList();

  List<DropdownMenuItem<String>> _categoryItems(List<Map<String, dynamic>> rows) =>
      rows.map((r) => DropdownMenuItem<String>(
        value: r['name'].toString(),
        child: Text(r['name'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis),
      )).toList();

  Widget _actions(bool received) {
    final key = received ? _company : _recipient;
    final links = received ? _receivedLinks : _paidLinks;
    final linked = key != null && links.containsKey(key);
    final compact = TextButton.styleFrom(
      minimumSize: const Size(0, 34),
      padding: const EdgeInsets.symmetric(horizontal: 9),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    return Row(mainAxisAlignment: MainAxisAlignment.end, children: [
      TextButton(onPressed: linked && !_saving ? () => _change(received) : null,
        style: compact, child: const Text('Change')),
      TextButton(onPressed: !_saving ? () => _save(received) : null,
        style: compact, child: const Text('Save')),
      TextButton(onPressed: linked && !_saving ? () => _unlink(received) : null,
        style: compact.copyWith(foregroundColor: WidgetStatePropertyAll(Theme.of(context).colorScheme.error)),
        child: const Text('Unlink')),
    ]);
  }

  Widget _section({
    required String title,
    required bool received,
    required List<Map<String, Object?>> entities,
    required List<Map<String, dynamic>> categories,
  }) {
    final selected = received ? _company : _recipient;
    final links = received ? _receivedLinks : _paidLinks;
    final linkedCategory = selected == null ? null : links[selected]?.toString();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
      const SizedBox(height: 8),
      Row(children: [
        _selector(
          label: received ? 'Company' : 'Recipient',
          value: selected,
          items: _entityItems(entities),
          onChanged: (v) => setState(() {
            if (received) { _company = v; _incomeCategory = v == null ? null : _receivedLinks[v]?.toString(); }
            else { _recipient = v; _expenseCategory = v == null ? null : _paidLinks[v]?.toString(); }
          }),
        ),
        const SizedBox(width: 8),
        _selector(
          label: received ? 'Income Category' : 'Expense Category',
          value: received ? _incomeCategory : _expenseCategory,
          items: _categoryItems(categories),
          onChanged: (v) => setState(() {
            if (received) { _incomeCategory = v; } else { _expenseCategory = v; }
          }),
        ),
      ]),
      if (linkedCategory != null) ...[
        const SizedBox(height: 4),
        Text('Linked to $linkedCategory',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.primary)),
      ],
      _actions(received),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.72;
    final colors = Theme.of(context).colorScheme;
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
      titlePadding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
      contentPadding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
      title: Row(
        children: [
          Expanded(
            child: Text(
              'Category Link',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          IconButton(
            tooltip: 'Close',
            visualDensity: VisualDensity.compact,
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
      content: SizedBox(
        width: 520,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: _loading
              ? const SizedBox(
                  height: 120,
                  child: Center(child: CircularProgressIndicator()),
                )
              : SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: colors.outlineVariant),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                          child: _section(
                            title: 'Royalties Received',
                            received: true,
                            entities: _companies,
                            categories: _income,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: colors.outlineVariant),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                          child: _section(
                            title: 'Royalties Paid',
                            received: false,
                            entities: _recipients,
                            categories: _expense,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}
