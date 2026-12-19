import 'package:flutter/material.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import '../services/royalty_service.dart';
import '../widgets/royalty_report.dart';

class RoyaltyReportsScreen extends StatefulWidget {
  const RoyaltyReportsScreen({super.key});

  @override
  State<RoyaltyReportsScreen> createState() => _RoyaltyReportsScreenState();
}

class _RoyaltyReportsScreenState extends State<RoyaltyReportsScreen> {
  final _service = RoyaltyService();
  bool _loading = true;
  String? _error;
  List<Map<String, Object?>> _records = [];
  Map<String, List<Map<String, Object?>>> _payments = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() { _loading = true; _error = null; });
    try {
      final records = await _service.allRecords();
      final payable = records.where((row) => row['record_type'] == 'payable');
      final histories = await Future.wait(payable.map((row) async {
        final id = row['id'].toString();
        return MapEntry(id, await _service.payments(id));
      }));
      if (!mounted) return;
      setState(() {
        _records = records;
        _payments = Map.fromEntries(histories);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() { _error = error.toString(); _loading = false; });
    }
  }

  Future<void> _recordPayment(Map<String, Object?> record) async {
    final currency = record['currency_code']?.toString().toUpperCase() ?? '';
    final remaining = (record['remaining_amount'] as num?)?.toDouble() ?? 0;
    final wallets = (await WalletService.getWallets()).where((wallet) =>
      (wallet['currency'] ?? 'PKR').toString().toUpperCase() == currency).toList();
    if (!mounted) return;
    final amount = TextEditingController();
    final date = TextEditingController(
      text: DateTime.now().toIso8601String().split('T').first,
    );
    int? walletId = wallets.isEmpty ? null : (wallets.first['id'] as num).toInt();
    final formKey = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Record Royalty Payout'),
          content: Form(
            key: formKey,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('Remaining: ${remaining.toStringAsFixed(2)} $currency'),
              const SizedBox(height: 12),
              TextFormField(
                controller: amount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Payment amount'),
                validator: (value) {
                  final parsed = double.tryParse(value?.trim() ?? '');
                  if (parsed == null || !parsed.isFinite || parsed <= 0 || parsed > remaining) {
                    return 'Enter a valid amount.';
                  }
                  return null;
                },
              ),
              TextFormField(
                controller: date,
                decoration: const InputDecoration(labelText: 'Payment date (YYYY-MM-DD)'),
                validator: (value) => DateTime.tryParse(value?.trim() ?? '') == null
                    ? 'Enter a valid date.' : null,
              ),
              DropdownButtonFormField<int>(
                value: walletId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Payment wallet'),
                items: wallets.map((wallet) => DropdownMenuItem<int>(
                  value: (wallet['id'] as num).toInt(),
                  child: Text(wallet['name']?.toString() ?? 'Wallet'),
                )).toList(),
                onChanged: (value) => setDialogState(() => walletId = value),
                validator: (value) => value == null ? 'Select a payment wallet.' : null,
              ),
              if (wallets.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('No wallet with matching currency is available.'),
                ),
            ]),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.pop(dialogContext, true);
                }
              },
              child: const Text('Save payout'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) {
      try {
        await _service.addPayment(
          payableId: record['id'].toString(),
          amount: double.parse(amount.text.trim()),
          paymentDate: date.text.trim(),
          walletId: walletId!,
        );
        await _load();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Royalty payout recorded successfully.')),
          );
        }
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not record payout: $error')),
          );
        }
      }
    }
    amount.dispose();
    date.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Royalty Reports'),
      actions: [
        IconButton(
          tooltip: 'Refresh reports',
          onPressed: _load,
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
    ),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : _error != null
            ? Center(
                child: TextButton.icon(
                  onPressed: _load,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Could not load royalty reports. Retry'),
                ),
              )
            : RoyaltyReport(
                records: _records,
                paymentsByPayable: _payments,
                onAddPayment: _recordPayment,
              ),
  );
}
