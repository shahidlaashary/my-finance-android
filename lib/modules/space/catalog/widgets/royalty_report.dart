import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:shared_preferences/shared_preferences.dart';

class RoyaltyReport extends StatefulWidget {
  const RoyaltyReport({super.key, required this.records, this.embedded = false, this.showRecords = true});
  final List<Map<String, Object?>> records;
  final bool embedded;
  final bool showRecords;

  @override
  State<RoyaltyReport> createState() => _RoyaltyReportState();
}

class _RoyaltyReportState extends State<RoyaltyReport> {
  String type = 'All';
  String currency = 'All';
  String period = 'All time';
  int roundingDecimals = 2;

  @override
  void initState() {
    super.initState();
    _loadDefaults();
  }

  Future<void> _loadDefaults() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      currency = prefs.getString('workspace_royalty_report_currency') ?? 'All';
      period = prefs.getString('workspace_royalty_report_period') ?? 'All time';
      roundingDecimals = prefs.getInt('workspace_royalty_rounding_decimals') ?? 2;
    });
  }

  double _amount(Map<String, Object?> row, String key) =>
      (row[key] as num?)?.toDouble() ?? 0;

  DateTime? _date(Map<String, Object?> row) {
    final raw = (row['received_date'] ?? row['created_at'])?.toString();
    return raw == null ? null : DateTime.tryParse(raw);
  }

  String _money(double value) => value.toStringAsFixed(roundingDecimals);

  @override
  Widget build(BuildContext context) {
    final currencies = widget.records.map((r) => r['currency_code']?.toString().toUpperCase() ?? '')
        .where((v) => v.isNotEmpty).toSet().toList()..sort();
    final selectedCurrency = currency == 'All' || currencies.contains(currency) ? currency : 'All';
    final now = DateTime.now();
    final cutoff = period == '30 days' ? now.subtract(const Duration(days: 30))
        : period == '90 days' ? now.subtract(const Duration(days: 90))
        : period == '12 months' ? DateTime(now.year - 1, now.month, now.day) : null;
    final rows = widget.records.where((row) {
      final recordType = row['record_type']?.toString() ?? '';
      if (type == 'Received' && recordType != 'received') return false;
      if (type == 'Paid' && recordType != 'paid') return false;
      if (selectedCurrency != 'All' && row['currency_code']?.toString().toUpperCase() != selectedCurrency) return false;
      if (cutoff != null) {
        final date = _date(row);
        if (date == null || date.isBefore(cutoff)) return false;
      }
      return true;
    }).toList();

    final totals = <String, Map<String, double>>{};
    for (final row in rows) {
      final code = row['currency_code']?.toString().toUpperCase() ?? '???';
      final summary = totals.putIfAbsent(code, () => {
        'received': 0, 'paid': 0,
      });
      if (row['record_type'] == 'received') {
        summary['received'] = summary['received']! + _amount(row, 'net_amount');
      } else {
        summary['paid'] = summary['paid']! + _amount(row, 'amount');
      }
    }

    Widget filter(String label, String value, List<String> options, ValueChanged<String?> onChanged) =>
      DropdownButtonFormField<String>(
        value: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), isDense: true),
        items: options.map((v) => DropdownMenuItem(value: v, child: Text(appText(context, v, v)))).toList(),
        onChanged: onChanged,
      );

    return ListView(
        shrinkWrap: widget.embedded,
        physics: widget.embedded ? const NeverScrollableScrollPhysics() : null,
        padding: widget.embedded ? EdgeInsets.zero : EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 16, AppPagePadding.defaultHorizontal, 16),
        children: [
          Text(appText(context, 'Filters', 'Filters'), style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: filter(appText(context, 'Record type', 'Record type'), type, const ['All', 'Received', 'Paid'],
              (v) => setState(() => type = v ?? 'All'))),
            const SizedBox(width: 8),
            Expanded(child: filter(appText(context, 'Currency', 'Currency'), selectedCurrency, ['All', ...currencies],
              (v) => setState(() => currency = v ?? 'All'))),
          ]),
          const SizedBox(height: 8),
          filter(appText(context, 'Period', 'Period'), period, const ['All time', '30 days', '90 days', '12 months'],
            (v) => setState(() => period = v ?? 'All time')),
          const SizedBox(height: 18),
          Text(appText(context, 'Totals by currency', 'Totals by currency'), style: Theme.of(context).textTheme.titleMedium),
          if (totals.isEmpty)
            Card(child: Padding(padding: const EdgeInsets.all(14), child: Text(appText(context, 'No royalty records match these filters.', 'No royalty records match these filters.'))))
          else
            ...totals.entries.map((entry) => Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(entry.key, style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 8),
                  Text('${appText(context, 'Royalty received:', 'Royalty received:')} ${_money(entry.value['received']!)}'),
                  Text('${appText(context, 'Royalties paid:', 'Royalties paid:')} ${_money(entry.value['paid']!)}',
                    style: Theme.of(context).textTheme.titleMedium),
                ]),
              ),
            )),
          if (widget.showRecords) ...[
          const SizedBox(height: 18),
          if (rows.isEmpty)
            Text(appText(context, 'No royalty records.', 'No royalty records.'))
          else
            ...rows.map((row) {
              final received = row['record_type'] == 'received';
              final code = row['currency_code']?.toString() ?? '';
              if (received) {
                final partnerType = row['type']?.toString() == 'publisher'
                    ? 'Publisher'
                    : 'Distributor';
                final partnerName = (row['type']?.toString() == 'publisher'
                        ? row['publisher']
                        : row['distributor'])
                    ?.toString()
                    .trim();
                final sourceName = partnerName == null || partnerName.isEmpty
                    ? appText(context, partnerType, partnerType)
                    : partnerName;
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.call_received_rounded),
                    title: Text(sourceName),
                    subtitle: Text([
                      appText(context, partnerType, partnerType),
                      row['label_name']?.toString(),
                    ].where((v) => v != null && v.toString().trim().isNotEmpty).join(' • ')),
                    trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('${_money(_amount(row, 'net_amount'))} $code'),
                        Text(appText(context, 'Net received', 'Net received'), style: Theme.of(context).textTheme.labelSmall),
                      ]),
                  ),
                );
              }
              final amount = _amount(row, 'amount');
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.payments_outlined),
                  title: Text(row['recipient_name']?.toString() ?? appText(context, 'Recipient', 'Recipient')),
                  subtitle: Text('${row['payment_date'] ?? '—'} • ${appText(context, 'Receipt:', 'Receipt:')} ${row['receipt_number'] ?? '—'}'),
                  trailing: Text('${_money(amount)} $code'),
                ),
              );

            }),
          ],
        ],
      );
  }
}
