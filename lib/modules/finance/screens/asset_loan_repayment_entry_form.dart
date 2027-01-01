import 'package:my_finance/shared/widgets/local_attachment_preview_grid.dart';
import 'package:flutter/material.dart' hide BottomSheet;
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:my_finance/modules/finance/services/currency_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'package:my_finance/core/files/attachment_service.dart';
import 'package:my_finance/modules/finance/models/loans_model.dart';
import 'package:my_finance/modules/finance/models/repayment_model.dart';
import 'package:my_finance/modules/finance/services/loans_service.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';

/// Aam ya asset-linked loans ki repayment add aur edit karne ka dedicated form.
class AssetLoanRepaymentEntryForm extends StatefulWidget {
  final LoansModel loan;
  final RepaymentModel? existingRepayment;
  const AssetLoanRepaymentEntryForm({super.key, required this.loan, this.existingRepayment});
  @override
  State<AssetLoanRepaymentEntryForm> createState() => _AssetLoanRepaymentEntryFormState();
}

class _AssetLoanRepaymentEntryFormState extends State<AssetLoanRepaymentEntryForm> {
  final _key = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _notes = TextEditingController();
  final _manualRate = TextEditingController();
  final _picker = ImagePicker();
  final List<Map<String, String>> _attachments = [];
  List<Map<String, dynamic>> _wallets = [];
  int? _walletId;
  DateTime _date = DateTime.now();
  bool _loading = false, _saving = false, _useManualRate = false;
  double? _loanRate, _walletRate;
  int _rateRequestId = 0;
  LoansModel get _loan => widget.loan;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingRepayment;
    if (existing != null) {
      _amount.text = existing.amount.toStringAsFixed(2);
      _notes.text = existing.notes;
      _walletId = existing.walletId;
      _date = DateTime.tryParse(existing.repaymentDate) ?? DateTime.now();
      _useManualRate = existing.isManualRate;
      if (existing.isManualRate && existing.walletAmount > 0) _manualRate.text = existing.walletAmount.toString();
    }
    AppRefreshController.revision.addListener(_onAppDataChanged);
    _loadWallets();
  }
  void _onAppDataChanged() { if (mounted) _loadWallets(preserveSelection: true); }

  @override
  void dispose() { AppRefreshController.revision.removeListener(_onAppDataChanged); _amount.dispose(); _notes.dispose(); _manualRate.dispose(); super.dispose(); }

  Future<void> _loadWallets({bool preserveSelection = false}) async {
    final previousWalletId = _walletId;
    try {
      final wallets = await WalletService.getWallets();
      final matching = wallets;
      if (!mounted) return;
      setState(() { _wallets = matching; if (matching.isNotEmpty) _walletId = matching.any((w) => (w['id'] as num).toInt() == (preserveSelection ? previousWalletId : _walletId)) ? (preserveSelection ? previousWalletId : _walletId) : (matching.first['id'] as num).toInt(); _loading = false; });
      if (matching.isNotEmpty) await _loadRates();
    } catch (e) { if (mounted && !preserveSelection) { setState(() => _loading = false); _message(e); } }
  }

  String get _walletCurrency => (_wallets.firstWhere((w) => (w['id'] as num).toInt() == _walletId, orElse: () => {'currency': _loan.currency})['currency']?.toString() ?? _loan.currency).toUpperCase();
  double? get _convertedAmount {
    final amount = double.tryParse(_amount.text.trim());
    if (amount == null || amount <= 0) return null;
    if (_loan.currency.toUpperCase() == _walletCurrency) return amount;
    if (_useManualRate) {
      final rate = double.tryParse(_manualRate.text.trim());
      return rate == null || !rate.isFinite || rate <= 0 ? null : rate;
    }
    if (_loanRate == null || _walletRate == null || _walletRate! <= 0) return null;
    return amount * _loanRate! / _walletRate!;
  }

  Future<void> _loadRates() async {
    final requestId = ++_rateRequestId;
    final selectedWalletId = _walletId;
    if (mounted) {
      setState(() { _loanRate = null; _walletRate = null; });
    }
    try {
      final wallet = _wallets.firstWhere(
        (w) => (w['id'] as num).toInt() == selectedWalletId,
      );
      final loanCurrency = _loan.currency.trim().toUpperCase();
      final walletCurrency =
          (wallet['currency']?.toString() ?? 'PKR').trim().toUpperCase();

      // Same-currency repayments need no exchange-rate lookup at all.
      if (loanCurrency == walletCurrency) {
        if (mounted &&
            requestId == _rateRequestId &&
            selectedWalletId == _walletId) {
          setState(() { _loanRate = 1.0; _walletRate = 1.0; });
        }
        return;
      }

      final cachedRates = await Future.wait<double?>([
        CurrencyService.getExchangeRate(loanCurrency),
        CurrencyService.getExchangeRate(walletCurrency),
      ]);
      var loanRate = cachedRates[0];
      var walletRate = cachedRates[1];

      // Reuse the Exchange Rates module's provider and save any missing rates.
      if (loanRate == null || walletRate == null) {
        await CurrencyService.refreshMissingExchangeRatesOnline(
          currencies: [loanCurrency, walletCurrency],
        );
        final refreshedRates = await Future.wait<double?>([
          CurrencyService.getExchangeRate(loanCurrency),
          CurrencyService.getExchangeRate(walletCurrency),
        ]);
        loanRate = refreshedRates[0];
        walletRate = refreshedRates[1];
      }

      if (mounted &&
          requestId == _rateRequestId &&
          selectedWalletId == _walletId) {
        setState(() { _loanRate = loanRate; _walletRate = walletRate; });
      }
    } catch (_) {
      if (mounted &&
          requestId == _rateRequestId &&
          selectedWalletId == _walletId) {
        setState(() { _loanRate = null; _walletRate = null; });
      }
    }
  }

  void _message(Object error) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))));

  Future<void> _pickImage(ImageSource source) async {
    try {
      if (source == ImageSource.camera) {
        final f = await _picker.pickImage(source: source, imageQuality: 85);
        if (f != null && mounted) setState(() => _attachments.add({'path': f.path, 'name': f.name}));
      } else {
        final files = await _picker.pickMultiImage(imageQuality: 85);
        if (mounted) setState(() => _attachments.addAll(files.map((f) => {'path': f.path, 'name': f.name})));
      }
    } catch (e) { if (mounted) _message(e); }
  }

  Future<void> _pickPdfs() async {
    try {
      final result = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['pdf'], allowMultiple: true);
      if (result != null && mounted) setState(() => _attachments.addAll(result.files.where((f) => f.path != null).map((f) => {'path': f.path!, 'name': f.name})));
    } catch (e) { if (mounted) _message(e); }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2000), lastDate: DateTime(2100));
    if (picked != null && mounted) setState(() => _date = picked);
  }

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    final amount = double.tryParse(_amount.text.trim());
    if (amount == null || !amount.isFinite || amount <= 0) return;
    final allowedOutstanding = _loan.remainingAmount + (widget.existingRepayment?.amount ?? 0);
    if (amount > allowedOutstanding + 0.000001) { _message(appText(context, 'Amount exceeds outstanding balance.', 'رقم بقایا واجب الادا رقم سے زیادہ ہے۔')); return; }
    if (_walletId == null) { _message(appText(context, 'Please select a wallet.', 'براہ کرم والٹ منتخب کریں۔')); return; }
    final convertedAmount = _convertedAmount;
    if (convertedAmount == null) { _message(appText(context, _useManualRate ? 'Enter a valid wallet amount to deduct.' : 'Exchange rate is unavailable for the selected currencies.', _useManualRate ? 'کٹوتی کے لیے والٹ کی درست رقم درج کریں۔' : 'منتخب کرنسیوں کے لیے شرحِ تبادلہ دستیاب نہیں۔')); return; }
    setState(() => _saving = true);
    try {
      final repayment = RepaymentModel(
        id: widget.existingRepayment?.id,
        loanId: _loan.id!, amount: amount, walletId: _walletId!,
        repaymentDate: DateFormat('yyyy-MM-dd').format(_date),
        walletCurrency: _walletCurrency, walletAmount: convertedAmount,
        exchangeRate: _useManualRate ? (convertedAmount / amount) : (_loan.currency.toUpperCase() == _walletCurrency ? 1.0 : (_loanRate! / _walletRate!)),
        isManualRate: _useManualRate && _loan.currency.toUpperCase() != _walletCurrency,
        paymentMethod: 'cash', notes: _notes.text.trim(),
        createdAt: widget.existingRepayment?.createdAt ?? DateTime.now().toIso8601String(),
      );
      final int id;
      if (widget.existingRepayment == null) {
        id = await LoansService.addRepayment(repayment);
      } else {
        await LoansService.updateRepayment(repayment);
        id = widget.existingRepayment!.id!;
      }
      var failures = 0;
      for (final file in _attachments) {
        try {
          await AttachmentService.addAttachment(ownerType: AttachmentOwnerTypes.repayment, ownerId: id, sourcePath: file['path']!, originalFileName: file['name']!);
        } catch (_) { failures++; }
      }
      if (!mounted) return;
      if (failures > 0) _message(appText(context, 'Repayment saved, but some attachments could not be added.', 'قرض کی واپسی محفوظ ہو گئی، لیکن کچھ منسلک فائلیں شامل نہیں ہو سکیں۔'));
      Navigator.of(context).pop(true);
    } catch (e) { if (mounted) { setState(() => _saving = false); _message(e); } }
  }

  @override
  Widget build(BuildContext context) {
    final isGiven = _loan.loanType == 'given';
    if (_loading) return const AlertDialog(content: SizedBox(height: 100, child: Center(child: CircularProgressIndicator())));
    if (_wallets.isEmpty) return AlertDialog(
      title: Text(widget.existingRepayment == null ? (isGiven ? appText(context, 'Receive Repayment', 'قرض کی واپسی وصول کریں') : appText(context, 'Pay Back Loan', 'قرض واپس ادا کریں')) : appText(context, 'Edit Repayment', 'واپسی میں ترمیم کریں')),
      content: Text(appText(context, 'Create at least one wallet first.', 'پہلے کم از کم ایک والٹ بنائیں۔')),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: Text(appText(context, 'Close', 'بند کریں')))],
    );
    return AlertDialog(
      title: Text(widget.existingRepayment == null ? (isGiven ? appText(context, 'Receive Repayment', 'قرض کی واپسی وصول کریں') : appText(context, 'Pay Back Loan', 'قرض واپس ادا کریں')) : appText(context, 'Edit Repayment', 'واپسی میں ترمیم کریں')),
      content: SizedBox(width: 420, child: Form(key: _key, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Align(alignment: Alignment.centerLeft, child: Text(appText(context, 'Outstanding', 'باقی واجب الادا') + ': ' + _loan.currency + ' ' + _loan.remainingAmount.toStringAsFixed(2))),
        const SizedBox(height: BottomSheet.fieldVerticalGap),
        BottomSheet.validatedTextFormField(context: context,controller: _amount, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: BottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Repayment Amount *', 'واپسی کی رقم *'))), onChanged: (_) => setState(() {}), validator: (v) { final n = double.tryParse(v?.trim() ?? ''); return n == null || !n.isFinite || n <= 0 ? appText(context, 'Enter a valid amount.', 'درست رقم درج کریں۔') : null; }),
        const SizedBox(height: BottomSheet.fieldVerticalGap),
        DropdownButtonFormField<int>(value: _walletId, isExpanded: true, decoration: BottomSheet.fieldDecoration(context, InputDecoration(labelText: isGiven ? appText(context, 'Receiving Wallet *', 'رقم وصول کرنے والا والٹ *') : appText(context, 'Paying Wallet *', 'ادائیگی کرنے والا والٹ *'))), items: _wallets.map((w) => DropdownMenuItem<int>(value: (w['id'] as num).toInt(), child: Text(w['name'].toString() + ' (' + w['currency'].toString() + ')'))).toList(), onChanged: (v) async { setState(() { _walletId = v; if (_loan.currency.toUpperCase() == _walletCurrency) { _useManualRate = false; _manualRate.clear(); } }); await _loadRates(); setState(() {}); }),
        if (_loan.currency.toUpperCase() != _walletCurrency)
          SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(appText(context, 'Manual Wallet Amount', 'والٹ کی دستی رقم')), subtitle: Text(appText(context, 'Enter the exact amount to deduct from the selected wallet', 'منتخب والٹ سے منہا کی جانے والی بالکل درست رقم درج کریں')), value: _useManualRate, onChanged: (v) => setState(() => _useManualRate = v)),
        if (_useManualRate && _loan.currency.toUpperCase() != _walletCurrency)
          BottomSheet.validatedTextFormField(context: context,controller: _manualRate, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: BottomSheet.fieldDecoration(context, InputDecoration(labelText: '${appText(context, 'Wallet Amount to Deduct', 'والٹ سے منہا کی جانے والی رقم')} ($_walletCurrency)', hintText: appText(context, 'Enter wallet amount', 'والٹ کی رقم درج کریں'), suffixText: _walletCurrency)), onChanged: (_) => setState(() {}), validator: (v) { if (!_useManualRate) return null; final n = double.tryParse(v?.trim() ?? ''); return n == null || !n.isFinite || n <= 0 ? appText(context, 'Enter a valid wallet amount.', 'والٹ کی درست رقم درج کریں۔') : null; }),
        if (!_useManualRate && (_loanRate == null || _walletRate == null))
          Align(alignment: Alignment.centerLeft, child: Text(appText(context, 'Exchange rate unavailable. Set the required currency rates or enter a manual wallet amount.', 'شرح تبادلہ دستیاب نہیں۔ مطلوبہ کرنسی کی شرح مقرر کریں یا والٹ کی رقم دستی درج کریں۔'), style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 12))),
        
        if (_useManualRate && _loan.currency.toUpperCase() != _walletCurrency && _loanRate != null && _walletRate != null && _walletRate! > 0)
          Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.only(top: 4), child: Text('${appText(context, 'Automatic reference', 'خودکار حوالہ')}: $_walletCurrency ${(_loanRate! / _walletRate!).toStringAsFixed(2)}', style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor)))),
        if (_convertedAmount != null)
          Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.only(top: 6), child: Text('${appText(context, 'Wallet', 'والٹ')} ${isGiven ? appText(context, 'credit', 'جمع') : appText(context, 'deduction', 'کٹوتی')}: $_walletCurrency ${_convertedAmount!.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.w700)))),

        ListTile(contentPadding: EdgeInsets.zero, title: Text(appText(context, 'Repayment Date', 'واپسی کی تاریخ')), subtitle: Text(DateFormat('dd MMM yyyy').format(_date)), trailing: const Icon(Icons.calendar_month), onTap: _pickDate),
        TextFormField(controller: _notes, maxLines: 2, decoration: BottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Notes', 'نوٹس')), multiline: true)),
        const SizedBox(height: BottomSheet.fieldVerticalGap),
        Align(alignment: Alignment.centerLeft, child: Text(appText(context, 'Attachments', 'منسلک فائلیں'), style: Theme.of(context).textTheme.titleSmall)),
        Wrap(spacing: 8, children: [
          OutlinedButton.icon(onPressed: () => _pickImage(ImageSource.camera), icon: const Icon(Icons.camera_alt_outlined), label: Text(appText(context, 'Camera', 'کیمرہ'))),
          OutlinedButton.icon(onPressed: () => _pickImage(ImageSource.gallery), icon: const Icon(Icons.photo_library_outlined), label: Text(appText(context, 'Gallery', 'گیلری'))),
          OutlinedButton.icon(onPressed: _pickPdfs, icon: const Icon(Icons.picture_as_pdf_outlined), label: Text(appText(context, 'PDF', 'PDF'))),
        ]),
        LocalAttachmentPreviewGrid(
          files: _attachments,
          onRemoveFile: (index) => setState(() => _attachments.removeAt(index)),
        ),
      ])))),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: Text(appText(context, 'Cancel', 'منسوخ کریں'))),
        FilledButton(onPressed: _saving ? null : _save, child: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Text(widget.existingRepayment == null ? (isGiven ? appText(context, 'Save Repayment', 'قرض کی واپسی محفوظ کریں') : appText(context, 'Save Payment', 'ادائیگی محفوظ کریں'))  : appText(context, 'Update Entry', 'اندراج اپ ڈیٹ کریں'))),
      ],
    );
  }
}
