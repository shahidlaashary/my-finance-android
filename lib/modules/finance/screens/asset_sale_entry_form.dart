import 'package:flutter/material.dart' hide BottomSheet;
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:intl/intl.dart';
import 'package:my_finance/modules/finance/services/currency_service.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/finance/models/assets_model.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'package:my_finance/modules/finance/services/party_service.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';

typedef CreateAssetSaleParty = Future<Map<String, dynamic>?> Function({
  required String initialCurrency,
  required bool lockCurrency,
});

/// Asset ki sale price, payment method aur receiving details enter karne ka form.
class AssetSaleEntryForm extends StatefulWidget {
  final AssetsModel asset;
  final List<Map<String, dynamic>> wallets;
  final List<Map<String, dynamic>> parties;
  final CreateAssetSaleParty onCreateParty;

  const AssetSaleEntryForm({super.key, required this.asset, required this.wallets, required this.parties, required this.onCreateParty});

  @override
  State<AssetSaleEntryForm> createState() => _AssetSaleEntryFormState();
}

class _AssetSaleEntryFormState extends State<AssetSaleEntryForm> {
  late final TextEditingController _price;
  final _manualWalletAmount = TextEditingController();
  late List<Map<String, dynamic>> _parties;
  late List<Map<String, dynamic>> _wallets;
  bool _refreshingOptions = false;
  DateTime _date = DateTime.now();
  int? _walletId, _partyId;
  String _paymentType = 'Wallet';
  bool _manualAmount = false, _loadingRate = false;
  int _rateRequest = 0;
  double? _assetRate, _walletRate;

  @override
  void initState() {
    super.initState();
    _price = TextEditingController(text: widget.asset.currentValue.toString());
    _parties = List<Map<String, dynamic>>.from(widget.parties);
    _wallets = List<Map<String, dynamic>>.from(widget.wallets);
    _walletId = _wallets.any((w) => (w['id'] as num).toInt() == widget.asset.walletId)
        ? widget.asset.walletId
        : (_wallets.isEmpty ? null : (_wallets.first['id'] as num).toInt());
    AppRefreshController.revision.addListener(_onAppDataChanged);
    _loadRates();
  }

  void _onAppDataChanged() {
    if (mounted) _refreshOptions();
  }

  Future<void> _refreshOptions() async {
    if (_refreshingOptions) return;
    _refreshingOptions = true;
    final previousWalletId = _walletId;
    final previousPartyId = _partyId;
    try {
      final results = await Future.wait([
        WalletService.getWallets(),
        PartyService.getParties(),
      ]);
      if (!mounted) return;
      final wallets = List<Map<String, dynamic>>.from(results[0] as List);
      final parties = List<Map<String, dynamic>>.from(results[1] as List);
      setState(() {
        _wallets = wallets;
        _parties = parties;
        _walletId = wallets.any((w) => (w['id'] as num).toInt() == previousWalletId)
            ? previousWalletId
            : (wallets.isEmpty ? null : (wallets.first['id'] as num).toInt());
        _partyId = parties.any((p) => (p['id'] as num).toInt() == previousPartyId)
            ? previousPartyId
            : (parties.isEmpty ? null : (parties.first['id'] as num).toInt());
      });
      if (previousWalletId != _walletId) await _loadRates();
    } catch (_) {
      // Keep the current form options if a background refresh fails.
    } finally {
      _refreshingOptions = false;
    }
  }

  @override
  void dispose() { AppRefreshController.revision.removeListener(_onAppDataChanged); _price.dispose(); _manualWalletAmount.dispose(); super.dispose(); }

  Map<String, dynamic>? get _wallet => _wallets.cast<Map<String, dynamic>?>().firstWhere(
    (w) => w != null && (w['id'] as num).toInt() == _walletId,
    orElse: () => null,
  );
  String get _walletCurrency => (_wallet?['currency']?.toString() ?? widget.asset.currency).toUpperCase();
  String get _assetCurrency => widget.asset.currency.toUpperCase();
  double? get _walletCredit {
    final amount = double.tryParse(_price.text.trim());
    if (amount == null || !amount.isFinite || amount < 0) return null;
    if (_walletCurrency == _assetCurrency) return amount;
    if (_manualAmount) {
      final manual = double.tryParse(_manualWalletAmount.text.trim());
      return manual != null && manual.isFinite && manual > 0 ? manual : null;
    }
    if (_assetRate == null || _walletRate == null || _walletRate! <= 0) return null;
    return amount * _assetRate! / _walletRate!;
  }

  Future<void> _loadRates() async {
    final request = ++_rateRequest;
    final assetCurrency = _assetCurrency;
    final walletCurrency = _walletCurrency;

    if (walletCurrency == assetCurrency) {
      if (mounted) {
        setState(() {
          _assetRate = 1;
          _walletRate = 1;
          _loadingRate = false;
        });
      }
      return;
    }

    if (mounted) setState(() => _loadingRate = true);
    try {
      final cachedRates = await Future.wait<double?>([
        CurrencyService.getExchangeRate(assetCurrency),
        CurrencyService.getExchangeRate(walletCurrency),
      ]);
      var assetRate = cachedRates[0];
      var walletRate = cachedRates[1];
      if (assetRate == null || walletRate == null) {
        await CurrencyService.refreshMissingExchangeRatesOnline(
          currencies: [assetCurrency, walletCurrency],
        );
        final refreshedRates = await Future.wait<double?>([
          CurrencyService.getExchangeRate(assetCurrency),
          CurrencyService.getExchangeRate(walletCurrency),
        ]);
        assetRate = refreshedRates[0];
        walletRate = refreshedRates[1];
      }
      if (mounted && request == _rateRequest &&
          assetCurrency == _assetCurrency &&
          walletCurrency == _walletCurrency) {
        setState(() {
          _assetRate = assetRate;
          _walletRate = walletRate;
          _loadingRate = false;
        });
      }
    } catch (_) {
      if (mounted && request == _rateRequest &&
          assetCurrency == _assetCurrency &&
          walletCurrency == _walletCurrency) {
        setState(() {
          _assetRate = null;
          _walletRate = null;
          _loadingRate = false;
        });
      }
    }
  }

  List<Map<String, dynamic>> get _matchingParties => _parties.where((p) =>
    (p['currency']?.toString() ?? 'PKR').toUpperCase() == _assetCurrency
  ).toList();

  Future<void> _createParty() async {
    final created = await widget.onCreateParty(initialCurrency: widget.asset.currency, lockCurrency: true);
    if (created == null || !mounted) return;
    if ((created['currency']?.toString() ?? 'PKR').toUpperCase() != _assetCurrency) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${appText(context, 'Buyer party currency must match', 'خریدار کی پارٹی کی کرنسی مماثل ہونی چاہیے')} $_assetCurrency.')));
      return;
    }
    setState(() {
      final id = (created['id'] as num).toInt();
      if (!_parties.any((p) => (p['id'] as num).toInt() == id)) _parties.add(created);
      _partyId = id;
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(context: context, initialDate: _date.isBefore(widget.asset.purchaseDate) ? widget.asset.purchaseDate : _date, firstDate: widget.asset.purchaseDate, lastDate: DateTime.now());
    if (picked != null && mounted) setState(() => _date = picked);
  }

  void _confirm() {
    final price = double.tryParse(_price.text.trim());
    if (price == null || !price.isFinite || price < 0) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(appText(context, 'Enter a valid sale price.', 'فروخت کی درست قیمت درج کریں۔'))));
      return;
    }
    if (_paymentType == 'Loan' && _partyId == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${appText(context, 'Select a buyer party with', 'ایسی خریدار پارٹی منتخب کریں جس کی کرنسی')} $_assetCurrency ${appText(context, 'currency.', 'ہو۔')}')));
      return;
    }
    if (_paymentType == 'Wallet' && _walletId == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(appText(context, 'Select a receiving wallet.', 'رقم وصول کرنے کے لیے والٹ منتخب کریں۔'))));
      return;
    }
    final walletCredit = _paymentType == 'Wallet' ? _walletCredit : null;
    if (_paymentType == 'Wallet' && walletCredit == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_manualAmount ? '${appText(context, 'Enter a valid amount received in', 'وصول شدہ درست رقم درج کریں')} $_walletCurrency.' : appText(context, 'Exchange rate is unavailable for the selected currencies.', 'منتخب کرنسیوں کے لیے شرح تبادلہ دستیاب نہیں۔'))));
      return;
    }
    Navigator.pop(context, {
      'price': price, 'date': _date, 'walletId': _walletId ?? 0,
      'paymentType': _paymentType, 'partyId': _partyId,
      'walletAmount': walletCredit ?? 0.0, 'walletCurrency': _walletCurrency,
      'exchangeRate': _paymentType == 'Wallet' ? (price <= 0 ? 1.0 : walletCredit! / price) : 1.0,
      'isManualRate': _paymentType == 'Wallet' && _manualAmount && _walletCurrency != _assetCurrency,
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(appText(context, 'Sell Asset', 'اثاثہ فروخت کریں')),
    content: SizedBox(width: 440, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextField(controller: _price, keyboardType: const TextInputType.numberWithOptions(decimal: true), onChanged: (_) => setState(() {}), decoration: BottomSheet.fieldDecoration(context, InputDecoration(labelText: '${appText(context, 'Sale Price', 'فروخت کی قیمت')} ($_assetCurrency)'))),
      const SizedBox(height: BottomSheet.fieldVerticalGap),
      DropdownButtonFormField<String>(
        value: _paymentType, isExpanded: true, decoration: BottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Payment Type', 'ادائیگی کی قسم'))),
        items: ['Wallet', 'Loan'].map((v) => DropdownMenuItem(value: v, child: Text(appText(context, v, v)))).toList(),
        onChanged: (v) => setState(() => _paymentType = v ?? 'Wallet'),
      ),
      const SizedBox(height: BottomSheet.fieldVerticalGap),
      if (_paymentType == 'Loan') ...[
        DropdownButtonFormField<int>(
          value: _partyId, isExpanded: true, decoration: BottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Buyer Party *', 'خریدار پارٹی *'))),
          items: _matchingParties.map((p) => DropdownMenuItem<int>(value: (p['id'] as num).toInt(), child: Text('${p['name']} • ${p['currency'] ?? 'PKR'}', overflow: TextOverflow.ellipsis))).toList(),
          onChanged: (v) => setState(() => _partyId = v),
        ),
        Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: _createParty, icon: const Icon(Icons.person_add_alt_1, size: 18), label: Text(appText(context, 'Create Party', 'پارٹی بنائیں')))),
      ] else ...[
        DropdownButtonFormField<int>(
          value: _walletId, isExpanded: true, decoration: BottomSheet.fieldDecoration(context, InputDecoration(labelText: appText(context, 'Receiving Wallet', 'رقم وصول کرنے والا والٹ'))),
          items: _wallets.map((w) => DropdownMenuItem<int>(value: (w['id'] as num).toInt(), child: Text('${w['name']} (${w['currency'] ?? 'PKR'})'))).toList(),
          onChanged: (v) { setState(() { _walletId = v; _manualAmount = false; _manualWalletAmount.clear(); }); _loadRates(); },
        ),
        if (_walletCurrency != _assetCurrency) ...[
          SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(appText(context, 'Manual Wallet Amount', 'والٹ میں دستی رقم')), subtitle: Text(appText(context, 'Enter the exact amount received in the selected wallet', 'منتخب والٹ میں وصول ہونے والی بالکل درست رقم درج کریں')), value: _manualAmount, onChanged: (v) => setState(() => _manualAmount = v)),
          if (_manualAmount)
            TextField(controller: _manualWalletAmount, keyboardType: const TextInputType.numberWithOptions(decimal: true), onChanged: (_) => setState(() {}), decoration: BottomSheet.fieldDecoration(context, InputDecoration(labelText: '${appText(context, 'Amount Received', 'وصول شدہ رقم')} ($_walletCurrency)', suffixText: _walletCurrency))),
          if (!_manualAmount && (_assetRate == null || _walletRate == null))
            Align(alignment: Alignment.centerLeft, child: Text(appText(context, 'Exchange rate unavailable. Set rates or enter a manual wallet amount.', 'شرح تبادلہ دستیاب نہیں۔ شرح مقرر کریں یا والٹ کی رقم دستی درج کریں۔'), style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 12))),
          if (_manualAmount && _assetRate != null && _walletRate != null)
            Align(alignment: Alignment.centerLeft, child: Text('${appText(context, 'Automatic reference', 'خودکار حوالہ')}: ${_walletCurrency} ${(_assetRate! / _walletRate!).toStringAsFixed(4)} per $_assetCurrency', style: const TextStyle(fontSize: 11))),
        ],
        if (_walletCredit != null)
          Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.only(top: 6), child: Text('${appText(context, 'Wallet credit', 'والٹ میں جمع رقم')}: $_walletCurrency ${_walletCredit!.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.w700)))),
        if (_loadingRate) const LinearProgressIndicator(),
      ],
      ListTile(contentPadding: EdgeInsets.zero, title: Text(appText(context, 'Sale Date', 'فروخت کی تاریخ')), subtitle: Text(DateFormat('dd MMM yyyy').format(_date)), trailing: const Icon(Icons.calendar_month), onTap: _pickDate),
    ]))),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(appText(context, 'Cancel', 'منسوخ کریں'))),
      FilledButton(onPressed: _confirm, child: Text(appText(context, 'Confirm Sale', 'فروخت کی تصدیق کریں'))),
    ],
  );
}
