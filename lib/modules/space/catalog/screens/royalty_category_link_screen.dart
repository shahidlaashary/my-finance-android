import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:sqflite/sqflite.dart';
import 'package:my_finance/modules/finance/services/category_service.dart';
import 'package:my_finance/modules/space/rights/services/rights_management_service.dart';
import 'package:my_finance/core/database/database_manager.dart';

/// Links royalty categories with the corresponding Rights records used for reporting.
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
  bool _receivedTab = true;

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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${appText(context, 'Could not load category links', 'Could not load category links')}: $error')));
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(appText(context, 'Select both fields first.', 'Select both fields first.'))));
      return;
    }
    setState(() => _saving = true);
    try {
      (received ? _receivedLinks : _paidLinks)[key] = category;
      await _persist();
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(appText(context, 'Category link saved.', 'Category link saved.'))));
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${appText(context, 'Could not save link', 'Could not save link')}: $error')));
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(appText(context, 'Category link removed.', 'Category link removed.'))));
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${appText(context, 'Could not unlink category', 'Could not unlink category')}: $error')));
    }
  }

  Widget _selector({
    required String label,
    required String? value,
    required List<DropdownMenuItem<String>> items,
    required ValueChanged<String?> onChanged,
  }) => Expanded(
    child: DropdownButtonFormField<String>(
      value: value,
      isExpanded: true,
      icon: const Icon(Icons.keyboard_arrow_down_rounded),
      style: Theme.of(context).textTheme.bodyMedium,
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        filled: true,
        fillColor: Theme.of(context).colorScheme.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        constraints: const BoxConstraints.tightFor(height: 44),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Theme.of(context).colorScheme.primary, width: 1.5),
        ),
      ),
      items: items,
      onChanged: _saving ? null : onChanged,
    ),
  );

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
    return Row(
      children: [
        if (linked)
          TextButton.icon(
            onPressed: !_saving ? () => _unlink(received) : null,
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 7),
            ),
            icon: const Icon(Icons.link_off_rounded, size: 16),
            label: Text(appText(context, 'Unlink', 'Unlink')),
          ),
        const Spacer(),
        if (linked)
          OutlinedButton(
            onPressed: !_saving ? () => _change(received) : null,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 32),
              padding: const EdgeInsets.symmetric(horizontal: 13),
              visualDensity: VisualDensity.compact,
            ),
            child: Text(appText(context, 'Change', 'Change')),
          ),
        const SizedBox(width: 8),
        FilledButton.icon(
          onPressed: !_saving ? () => _save(received) : null,
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 36),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            visualDensity: VisualDensity.compact,
          ),
          icon: Icon(_saving ? Icons.hourglass_top_rounded : Icons.check_rounded, size: 16),
          label: Text(_saving ? appText(context, 'Saving', 'Saving') : linked ? appText(context, 'Update', 'Update') : appText(context, 'Save', 'Save')),
        ),
      ],
    );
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
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                received ? Icons.call_received_rounded : Icons.call_made_rounded,
                size: 17,
                color: colors.onPrimaryContainer,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(appText(context, title, title), style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  Text(
                    received ? appText(context, 'Connect a company to an income category', 'Connect a company to an income category') : appText(context, 'Connect a recipient to an expense category', 'Connect a recipient to an expense category'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            if (linkedCategory != null)
              Container(
                constraints: const BoxConstraints(maxWidth: 112),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: colors.secondaryContainer,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_circle_rounded, size: 13, color: colors.onSecondaryContainer),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        appText(context, 'Linked', 'Linked'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: colors.onSecondaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _selector(
              label: received ? appText(context, 'Company', 'Company') : appText(context, 'Recipient', 'Recipient'),
              value: selected,
              items: _entityItems(entities),
              onChanged: (v) => setState(() {
                if (received) { _company = v; _incomeCategory = v == null ? null : _receivedLinks[v]?.toString(); }
                else { _recipient = v; _expenseCategory = v == null ? null : _paidLinks[v]?.toString(); }
              }),
            ),
            const SizedBox(width: 6),
            _selector(
              label: received ? appText(context, 'Income Category', 'Income Category') : appText(context, 'Expense Category', 'Expense Category'),
              value: received ? _incomeCategory : _expenseCategory,
              items: _categoryItems(categories),
              onChanged: (v) => setState(() {
                if (received) { _incomeCategory = v; } else { _expenseCategory = v; }
              }),
            ),
          ],
        ),
        const SizedBox(height: 4),
        if (linkedCategory != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Text(
              '${appText(context, 'Currently linked', 'Currently linked')}: $linkedCategory',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
            ),
          ),
        _actions(received),
      ],
    );
  }

  Widget _modeTab({required bool received, required String title, required IconData icon}) {
    final selected = _receivedTab == received;
    final colors = Theme.of(context).colorScheme;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: _saving ? null : () => setState(() => _receivedTab = received),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
          decoration: BoxDecoration(
            color: selected ? colors.primaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? colors.primary.withValues(alpha: 0.35) : colors.outlineVariant,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 17, color: selected ? colors.onPrimaryContainer : colors.onSurfaceVariant),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: selected ? colors.onPrimaryContainer : colors.onSurfaceVariant,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titlePadding: const EdgeInsets.fromLTRB(18, 16, 10, 8),
      contentPadding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
      title: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(Icons.link_rounded, color: colors.onPrimaryContainer, size: 21),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(appText(context, 'Category Link', 'Category Link'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                Text(
                  appText(context, 'Connect royalty records with finance categories', 'Connect royalty records with finance categories'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: appText(context, 'Close', 'Close'),
            visualDensity: VisualDensity.compact,
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
      content: SizedBox(
        width: 520,
        child: _loading
            ? const SizedBox(
                height: 120,
                child: Center(child: CircularProgressIndicator()),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      _modeTab(received: true, title: appText(context, 'Royalties Received', 'Royalties Received'), icon: Icons.south_west_rounded),
                      const SizedBox(width: 8),
                      _modeTab(received: false, title: appText(context, 'Royalties Paid', 'Royalties Paid'), icon: Icons.north_east_rounded),
                    ],
                  ),
                  const SizedBox(height: 18),
                  _section(
                    title: _receivedTab ? appText(context, 'Income Category', 'Income Category') : appText(context, 'Expense Category', 'Expense Category'),
                    received: _receivedTab,
                    entities: _receivedTab ? _companies : _recipients,
                    categories: _receivedTab ? _income : _expense,
                  ),
                ],
              ),
      ),
    );
  }
}
