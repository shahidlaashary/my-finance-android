import 'package:flutter/material.dart' hide BottomSheet;
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/core/widgets/bottom_sheet.dart' as app_bottom_sheet;
import 'package:my_finance/app/theme/app_theme.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:intl/intl.dart';
import 'package:my_finance/modules/installments/services/installment_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';

/// Installment plans aur un ki paid ya pending entries manage karne ki screen.
class InstallmentsScreen extends StatefulWidget {
  const InstallmentsScreen({super.key});
  @override
  State<InstallmentsScreen> createState() => _InstallmentsScreenState();
}

class _InstallmentsScreenState extends State<InstallmentsScreen> {
  List<Map<String, dynamic>> _contracts = [];
  List<Map<String, dynamic>> _wallets = [];
  bool _loading = true;
  String _filter = 'all';
  final _money = NumberFormat('#,##0.00');
  String _date(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
  String _cash(double n) => _money.format(n);

  @override
  void initState() { super.initState(); AppRefreshController.revision.addListener(_onAppDataChanged); _load(); }
  void _onAppDataChanged() { if (mounted) _load(); }
  @override
  void dispose() { AppRefreshController.revision.removeListener(_onAppDataChanged); super.dispose(); }

  /// Installment service se latest plans aur payment status load karta hai.
  Future<void> _load() async {
    try {
      final values = await Future.wait<dynamic>([
        InstallmentService.getContracts(),
        WalletService.getWallets(orderBy: 'name'),
      ]);
      if (!mounted) return;
      setState(() {
        _contracts = values[0] as List<Map<String, dynamic>>;
        _wallets = values[1] as List<Map<String, dynamic>>;
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() => _loading = false);
      _message('Could not load installment records: $e');
    }
  }

  void _message(String s) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
  }

  String _currency(int id) {
    final w = _wallets.where((x) => x['id'] == id);
    return w.isEmpty ? 'PKR' : (w.first['currency']?.toString() ?? 'PKR').toUpperCase();
  }

  Future<void> _addContract(String direction) async {
    if (_wallets.isEmpty) { _message(appText(context, 'Please create an wallet first.', 'براہِ کرم پہلے ایک والٹ بنائیں۔')); return; }
    final item = TextEditingController();
    final party = TextEditingController();
    final phone = TextEditingController();
    final total = TextEditingController();
    final advance = TextEditingController(text: '0');
    final installment = TextEditingController();
    final notes = TextEditingController();
    int walletId = _wallets.first['id'] as int;
    String frequency = 'Monthly';
    DateTime start = DateTime.now();
    final formKey = GlobalKey<FormState>();
    final result = await app_bottom_sheet.BottomSheet.show<bool>(
      context: context,
      title: direction == 'sell' ? appText(context, 'Give / Sell on Installments', 'قسطوں پر دیں / فروخت کریں') : appText(context, 'Take / Buy on Installments', 'قسطوں پر لیں / خریدیں'),

      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (ctx, setD) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                          padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 4, AppPagePadding.defaultHorizontal, 16),
                          child: Form(
                            key: formKey,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                app_bottom_sheet.app_bottom_sheet.BottomSheet.validatedTextFormField(context: context,
                                  controller: item,
                                  decoration: app_bottom_sheet.BottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Item / Product name *', 'آئٹم / پروڈکٹ کا نام *'))),
                                  validator: (v) => v == null || v.trim().isEmpty ? appText(context, 'Required', 'ضروری ہے') : null,
                                ),
                                const SizedBox(height: app_bottom_sheet.BottomSheet.fieldVerticalGap),
                                app_bottom_sheet.BottomSheet.validatedTextFormField(context: context,
                                  controller: party,
                                  decoration: app_bottom_sheet.BottomSheet.fieldDecoration(context, InputDecoration(labelText: direction == 'sell' ? appText(context, 'Customer name *', 'گاہک کا نام *') : appText(context, 'Seller name *', 'فروخت کنندہ کا نام *'))),
                                  validator: (v) => v == null || v.trim().isEmpty ? appText(context, 'Required', 'ضروری ہے') : null,
                                ),
                                  const SizedBox(height: app_bottom_sheet.BottomSheet.fieldVerticalGap),
                                TextField(
                                  controller: phone,
                                  keyboardType: TextInputType.phone,
                                  decoration: app_bottom_sheet.BottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Phone number', 'فون نمبر'))),
                                ),
                                const SizedBox(height: app_bottom_sheet.BottomSheet.fieldVerticalGap),
                                TextField(
                                  controller: total,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  decoration: app_bottom_sheet.BottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Total price *', 'کل قیمت *'))),
                                ),
                                const SizedBox(height: app_bottom_sheet.BottomSheet.fieldVerticalGap),
                                TextField(
                                  controller: advance,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  decoration: app_bottom_sheet.BottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Advance payment', 'ایڈوانس ادائیگی'))),
                                ),
                                const SizedBox(height: app_bottom_sheet.BottomSheet.fieldVerticalGap),
                                TextField(
                                  controller: installment,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  decoration: app_bottom_sheet.BottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Each installment *', 'ہر قسط کی رقم *'))),
                                ),
                                const SizedBox(height: app_bottom_sheet.BottomSheet.fieldVerticalGap),
                                DropdownButtonFormField<int>(
                                  value: walletId,
                                  isExpanded: true,
                                  decoration: app_bottom_sheet.BottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Linked wallet', 'منسلک والٹ'))),
                                  items: _wallets.map((w) => DropdownMenuItem(
                                    value: w['id'] as int,
                                    child: Text('${w['name']} (${w['currency'] ?? 'PKR'})'),
                                  )).toList(),
                                  onChanged: (v) { if (v != null) setD(() => walletId = v); },
                                ),
                                const SizedBox(height: app_bottom_sheet.BottomSheet.fieldVerticalGap),
                                DropdownButtonFormField<String>(
                                  value: frequency,
                                  decoration: app_bottom_sheet.BottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Installment frequency', 'قسط کی مدت'))),
                                  items: ['Weekly', 'Bi-weekly', 'Monthly'].map((v) => DropdownMenuItem(value: v, child: Text(appText(context, v, v == 'Weekly' ? 'ہفتہ وار' : v == 'Bi-weekly' ? 'ہر دو ہفتے' : 'ماہانہ')))).toList(), 
                                  onChanged: (v) { if (v != null) setD(() => frequency = v); },
                                ),
                                const SizedBox(height: app_bottom_sheet.BottomSheet.fieldVerticalGap),
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(appText(context, 'First installment date', 'پہلی قسط کی تاریخ')),
                                  subtitle: Text(_date(start)),
                                  trailing: const Icon(Icons.calendar_month),
                                  onTap: () async {
                                    final d = await showDatePicker(context: ctx, initialDate: start, firstDate: DateTime(2000), lastDate: DateTime(2100));
                                    if (d != null) setD(() => start = d);
                                  },
                                ),
                                  const SizedBox(height: app_bottom_sheet.BottomSheet.fieldVerticalGap),
                                TextField(
                                  controller: notes,
                                  maxLines: 2,
                                  decoration: app_bottom_sheet.BottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Notes', 'نوٹس')), multiline: true),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 14),
                        child: Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () => Navigator.pop(sheetContext, false),
                                child: Text(appText(context, 'Cancel', 'منسوخ کریں')),
                              ),
                            ),
                            const SizedBox(width: app_bottom_sheet.BottomSheet.fieldHorizontalGap),
                            Expanded(
                              child: FilledButton(
                                onPressed: () {
                                  if (formKey.currentState!.validate()) {
                                    Navigator.pop(sheetContext, true);
                                  }
                                },
                                child: Text(appText(context, 'Create Plan', 'منصوبہ بنائیں')),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
        },
      ),
    );
    if (result == true) {
      try {
        await InstallmentService.addContract(
          direction: direction, itemName: item.text, partyName: party.text, phone: phone.text,
          totalAmount: double.parse(total.text), advance: double.tryParse(advance.text) ?? 0,
          walletId: walletId, installmentAmount: double.parse(installment.text),
          frequency: frequency, startDate: _date(start), notes: notes.text,
        );
        await _load();
        _message('Installment plan created successfully.');
      } catch (e) {  _message(e.toString().replaceFirst('Exception: ', '')); }
    }
    for (final c in [item, party, phone, total, advance, installment, notes]) { c.dispose(); }
  }

  Future<void> _recordPayment(Map<String, dynamic> c) async {
    final amount = TextEditingController(text: _cash((c['installment_amount'] as num).toDouble().clamp(0, (c['total_amount'] as num).toDouble() - (c['paid_amount'] as num).toDouble())));
    final note = TextEditingController();
    DateTime date = DateTime.now();
    final result = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(
      builder: (ctx, setD) => AlertDialog(
        title: Text(c['direction'] == 'sell' ? appText(context, 'Receive Installment', 'قسط وصول کریں') : appText(context, 'Pay Installment', 'قسط ادا کریں')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${c['item_name']} • ${appText(context, 'Balance', 'بقیہ رقم')}: ${_currency(c['wallet_id'] as int)} ${_cash((c['total_amount'] as num).toDouble() - (c['paid_amount'] as num).toDouble())}'),
          TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: app_bottom_sheet.BottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Payment amount', 'ادائیگی کی رقم')))),
          ListTile(contentPadding: EdgeInsets.zero, title: Text(appText(context, 'Payment date', 'ادائیگی کی تاریخ')), subtitle: Text(_date(date)), trailing: const Icon(Icons.calendar_month),
            onTap: () async { final d = await showDatePicker(context: ctx, initialDate: date, firstDate: DateTime(2000), lastDate: DateTime(2100)); if (d != null) setD(() => date = d); }),
          TextField(controller: note, decoration: app_bottom_sheet.BottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Note', 'نوٹ')))),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(appText(context, 'Cancel', 'منسوخ کریں'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(appText(context, 'Save Payment', 'ادائیگی محفوظ کریں')))],
      ),
    ));
    if (result == true) {
      try {
        await InstallmentService.addPayment(contractId: c['id'] as int,
          amount: double.parse(amount.text), date: _date(date), note: note.text);
        await _load(); _message(appText(context, 'Payment recorded.', 'ادائیگی درج کر دی گئی۔'));
      } catch (e) { _message(e.toString().replaceFirst('Exception: ', '')); }
    }
    amount.dispose(); note.dispose();
  }

  Future<void> _details(Map<String, dynamic> c) async {
    final payments = await InstallmentService.getPayments(c['id'] as int);
    if (!mounted) return;
    final total = (c['total_amount'] as num).toDouble();
    final paid = (c['paid_amount'] as num).toDouble();
    final remaining = (total - paid).clamp(0.0, total);
    await app_bottom_sheet.BottomSheet.show(
      title: c['item_name'].toString(),
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 24),
                children: [
                  Text('${c['direction'] == 'sell' ? appText(context, 'Customer', 'گاہک') : appText(context, 'Seller', 'فروخت کنندہ')}: ${c['party_name']} • ${c['phone'] ?? ''}'),
                  const SizedBox(height: 14),
                  Row(children: [
                    Expanded(child: _metric(appText(context, 'Total', 'کل'), '${_currency(c['wallet_id'] as int)} ${_cash(total)}')),
                    Expanded(child: _metric(appText(context, 'Paid', 'ادا شدہ'), _cash(paid))),
                    Expanded(child: _metric(appText(context, 'Remaining', 'باقی'), _cash(remaining))),
                  ]),
                  const SizedBox(height: 14),
                  LinearProgressIndicator(value: total == 0 ? 0 : (paid / total).clamp(0.0, 1.0)),
                  const SizedBox(height: 18),
                  Text(appText(context, 'Payment history', 'ادائیگیوں کی تاریخ'), style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  if (payments.isEmpty)
                    Text(appText(context, 'No payments recorded yet.', 'ابھی کوئی ادائیگی درج نہیں ہوئی۔'))
                  else
                    ...payments.map((p) => ListTile(
                      dense: true,
                      leading: const CircleAvatar(child: Icon(Icons.check_rounded, size: 18)),
                      title: Text('${_currency(c['wallet_id'] as int)} ${_cash((p['amount'] as num).toDouble())}'),
                      subtitle: Text('${p['payment_date']} • ${p['note'] ?? ''}'),
                    )),
                  if (remaining > 0)
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _recordPayment(c);
                        },
                        icon: const Icon(Icons.payments_outlined),
                        label: Text(c['direction'] == 'sell'
                            ? appText(context, 'Receive Payment', 'ادائیگی وصول کریں')
                            : appText(context, 'Pay Installment', 'قسط ادا کریں')),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _metric(String label, String value) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(label, style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor)),
    const SizedBox(height: 3), Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
  ]);

  Future<void> _deleteContract(Map<String,dynamic> contract) async {
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: Text(appText(context, 'Move to Recycle Bin?', 'ری سائیکل بن میں منتقل کریں؟')),
      content: Text('“${contract['item_name']}” ${appText(context, 'and its payment history will be moved to Recycle Bin. Wallet balance will be reversed.', 'اور اس کی ادائیگیوں کی تاریخ ری سائیکل بن میں منتقل ہو جائے گی۔ والٹ کا بیلنس واپس ایڈجسٹ کیا جائے گا۔')}'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(appText(context, 'Cancel', 'منسوخ کریں'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(appText(context, 'Delete', 'حذف کریں'))),
      ],
    ));
    if (confirmed != true) return;
    try {
      await InstallmentService.deleteContract((contract['id'] as num).toInt());
      await _load();
    }
    catch (e) { _message('${appText(context, 'Could not delete installment:', 'قسط حذف نہیں ہو سکی:')} $e'); }
  }

  @override
  Widget build(BuildContext context) {
    final active = _contracts.where((c) => c['status'] == 'active').toList();
    final filtered = _filter == 'all' ? _contracts : _contracts.where((c) => c['direction'] == _filter).toList();
    final receivable = active.where((c) => c['direction'] == 'sell').fold<double>(0, (s, c) => s + (c['total_amount'] as num).toDouble() - (c['paid_amount'] as num).toDouble());
    final payable = active.where((c) => c['direction'] == 'buy').fold<double>(0, (s, c) => s + (c['total_amount'] as num).toDouble() - (c['paid_amount'] as num).toDouble());
    return Scaffold(
      appBar: AppBar(title: Text(appText(context, 'Installment Manager', 'اقساط کا انتظام')), actions: [
        IconButton(tooltip: appText(context, 'Add installment plan', 'قسطوں کا منصوبہ شامل کریں'), onPressed: _showAddMenu, icon: const Icon(Icons.add_card_rounded)),
      ]),
      body: _loading ? Center(child: CircularProgressIndicator()) : RefreshIndicator(onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 16), children: [
          Container(padding: const EdgeInsets.all(18), decoration: BoxDecoration(
            gradient: AppTheme.sectionCardGradient(context),
            borderRadius: BorderRadius.circular(20)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(appText(context, 'INSTALLMENT OVERVIEW', 'اقساط کا جائزہ'), style: TextStyle(color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: .78), fontSize: 11, letterSpacing: 1)),
              const SizedBox(height: 14),
              Row(children: [Expanded(child: _whiteMetric(appText(context, 'To Receive', 'وصول کرنا'), receivable)), Expanded(child: _whiteMetric(appText(context, 'To Pay', 'ادا کرنا'), payable))]),
              const SizedBox(height: 14),
              Text('${active.length} ${appText(context, 'active plans', 'فعال منصوبے')} • ${_contracts.length} ${appText(context, 'total records', 'کل ریکارڈ')}', style: TextStyle(color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: .78), fontSize: 12)), 
            ])),
          const SizedBox(height: 18),
          SegmentedButton<String>(segments: [
            ButtonSegment(value: 'all', label: Text(appText(context, 'All', 'تمام'))),
            ButtonSegment(value: 'sell', label: Text(appText(context, 'Giving', 'دینا'))),
            ButtonSegment(value: 'buy', label: Text(appText(context, 'Taking', 'لینا'))),
          ], selected: {_filter}, onSelectionChanged: (v) => setState(() => _filter = v.first)),
          const SizedBox(height: 14),
          if (filtered.isEmpty) Container(padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(18)),
            child: Column(children: [Icon(Icons.receipt_long_outlined, size: 42, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: app_bottom_sheet.BottomSheet.fieldVerticalGap), Text(appText(context, 'No installment plans yet', 'ابھی کوئی اقساطی منصوبہ موجود نہیں'), style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 4), Text(appText(context, 'Create a plan to track buying or selling on installments.', 'قسطوں پر خرید و فروخت کا ریکارڈ رکھنے کے لیے منصوبہ بنائیں۔'), textAlign: TextAlign.center)]))
          else ...filtered.map((c) => _contractCard(c)),
        ])),
    );
  }

  Widget _whiteMetric(String label, double value) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(label, style: TextStyle(color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: .78), fontSize: 12)),
    const SizedBox(height: 4), Text(_cash(value), style: TextStyle(color: Theme.of(context).colorScheme.onPrimary, fontSize: 19, fontWeight: FontWeight.bold)),
  ]);

  Widget _contractCard(Map<String, dynamic> c) {
    final sell = c['direction'] == 'sell';
    final total = (c['total_amount'] as num).toDouble();
    final paid = (c['paid_amount'] as num).toDouble();
    final remaining = (total - paid).clamp(0.0, total);
    final progress = total <= 0 ? 0.0 : (paid / total).clamp(0.0, 1.0);
    final color = sell ? Theme.of(context).colorScheme.secondary : Theme.of(context).colorScheme.tertiary;
    return Card(margin: const EdgeInsets.only(bottom: 11), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(borderRadius: BorderRadius.circular(16), onTap: () => _details(c),
        child: Padding(padding: const EdgeInsets.all(14), child: Column(children: [
          Row(children: [Container(width: 40, height: 40, decoration: BoxDecoration(color: color.withOpacity(.12), borderRadius: BorderRadius.circular(12)),
            child: Icon(sell ? Icons.north_east_rounded : Icons.south_west_rounded, color: color)),
            const SizedBox(width: 11), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c['item_name'].toString(), style: const TextStyle(fontWeight: FontWeight.bold)),
              Text('${c['party_name']} • ${sell ? appText(context, 'Giving', 'دینا') : appText(context, 'Taking', 'لینا')}', style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
            ])),
            Text(c['status'] == 'completed' ? appText(context, 'PAID', 'ادا شدہ') : appText(context, 'ACTIVE', 'فعال'), style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: c['status'] == 'completed' ? Theme.of(context).colorScheme.secondary : color)),
            IconButton(tooltip: appText(context, 'Move to Recycle Bin', 'ری سائیکل بن میں منتقل کریں'), visualDensity: VisualDensity.compact, onPressed: () => _deleteContract(c), icon: const Icon(Icons.delete_outline_rounded)),
          ]),
          const SizedBox(height: 13),
          Row(children: [Expanded(child: _metric(appText(context, 'Total', 'کل'), '${_currency(c['wallet_id'] as int)} ${_cash(total)}')),
            Expanded(child: _metric(appText(context, 'Paid', 'ادا شدہ'), _cash(paid))), Expanded(child: _metric(appText(context, 'Remaining', 'باقی'), _cash(remaining)))]),
          const SizedBox(height: app_bottom_sheet.BottomSheet.fieldVerticalGap), ClipRRect(borderRadius: BorderRadius.circular(10), child: LinearProgressIndicator(value: progress, minHeight: 7, color: color)),
          const SizedBox(height: 7),
          Row(children: [Text('${(progress * 100).toStringAsFixed(0)}% ${appText(context, 'complete', 'مکمل')}', style: const TextStyle(fontSize: 11)), 
            const Spacer(), Text('${_cash((c['installment_amount'] as num).toDouble())} / ${appText(context, c['frequency'].toString(), c['frequency'] == 'Weekly' ? 'ہفتہ وار' : c['frequency'] == 'Bi-weekly' ? 'ہر دو ہفتے' : 'ماہانہ')}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600))]),
          if (remaining > 0) Align(alignment: Alignment.centerRight, child: TextButton.icon(
            onPressed: () => _recordPayment(c), icon: const Icon(Icons.add_card_rounded, size: 18),
            label: Text(sell ? appText(context, 'Receive installment', 'قسط وصول کریں') : appText(context, 'Pay installment', 'قسط ادا کریں')))),
        ]))));
  }

  void _showAddMenu() {
    app_bottom_sheet.BottomSheet.show(
      context: context,
      title: appText(context, 'Create Installment Plan', 'قسطوں کا منصوبہ بنائیں'),
      builder: (ctx) => SafeArea(child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        
        Padding(
          padding: const EdgeInsets.all(AppPagePadding.defaultHorizontal),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(leading: const CircleAvatar(child: Icon(Icons.north_east_rounded)), title: Text(appText(context, 'Give / Sell on Installments', 'قسطوں پر دیں / فروخت کریں')),
          subtitle: Text(appText(context, 'Track payments you will receive', 'وصول ہونے والی ادائیگیوں کا ریکارڈ رکھیں')), onTap: () { Navigator.pop(ctx); _addContract('sell'); }),
        ListTile(leading: const CircleAvatar(child: Icon(Icons.south_west_rounded)), title: Text(appText(context, 'Take / Buy on Installments', 'قسطوں پر لیں / خریدیں')),
          subtitle: Text(appText(context, 'Track payments you need to make', 'ادا کی جانے والی قسطوں کا ریکارڈ رکھیں')), onTap: () { Navigator.pop(ctx); _addContract('buy'); }),
          ]),
        ),
      ],
    )));
  }
}
