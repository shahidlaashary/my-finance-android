import 'package:flutter/material.dart';

class RoyaltyReport extends StatefulWidget {
  const RoyaltyReport({super.key, required this.records, this.paymentsByPayable = const {}, this.onAddPayment, this.embedded = false, this.showRecords = true});
  final List<Map<String, Object?>> records;
  final Map<String, List<Map<String, Object?>>> paymentsByPayable;
  final ValueChanged<Map<String, Object?>>? onAddPayment;
  final bool embedded;
  final bool showRecords;

  @override
  State<RoyaltyReport> createState() => _RoyaltyReportState();
}

class _RoyaltyReportState extends State<RoyaltyReport> {
  String type = 'All';
  String currency = 'All';
  String period = 'All time';

  double _amount(Map<String, Object?> row, String key) =>
      (row[key] as num?)?.toDouble() ?? 0;

  DateTime? _date(Map<String, Object?> row) {
    final raw = (row['received_date'] ?? row['created_at'])?.toString();
    return raw == null ? null : DateTime.tryParse(raw);
  }

  String _money(double value) => value.toStringAsFixed(2);

  @override
  Widget build(BuildContext context) {
    final currencies = widget.records.map((r) => r['currency_code']?.toString().toUpperCase() ?? '')
        .where((v) => v.isNotEmpty).toSet().toList()..sort();
    final now = DateTime.now();
    final cutoff = period == '30 days' ? now.subtract(const Duration(days: 30))
        : period == '90 days' ? now.subtract(const Duration(days: 90))
        : period == '12 months' ? DateTime(now.year - 1, now.month, now.day) : null;
    final rows = widget.records.where((row) {
      final recordType = row['record_type']?.toString() ?? '';
      if (type == 'Received' && recordType != 'received') return false;
      if (type == 'Payable' && recordType != 'payable') return false;
      if (currency != 'All' && row['currency_code']?.toString().toUpperCase() != currency) return false;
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
        'received': 0, 'payable': 0, 'paid': 0, 'remaining': 0,
      });
      if (row['record_type'] == 'received') {
        summary['received'] = summary['received']! + _amount(row, 'net_amount');
      } else {
        summary['payable'] = summary['payable']! + _amount(row, 'payable_amount');
        summary['paid'] = summary['paid']! + _amount(row, 'paid_amount');
        summary['remaining'] = summary['remaining']! + _amount(row, 'remaining_amount');
      }
    }

    Widget filter(String label, String value, List<String> options, ValueChanged<String?> onChanged) =>
      DropdownButtonFormField<String>(
        value: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), isDense: true),
        items: options.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
        onChanged: onChanged,
      );

    return ListView(
        shrinkWrap: widget.embedded,
        physics: widget.embedded ? const NeverScrollableScrollPhysics() : null,
        padding: widget.embedded ? EdgeInsets.zero : const EdgeInsets.all(16),
        children: [
          Text('Filters', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: filter('Record type', type, const ['All', 'Received', 'Payable'],
              (v) => setState(() => type = v ?? 'All'))),
            const SizedBox(width: 8),
            Expanded(child: filter('Currency', currency, ['All', ...currencies],
              (v) => setState(() => currency = v ?? 'All'))),
          ]),
          const SizedBox(height: 8),
          filter('Period', period, const ['All time', '30 days', '90 days', '12 months'],
            (v) => setState(() => period = v ?? 'All time')),
          const SizedBox(height: 18),
          Text('Totals by currency', style: Theme.of(context).textTheme.titleMedium),
          if (totals.isEmpty)
            const Card(child: Padding(padding: EdgeInsets.all(14), child: Text('No royalty records match these filters.')))
          else
            ...totals.entries.map((entry) => Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(entry.key, style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 8),
                  Text('Royalty received: ${_money(entry.value['received']!)}'),
                  Text('Artist payable: ${_money(entry.value['payable']!)}'),
                  Text('Paid to artists: ${_money(entry.value['paid']!)}'),
                  Text('Outstanding: ${_money(entry.value['remaining']!)}',
                    style: Theme.of(context).textTheme.titleMedium),
                ]),
              ),
            )),
          if (widget.showRecords) ...[
          const SizedBox(height: 18),
          Text('Royalty records', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (rows.isEmpty)
            const Text('No royalty records.')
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
                    ? partnerType
                    : partnerName;
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.call_received_rounded),
                    title: Text(sourceName),
                    subtitle: Text([
                      partnerType,
                      row['label_name']?.toString(),
                      '${row['period_start'] ?? ''} – ${row['period_end'] ?? ''}',
                    ].where((v) => v != null && v.toString().trim().isNotEmpty).join(' • ')),
                    trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('${_money(_amount(row, 'net_amount'))} $code'),
                        Text('Net received', style: Theme.of(context).textTheme.labelSmall),
                      ]),
                  ),
                );
              }
              final remaining = _amount(row, 'remaining_amount');
              final payments = widget.paymentsByPayable[row['id']?.toString() ?? ''] ?? const <Map<String, Object?>>[];
              return Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      const Icon(Icons.call_made_rounded),
                      const SizedBox(width: 8),
                      Expanded(child: Text(row['rights_holder_name']?.toString() ?? 'Rights holder',
                        style: Theme.of(context).textTheme.titleSmall)),
                      Text('${_money(_amount(row, 'payable_amount'))} $code',
                        style: Theme.of(context).textTheme.titleSmall),
                    ]),
                    const SizedBox(height: 4),
                    Text('${row['asset_name'] ?? 'Catalog asset'} • ${_amount(row, 'share_percent').toStringAsFixed(2)}% share'),
                    const SizedBox(height: 4),
                    Text('Paid: ${_money(_amount(row, 'paid_amount'))}  •  Remaining: ${_money(remaining)} $code'),
                    if (payments.isNotEmpty) ...[
                      const Divider(height: 16),
                      Text('Payout history', style: Theme.of(context).textTheme.labelLarge),
                      ...payments.map((payment) => Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(children: [
                          Expanded(child: Text('${payment['payment_date']} • ${payment['reference'] ?? 'Payout'}',
                            style: Theme.of(context).textTheme.bodySmall)),
                          Text('${_money(_amount(payment, 'amount'))} $code',
                            style: Theme.of(context).textTheme.bodySmall),
                        ]),
                      )),
                    ],
                    if (remaining > 0 && widget.onAddPayment != null)
                      Align(alignment: Alignment.centerRight, child: TextButton.icon(
                        onPressed: () => widget.onAddPayment!(row),
                        icon: const Icon(Icons.payments_outlined),
                        label: const Text('Record payout'),
                      )),
                  ]),
                ),
              );
            }),
          ],
        ],
      );
  }
}
