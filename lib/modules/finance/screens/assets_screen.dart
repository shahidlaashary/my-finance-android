
import 'package:flutter/material.dart' hide BottomSheet;
import 'package:my_finance/modules/finance/navigation/finance_navigation.dart';
import 'package:my_finance/app/theme/app_theme.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/core/preferences/general_preferences.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:my_finance/core/currency/currency_catalog.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:my_finance/core/files/attachment_service.dart';

import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/finance/models/assets_model.dart';
import 'package:my_finance/modules/finance/models/loans_model.dart';
import 'package:my_finance/modules/finance/models/repayment_model.dart';
import 'package:my_finance/modules/finance/screens/asset_loan_repayment_entry_form.dart';
import 'package:my_finance/modules/finance/services/assets_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'package:my_finance/modules/finance/services/currency_service.dart';
import 'package:my_finance/modules/finance/screens/asset_valuation_entry_form.dart';
import 'package:my_finance/modules/finance/screens/asset_purchase_entry_form.dart';
import 'package:my_finance/modules/finance/screens/asset_sale_entry_form.dart';
import 'package:my_finance/modules/finance/services/loans_service.dart';
import 'package:my_finance/modules/parties/services/party_service.dart';
import 'package:my_finance/modules/parties/screens/manage_parties_screen.dart';
import 'package:my_finance/modules/finance/screens/finance_graph_screens.dart';
import 'package:my_finance/shared/widgets/shared_app_bar_actions.dart';

/// Assets list, filters aur asset-related actions ki main screen hai.
class AssetsScreen extends StatefulWidget {
  const AssetsScreen({super.key});

  @override
  State<AssetsScreen> createState() => AssetsScreenState();
}

class AssetsScreenState extends State<AssetsScreen> {
  final AssetsService _service = AssetsService();

  List<AssetsModel> _assets = [];
  List<Map<String, dynamic>> _wallets = [];
  List<Map<String, dynamic>> _parties = [];
  Map<int, LoansModel> _linkedLoans = {};

  Map<String, double> _currentValues = {};
  Map<String, double> _purchaseValues = {};

  bool _loading = true;
  bool _refreshInProgress = false;
  bool _refreshPending = false;
  bool _hideBalances = false;
  bool _showSold = false;
  String? _selectedAssetType;

  final NumberFormat _numberFormat =
      NumberFormat('#,##0.00');

  String _money(double value) {
    return _hideBalances ? '••••••' : _numberFormat.format(value);
  }

  Future<void> _showParties() async {
    await financeNavigator(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ManageParties(
          hideBalances: _hideBalances,
          onLoanTap: (_) {
            _message('Open loan details from the Loans section.');
          },
        ),
      ),
    );
    await _loadData(showLoading: false);
  }

  void _message(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  void _onAppDataChanged() {
    if (mounted) _refreshInBackground();
  }

  Future<void> _refreshInBackground() async {
    if (!mounted) return;
    if (_refreshInProgress) {
      _refreshPending = true;
      return;
    }
    _refreshInProgress = true;
    try {
      await _loadData(showLoading: false);
    } finally {
      _refreshInProgress = false;
      if (mounted && _refreshPending) {
        _refreshPending = false;
        _refreshInBackground();
      }
    }
  }

  void _onPreferencesChanged() async {
    final hidden = await GeneralPreferences.instance.hideBalances;
    if (mounted && hidden != _hideBalances) {
      setState(() => _hideBalances = hidden);
    }
  }

  @override
  void dispose() {
    GeneralPreferences.instance.revision.removeListener(_onPreferencesChanged);
    AppRefreshController.revision.removeListener(_onAppDataChanged);
    super.dispose();
  }

  Future<void> _loadData({bool showLoading = true}) async {
    if (mounted && showLoading) {
      setState(() => _loading = true);
    }

    try {
      final hideBalances = await GeneralPreferences.instance.hideBalances;
      final assets = await _service.getAssets(
        includeSold: _showSold,
      );

      final current =
          await _service.getTotalCurrentValueByCurrency();

      final purchase =
          await _service.getTotalPurchaseValueByCurrency();

      final wallets = await WalletService.getWallets(orderBy: 'name ASC');
      final parties = await PartyService.getParties();
      final linkedLoanIds = <int>{
        for (final asset in assets)
          if (asset.linkedLoanId != null) asset.linkedLoanId!,
        for (final asset in assets)
          if (asset.saleLinkedLoanId != null) asset.saleLinkedLoanId!,
      };
      final linkedLoans = <int, LoansModel>{};
      for (final loanId in linkedLoanIds) {
        final loan = await LoansService.getLoanById(loanId);
        if (loan != null) linkedLoans[loanId] = loan;
      }

      if (!mounted) return;

      setState(() {
        _hideBalances = hideBalances;
        _assets = assets;
        _wallets = wallets;
        _parties = parties;
        _linkedLoans = linkedLoans;
        _currentValues = current;
        _purchaseValues = purchase;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => _loading = false);
      if (showLoading) _message('Error loading assets: $e');
    }
  }

  Future<Map<String, dynamic>?> _createParty({
    required String initialCurrency,
    bool lockCurrency = false,
  }) async {
    final name = TextEditingController();
    final phone = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final currencies = CurrencyCatalog.supported;
    String selectedCurrency = currencies.contains(initialCurrency.toUpperCase())
        ? initialCurrency.toUpperCase()
        : 'PKR';

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(appText(context, 'Create Party', 'پارٹی بنائیں')),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  BottomSheet.validatedTextFormField(context: context,
                    controller: name,
                    autofocus: true,
                    decoration: InputDecoration(labelText: appText(context, 'Party Name *', 'پارٹی کا نام *')),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Party name is required'
                        : null,
                  ),
                  TextFormField(
                    controller: phone,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(labelText: appText(context, 'Phone Number', 'فون نمبر')),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: selectedCurrency,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: appText(context, 'Party Currency *', 'پارٹی کی کرنسی *')),
                    items: currencies.map((currency) => DropdownMenuItem(
                      value: currency,
                      child: Text(currency),
                    )).toList(),
                    onChanged: lockCurrency ? null : (value) {
                      if (value != null) {
                        setDialogState(() => selectedCurrency = value);
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(appText(context, 'Cancel', 'منسوخ کریں')),
            ),
            ElevatedButton(
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.pop(dialogContext, true);
                }
              },
              child: Text(appText(context, 'Save', 'محفوظ کریں')),
            ),
          ],
        ),
      ),
    );

    Map<String, dynamic>? createdParty;
    if (saved == true) {
      try {
        final id = await PartyService.addParty(
          name: name.text.trim(),
          phone: phone.text.trim(),
          currency: selectedCurrency,
        );
        final refreshed = await PartyService.getParties();
        if (!mounted) return null;
        setState(() => _parties = refreshed);
        createdParty = refreshed.firstWhere(
          (party) => (party['id'] as num).toInt() == id,
        );
      } catch (error) {
        _message('Could not create party: $error');
      }
    }
    name.dispose();
    phone.dispose();
    return createdParty;
  }

  List<AssetsModel> get _visibleAssets => _selectedAssetType == null
      ? _assets
      : _assets.where((asset) => asset.assetType.trim().toLowerCase() == _selectedAssetType!.toLowerCase()).toList();

  List<String> get _availableCurrencies {
    final currencies = <String>{
      ..._currentValues.keys,
      ..._purchaseValues.keys,
      ..._assets.map((asset) => asset.currency.toUpperCase()),
    };

    final result = currencies.toList()..sort();

    return result;
  }

  void _closeAssetForm(BuildContext sheetContext) {
    if (Navigator.of(sheetContext).canPop()) {
      Navigator.of(sheetContext).pop();
    }
  }

  Future<void> _showAssetDialog({
    required AssetsModel asset,
  }) async {
    if (asset.isSold || asset.id == null) return;

    final saved = await BottomSheet.show<bool>(
      context: context,
      title: asset == null ? appText(context, 'Add Asset', 'اثاثہ شامل کریں') : appText(context, 'Edit Asset', 'اثاثے میں ترمیم کریں'),
      builder: (_) => AssetPurchaseEntryForm(asset: asset),
    );

    if (saved == true && mounted) {
      await _loadData(showLoading: false);
      if (mounted) _message('Asset updated successfully.');
    }
  }

  Future<void> _updateValuation(AssetsModel asset) async {
    if (asset.id == null) return;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => AssetValuationEntryForm(asset: asset),
    );
    if (saved == true) {
      await _loadData(showLoading: false);
      if (mounted) _message('Asset valuation updated.');
    }
  }

  Future<void> _sellAsset(AssetsModel asset) async {
    if (asset.id == null) return;
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => AssetSaleEntryForm(
        asset: asset,
        wallets: _wallets,
        parties: _parties,
        onCreateParty: _createParty,
      ),
    );
    if (result == null) return;
    try {
      await _service.sellAsset(
        assetId: asset.id!,
        salePrice: result['price'] as double,
        saleDate: result['date'] as DateTime,
        saleWalletId: result['walletId'] as int,
        paymentType: result['paymentType'] as String,
        partyId: result['partyId'] as int?,
        walletAmount: result['walletAmount'] as double?,
        walletCurrency: result['walletCurrency'] as String?,
        exchangeRate: (result['exchangeRate'] as num?)?.toDouble() ?? 1.0,
        isManualRate: result['isManualRate'] as bool? ?? false,
      );
      await _loadData(showLoading: false);
      _message('Asset sold successfully.');
    } catch (e) {
      _message('Error selling asset: $e');
    }
  }

  Future<void> _deleteAsset(AssetsModel asset) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(appText(context, 'Delete Asset', 'اثاثہ حذف کریں')),
          content: Text(
            'Are you sure you want to delete "${asset.name}"? Any linked asset loan entries and repayments will also be removed and their wallet effects reversed.',
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.pop(context, false),
              child: Text(appText(context, 'Cancel', 'منسوخ کریں')),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(context, true),
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
              ),
              child: Text(appText(context, "Delete", "حذف کریں")),
            ),
          ],
        );
      },
    );

    if (confirm != true || asset.id == null) return;

    try {
      await _service.deleteAsset(asset.id!);
      await _loadData(showLoading: false);
      _message('Asset deleted successfully.');
    } catch (e) {
      _message('Error deleting asset: $e');
    }
  }

  Widget _heroMetric(String label, String value, {Color valueColor = Colors.white}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: .82), fontSize: 10)),
        SizedBox(height: 5),
        Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: TextStyle(color: valueColor, fontSize: 13, fontWeight: FontWeight.w800)),
      ],
    );
  }

  Widget _assetAttachmentButton(IconData icon, String label, VoidCallback onPressed, Color color) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 17),
      label: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color.withValues(alpha: .35)),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  Future<void> _openAssetDetails(AssetsModel asset) async {
    final purchaseLoan = asset.linkedLoanId == null
        ? null
        : _linkedLoans[asset.linkedLoanId!];
    final saleLoan = asset.saleLinkedLoanId == null
        ? null
        : _linkedLoans[asset.saleLinkedLoanId!];
    final purchaseRepayments = purchaseLoan?.id == null
        ? <RepaymentModel>[]
        : await LoansService.getRepayments(purchaseLoan!.id!);
    final saleRepayments = saleLoan?.id == null
        ? <RepaymentModel>[]
        : await LoansService.getRepayments(saleLoan!.id!);
    if (!mounted) return;
    await financeNavigator(context).push(
      MaterialPageRoute(
        builder: (_) => AssetDetailsScreen(
          asset: asset,
          purchaseLoan: purchaseLoan,
          saleLoan: saleLoan,
          purchaseRepayments: purchaseRepayments,
          saleRepayments: saleRepayments,
          wallets: _wallets,
          parties: _parties,
          hideBalances: _hideBalances,
        ),
      ),
    );
    if (mounted) await _loadData(showLoading: false);
  }

  Future<void> _addAssetRepayment(LoansModel loan) async {
    if (loan.id == null || loan.remainingAmount <= 0) return;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => AssetLoanRepaymentEntryForm(loan: loan),
    );
    if (saved == true) {
      await _loadData(showLoading: false);
      if (mounted) {
        _message(loan.loanType == 'given'
            ? 'Payment received successfully.'
            : 'Repayment saved successfully.');
      }
    }
  }


  // Naya comparison design hai; original asset card neeche available rehta hai.
  Widget _redesignedAssetCard(AssetsModel asset, {bool isLast = false}) {
    final currency = asset.currency.toUpperCase();
    final displayedValue = asset.isSold && asset.salePrice != null
        ? asset.salePrice!
        : asset.currentValue;
    final profitLoss = displayedValue - asset.purchasePrice;
    final purchaseLoan = asset.linkedLoanId == null ? null : _linkedLoans[asset.linkedLoanId!];
    final saleLoan = asset.saleLinkedLoanId == null ? null : _linkedLoans[asset.saleLinkedLoanId!];
    final showPurchaseProgress = asset.paymentType.toLowerCase() == 'loan' && purchaseLoan != null;
    final showSaleProgress = asset.isSold &&
        asset.salePaymentType.toLowerCase() == 'loan' && saleLoan != null;
    final purchaseProgress = purchaseLoan == null || purchaseLoan.amount <= 0
        ? 0.0
        : (purchaseLoan.repaidAmount / purchaseLoan.amount).clamp(0.0, 1.0).toDouble();
    final saleProgress = saleLoan == null || saleLoan.amount <= 0
        ? 0.0
        : (saleLoan.repaidAmount / saleLoan.amount).clamp(0.0, 1.0).toDouble();
    final assetTypeIcon = <String, IconData>{
      'Property': Icons.home_work_outlined,
      'Vehicles': Icons.directions_car_outlined,
      'Gold': Icons.diamond_outlined,
      'Jewellery': Icons.watch_outlined,
      'Electronics': Icons.devices_other_outlined,
      'Investments': Icons.trending_up_rounded,
      'Livestock': Icons.pets_outlined,
      'Business': Icons.storefront_outlined,
    }[asset.assetType] ?? Icons.inventory_2_outlined;

    Widget progressSection({
      required String title,
      required String completedLabel,
      required double completed,
      required double total,
      required double remaining,
      required double progress,
      required Color color,
      required IconData icon,
    }) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface.withValues(alpha: .82),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 6),
              Expanded(child: Text(title, style: TextStyle(
                fontSize: 11.5, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurface))),
              Text('${(progress * 100).round()}%', style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w800, color: color)),
            ]),
            const SizedBox(height: 3),
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 4,
                backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            ),
            const SizedBox(height: 3),
            Row(children: [
              Expanded(child: Text('$completedLabel: $currency ${_money(completed)}',
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.onSurfaceVariant, fontWeight: FontWeight.w600))),
              const SizedBox(width: 6),
              Expanded(child: Text('${appText(context, 'Remaining', 'باقی')}: $currency ${_money(remaining)}', textAlign: TextAlign.end,
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 9, color: Theme.of(context).colorScheme.onSurfaceVariant, fontWeight: FontWeight.w600))),
            ]),
          ],
        ),
      );
    }

    return Container(
      margin: EdgeInsets.only(top: 6, bottom: isLast ? 4 : 6),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        boxShadow: const [
          BoxShadow(color: Color(0x08000000), blurRadius: 9, offset: Offset(0, 3)),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _openAssetDetails(asset),
            child: Row(children: [
              Container(
                width: 38, height: 38,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(assetTypeIcon, color: Theme.of(context).colorScheme.onPrimaryContainer, size: 21),
              ),
              const SizedBox(width: 8),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(asset.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurface)),
                const SizedBox(height: 3),
                Text('Asset Type: ${asset.assetType} • ${asset.paymentType.toUpperCase()} • ${DateFormat('dd MMM yyyy').format(asset.purchaseDate)}',
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ])),
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: asset.isSold ? Theme.of(context).colorScheme.errorContainer : Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(asset.isSold ? appText(context, 'SOLD', 'فروخت شدہ') : appText(context, 'ACTIVE', 'فعال'),
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800,
                    color: asset.isSold ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.primary)),
              ),
              PopupMenuButton<String>(
                tooltip: appText(context, 'Manage Asset', 'اثاثہ منظم کریں'),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 160),
                icon: Icon(Icons.more_vert_rounded, size: 20, color: Theme.of(context).colorScheme.onSurfaceVariant),
                onSelected: (value) {
                  if (value == 'edit' && !asset.isSold) {
                    _showAssetDialog(asset: asset);
                  } else if (value == 'valuation' && !asset.isSold) {
                    _updateValuation(asset);
                  } else if (value == 'sell' && !asset.isSold) {
                    _sellAsset(asset);
                  } else if (value == 'delete') {
                    _deleteAsset(asset);
                  }
                },
                itemBuilder: (context) => [
                  if (!asset.isSold) PopupMenuItem(value: 'edit', child: Text(appText(context, 'Edit Asset', 'اثاثے میں ترمیم کریں'))),
                  if (!asset.isSold) PopupMenuItem(value: 'valuation', child: Text(appText(context, 'Update Valuation', 'مالیت اپ ڈیٹ کریں'))),
                  if (!asset.isSold) PopupMenuItem(value: 'sell', child: Text(appText(context, 'Sell Asset', 'اثاثہ فروخت کریں'))),
                  PopupMenuItem(value: 'delete', child: Text(appText(context, 'Delete Asset', 'اثاثہ حذف کریں'))),
                ],
              ),
            ]),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
            ),
            child: Row(children: [
              Expanded(child: _assetCardMetric('Purchase Value', '$currency ${_money(asset.purchasePrice)}',
                valueColor: Theme.of(context).colorScheme.onSurface)),
              Container(width: 1, height: 31, color: Theme.of(context).colorScheme.outlineVariant),
              const SizedBox(width: 10),
              Expanded(child: _assetCardMetric(asset.isSold ? 'Sale Value' : 'Current Value',
                '$currency ${_money(displayedValue)}', valueColor: Theme.of(context).colorScheme.onSurface)),
              Container(width: 1, height: 31, color: Theme.of(context).colorScheme.outlineVariant),
              const SizedBox(width: 10),
              Expanded(child: _assetCardMetric(asset.isSold ? 'Realized P/L' : 'Unrealized P/L',
                '$currency ${_money(profitLoss)}',
                valueColor: profitLoss >= 0 ? Theme.of(context).colorScheme.tertiary : Theme.of(context).colorScheme.error)),
            ]),
          ),
          if (showPurchaseProgress || showSaleProgress) ...[
            const SizedBox(height: 7),
            if (showPurchaseProgress)
              progressSection(
                title: appText(context, 'Credit Purchase Progress', 'ادھار خریداری کی پیش رفت'),
                completedLabel: 'Paid',
                completed: purchaseLoan!.repaidAmount,
                total: purchaseLoan.amount,
                remaining: purchaseLoan.remainingAmount,
                progress: purchaseProgress,
                color: Theme.of(context).colorScheme.tertiary,
                icon: Icons.payments_outlined,
              ),
            if (showPurchaseProgress && showSaleProgress) const SizedBox(height: 6),
            if (showSaleProgress)
              progressSection(
                title: appText(context, 'Credit Sale Recovery', 'ادھار فروخت کی وصولی'),
                completedLabel: 'Received',
                completed: saleLoan!.repaidAmount,
                total: saleLoan.amount,
                remaining: saleLoan.remainingAmount,
                progress: saleProgress,
                color: Theme.of(context).colorScheme.secondary,
                icon: Icons.call_received_rounded,
              ),
          ],
          const SizedBox(height: 7),
          Row(children: [
            if (purchaseLoan != null && purchaseLoan.remainingAmount > 0)
              TextButton.icon(
                onPressed: () => _addAssetRepayment(purchaseLoan),
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.tertiary,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  minimumSize: const Size(0, 32),
                ),
                icon: const Icon(Icons.payments_outlined, size: 15),
                label: Text(appText(context, 'Pay Back', 'واپس ادا کریں'), style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
              ),
            if (saleLoan != null && saleLoan.remainingAmount > 0)
              TextButton.icon(
                onPressed: () => _addAssetRepayment(saleLoan),
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.secondary,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  minimumSize: const Size(0, 32),
                ),
                icon: const Icon(Icons.call_received_rounded, size: 15),
                label: Text(appText(context, 'Receive', 'وصول کریں'), style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
              ),
            const Spacer(),
            TextButton.icon(
              onPressed: () => _openAssetDetails(asset),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 5),
                minimumSize: const Size(0, 32),
              ),
              icon: const Icon(Icons.receipt_long_outlined, size: 16),
              label: Text(appText(context, 'View Entries', 'اندراجات دیکھیں'), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
            ),
          ]),
        ]),
      ),
    );
  }

  Widget _assetCard(AssetsModel asset, {bool isLast = false}) {
    return _redesignedAssetCard(asset, isLast: isLast);
  }

  Widget _assetCardMetric(String label, String value, {Color? valueColor}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 10.5, color: Theme.of(context).hintColor, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: valueColor ?? Theme.of(context).colorScheme.onSurface)),
      ],
    );
  }



  @override
  void initState() {
    super.initState();
    GeneralPreferences.instance.revision.addListener(_onPreferencesChanged);
    AppRefreshController.revision.addListener(_onAppDataChanged);
    _loadData();
  }

  @override
  Widget build(BuildContext context) {
    final currencies = _availableCurrencies;

    final primaryCurrency = currencies.contains('PKR')
        ? 'PKR'
        : (currencies.isNotEmpty ? currencies.first : 'PKR');
    final currentTotal = _currentValues[primaryCurrency] ?? 0;
    final purchaseTotal = _purchaseValues[primaryCurrency] ?? 0;
    final unrealized = currentTotal - purchaseTotal;
    final assetTypeItems = <Map<String, dynamic>>[
      {'name': 'Business', 'icon': Icons.storefront_outlined},
      {'name': 'Electronics', 'icon': Icons.devices_other_outlined},
      {'name': 'Gold', 'icon': Icons.diamond_outlined},
      {'name': 'Investments', 'icon': Icons.trending_up_rounded},
      {'name': 'Jewellery', 'icon': Icons.watch_outlined},
      {'name': 'Livestock', 'icon': Icons.pets_outlined},
      {'name': 'Property', 'icon': Icons.home_work_outlined},
      {'name': 'Vehicles', 'icon': Icons.directions_car_outlined},
    ];

    return Scaffold(
            body: _loading
          ? Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 16),
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                    decoration: BoxDecoration(
                      gradient: AppTheme.sectionCardGradient(context),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text('${appText(context, 'TOTAL ASSET VALUE', 'کل اثاثوں کی مالیت')}  •  $primaryCurrency',
                                style: TextStyle(color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: .82), fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .5)),
                            ),
                            IconButton(
                              tooltip: appText(context, 'View asset analytics', 'اثاثے کا تجزیہ دیکھیں'),
                              visualDensity: VisualDensity.compact,
                              constraints: const BoxConstraints.tightFor(width: 36, height: 36),
                              padding: EdgeInsets.zero,
                              onPressed: () => financeNavigator(context).push<void>(
      MaterialPageRoute(builder: (_) => AssetGraphScreen(hideBalances: _hideBalances)),
                              ),
                              icon: Icon(Icons.trending_up_rounded, color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: 0.8), size: 22),
                            ),
                          ],
                        ),
                        SizedBox(height: 5),
                        Text('$primaryCurrency ${_money(currentTotal)}',
                          style: TextStyle(color: Theme.of(context).colorScheme.onPrimary, fontSize: 25, fontWeight: FontWeight.w800)),
                        SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(child: _heroMetric('Purchase Value', '$primaryCurrency ${_money(purchaseTotal)}')),
                            Container(width: 1, height: 28, color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: .14)),
                            SizedBox(width: 14),
                            Expanded(child: _heroMetric('Unrealized P/L', '$primaryCurrency ${_money(unrealized)}', valueColor: unrealized >= 0 ? Theme.of(context).colorScheme.onPrimary : Theme.of(context).colorScheme.errorContainer)),
                          ],
                        ),

                      ],
                    ),
                  ),
                  SizedBox(height: 10),
                  SizedBox(height: 10),
                  GridView.builder(
                    itemCount: assetTypeItems.length,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 4, crossAxisSpacing: 7, mainAxisSpacing: 7, childAspectRatio: 1.70),
                    itemBuilder: (context, index) {
                      final item = assetTypeItems[index];
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => setState(() => _selectedAssetType = _selectedAssetType == item['name'] ? null : item['name'] as String),
                        child: Container(
                          decoration: BoxDecoration(color: _selectedAssetType == item['name'] ? Theme.of(context).colorScheme.primaryContainer : Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: _selectedAssetType == item['name'] ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.outlineVariant, width: _selectedAssetType == item['name'] ? 1.5 : 1)),
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Icon(item['icon'] as IconData, color: Theme.of(context).colorScheme.primary, size: 19),
                            SizedBox(height: 2),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 2),
                              child: Text(item['name'] as String, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700)),
                            ),
                          ]),
                        ),
                      );
                    },
                  ),
                  SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                _selectedAssetType == null ? 'My Assets' : '${_selectedAssetType!} Assets',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '(${_visibleAssets.where((a) => !a.isSold).length} ${appText(context, 'Active', 'فعال')})',
                              style: TextStyle(color: Theme.of(context).colorScheme.primary, fontSize: 11, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        onPressed: _showParties,
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                          minimumSize: const Size(0, 32),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                          textStyle: TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.people_alt_outlined, size: 16),
                            const SizedBox(width: 3),
                            Text('${appText(context, 'Parties', 'پارٹیاں')} (${_parties.length})'),
                          ],
                        ),
                      ),
                    ],
                  ),
                  SizedBox(
                    height: 38,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          appText(context, "Show Sold Assets", "فروخت شدہ اثاثے دکھائیں"),
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        Transform.scale(
                          scale: 0.82,
                          child: Switch(
                            value: _showSold,
                            onChanged: (value) {
                              setState(() => _showSold = value);
                              _loadData();
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_visibleAssets.isEmpty)
                    Column(children: [
                      Icon(Icons.inventory_2_outlined, size: 48, color: Theme.of(context).colorScheme.primary),
                      SizedBox(height: 10),
                      Text(_selectedAssetType == null ? appText(context, 'No assets added yet.', 'ابھی کوئی اثاثہ شامل نہیں کیا گیا۔') : '${appText(context, 'No', 'نہیں')} ${_selectedAssetType!} ${appText(context, 'assets found.', 'اثاثے ملے۔')}', style: TextStyle(fontWeight: FontWeight.w700)),
                    ])
                  else
                    ..._visibleAssets.asMap().entries.map((entry) =>
                      _assetCard(entry.value, isLast: entry.key == _visibleAssets.length - 1)),
                ],
              ),
            ),
    );
  }
}


/// Selected asset ki details, linked entries aur available actions show karta hai.
class AssetDetailsScreen extends StatelessWidget {
  final AssetsModel asset;
  final LoansModel? purchaseLoan;
  final LoansModel? saleLoan;
  final List<RepaymentModel> purchaseRepayments;
  final List<RepaymentModel> saleRepayments;
  final List<Map<String, dynamic>> wallets;
  final List<Map<String, dynamic>> parties;
  final bool hideBalances;

  const AssetDetailsScreen({
    super.key,
    required this.asset,
    required this.purchaseLoan,
    required this.saleLoan,
    required this.purchaseRepayments,
    required this.saleRepayments,
    required this.wallets,
    required this.parties,
    required this.hideBalances,
  });

  String _money(double value) => hideBalances ? '••••••' : NumberFormat('#,##0.00').format(value);

  String _walletName(int? id) {
    if (id == null) return 'Wallet';
    for (final wallet in wallets) {
      if ((wallet['id'] as num).toInt() == id) return wallet['name'].toString();
    }
    return 'Wallet';
  }

  String _partyName(int? id) {
    if (id == null) return 'Party';
    for (final party in parties) {
      if ((party['id'] as num).toInt() == id) return party['name'].toString();
    }
    return 'Party';
  }

  Widget _detailRow(context, String title, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(title, style: TextStyle(color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: .82), fontSize: 11))),
        const SizedBox(width: 12),
        Expanded(child: Text(value, textAlign: TextAlign.end, style: TextStyle(color: Theme.of(context).colorScheme.onPrimary, fontSize: 11, fontWeight: FontWeight.w600))),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final currency = asset.currency.toUpperCase();
    final events = <Map<String, dynamic>>[
      {
        'date': asset.purchaseDate,
        'title': 'Asset Purchased',
        'subtitle': asset.paymentType.toLowerCase() == 'loan'
            ? 'Loan taken from ${_partyName(asset.partyId)}'
            : 'Paid from ${_walletName(asset.walletId)}',
        'amount': asset.purchasePrice,
        'type': 'debit',
        'icon': Icons.shopping_bag_outlined,
      },
      if (asset.isSold && asset.saleDate != null)
        {
          'date': asset.saleDate!,
          'title': 'Asset Sold',
          'subtitle': asset.salePaymentType.toLowerCase() == 'loan'
              ? 'Sold on credit to ${_partyName(asset.salePartyId)}'
              : 'Received in ${_walletName(asset.saleWalletId ?? asset.walletId)}',
          'amount': asset.salePrice ?? 0.0,
          'wallet_amount': asset.saleWalletAmount,
          'wallet_currency': asset.saleWalletCurrency,
          'exchange_rate': asset.saleExchangeRate,
          'type': 'credit',
          'icon': Icons.sell_outlined,
        },
      ...purchaseRepayments.map((payment) => {
        'date': DateTime.tryParse(payment.repaymentDate) ?? DateTime.now(),
        'title': 'Loan Repayment',
        'subtitle': '${_walletName(payment.walletId)} • ${payment.notes.isEmpty ? 'Payment to ${_partyName(purchaseLoan?.partyId)}' : payment.notes}',
        'amount': payment.amount,
        'wallet_amount': payment.walletAmount,
        'wallet_currency': payment.walletCurrency,
        'exchange_rate': payment.exchangeRate,
        'type': 'debit',
        'icon': Icons.payments_outlined,
      }),
      ...saleRepayments.map((payment) => {
        'date': DateTime.tryParse(payment.repaymentDate) ?? DateTime.now(),
        'title': 'Payment Received',
        'subtitle': '${_walletName(payment.walletId)} • ${payment.notes.isEmpty ? 'Received from ${_partyName(saleLoan?.partyId)}' : payment.notes}',
        'amount': payment.amount,
        'wallet_amount': payment.walletAmount,
        'wallet_currency': payment.walletCurrency,
        'exchange_rate': payment.exchangeRate,
        'type': 'credit',
        'icon': Icons.call_received_rounded,
      }),
    ];
    events.sort((a, b) => (b['date'] as DateTime).compareTo(a['date'] as DateTime));
    final currentValue = asset.isSold && asset.salePrice != null ? asset.salePrice! : asset.currentValue;
    final profitLoss = currentValue - asset.purchasePrice;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        title: Text(appText(context, 'Asset Details', 'اثاثے کی تفصیلات'), style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 12, AppPagePadding.defaultHorizontal, 16),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: AppTheme.sectionCardGradient(context),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [BoxShadow(color: Theme.of(context).colorScheme.primary.withValues(alpha: .14), blurRadius: 14, offset: const Offset(0, 6))],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(width: 42, height: 42,
                    decoration: BoxDecoration(color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: .14), borderRadius: BorderRadius.circular(13)),
                    child: Icon(Icons.inventory_2_outlined, color: Theme.of(context).colorScheme.onPrimary, size: 23)),
                  const SizedBox(width: 11),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(asset.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Theme.of(context).colorScheme.onPrimary, fontSize: 17, fontWeight: FontWeight.w800)),
                    Text(
                      'Asset Type: ${asset.assetType}${asset.paymentType.toLowerCase() == 'loan' ? ' • ${_partyName(asset.partyId)}' : ''} • ${DateFormat('dd MMM yyyy').format(asset.purchaseDate)}',
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: .82), fontSize: 11),
                    ),
                  ])),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: .16),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(asset.isSold ? appText(context, 'Sold', 'فروخت شدہ') : appText(context, 'Active', 'فعال'),
                      style: TextStyle(color: Theme.of(context).colorScheme.onPrimary, fontSize: 10, fontWeight: FontWeight.w700)),
                  ),
                ]),
                const SizedBox(height: 10),
                Text(appText(context, 'CURRENT ASSET VALUE', 'موجودہ اثاثوں کی مالیت'), style: TextStyle(color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: .82), fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: .5)),
                const SizedBox(height: 4),
                Text('$currency ${_money(currentValue)}', style: TextStyle(color: Theme.of(context).colorScheme.onPrimary, fontSize: 24, fontWeight: FontWeight.w800)),
                const SizedBox(height: 9),
                Row(children: [
                  Expanded(child: _metric(context, 'Purchase Value', '$currency ${_money(asset.purchasePrice)}')),
                  Container(width: 1, height: 30, color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: .14)),
                  const SizedBox(width: 14),
                  Expanded(child: _metric(context, asset.isSold ? 'Realized P/L' : 'Unrealized P/L',
                    '$currency ${_money(profitLoss)}', color: profitLoss >= 0 ? Theme.of(context).colorScheme.onPrimary : Theme.of(context).colorScheme.errorContainer)),
                ]),
                const SizedBox(height: 10),
                _detailRow(context, 'Purchase Payment Type', asset.paymentType),
                if (asset.paymentType.toLowerCase() == 'loan')
                  _detailRow(context, 'Payable Party', _partyName(asset.partyId)),
                _detailRow(context, 'Purchase Wallet', asset.paymentType.toLowerCase() == 'loan' ? 'Loan (no initial wallet debit)' : _walletName(asset.walletId)),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(children: [
            Expanded(child: Text(appText(context, 'Related Entries', 'متعلقہ اندراجات'), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurface))),
            Text('${events.length} ${appText(context, 'entries', 'اندراجات')}', style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor, fontWeight: FontWeight.w600)),
          ]),
          const SizedBox(height: 9),
          if (events.isEmpty)
            Container(
              margin: const EdgeInsets.only(bottom: 4),
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(16)),
              child: Center(child: Text(appText(context, 'No entries found for this asset.', 'اس اثاثے کے لیے کوئی اندراج نہیں ملا۔'))),
            )
          else
            ...events.asMap().entries.map((entry) {
              final event = entry.value;
              final isLast = entry.key == events.length - 1;
              final isCredit = event['type'] == 'credit';
              final amount = event['amount'] as double;
              final date = event['date'] as DateTime;
              return Container(
                margin: EdgeInsets.only(bottom: isLast ? 4 : 8),
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
                decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: Theme.of(context).colorScheme.outlineVariant)),
                child: Row(children: [
                  Container(width: 40, height: 40,
                    decoration: BoxDecoration(color: isCredit ? Theme.of(context).colorScheme.primaryContainer : Theme.of(context).colorScheme.errorContainer, borderRadius: BorderRadius.circular(12)),
                    child: Icon(event['icon'] as IconData, color: isCredit ? Theme.of(context).colorScheme.secondary : Theme.of(context).colorScheme.tertiary, size: 20)),
                  const SizedBox(width: 11),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(event['title'] as String, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurface)),
                    const SizedBox(height: 3),
                    Text(event['subtitle'] as String, maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10.5, color: Theme.of(context).hintColor)),
                    const SizedBox(height: 3),
                    Text(DateFormat('dd MMM yyyy').format(date),
                      style: TextStyle(fontSize: 10, color: Theme.of(context).hintColor)),
                  ])),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('${isCredit ? '+' : '−'}$currency ${_money(amount)}',
                        textAlign: TextAlign.end,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800,
                          color: isCredit ? Theme.of(context).colorScheme.secondary : Theme.of(context).colorScheme.tertiary)),
                      if (event['wallet_amount'] is num &&
                          (event['wallet_currency']?.toString().toUpperCase() ?? currency) != currency) ...[
                        const SizedBox(height: 2),
                        Text(
                          '${event['wallet_currency']} ${_money((event['wallet_amount'] as num).toDouble())}',
                          textAlign: TextAlign.end,
                          style: TextStyle(fontSize: 10, color: Theme.of(context).hintColor),
                        ),
                        if (event['exchange_rate'] is num && (event['exchange_rate'] as num).toDouble() > 0)
                          Text(
                            'Rate: 1 $currency = ${event['wallet_currency']} ${((event['exchange_rate'] as num).toDouble()).toStringAsFixed(4)}',
                            textAlign: TextAlign.end,
                            style: TextStyle(fontSize: 9, color: Theme.of(context).hintColor),
                          ),
                      ],
                    ],
                  ),
                ]),
              );
            }),
        ],
      ),
    );
  }

  Widget _metric(context, String label, String value, {Color? color}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: TextStyle(color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: .82), fontSize: 10)),
      const SizedBox(height: 4),
      Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
        style: TextStyle(color: color ?? Theme.of(context).colorScheme.onPrimary, fontSize: 13, fontWeight: FontWeight.w800)),
    ],
  );
}
