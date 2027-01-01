
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:my_finance/modules/finance/utils/finance_icon_resolver.dart';
import 'package:my_finance/modules/finance/navigation/finance_navigation.dart';
import 'package:my_finance/app/theme/app_theme.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart';
import 'package:my_finance/core/files/attachment_service.dart';
import 'package:my_finance/core/preferences/general_preferences.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';


import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/finance/models/finance_category.dart';
import 'package:my_finance/modules/finance/models/assets_model.dart';
import 'package:my_finance/modules/finance/models/loans_model.dart';
import 'package:my_finance/modules/finance/models/repayment_model.dart';
import 'package:my_finance/modules/finance/models/recurring_transaction_model.dart';
import 'package:my_finance/modules/finance/services/category_service.dart';
import 'package:my_finance/modules/finance/services/transactions_service.dart';
import 'package:my_finance/modules/finance/services/assets_service.dart';
import 'package:my_finance/modules/finance/services/loans_service.dart';
import 'package:my_finance/modules/finance/services/whatsapp_message_settings_service.dart';
import 'package:my_finance/modules/finance/services/bank_qr_setup_service.dart';
import 'package:my_finance/modules/finance/services/party_service.dart';
import 'package:my_finance/modules/finance/services/recurring_transaction_service.dart';
import 'package:my_finance/modules/finance/screens/recurring_transactions_screen.dart';
import 'package:my_finance/shared/widgets/attachment_section.dart';
import 'package:my_finance/shared/widgets/shared_app_bar_actions.dart';

/// Displays and filters the Finance ledger, with access to transaction entry and details.
/// Ledger writes are delegated to TransactionsService and related domain services.
class TransactionsScreen extends StatefulWidget {
  final int? walletId;
  final String? walletName;
  final bool showAllTransactions;
  final bool showAppBar;

  const TransactionsScreen({super.key, this.walletId, this.walletName, this.showAllTransactions = false, this.showAppBar = true});

  @override
  State<TransactionsScreen> createState() =>
      _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  List<Map<String, dynamic>> transactions = [];
  Map<String, dynamic>? walletInfo;
  bool loading = false;
  bool _refreshInProgress = false;
  bool _refreshPending = false;
  bool hideBalances = false;
  String numberFormat = '1,234.56';
  String dateFormat = 'dd/MM/yyyy';
  String weekStart = 'Monday';
  String selectedFilter = 'all';
  int currentPage = 0;

  @override
  void initState() {
    super.initState();
    GeneralPreferences.instance.revision.addListener(_onPreferencesChanged);
    AppRefreshController.revision.addListener(_onAppDataChanged);
    loadTransactions();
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
      await loadTransactions(showLoading: false);
    } finally {
      _refreshInProgress = false;
      if (mounted && _refreshPending) {
        _refreshPending = false;
        _refreshInBackground();
      }
    }
  }

  void _onPreferencesChanged() {
    if (mounted) loadTransactions(showLoading: false);
  }

  @override
  void dispose() {
    GeneralPreferences.instance.revision.removeListener(_onPreferencesChanged);
    AppRefreshController.revision.removeListener(_onAppDataChanged);
    super.dispose();
  }

  Future<void> loadTransactions({bool showLoading = false}) async {
    if (mounted && showLoading) setState(() => loading = true);

    try {
      final initialResults = await Future.wait<dynamic>([
        GeneralPreferences.instance.hideBalances,
        GeneralPreferences.instance.numberFormat,
        GeneralPreferences.instance.dateFormat,
        GeneralPreferences.instance.weekStart,
        TransactionsService.getTransactions(walletId: widget.walletId),
        AssetsService().getAssets(),
        LoansService.getLoans(),
        PartyService.getParties(),
        RecurringTransactionService().getRecurringTransactions(activeOnly: true),
        WalletService.getWalletCurrencyMap(),
        if (widget.walletId != null) WalletService.getWallet(widget.walletId!),
      ]);
      final hide = initialResults[0] as bool;
      final number = initialResults[1] as String;
      final date = initialResults[2] as String;
      final week = initialResults[3] as String;
      final result = initialResults[4] as List<Map<String, dynamic>>;
      final assetModels = initialResults[5] as List<AssetsModel>;
      final loanModels = initialResults[6] as List<LoansModel>;
      final loanParties = initialResults[7] as List<Map<String, dynamic>>;
      final recurringItems = initialResults[8] as List<RecurringTransactionModel>;
      final currencyByWallet = initialResults[9] as Map<int, String>;
      final wallet = widget.walletId == null
          ? null
          : initialResults[10] as Map<String, dynamic>?;

      final repaymentLoanIds = loanModels
          .map((loan) => loan.id)
          .whereType<int>()
          .toSet();
      final adjustmentLoanIds = loanModels
          .where((loan) => !loan.isAssetLinked)
          .map((loan) => loan.id)
          .whereType<int>()
          .toSet();
      final detailResults = await Future.wait<dynamic>([
        LoansService.getRepaymentsForLoans(repaymentLoanIds),
        LoansService.getLoanAdjustmentsForLoans(adjustmentLoanIds),
      ]);
      final repaymentsByLoan =
          detailResults[0] as Map<int, List<RepaymentModel>>;
      final adjustmentsByLoan =
          detailResults[1] as Map<int, List<Map<String, dynamic>>>;

      // Existing Others filter mein asset aur loan activity bhi include karein.
      // Ye source records read-only hain; wallet transactions editable rehti hain.
      final partyNames = <int, String>{
        for (final party in loanParties)
          if (party['id'] is num) (party['id'] as num).toInt(): party['name']?.toString() ?? 'Unknown Party',
      };
      final assetNames = <int, String>{
        for (final asset in assetModels)
          if (asset.id != null) asset.id!: asset.name,
      };
      final otherRows = <Map<String, dynamic>>[];
      for (final asset in assetModels) {
        otherRows.add({
          'id': 'asset_purchase_${asset.id}',
          'source_record': true,
          'asset_entry': true,
          'asset_action': 'purchase',
          'asset_id': asset.id,
          'asset_name': asset.name,
          'asset_description': asset.description,
          'asset_notes': asset.notes,
          'party_id': asset.partyId,
          'party_name': asset.partyId == null ? null : (partyNames[asset.partyId] ?? 'Unknown Party'),
          'type': 'asset',
          'amount': asset.purchasePrice,
          'wallet_id': asset.walletId,
          'category': asset.AssetType,
          'note': 'Purchased: ${asset.name}',
          'date': asset.purchaseDate.toIso8601String(),
          'wallet_currency': asset.currency,
          'payment_type': asset.paymentType,
        });
        if (asset.isSold && asset.salePrice != null && asset.saleDate != null) {
          otherRows.add({
            'id': 'asset_sale_${asset.id}',
            'source_record': true,
            'asset_entry': true,
            'asset_action': 'sale',
            'asset_id': asset.id,
            'asset_name': asset.name,
            'asset_description': asset.description,
            'asset_notes': asset.notes,
            'party_id': asset.salePartyId,
            'party_name': asset.salePartyId == null ? null : (partyNames[asset.salePartyId] ?? 'Unknown Party'),
            'type': 'asset',
            'amount': asset.saleWalletAmount ?? asset.salePrice,
            'wallet_id': asset.saleWalletId ?? asset.walletId,
            'category': asset.AssetType,
            'note': 'Sold: ${asset.name}',
            'date': asset.saleDate!.toIso8601String(),
            'wallet_currency': asset.saleWalletCurrency,
            'payment_type': asset.salePaymentType,
          });
        }
      }
      for (final loan in loanModels) {
        // Asset-linked loans asset ki purchase/sale row se represent hote hain,
        // lekin unki repayments Others transaction filter mein phir bhi show honi chahiye.
        final isAssetLinked =
            loan.sourceType == 'asset_purchase' || loan.sourceType == 'asset_sale';
        if (!isAssetLinked) {
          otherRows.add({
            'id': 'loan_${loan.id}',
            'loan_id': loan.id,
            'loan_entry': true,
            'source_record': true,
            'type': 'loan',
            'amount': loan.amount,
            'remaining_amount': loan.remainingAmount,
            'wallet_id': loan.walletId,
            'party_id': loan.partyId,
            'party_name': loan.partyId == null ? '—' : (partyNames[loan.partyId] ?? 'Unknown Party'),
            'loan_type': loan.loanType,
            'lending_date': loan.lendingDate,
            'due_date': loan.dueDate,
            'status': loan.status,
            'description': loan.description,
            'category': loan.loanType == 'given' ? 'Loan Given' : 'Loan Taken',
            'note': loan.notes,
            'date': loan.createdAt,
            'wallet_currency': loan.currency,
          });
        }
        if (loan.id != null) {
          final repayments = repaymentsByLoan[loan.id!] ?? const <RepaymentModel>[];
          for (final repayment in repayments) {
            otherRows.add({
              'id': 'loan_repayment_${repayment.id}',
              'source_record': true,
              'loan_repayment_entry': true,
              'repayment_id': repayment.id,
              'loan_id': loan.id,
              'party_id': loan.partyId,
              'party_name': loan.partyId == null ? '—' : (partyNames[loan.partyId] ?? 'Unknown Party'),
              'loan_type': loan.loanType,
              'asset_loan_repayment_entry': loan.isAssetLinked,
              'asset_name': loan.isAssetLinked && loan.sourceId != null
                  ? (assetNames[loan.sourceId!] ?? 'Asset')
                  : null,
              'type': 'loan',
              // Wallet history mein exact saved wallet-side snapshot use karein.
              // Loan/Asset Details repayment.amount ko loan currency mein hi use karte hain.
              'amount': repayment.walletAmount,
              'wallet_id': repayment.walletId,
              'category': loan.loanType == 'given' ? 'Loan Collection' : 'Loan Repayment',
              'description': loan.loanType == 'given' ? 'Loan Collection' : 'Loan Repayment',
              'date': repayment.createdAt,
              'repayment_date': repayment.repaymentDate,
              'created_at': repayment.createdAt,
              'payment_method': repayment.paymentMethod,
              'note': repayment.notes,
              'wallet_currency': repayment.walletCurrency,
              'original_currency': loan.currency,
              'original_amount': repayment.amount,
              'exchange_rate': repayment.exchangeRate,
            });
          }
          if (!loan.isAssetLinked && loan.id != null) {
            final adjustments = adjustmentsByLoan[loan.id!] ?? const <Map<String, dynamic>>[];
            for (final adjustment in adjustments) {
              final actionType = adjustment['action_type']?.toString().toLowerCase() ?? '';
              otherRows.add({
                'id': 'loan_adjustment_${adjustment['id']}',
                'source_record': true,
                'loan_adjustment_entry': true,
                'loan_adjustment_type': actionType,
                'adjustment_id': adjustment['id'],
                'loan_id': loan.id,
                'party_id': loan.partyId,
                'party_name': loan.partyId == null ? '—' : (partyNames[loan.partyId] ?? 'Unknown Party'),
                'loan_type': loan.loanType,
                'type': 'loan',
                'amount': adjustment['amount'],
                'wallet_id': adjustment['wallet_id'],
                'category': actionType == 'increase' ? 'Increase' : 'Interest',
                'description': actionType == 'increase' ? 'Loan Increase' : 'Loan Interest',
                'date': adjustment['action_date'],
                'note': adjustment['notes'],
                'wallet_currency': loan.currency,
              });
            }
          }
        }
      }
      if (widget.walletId != null) {
        // Loan-financed asset purchase/sale source records hain, wallet cash flows nahi.
        // Inhein global Others list mein rakhein, lekin wallet-specific history se hide karein.
        otherRows.removeWhere((row) =>
            row['wallet_id'] != widget.walletId ||
            (row['type'] == 'asset' &&
                row['payment_type']?.toString().trim().toLowerCase() == 'loan'));
      }
      // Upcoming recurring schedules sirf display ke liye hain; ye balances affect nahi karte.
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final scheduledRows = <Map<String, dynamic>>[];
      for (final schedule in recurringItems) {
        final nextDate = schedule.nextRunDate;
        if (nextDate == null) continue;
        final scheduledDate = DateTime(nextDate.year, nextDate.month, nextDate.day);
        if (!scheduledDate.isAfter(today)) continue;
        if (widget.walletId != null && schedule.walletId != widget.walletId && schedule.toWalletId != widget.walletId) continue;
        scheduledRows.add({
          'id': schedule.id,
          'is_scheduled': true,
          'type': schedule.type[0].toUpperCase() + schedule.type.substring(1).toLowerCase(),
          'amount': schedule.amount,
          'transfer_fee': schedule.transferFee,
          'wallet_id': schedule.walletId,
          'to_wallet_id': schedule.toWalletId,
          'category': schedule.category ?? '',
          'note': schedule.note.trim().isNotEmpty ? schedule.note : schedule.title,
          'date': DateFormat('yyyy-MM-dd').format(scheduledDate),
          'wallet_currency': currencyByWallet[schedule.walletId] ?? '',
          'frequency': schedule.frequency,
        });
      }

      if (!mounted) return;

      setState(() {
        transactions = [...result, ...scheduledRows, ...otherRows];
        walletInfo = wallet;
        hideBalances = hide;
        numberFormat = number;
        dateFormat = date;
        weekStart = week;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() => loading = false);

      if (showLoading) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${appText(context, 'Error', 'Error')}: $e')),
        );
      }
    }
  }


  Future<void> adjustWalletBalance() async {
    final wallet = walletInfo;
    if (wallet == null) return;
    final controller = TextEditingController(
      text: (wallet['balance'] as num).toStringAsFixed(2),
    );
    final newBalance = await showDialog<double>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(appText(context, 'Adjust Balance', 'بیلنس ایڈجسٹ کریں')),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
          decoration: InputDecoration(
            labelText: appText(context, 'New balance', 'نیا بیلنس'),
            prefixText: '${wallet['currency']} ',
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(appText(context, 'Cancel', 'Cancel')),
          ),
          FilledButton(
            onPressed: () {
              final value = double.tryParse(controller.text.trim());
              if (value == null || !value.isFinite) return;
              Navigator.pop(dialogContext, value);
            },
            child: Text(appText(context, 'Save', 'Save')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (newBalance == null) return;
    try {
      await WalletService.updateWallet(
        id: (wallet['id'] as num).toInt(),
        name: wallet['name'] as String,
        type: wallet['type'] as String,
        customType: wallet['custom_type'] as String?,
        currency: wallet['currency'] as String,
        requestedCurrentBalance: newBalance,
        accountHolder: wallet['account_holder'] as String?,
        accountNoIban: wallet['account_no_iban'] as String?,
        swiftBicCode: wallet['swift_bic_code'] as String?,
        localBankCode: wallet['local_bank_code'] as String?,
        iconCode: (wallet['icon_code'] as num).toInt(),
        excludeTotal: (wallet['exclude_total'] as num? ?? 0).toInt() == 1,
      );
      await loadTransactions(showLoading: false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(appText(context, 'Balance adjusted. Adjustment transaction added.', 'بیلنس ایڈجسٹ ہو گیا۔ ایڈجسٹمنٹ کا لین دین شامل کر دیا گیا۔'))),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Widget _buildWalletSummaryCard() {
    final wallet = walletInfo;
    if (widget.walletId == null || wallet == null) return const SizedBox.shrink();
    final currency = wallet['currency']?.toString() ?? '';
    final balance = (wallet['balance'] as num?)?.toDouble() ?? 0;
    final iconCode = (wallet['icon_code'] as num?)?.toInt() ??
        Icons.account_balance_wallet_outlined.codePoint;
    return Container(
      margin: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 4),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: AppTheme.sectionCardGradient(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(FinanceIconResolver.fromCodePoint(iconCode),
                color: Theme.of(context).colorScheme.onPrimary, size: 25),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(wallet['name']?.toString() ?? appText(context, 'Wallet', 'Wallet'),
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onPrimary)),
                const SizedBox(height: 4),
                Text(hideBalances ? '${currency} ••••••' : '${currency} ${money(balance, conceal: false)}',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700,
                        color: Theme.of(context).colorScheme.onPrimary)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.tonal(
            onPressed: adjustWalletBalance,
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.onPrimary,
              foregroundColor: Theme.of(context).colorScheme.primary,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
              visualDensity: VisualDensity.compact,
            ),
            child: Text(appText(context, 'Adjust Balance', 'Adjust Balance'), style: TextStyle(fontSize: 11.5)),
          ),
        ],
      ),
    );
  }

  String money(dynamic amount, {bool conceal = true}) {
    if (conceal && hideBalances) return '••••••';
    final locale = numberFormat == '1.234,56' ? 'de_DE' : 'en_US';
    return NumberFormat('#,##0.00', locale).format((amount as num).toDouble());
  }

  String displayDate(dynamic value) {
    final parsed = DateTime.tryParse(value?.toString() ?? '');
    return parsed == null ? (value?.toString() ?? '') : DateFormat(dateFormat).format(parsed);
  }

  String normalizeType(String type) {
    return type.trim().toLowerCase();
  }

  Future<void> _editAdjustmentTransaction(Map<String, dynamic> item) async {
    final controller = TextEditingController(
      text: ((item['balance_delta'] as num?)?.toDouble() ?? 0).toStringAsFixed(2),
    );
    final noteController = TextEditingController(text: item['note']?.toString() ?? '');
    DateTime selectedDate = DateTime.tryParse(item['date']?.toString() ?? '') ?? DateTime.now();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, updateDialog) => AlertDialog(
          title: Text(appText(context, 'Edit Adjustment', 'ایڈجسٹمنٹ میں ترمیم کریں')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                controller: controller,
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                decoration: InputDecoration(
                  labelText: appText(context, 'Balance change (+ / -)', 'بیلنس میں تبدیلی (+ / -)'),
                  helperText: appText(context, 'Use + to increase and - to decrease the wallet balance', 'Use + to increase and - to decrease the wallet balance'),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: noteController,
                decoration: InputDecoration(labelText: appText(context, 'Description', 'تفصیل'), border: OutlineInputBorder()),
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(appText(context, 'Transaction Date', 'Transaction Date')),
                subtitle: Text(DateFormat(dateFormat).format(selectedDate)),
                trailing: Icon(Icons.calendar_month),
                onTap: () async {
                  final date = await showDatePicker(
                    context: context,
                    initialDate: selectedDate,
                    locale: weekStart == 'Sunday' ? const Locale('en', 'US') : const Locale('en', 'GB'),
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                  if (date != null) updateDialog(() => selectedDate = date);
                },
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(appText(context, 'Cancel', 'Cancel'))),
            FilledButton(
              onPressed: () async {
                final delta = double.tryParse(controller.text.trim());
                if (delta == null || !delta.isFinite || delta == 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(appText(context, 'Enter a valid non-zero balance change.', 'بیلنس میں صفر سے مختلف درست تبدیلی درج کریں۔'))),
                  );
                  return;
                }
                try {
                  await TransactionsService.updateAdjustmentTransaction(
                    id: item['id'] as int,
                    balanceDelta: delta,
                    note: noteController.text.trim(),
                    date: selectedDate.toIso8601String(),
                  );
                  if (dialogContext.mounted) Navigator.pop(dialogContext, true);
                } catch (e) {
                  if (dialogContext.mounted) {
                    ScaffoldMessenger.of(dialogContext).showSnackBar(SnackBar(content: Text('$e')));
                  }
                }
              },
              child: Text(appText(context, 'Save Changes', 'Save Changes')),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    noteController.dispose();
    if (result == true) await loadTransactions(showLoading: false);
  }

  Future<void> editTransaction(
    Map<String, dynamic> item,
  ) async {
    final wallets = await WalletService.getWallets(includeArchived: true);

    if (!mounted) return;

    if (wallets.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(appText(context, "No wallets available.", "No wallets available."))),
      );
      return;
    }

    final type = normalizeType(item['type'] as String);
    if (type == 'adjustment') {
      await _editAdjustmentTransaction(item);
      return;
    }

    if (!['income', 'expense', 'transfer'].contains(type)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(appText(context, "Unknown transaction type.", "Unknown transaction type."))),
      );
      return;
    }

    final categories = type == 'transfer'
        ? <FinanceCategory>[]
        : await CategoryService.getCategories(type);

    if (!mounted) return;

    final amountController = TextEditingController(
      text: money(item['amount'], conceal: false),
    );

    final descriptionController = TextEditingController(
      text: item['description']?.toString() ?? '',
    );
    final noteController = TextEditingController(
      text: item['note']?.toString() ?? '',
    );

    int? walletId = item['wallet_id'] as int?;
    int? toWalletId = item['to_wallet_id'] as int?;
    String? category = item['category']?.toString();

    DateTime selectedDate =
        DateTime.tryParse(item['date']?.toString() ?? '') ??
            DateTime.now();

    if (!wallets.any((a) => a['id'] == walletId)) {
      walletId = wallets.first['id'] as int;
    }

    if (type == 'transfer' &&
        !wallets.any((a) => a['id'] == toWalletId)) {
      toWalletId = null;
    }

    InputDecoration editFieldDecoration(String label) => InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          constraints: const BoxConstraints(minHeight: 48, maxHeight: 48),
        );

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, updateDialog) {
            final availableDestinations = wallets
                .where((a) => a['id'] != walletId)
                .toList();

            return AlertDialog(
              title: Text(appText(context, 'Edit Transaction', 'لین دین میں ترمیم کریں')),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: amountController,
                      keyboardType:
                          const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: editFieldDecoration(appText(context, "Amount", "Amount")),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<int>(
                      value: walletId,
                      isExpanded: true,
                      decoration: editFieldDecoration(
                        type == 'transfer'
                            ? appText(context, "From Wallet", "From Wallet")
                            : appText(context, "Wallet", "Wallet"),
                      ),
                      items: wallets.map((wallet) {
                        return DropdownMenuItem<int>(
                          value: wallet['id'] as int,
                          child: Text(
                            '${wallet['name']} (${wallet['currency']})',
                          ),
                        );
                      }).toList(),
                      onChanged: (value) {
                        updateDialog(() {
                          walletId = value;
                          if (toWalletId == walletId) {
                            toWalletId = null;
                          }
                        });
                      },
                    ),
                    if (type == 'transfer') ...[
                      const SizedBox(height: 10),
                      DropdownButtonFormField<int>(
                        value: toWalletId,
                        isExpanded: true,
                        decoration: editFieldDecoration(appText(context, "Destination Wallet", "Destination Wallet")),
                        items: availableDestinations.map((wallet) {
                          return DropdownMenuItem<int>(
                            value: wallet['id'] as int,
                            child: Text(
                              '${wallet['name']} (${wallet['currency']})',
                            ),
                          );
                        }).toList(),
                        onChanged: (value) {
                          updateDialog(() {
                            toWalletId = value;
                          });
                        },
                      ),
                    ],
                    if (type != 'transfer') ...[
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String?>(
                        value: categories.any(
                          (c) => c.name == category,
                        )
                            ? category
                            : null,
                        isExpanded: true,
                        decoration: editFieldDecoration(appText(context, "Category", "Category")),
                        items: [
                          DropdownMenuItem<String?>(
                            value: null,
                            child: Text(appText(context, "No category", "No category")),
                          ),
                          ...categories.map((category) {
                            return DropdownMenuItem<String?>(
                              value: category.name,
                              child: Row(
                                children: [
                                  Icon(
                                    FinanceIconResolver.fromCodePoint(
                                      int.tryParse(category.icon) ?? 0,
                                    ),
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      category.name,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ],
                        onChanged: (value) {
                          updateDialog(() {
                            category = value;
                          });
                        },
                      ),
                    ],
                    const SizedBox(height: 10),
                    TextField(
                      controller: descriptionController,
                      maxLines: 1,
                      decoration: editFieldDecoration(appText(context, 'Description', 'تفصیل')),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: noteController,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: appText(context, 'Notes (Optional)', 'نوٹس (اختیاری)'),
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(appText(context, 'Transaction Date', 'لین دین کی تاریخ')),
                      subtitle: Text(
                        DateFormat(dateFormat).format(selectedDate),
                      ),
                      trailing: Icon(Icons.calendar_month),
                      onTap: () async {
                        final date = await showDatePicker(
                          context: context,
                          initialDate: selectedDate,
                          locale: weekStart == 'Sunday' ? const Locale('en', 'US') : const Locale('en', 'GB'),
                          firstDate: DateTime(2000),
                          lastDate: DateTime(2100),
                        );

                        if (date != null) {
                          updateDialog(() {
                            selectedDate = date;
                          });
                        }
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext, false);
                  },
                  child: Text(appText(context, 'Cancel', 'منسوخ کریں')),
                ),
                FilledButton(
                  onPressed: () async {
                    final amount = double.tryParse(
                      amountController.text.trim(),
                    );

                    if (amount == null || !amount.isFinite || amount <= 0) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(appText(context, 'Enter a valid amount.', 'درست رقم درج کریں۔')),
                        ),
                      );
                      return;
                    }

                    if (walletId == null) return;

                    if (type == 'transfer' && toWalletId == null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(appText(context, 'Select a destination wallet.', 'رقم وصول کرنے والا اکاؤنٹ منتخب کریں۔')),
                        ),
                      );
                      return;
                    }

                    try {
                      await TransactionsService.updateTransaction(
                        id: item['id'] as int,
                        type: type,
                        amount: amount,
                        walletId: walletId!,
                        toWalletId:
                            type == 'transfer' ? toWalletId : null,
                        toAmount: type == 'transfer' ? amount : null,
                        exchangeRate: type == 'transfer' ? 1.0 : null,
                        category:
                            type == 'transfer' ? null : category,
                        note: noteController.text.trim(),
                        description: descriptionController.text.trim(),
                        date: selectedDate.toIso8601String(),
                      );
                      if (await GeneralPreferences.instance.hapticFeedback) {
                        await HapticFeedback.selectionClick();
                      }

                      if (dialogContext.mounted) {
                        Navigator.pop(dialogContext, true);
                      }
                    } catch (e) {
                      if (dialogContext.mounted) {
                        ScaffoldMessenger.of(dialogContext).showSnackBar(
                          SnackBar(content: Text('$e')),
                        );
                      }
                    }
                  },
                  child: Text(appText(context, 'Save Changes', 'تبدیلیاں محفوظ کریں')),
                ),
              ],
            );
          },
        );
      },
    );

    amountController.dispose();
    descriptionController.dispose();
    noteController.dispose();

    if (result == true) {
      await loadTransactions(showLoading: false);
    }
  }

  Future<void> deleteTransaction(
    Map<String, dynamic> item,
  ) async {
    final requireConfirmation = await GeneralPreferences.instance.deleteConfirmation;
    final confirmed = requireConfirmation ? await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(appText(context, 'Delete Transaction?', 'لین دین حذف کریں؟')),
        content: Text(appText(context, "This transaction will be deleted and its effect on wallet balances will be reversed.", "یہ لین دین حذف ہوگا اور اکاؤنٹ بیلنس پر اس کا اثر واپس ہوگا۔"),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(appText(context, 'Cancel', 'منسوخ کریں')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(appText(context, "Delete", "Delete")),
          ),
        ],
      ),
    ) : true;

    if (confirmed == true) {
      try {
        await TransactionsService.deleteTransaction(
          item['id'] as int,
        );
        if (await GeneralPreferences.instance.hapticFeedback) {
          await HapticFeedback.selectionClick();
        }
        await loadTransactions(showLoading: false);
      } catch (e) {
        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final filteredTransactions = transactions.where((item) {
      final type = normalizeType(item['type']?.toString() ?? '');
      if (selectedFilter == 'others') {
        return !['income', 'expense', 'transfer'].contains(type);
      }
      return selectedFilter == 'all' || type == selectedFilter;
    }).toList()
      ..sort((a, b) {
        final aDate = DateTime.tryParse(a['date']?.toString() ?? '') ?? DateTime(1970);
        final bDate = DateTime.tryParse(b['date']?.toString() ?? '') ?? DateTime(1970);
        return bDate.compareTo(aDate);
      });

    // Pehle compact page show karein; View All mein complete history paginate karein.
    const transactionsPerPage = 10;
    final pageCount = (filteredTransactions.length / transactionsPerPage).ceil();
    final safePage = currentPage.clamp(0, pageCount > 0 ? pageCount - 1 : 0).toInt();
    final pageTransactions = filteredTransactions
        .skip((widget.showAllTransactions ? safePage : 0) * transactionsPerPage)
        .take(transactionsPerPage)
        .toList();
    final groupedByDate = <String, List<Map<String, dynamic>>>{};
    for (final item in pageTransactions) {
      final parsed = DateTime.tryParse(item['date']?.toString() ?? '');
      final key = parsed == null ? 'Unknown date' : DateFormat('yyyy-MM-dd').format(parsed);
      groupedByDate.putIfAbsent(key, () => []).add(item);
    }
    final displayRows = <Map<String, dynamic>>[];
    for (final entry in groupedByDate.entries) {
      // Daily net har currency ke liye alag calculate hota hai. Income add aur
      // expenses subtract hote hain; transfers aur balance adjustments exclude hain
      // kyun ke ye income/expense activity nahi hain.
      final dailyNetByCurrency = <String, double>{};
      for (final item in entry.value) {
        final type = normalizeType(item['type']?.toString() ?? '');
        if (item['is_scheduled'] == true || (type != 'income' && type != 'expense')) continue;
        final currency = item['wallet_currency']?.toString().trim().toUpperCase() ?? '';
        if (currency.isEmpty) continue;
        final amount = (item['amount'] as num?)?.toDouble() ?? 0;
        dailyNetByCurrency.update(
          currency,
          (current) => current + (type == 'income' ? amount : -amount),
          ifAbsent: () => type == 'income' ? amount : -amount,
        );
      }
      displayRows.add({
        'dateHeader': entry.key,
        'dailyNetByCurrency': dailyNetByCurrency,
      });
      for (final item in entry.value) {
        displayRows.add({'transaction': item});
      }
    }

    final filters = [
      ('all', 'All'),
      ('income', 'Income'),
      ('expense', 'Expense'),
      ('transfer', 'Transfer'),
      ('others', 'Others'),
    ];

    return Scaffold(
      appBar: widget.showAppBar ? AppBar(
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        titleSpacing: AppPagePadding.defaultHorizontal,
        toolbarHeight: 56,
        title: widget.walletId == null
            ? GeneralPreferences.instance.personalizedHeaderTitle(
                context,
                Text(
                  appText(context, "Transactions", "Transactions"),
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurface),
                ),
              )
            : Text(
                widget.walletName ?? appText(context, "Transactions", "Transactions"),
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurface),
              ),
        actions: buildSharedAppBarActions(context),
      ) : null,
      body: Column(
              children: [
                _buildWalletSummaryCard(),
                if (transactions.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      ...filters.asMap().entries.map((entry) {
                        final filter = entry.value;
                        final selected = selectedFilter == filter.$1;
                        final chipFlex = switch (filter.$1) {
                          'all' => 5,
                          'income' => 8,
                          'expense' => 8,
                          'transfer' => 8,
                          _ => 7,
                        };
                        return Expanded(
                          flex: chipFlex,
                          child: Padding(
                            padding: EdgeInsets.only(
                              right: entry.key == filters.length - 1 ? 0 : 3,
                            ),
                            child: ChoiceChip(
                              label: SizedBox(
                                width: double.infinity,
                                child: Text(
                                  filter.$2,
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  softWrap: false,
                                ),
                              ),
                              labelPadding: EdgeInsets.zero,
                              padding: const EdgeInsets.symmetric(horizontal: 5),
                              selected: selected,
                              onSelected: (_) => setState(() {
                                selectedFilter = filter.$1;
                                currentPage = 0;
                              }),
                              labelStyle: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: selected
                                    ? Theme.of(context).colorScheme.onPrimary
                                    : Theme.of(context).hintColor,
                              ),
                              selectedColor: Theme.of(context).colorScheme.primary,
                              backgroundColor: Theme.of(context).cardColor,
                              side: BorderSide(
                                color: selected
                                    ? Theme.of(context).colorScheme.primary
                                    : Theme.of(context).colorScheme.outlineVariant,
                              ),
                              visualDensity: VisualDensity.compact,
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              showCheckmark: false,
                            ),
                          ),
                        );
                      }),
                      const SizedBox(width: 3),
                      Expanded(
                        flex: 11,
                        child: ActionChip(
                          label: SizedBox(
                            width: double.infinity,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.settings_outlined,
                                  size: 14,
                                  color: Theme.of(context).hintColor,
                                ),
                                SizedBox(width: 2),
                                Flexible(
                                  child: Text(
                                    'Recurring',
                                    maxLines: 1,
                                    softWrap: false,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          labelPadding: EdgeInsets.zero,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          onPressed: () {
                            financeNavigator(context).push(
      MaterialPageRoute(
                                builder: (_) =>
                                    const RecurringTransactionsScreen(),
                              ),
                            ).then((_) => loadTransactions());
                          },
                          labelStyle: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Theme.of(context).hintColor,
                          ),
                          backgroundColor: Theme.of(context).cardColor,
                          side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                    ],
                  ),
                  ),
                  const SizedBox(height: 6),
                ],
                Expanded(
                  child: filteredTransactions.isEmpty
                      ? RefreshIndicator(
                          onRefresh: loadTransactions,
                          child: CustomScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            slivers: [
                              SliverFillRemaining(
                                hasScrollBody: false,
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 16),
                                  child: Center(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.receipt_long_outlined, size: 48, color: Theme.of(context).colorScheme.primary),
                                        SizedBox(height: 10),
                                        Text(
                                          appText(context, "No transactions available", "No transactions available"),
                                          style: TextStyle(fontWeight: FontWeight.w700),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      : RefreshIndicator(
                          onRefresh: loadTransactions,
                          child: ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 16),
                            itemCount: displayRows.length + 1,
                            itemBuilder: (context, index) {
                              if (index == displayRows.length) {
                                if (!widget.showAllTransactions && filteredTransactions.length > transactionsPerPage) {
                                  return Align(
                                    alignment: Alignment.center,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 16),
                                      child: OutlinedButton.icon(
                                        onPressed: () => financeNavigator(context).push(
      MaterialPageRoute(
                                          builder: (_) => TransactionsScreen(
                                            walletId: widget.walletId,
                                            walletName: widget.walletName,
                                            showAllTransactions: true,
                                          ),
                                        )),
                                        icon: Icon(Icons.view_list_rounded),
                                        label: Text(appText(context, 'View All Transactions', 'تمام لین دین دیکھیں')),
                                      ),
                                    ),
                                  );
                                }
                                if (widget.showAllTransactions && pageCount > 1) {
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 16),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        OutlinedButton(
                                          onPressed: safePage > 0 ? () => setState(() => currentPage--) : null,
                                          child: Text(appText(context, 'Previous', 'پچھلا')),
                                        ),
                                        Padding(
                                          padding: AppPagePadding.horizontalInsets,
                                          child: Text('Page ${safePage + 1} of $pageCount'),
                                        ),
                                        OutlinedButton(
                                          onPressed: safePage < pageCount - 1 ? () => setState(() => currentPage++) : null,
                                          child: Text(appText(context, 'Next', 'اگلا')),
                                        ),
                                      ],
                                    ),
                                  );
                                }
                                return const SizedBox.shrink();
                              }
                              final row = displayRows[index];
                              if (row.containsKey('dateHeader')) {
                                final rawDate = row['dateHeader'] as String;
                                final parsedHeader = DateTime.tryParse(rawDate);
                                final dailyNet = row['dailyNetByCurrency'] as Map<String, double>? ?? const {};
                                final netEntries = dailyNet.entries.toList()
                                  ..sort((a, b) => a.key.compareTo(b.key));
                                final dayNumber = parsedHeader == null
                                    ? '—'
                                    : DateFormat('dd').format(parsedHeader);
                                final dayName = parsedHeader == null
                                    ? 'Unknown day'
                                    : DateFormat('EEEE').format(parsedHeader);
                                final monthYear = parsedHeader == null
                                    ? rawDate
                                    : DateFormat('MMM yyyy').format(parsedHeader);
                                return Container(
                                  margin: const EdgeInsets.fromLTRB(0, 12, 0, 9),
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                                  decoration: BoxDecoration(
                                    color: Theme.of(context).colorScheme.surfaceContainerLowest,
                                    borderRadius: BorderRadius.circular(15),
                                    border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                                  ),
                                  child: Row(
                                    children: [
                                      Text(
                                        dayNumber,
                                        style: TextStyle(
                                          fontSize: 34,
                                          height: 1,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: -1.2,
                                          color: Theme.of(context).colorScheme.primary,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              dayName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 13,
                                                height: 1.15,
                                                fontWeight: FontWeight.w800,
                                                color: Theme.of(context).colorScheme.onSurface,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              monthYear,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                height: 1.1,
                                                fontWeight: FontWeight.w600,
                                                color: Theme.of(context).hintColor,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (netEntries.isNotEmpty) ...[
                                        const SizedBox(width: 8),
                                        Column(
                                          crossAxisAlignment: CrossAxisAlignment.end,
                                          mainAxisSize: MainAxisSize.min,
                                          children: netEntries.map((entry) {
                                            final net = entry.value;
                                            final netColor = net > 0
                                                ? Theme.of(context).colorScheme.secondary
                                                : net < 0
                                                    ? Theme.of(context).colorScheme.error
                                                    : Theme.of(context).hintColor;
                                            return Padding(
                                              padding: const EdgeInsets.symmetric(vertical: 1),
                                              child: Text(
                                                hideBalances
                                                    ? '${entry.key} ••••••'
                                                    : '${net > 0 ? '+' : net < 0 ? '−' : ''}${entry.key} ${money(net.abs())}',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w900,
                                                  color: netColor,
                                                ),
                                              ),
                                            );
                                          }).toList(),
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              }
                              final item = row['transaction'] as Map<String, dynamic>;
                              final type = normalizeType(item['type']?.toString() ?? '');
                              final isIncome = type == 'income';
                              final isExpense = type == 'expense';
                              final isTransfer = type == 'transfer';
                              final isCommittee = type == 'committee';
                              final isSourceRecord = item['source_record'] == true;
                              final isAssetRecord = type == 'asset';
                              final isLoanRecord = type == 'loan';
                              final isCommitteeTransfer = item['category']?.toString() == 'Committee Transfer';
                              final isAdjustment = type == 'adjustment';
                              final color = isAssetRecord
                                  ? Theme.of(context).colorScheme.tertiary
                                  : isLoanRecord
                                      ? Theme.of(context).colorScheme.tertiary
                                      : isCommittee
                                  ? Theme.of(context).colorScheme.secondary
                                  : isAdjustment
                                      ? Theme.of(context).colorScheme.tertiary
                                      : isIncome
                                  ? Theme.of(context).colorScheme.secondary
                                  : isExpense
                                      ? Theme.of(context).colorScheme.error
                                      : Theme.of(context).colorScheme.primary;
                              final icon = isAssetRecord
                                  ? Icons.real_estate_agent_outlined
                                  : isLoanRecord
                                      ? Icons.handshake_outlined
                                      : isCommittee
                                  ? Icons.groups_2_outlined
                                  : isIncome
                                  ? Icons.south_west_rounded
                                  : isExpense
                                      ? Icons.north_east_rounded
                                      : isAdjustment
                                          ? Icons.tune_rounded
                                          : Icons.swap_horiz_rounded;
                              final description = item['description']?.toString().trim() ?? '';
                              final note = item['note']?.toString().trim() ?? '';
                              final title = isCommittee
                                  ? (note.isNotEmpty ? note : 'Committee')
                                  : isAdjustment
                                      ? 'Adjustment'
                                      : isIncome
                                          ? (description.isNotEmpty ? description : 'Income')
                                          : isExpense
                                              ? (description.isNotEmpty ? description : 'Expense')
                                              : isTransfer
                                                  ? (description.isNotEmpty ? description : 'Transfer')
                                                  : item['loan_entry'] == true
                                                      ? (description.isNotEmpty
                                                          ? description
                                                          : ((item['party_name']?.toString().trim().isNotEmpty ?? false) &&
                                                                  item['party_name']?.toString() != '—'
                                                              ? item['party_name'].toString()
                                                              : 'Loan'))
                                                      : (note.isNotEmpty ? note : 'Transfer');
                              final category = item['category']?.toString().trim() ?? '';
                              final currency = item['wallet_currency']?.toString() ?? '';
                              final amount = (item['amount'] as num?)?.toDouble() ?? 0.0;
                              final originalAmount = (item['original_amount'] as num?)?.toDouble();
                              final originalCurrency = item['original_currency']?.toString() ?? '';
                              final exchangeRate = (item['exchange_rate'] as num?)?.toDouble();
                              final showOriginalAmount = isLoanRecord && originalAmount != null &&
                                  originalCurrency.isNotEmpty && originalCurrency.toUpperCase() != currency.toUpperCase();
                              final foreignIncomeAmount = (item['foreign_amount'] as num?)?.toDouble();
                              final foreignIncomeCurrency = item['foreign_currency']?.toString() ?? '';
                              final foreignIncomeRate = (item['foreign_exchange_rate'] as num?)?.toDouble();
                              final foreignIncomeRateSource = item['foreign_rate_source']?.toString() ?? '';
                              final showForeignIncomeDetails = isIncome &&
                                  foreignIncomeAmount != null &&
                                  foreignIncomeCurrency.isNotEmpty;
                              final fee = (item['transfer_fee'] as num?)?.toDouble() ?? 0.0;
                              final parsedDate = DateTime.tryParse(item['date']?.toString() ?? '');
                              final dateLabel = parsedDate == null
                                   ? displayDate(item['date'])
                                   : DateFormat(item['is_scheduled'] == true ? 'dd MMM yyyy' : 'dd MMM yyyy  •  hh:mm a').format(parsedDate);

                              final isScheduled = item['is_scheduled'] == true;
                              final isLoanEntry = item['loan_entry'] == true;
                              final isLoanRepaymentEntry = item['loan_repayment_entry'] == true;
                              final isAssetEntry = item['asset_entry'] == true;
                              final isAssetLoanRepaymentEntry = item['asset_loan_repayment_entry'] == true;
                              final isReadOnlySource = isScheduled ||
                                  (isSourceRecord && !isLoanEntry && !isLoanRepaymentEntry &&
                                      !isAssetEntry && !isAssetLoanRepaymentEntry);
                              return Card(
                                margin: EdgeInsets.only(
                                  bottom: index == displayRows.length - 1 ? 4 : 9,
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  onTap: isReadOnlySource ? null : () {
                                    financeNavigator(context).push(
                                      MaterialPageRoute(
                                        builder: (_) => TransactionDetailScreen(
                                          transaction: item,
                                        ),
                                      ),
                                    );
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.center,
                                      children: [
                                        Container(
                                          width: 42,
                                          height: 42,
                                          decoration: BoxDecoration(
                                            color: color.withValues(alpha: 0.11),
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          child: Icon(icon, color: color, size: 22),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      title,
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 14,
                                                        fontWeight: FontWeight.w700,
                                                        color: Theme.of(context).colorScheme.onSurface,
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Text(
                                                    '${isIncome ? '+' : isExpense ? '-' : isAdjustment ? (((item['balance_delta'] as num?)?.toDouble() ?? 0) >= 0 ? '+' : '-') : isCommittee ? ((item['category']?.toString().toLowerCase().contains('installment') ?? false) ? '+' : '-') : '⇄'} $currency ${money(isAdjustment ? ((item['balance_delta'] as num?)?.toDouble().abs() ?? amount) : amount)}',
                                                    maxLines: 1,
                                                    style: TextStyle(
                                                      fontSize: 12.5,
                                                      fontWeight: FontWeight.w800,
                                                      color: color,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 2),
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      '${[
                                                        if (isSourceRecord) (category.isEmpty ? (isAssetRecord ? 'Asset' : 'Loan') : category),
                                                        if (!isScheduled && !isSourceRecord) isAdjustment ? 'Balance Adjustment' : (isTransfer ? 'Transfer' : (category.isEmpty ? 'No category' : category)),
                                                        if (isScheduled && item['frequency'] != null) item['frequency'].toString(),
                                                        if (isTransfer && fee > 0) 'Fee: $currency ${money(fee)}',
                                                        if (isAssetRecord && item['payment_type'] != null) 'Payment: ${item['payment_type']}',
                                                      ].join('  •  ')} ($dateLabel)',
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        fontSize: 11.5,
                                                        color: Theme.of(context).hintColor,
                                                      ),
                                                    ),
                                                  ),
                                                  if (isScheduled)
                                                    Container(
                                                      margin: const EdgeInsets.only(left: 4),
                                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                                                      decoration: BoxDecoration(
                                                        color: Theme.of(context).colorScheme.primaryContainer,
                                                        borderRadius: BorderRadius.circular(8),
                                                      ),
                                                      child: Text(
                                                        appText(context, 'Scheduled', 'Scheduled'),
                                                        style: TextStyle(
                                                          color: Theme.of(context).colorScheme.primary,
                                                          fontSize: 9.5,
                                                          fontWeight: FontWeight.w800,
                                                        ),
                                                      ),
                                                    )
                                                  else if (isSourceRecord)
                                                    Padding(
                                                      padding: const EdgeInsets.only(left: 4),
                                                      child: Icon(
                                                        Icons.lock_outline_rounded,
                                                        size: 16,
                                                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                                                      ),
                                                    )
                                                  else
                                                    PopupMenuButton<String>(
                                                      padding: EdgeInsets.zero,
                                                      constraints: const BoxConstraints(minWidth: 150),
                                                      iconSize: 19,
                                                      style: IconButton.styleFrom(
                                                        minimumSize: const Size(30, 28),
                                                        maximumSize: const Size(30, 28),
                                                        padding: EdgeInsets.zero,
                                                        visualDensity: VisualDensity.compact,
                                                      ),
                                                      icon: Icon(
                                                        Icons.more_horiz,
                                                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                                                        size: 19,
                                                      ),
                                                      onSelected: (value) {
                                                        if (value == 'edit') {
                                                          editTransaction(item);
                                                        } else if (value == 'delete') {
                                                          deleteTransaction(item);
                                                        }
                                                      },
                                                      itemBuilder: (context) => [
                                                        if (!isCommittee && !isCommitteeTransfer)
                                                          PopupMenuItem(
                                                            value: 'edit',
                                                            child: Text(appText(context, 'Edit', 'ترمیم کریں')),
                                                          ),
                                                        if (!isCommittee && !isCommitteeTransfer)
                                                          PopupMenuItem(
                                                            value: 'delete',
                                                            child: Text(appText(context, 'Delete', 'Delete')),
                                                          ),
                                                      ],
                                                    ),
                                                ],
                                              ),
                                              if (showOriginalAmount) ...[
                                                const SizedBox(height: 3),
                                                Text(
                                                  'Loan amount: $originalCurrency ${money(originalAmount)}',
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(fontSize: 10.5, color: Theme.of(context).hintColor),
                                                ),
                                                if (exchangeRate != null && exchangeRate > 0)
                                                  Text(
                                                    'Rate: 1 $originalCurrency = $currency ${exchangeRate.toStringAsFixed(4)}',
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: TextStyle(fontSize: 9.5, color: Theme.of(context).hintColor),
                                                  ),
                                              ],
                                              if (showForeignIncomeDetails) ...[
                                                const SizedBox(height: 3),
                                                Text(
                                                  'Foreign: $foreignIncomeCurrency ${money(foreignIncomeAmount)}',
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(fontSize: 10.5, color: Theme.of(context).hintColor),
                                                ),
                                                if (foreignIncomeRate != null && foreignIncomeRate > 0)
                                                  Text(
                                                    'Rate: 1 $foreignIncomeCurrency = $currency ${foreignIncomeRate.toStringAsFixed(4)} • $foreignIncomeRateSource',
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: TextStyle(fontSize: 9.5, color: Theme.of(context).hintColor),
                                                  ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                ),
              ],
            ),
    );
  }
}


/// Selected transaction ki complete details aur available actions show karta hai.
class TransactionDetailScreen extends StatefulWidget {
  const TransactionDetailScreen({super.key, required this.transaction});

  final Map<String, dynamic> transaction;

  @override
  State<TransactionDetailScreen> createState() =>
      _TransactionDetailScreenState();
}

class _TransactionDetailScreenState extends State<TransactionDetailScreen> {
  late final Future<List<Map<String, dynamic>>> _walletsFuture;

  Map<String, dynamic> get transaction => widget.transaction;

  @override
  void initState() {
    super.initState();
    _walletsFuture = WalletService.getWallets(includeArchived: true);
  }

  Future<void> _showLoanWhatsAppOptions(BuildContext context) async {
    try {
      final partyId = (transaction['party_id'] as num?)?.toInt();
      final loanId = (transaction['loan_id'] as num?)?.toInt();
      if (partyId == null || partyId <= 0 || loanId == null || loanId <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Loan or party record could not be found.')));
        return;
      }
      final parties = await PartyService.getParties(includeArchived: true);
      final matches = parties.where((party) => (party['id'] as num?)?.toInt() == partyId);
      final party = matches.isEmpty ? null : matches.first;
      var phone = (party?['phone']?.toString() ?? '').replaceAll(RegExp(r'[^0-9]'), '');
      if (phone.startsWith('0')) {
        phone = '92${phone.substring(1)}';
      } else if (phone.length == 10 && phone.startsWith('3')) {
        phone = '92$phone';
      }
      if (phone.length < 10 || phone.length > 15) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Add a valid phone number to this party first.')));
        return;
      }

      final loan = await LoansService.getLoanById(loanId);
      if (loan == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Loan record could not be found.')));
        return;
      }
      if (!context.mounted) return;

      final isRepayment = transaction['loan_repayment_entry'] == true;
      final isIncrease = transaction['loan_adjustment_entry'] == true &&
          transaction['loan_adjustment_type']?.toString().toLowerCase() == 'increase';
      final templateType = isRepayment
          ? WhatsAppMessageSettingsService.repayment
          : WhatsAppMessageSettingsService.loan;
      final language = await WhatsAppMessageSettingsService.getSelectedLanguage();
      final isUrdu = language == 'ur';
      final currency = loan.currency.trim().isNotEmpty
          ? loan.currency.trim().toUpperCase()
          : 'PKR';

      final double messageAmount;
      final DateTime? messageDate;
      String action;
      if (isRepayment) {
        final originalAmount = transaction['original_amount'];
        messageAmount = originalAmount is num
            ? originalAmount.toDouble()
            : ((transaction['amount'] as num?)?.toDouble() ?? 0);
        messageDate = DateTime.tryParse(
          transaction['repayment_date']?.toString() ??
              transaction['date']?.toString() ?? '',
        );
        action = loan.loanType == 'given'
            ? (isUrdu
                ? 'آپ کی طرف سے کی گئی ادائیگی موصول ہو گئی ہے۔'
                : 'Your repayment has been received.')
            : (isUrdu
                ? 'آپ کو قرض کی واپسی کی ادائیگی کر دی گئی ہے۔'
                : 'Your loan repayment has been made.');
      } else {
        messageAmount = ((transaction['amount'] as num?)?.toDouble() ?? loan.amount);
        messageDate = DateTime.tryParse(
          (isIncrease ? transaction['date'] : loan.lendingDate)?.toString() ?? '',
        );
        if (isIncrease) {
          action = isUrdu
              ? 'آپ کے قرض میں اضافی رقم کا اضافہ کیا گیا ہے۔'
              : 'An additional amount has been added to your loan.';
        } else if (loan.loanType == 'given') {
          action = isUrdu
              ? 'آپ کو قرض کی رقم فراہم کی گئی ہے۔'
              : 'A loan amount has been given to you.';
        } else {
          action = isUrdu
              ? 'آپ سے قرض کی رقم لی گئی ہے۔'
              : 'A loan amount has been taken from you.';
        }
      }

      final dateText = messageDate == null
          ? '—'
          : DateFormat('dd MMM yyyy').format(messageDate);
      final amountText = NumberFormat('#,##0.00').format(messageAmount);
      final remainingText = NumberFormat('#,##0.00').format(loan.remainingAmount);
      final template = await WhatsAppMessageSettingsService.getTemplate(
        language: language,
        type: templateType,
      );
      final message = template
          .replaceAll('{action}', action)
          .replaceAll('{date}', dateText)
          .replaceAll('{currency}', currency)
          .replaceAll('{amount}', amountText)
          .replaceAll('{remaining_balance}', remainingText)
          .trim();
      if (message.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('WhatsApp message is empty.')),
        );
        return;
      }

      final uri = Uri.https('wa.me', '/$phone', {'text': message});
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open WhatsApp.')),
        );
      }
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not open WhatsApp: $error')));
    }
  }

  Future<void> _showLoanShareOptions(BuildContext context) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Share'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.receipt_long_outlined),
            title: const Text('Share Receipt'),
            onTap: () => Navigator.pop(dialogContext, 'receipt'),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.picture_as_pdf_outlined),
            title: const Text('Loan Statement (PDF)'),
            onTap: () => Navigator.pop(dialogContext, 'statement'),
          ),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel'))],
      ),
    );
    if (!context.mounted || choice == null) return;
    if (choice == 'receipt') {
      await _shareReceipt(context);
    } else if (choice == 'statement') {
      await _shareLoanStatement(context);
    }
  }

  Future<void> _shareLoanStatement(BuildContext context) async {
    try {
      final loanId = (transaction['loan_id'] as num?)?.toInt();
      final partyId = (transaction['party_id'] as num?)?.toInt();
      if (loanId == null || loanId <= 0 || partyId == null || partyId <= 0) {
        throw StateError('Loan or party record could not be found.');
      }
      final loan = await LoansService.getLoanById(loanId);
      if (loan == null) throw StateError('Loan record could not be found.');
      final parties = await PartyService.getParties(includeArchived: true);
      final matches = parties.where((party) => (party['id'] as num?)?.toInt() == partyId);
      final party = matches.isEmpty ? null : matches.first;
      if (!context.mounted) return;
      final currency = loan.currency.trim().isNotEmpty ? loan.currency.trim().toUpperCase() : 'PKR';
      var remainingText = '$currency ${loan.remainingAmount.toStringAsFixed(2)}';
      final repayments = await LoansService.getRepayments(loanId);
      final adjustments = await LoansService.getLoanAdjustments(loanId);
      final statementDay = DateTime.now();
      final statementCutoff = DateTime(statementDay.year, statementDay.month, statementDay.day, 23, 59, 59, 999);
      DateTime parseLoanDate(dynamic value) =>
          DateTime.tryParse(value?.toString() ?? '') ?? DateTime(1970);

      // loans.amount includes every saved Increase and Interest adjustment.
      // Subtract all adjustments to recover original principal; only entries
      // dated on/before the statement date are included in the ledger.
      final allAdjustmentsTotal = adjustments.fold<double>(
        0,
        (sum, adjustment) {
          final value = (adjustment['amount'] as num?)?.toDouble() ?? 0.0;
          if (!value.isFinite || value < 0) {
            throw StateError('Loan statement contains an invalid adjustment amount.');
          }
          return sum + value;
        },
      );
      final originalLoanAmount = loan.amount - allAdjustmentsTotal;
      if (!loan.amount.isFinite ||
          !loan.remainingAmount.isFinite ||
          !originalLoanAmount.isFinite ||
          originalLoanAmount <= 0) {
        throw StateError('Loan statement amounts could not be reconciled.');
      }

      final rows = <Map<String, dynamic>>[];
      final loanDate = parseLoanDate(loan.lendingDate);
      if (!loanDate.isAfter(statementCutoff)) {
        rows.add({
          'date': loanDate,
          'description': loan.loanType == 'given' ? 'Loan Given' : 'Loan Taken',
          'amount': originalLoanAmount,
          'order': 0,
        });
      }
      for (final repayment in repayments) {
        final date = parseLoanDate(repayment.repaymentDate);
        final amount = repayment.amount;
        if (!amount.isFinite || amount <= 0) {
          throw StateError('Loan statement contains an invalid repayment amount.');
        }
        if (!date.isAfter(statementCutoff)) {
          rows.add({
            'date': date,
            'description': loan.loanType == 'given' ? 'Receive Repayment' : 'Make Repayment',
            'amount': -amount,
            'order': repayment.id ?? 0,
          });
        }
      }
      for (final adjustment in adjustments) {
        final date = parseLoanDate(adjustment['action_date']);
        final amount = (adjustment['amount'] as num?)?.toDouble() ?? 0.0;
        if (!date.isAfter(statementCutoff)) {
          final actionType = adjustment['action_type']?.toString().toLowerCase();
          rows.add({
            'date': date,
            'description': actionType == 'interest' ? 'Interest' : 'Increase',
            'amount': amount,
            'order': adjustment['id'] as int? ?? 0,
          });
        }
      }
      rows.sort((x, y) {
        final d = (x['date'] as DateTime).compareTo(y['date'] as DateTime);
        return d != 0 ? d : (x['order'] as int).compareTo(y['order'] as int);
      });

      // This is a complete statement from loan origination, so opening is zero.
      const openingBalance = 0.0;
      final calculatedRemaining = rows.fold<double>(
        openingBalance,
        (balance, row) => balance + (row['amount'] as num).toDouble(),
      );
      if (!calculatedRemaining.isFinite || calculatedRemaining < -0.005) {
        throw StateError('Loan statement balance does not reconcile.');
      }
      final hasFutureDatedActivity = loanDate.isAfter(statementCutoff) ||
          repayments.any((repayment) => parseLoanDate(repayment.repaymentDate).isAfter(statementCutoff)) ||
          adjustments.any((adjustment) => parseLoanDate(adjustment['action_date']).isAfter(statementCutoff));
      if (!hasFutureDatedActivity &&
          (calculatedRemaining - loan.remainingAmount).abs() > 0.01) {
        throw StateError('Loan statement total does not match the saved loan balance.');
      }
      final remainingAtStatementDate = calculatedRemaining < 0.005 ? 0.0 : calculatedRemaining;
      remainingText = '$currency ${remainingAtStatementDate.toStringAsFixed(2)}';

      pw.Widget cell(String value, {bool header = false, bool right = false}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 8, horizontal: 5),
        child: pw.Align(
          alignment: right ? pw.Alignment.centerRight : pw.Alignment.centerLeft,
          child: pw.Text(value, style: pw.TextStyle(
            fontSize: header ? 8 : 9,
            fontWeight: header ? pw.FontWeight.bold : pw.FontWeight.normal,
            color: header ? PdfColor.fromInt(0xFF526568) : PdfColor.fromInt(0xFF263638),
          )),
        ),
      );

      final partyName = party?['name']?.toString().trim().isNotEmpty == true ? party!['name'].toString().trim() : '—';
      final statementDate = DateFormat('dd MMM yyyy').format(statementDay);
      final paymentQrBytes = await BankQrSetupService.getPaymentQrImage();
      final paymentQrType = await BankQrSetupService.getPaymentQrType();
      final paymentQrImage = paymentQrBytes == null ? null : pw.MemoryImage(paymentQrBytes);
      final paymentQrLabel = paymentQrType == BankQrSetupService.raastP2pQr
          ? 'Raast P2P QR'
          : 'Bank Specific QR';
      final pdf = pw.Document();
      pdf.addPage(pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(34),
        footer: (_) => pw.Container(
          margin: const pw.EdgeInsets.only(top: 12),
          padding: const pw.EdgeInsets.only(top: 6),
          decoration: pw.BoxDecoration(
            border: pw.Border(top: pw.BorderSide(color: PdfColor.fromInt(0xFFCBD4D4), width: 0.7)),
          ),
          child: pw.Align(
            alignment: pw.Alignment.center,
            child: pw.Text(
              'This is a system-generated loan statement and does not require a signature.',
              style: pw.TextStyle(fontSize: 8, color: PdfColor.fromInt(0xFF718082)),
              textAlign: pw.TextAlign.center,
            ),
          ),
        ),
        build: (_) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColor.fromInt(0xFFCBD4D4), width: 0.7),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
            ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'Name: $partyName',
                        style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColor.fromInt(0xFF263638)),
                      ),
                      pw.SizedBox(height: 7),
                      pw.Text(
                        'Statement Date: $statementDate',
                        style: pw.TextStyle(fontSize: 10, color: PdfColor.fromInt(0xFF526568)),
                      ),
                    ],
                  ),
                ),
                pw.SizedBox(width: 12),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'Opening Balance:',
                      style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColor.fromInt(0xFF263638)),
                      textAlign: pw.TextAlign.right,
                    ),
                    pw.SizedBox(height: 7),
                    pw.Text(
                      '$currency ${openingBalance.toStringAsFixed(2)}',
                      style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColor.fromInt(0xFF174E46)),
                      textAlign: pw.TextAlign.right,
                    ),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 16),
          pw.Table(
            columnWidths: const {0: pw.FlexColumnWidth(1.15), 1: pw.FlexColumnWidth(2.5), 2: pw.FlexColumnWidth(1.35)},
            border: pw.TableBorder(
              top: pw.BorderSide(color: PdfColor.fromInt(0xFFCBD4D4), width: 0.7),
              bottom: pw.BorderSide(color: PdfColor.fromInt(0xFFCBD4D4), width: 0.7),
              horizontalInside: pw.BorderSide(color: PdfColor.fromInt(0xFFE2E8E8), width: 0.5),
            ),
            children: [
              pw.TableRow(children: [cell('DATE', header: true), cell('DESCRIPTION', header: true), cell('AMOUNT', header: true, right: true)]),
              ...rows.map((r) {
                final date = r['date'] as DateTime;
                final amount = (r['amount'] as num).toDouble();
                final sign = amount > 0 ? '+' : amount < 0 ? '−' : '';
                return pw.TableRow(children: [
                  cell(DateFormat('dd MMM yyyy').format(date)),
                  cell(r['description'].toString()),
                  cell('$sign$currency ${amount.abs().toStringAsFixed(2)}', right: true),
                ]);
              }),
            ],
          ),
          pw.SizedBox(height: 18),
          pw.Container(
            padding: const pw.EdgeInsets.only(top: 10),
            decoration: pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: PdfColor.fromInt(0xFFCBD4D4), width: 0.8))),
            child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
              pw.Text('Remaining Balance', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColor.fromInt(0xFF263638))),
              pw.Text(remainingText, style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: PdfColor.fromInt(0xFF174E46))),
            ]),
          ),
          if (paymentQrImage != null) ...[
            pw.SizedBox(height: 20),
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColor.fromInt(0xFFCBD4D4), width: 0.7),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
              ),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  pw.Image(paymentQrImage, width: 112, height: 112, fit: pw.BoxFit.contain),
                  pw.SizedBox(width: 14),
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text('Payment QR Code', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColor.fromInt(0xFF263638))),
                        pw.SizedBox(height: 5),
                        pw.Text(paymentQrLabel, style: pw.TextStyle(fontSize: 9, color: PdfColor.fromInt(0xFF526568))),
                        pw.SizedBox(height: 5),
                        pw.Text('Scan using a supported banking app to continue payment.', style: pw.TextStyle(fontSize: 8, color: PdfColor.fromInt(0xFF526568))),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ));
      await Printing.sharePdf(bytes: await pdf.save(), filename: 'loan_statement_$loanId.pdf');
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not share: $error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final type = transaction['type']?.toString() ?? 'Transaction';
    final normalized = type.toLowerCase();
    final isIncome = normalized == 'income';
    final isExpense = normalized == 'expense';
    final isTransfer = normalized == 'transfer';
    final isAdjustment = normalized == 'adjustment';
    final isCommittee = normalized == 'committee';
    final isLoanEntry = transaction['loan_entry'] == true;
    final isLoanRepaymentEntry = transaction['loan_repayment_entry'] == true;
    final isLoanAdjustmentEntry = transaction['loan_adjustment_entry'] == true;
    final isAssetEntry = transaction['asset_entry'] == true;
    final isAssetLoanRepaymentEntry = transaction['asset_loan_repayment_entry'] == true;
    final isLoanActivity = isLoanEntry || isLoanRepaymentEntry || isLoanAdjustmentEntry;
    final isCommitteeTransfer = transaction['category']?.toString() == 'Committee Transfer';
    final color = isLoanActivity
        ? Theme.of(context).colorScheme.tertiary
        : isCommittee
        ? Theme.of(context).colorScheme.secondary
        : isAdjustment
        ? Theme.of(context).colorScheme.tertiary
        : isIncome
        ? Theme.of(context).colorScheme.secondary
        : isExpense
            ? Theme.of(context).colorScheme.error
            : Theme.of(context).colorScheme.primary;
    final icon = isLoanActivity
        ? Icons.handshake_outlined
        : isCommittee
        ? Icons.groups_2_outlined
        : isIncome
        ? Icons.south_west_rounded
        : isExpense
            ? Icons.north_east_rounded
            : isAdjustment
                ? Icons.tune_rounded
                : Icons.swap_horiz_rounded;
    final amount = (transaction['amount'] as num?)?.toDouble() ?? 0;
    final currency = transaction['wallet_currency']?.toString() ?? '';
    final date = DateTime.tryParse(transaction['date']?.toString() ?? '');
    final description = transaction['description']?.toString().trim() ?? '';
    final category = transaction['category']?.toString().trim() ?? '';

    return Scaffold(
      appBar: AppBar(
        title: Text(appText(context,
          isLoanActivity ? 'Loan Transaction Details' : 'Transaction Details',
          isLoanActivity ? 'Loan Transaction Details' : 'Transaction Details')),
        actions: [
          if (isLoanActivity && (!isLoanAdjustmentEntry || transaction['loan_adjustment_type'] == 'increase'))
            IconButton(
              tooltip: appText(context, 'Share on WhatsApp', 'Share on WhatsApp'),
              icon: const Icon(Icons.chat_rounded),
              onPressed: () => _showLoanWhatsAppOptions(context),
            ),
          IconButton(
            tooltip: appText(context, isLoanActivity ? 'Share loan details' : 'Share Receipt', isLoanActivity ? 'Share loan details' : 'Share Receipt'),
            icon: const Icon(Icons.share_rounded),
            onPressed: () => isLoanActivity
                ? _showLoanShareOptions(context)
                : _shareReceipt(context),
          ),
        ],
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _walletsFuture,
        builder: (context, snapshot) {
          final wallets = snapshot.data ?? const <Map<String, dynamic>>[];
          String walletName(dynamic id) {
            final match = wallets.where((wallet) => wallet['id'] == id);
            return match.isEmpty ? 'Wallet #$id' : match.first['name'].toString();
          }

          final sourceId = transaction['wallet_id'];
          final lendingDate = DateTime.tryParse(transaction['lending_date']?.toString() ?? '');
          final dueDate = DateTime.tryParse(transaction['due_date']?.toString() ?? '');
          final details = <Widget>[
            if (isAssetEntry) ...[
              _detailRow(context, 'Asset ID', '#${transaction['asset_id']}'),
              _detailRow(context, 'Asset', transaction['asset_name']?.toString() ?? '—'),
              _detailRow(context, 'Activity', transaction['asset_action'] == 'sale' ? 'Asset Sale' : 'Asset Purchase'),
              _detailRow(context, 'Date & Time', date == null
                  ? (transaction['date']?.toString() ?? '—')
                  : DateFormat('dd MMM yyyy, hh:mm a').format(date)),
              _detailRow(context, 'Category', category.isEmpty ? '—' : category),
              _detailRow(context, 'Payment Type', transaction['payment_type']?.toString() ?? '—'),
              if ((transaction['party_name']?.toString().isNotEmpty ?? false))
                _detailRow(context, 'Party', transaction['party_name'].toString()),
              if ((sourceId as num?)?.toInt() != null && (sourceId as num).toInt() > 0)
                _detailRow(context, 'Wallet', walletName(sourceId)),
              _detailRow(context, transaction['asset_action'] == 'sale' ? 'Sale Amount' : 'Purchase Amount',
                  '${currency} ${amount.toStringAsFixed(2)}'),
              _detailRow(context, 'Description',
                  (transaction['asset_description']?.toString().trim().isNotEmpty ?? false)
                      ? transaction['asset_description'].toString().trim() : '—'),
              _detailRow(context, 'Notes',
                  (transaction['asset_notes']?.toString().trim().isNotEmpty ?? false)
                      ? transaction['asset_notes'].toString().trim() : '—'),
            ] else if (isLoanEntry) ...[
              _detailRow(context, 'Loan ID', '#${transaction['loan_id']}'),
              _detailRow(context, 'Party', transaction['party_name']?.toString() ?? '—'),
              _detailRow(context, 'Loan Type', transaction['category']?.toString() ?? type),
              _detailRow(context, 'Created At', date == null
                  ? (transaction['date']?.toString() ?? '—')
                  : DateFormat('dd MMM yyyy, hh:mm a').format(date)),
              _detailRow(context, 'Lending Date', lendingDate == null
                  ? (transaction['lending_date']?.toString() ?? '—')
                  : DateFormat('dd MMM yyyy').format(lendingDate)),
              _detailRow(context, 'Due Date', dueDate == null
                  ? ((transaction['due_date']?.toString().isNotEmpty ?? false) ? transaction['due_date'].toString() : '—')
                  : DateFormat('dd MMM yyyy').format(dueDate)),
              if ((sourceId as num?)?.toInt() != null && (sourceId as num).toInt() > 0)
                _detailRow(context, 'Wallet', walletName(sourceId)),
              _detailRow(context, 'Amount', '${currency} ${amount.toStringAsFixed(2)}'),
              _detailRow(context, 'Remaining Amount', '${currency} ${((transaction['remaining_amount'] as num?)?.toDouble() ?? amount).toStringAsFixed(2)}'),
              _detailRow(context, 'Status', transaction['status']?.toString() ?? '—'),
              _detailRow(context, 'Description', description.isEmpty ? '—' : description),
              _detailRow(context, 'Notes',
                (transaction['note']?.toString().trim().isNotEmpty ?? false)
                  ? transaction['note'].toString().trim() : '—'),
            ] else if (isLoanRepaymentEntry) ...[
              _detailRow(context, 'Loan ID', '#${transaction['loan_id']}'),
              _detailRow(context, 'Party', transaction['party_name']?.toString() ?? '—'),
              if (isAssetLoanRepaymentEntry)
                _detailRow(context, 'Asset', transaction['asset_name']?.toString() ?? 'Asset'),
              _detailRow(context, 'Loan Type', transaction['category']?.toString() ?? 'Loan'),
              _detailRow(context, 'Date & Time', date == null
                  ? (transaction['date']?.toString() ?? '—')
                  : DateFormat('dd MMM yyyy, hh:mm a').format(date)),
              _detailRow(context, 'Repayment Date', DateTime.tryParse(transaction['repayment_date']?.toString() ?? '') == null
                  ? (transaction['repayment_date']?.toString() ?? '—')
                  : DateFormat('dd MMM yyyy').format(DateTime.parse(transaction['repayment_date'].toString()))),
              _detailRow(context, 'Wallet', walletName(sourceId)),
              _detailRow(context, 'Amount', '${currency} ${amount.toStringAsFixed(2)}'),
              if (transaction['original_amount'] is num && (transaction['original_currency']?.toString().isNotEmpty ?? false))
                _detailRow(context, 'Loan Currency Amount', '${transaction['original_currency']} ${((transaction['original_amount'] as num).toDouble()).toStringAsFixed(2)}'),
              if (transaction['exchange_rate'] is num && (transaction['original_currency']?.toString().toUpperCase() != currency.toUpperCase()))
                _detailRow(context, 'Applied Rate', '1 ${transaction['original_currency']} = $currency ${((transaction['exchange_rate'] as num).toDouble()).toStringAsFixed(4)}'),
              _detailRow(context, 'Payment Method', transaction['payment_method']?.toString() ?? '—'),
              _detailRow(context, 'Notes', (transaction['note']?.toString().trim().isNotEmpty ?? false) ? transaction['note'].toString().trim() : '—'),
            ] else if (isLoanAdjustmentEntry) ...[
              _detailRow(context, 'Loan ID', '#${transaction['loan_id']}'),
              _detailRow(context, 'Party', transaction['party_name']?.toString() ?? '—'),
              _detailRow(context, 'Activity', transaction['loan_adjustment_type'] == 'increase' ? 'Increase' : 'Interest'),
              _detailRow(context, 'Date', date == null ? (transaction['date']?.toString() ?? '—') : DateFormat('dd MMM yyyy').format(date)),
              _detailRow(context, 'Amount', '$currency ${amount.toStringAsFixed(2)}'),
              _detailRow(context, 'Notes', (transaction['note']?.toString().trim().isNotEmpty ?? false) ? transaction['note'].toString().trim() : '—'),
            ] else ...[
            _detailRow(context, 'Transaction ID', '#${transaction['id']}'),
            _detailRow(context, 'Type', type),
            _detailRow(context, 'Date & Time', date == null
                ? (transaction['date']?.toString() ?? '—')
                : DateFormat('dd MMM yyyy, hh:mm a').format(date)),
            if (isTransfer) ...[
              _detailRow(context, 'From Wallet', walletName(sourceId)),
              _detailRow(context, 'To Wallet', walletName(transaction['to_wallet_id'])),
            ] else
              _detailRow(context, 'Wallet', walletName(sourceId)),
            if (isCommitteeTransfer)
              _detailRow(context, 'Transfer link', (transaction['balance_delta'] as num?)?.toDouble() != null &&
                ((transaction['balance_delta'] as num).toDouble() < 0)
                  ? 'Personal Wallet → Committee Ledger'
                  : 'Committee Ledger → Personal Wallet'),
            _detailRow(context, 'Category', category.isEmpty ? (isTransfer ? 'Transfer' : 'No category') : category),
            _detailRow(context, 'Description', description.isEmpty ? '—' : description),
            _detailRow(
              context,
              'Notes',
              (transaction['note']?.toString().trim().isNotEmpty ?? false)
                  ? transaction['note'].toString().trim()
                  : '—',
            ),
            if (transaction['original_amount'] is num && (transaction['original_currency']?.toString().isNotEmpty ?? false))
              _detailRow(context, 'Original loan amount',
                '${transaction['original_currency']} ${((transaction['original_amount'] as num).toDouble()).toStringAsFixed(2)}'),
            if (transaction['exchange_rate'] is num && (transaction['original_currency']?.toString().toUpperCase() != currency.toUpperCase()))
              _detailRow(context, 'Applied rate',
                '1 ${transaction['original_currency']} = $currency ${((transaction['exchange_rate'] as num).toDouble()).toStringAsFixed(4)}'),
            if (isIncome && transaction['foreign_amount'] is num &&
                (transaction['foreign_currency']?.toString().isNotEmpty ?? false))
              _detailRow(context, 'Foreign amount',
                '${transaction['foreign_currency']} ${((transaction['foreign_amount'] as num).toDouble()).toStringAsFixed(2)}'),
            if (isIncome && transaction['foreign_exchange_rate'] is num)
              _detailRow(context, 'Exchange rate',
                '1 ${transaction['foreign_currency']} = $currency ${((transaction['foreign_exchange_rate'] as num).toDouble()).toStringAsFixed(4)}'),
            if (isIncome && (transaction['foreign_rate_source']?.toString().isNotEmpty ?? false))
              _detailRow(context, 'Rate source', transaction['foreign_rate_source'].toString()),
            ],
          ];

          return ListView(
            padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 10, AppPagePadding.defaultHorizontal, 16),
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [color.withValues(alpha: 0.13), color.withValues(alpha: 0.045)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: color.withValues(alpha: 0.18)),
                ),
                child: Column(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, color: color, size: 21),
                    ),
                    const SizedBox(height: 4),
                    Text(isLoanActivity ? (transaction['category']?.toString() ?? type) : type,
                      style: TextStyle(color: color, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(
                      '${isIncome ? '+' : isExpense ? '-' : (isAdjustment || isCommitteeTransfer) ? (((transaction['balance_delta'] as num?)?.toDouble() ?? 0) >= 0 ? '+' : '-') : ''} $currency ${(isAdjustment || isCommitteeTransfer ? ((transaction['balance_delta'] as num?)?.toDouble().abs() ?? amount) : amount).toStringAsFixed(2)}',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: color),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              _detailSection(
                context,
                title: appText(context, 'Transaction Information', 'Transaction Information'),
                icon: Icons.receipt_long_outlined,
                children: details,
              ),
              const SizedBox(height: 12),
              if (isAssetEntry)
                AttachmentSection(
                  ownerType: AttachmentOwnerTypes.asset,
                  ownerId: transaction['asset_id'] as int,
                  allowAdd: false,
                  showManagementMenu: false,
                  thumbnailGrid: true,
                  thumbnailCard: true,
                )
              else if (isLoanEntry)
                AttachmentSection(
                  ownerType: AttachmentOwnerTypes.loan,
                  ownerId: transaction['loan_id'] as int,
                  allowAdd: false,
                  showManagementMenu: false,
                  thumbnailGrid: true,
                  thumbnailCard: true,
                )
              else if (isLoanRepaymentEntry)
                AttachmentSection(
                  ownerType: AttachmentOwnerTypes.repayment,
                  ownerId: transaction['repayment_id'] as int,
                  allowAdd: false,
                  showManagementMenu: false,
                  thumbnailGrid: true,
                  thumbnailCard: true,
                )
              else if (isLoanAdjustmentEntry)
                AttachmentSection(
                  ownerType: AttachmentOwnerTypes.loan,
                  ownerId: transaction['loan_id'] as int,
                  allowAdd: false,
                  showManagementMenu: false,
                  thumbnailGrid: true,
                  thumbnailCard: true,
                )
              else
                AttachmentSection(
                  ownerType: 'transaction',
                  ownerId: transaction['id'] as int,
                  allowAdd: false,
                  showManagementMenu: false,
                  thumbnailGrid: true,
                  thumbnailCard: true,
                ),
              const SizedBox(height: 4),
            ],
          );
        },
      ),
    );
  }

  Future<void> _shareReceipt(BuildContext context) async {
    try {
      final wallets = await WalletService.getWallets(includeArchived: true);
      String walletName(dynamic id) {
        final match = wallets.where((wallet) => wallet['id'] == id);
        return match.isEmpty ? 'Wallet #' + id.toString() : match.first['name'].toString();
      }

      final type = transaction['type']?.toString() ?? 'Transaction';
      final isIncome = type.toLowerCase() == 'income';
      final isExpense = type.toLowerCase() == 'expense';
      final isTransfer = type.toLowerCase() == 'transfer';
      final isLoan = transaction['loan_entry'] == true;
      final isRepayment = transaction['loan_repayment_entry'] == true;
      final isAsset = transaction['asset_entry'] == true;
      final isAssetRepayment = transaction['asset_loan_repayment_entry'] == true;
      final isAdjustment = type.toLowerCase() == 'adjustment';
      final isCommitteeTransfer = transaction['category']?.toString() == 'Committee Transfer';
      final isLoanActivity = isLoan || isRepayment;
      final currency = transaction['wallet_currency']?.toString() ?? '';
      final amount = (transaction['amount'] as num?)?.toDouble() ?? 0;
      final date = DateTime.tryParse(transaction['date']?.toString() ?? '');
      final category = transaction['category']?.toString().trim() ?? '';
      final description = transaction['description']?.toString().trim() ?? '';
      final rows = <MapEntry<String, String>>[];
      void add(String label, dynamic value) {
        final text = value?.toString().trim() ?? '';
        rows.add(MapEntry(label, text.isEmpty ? '—' : text));
      }
      String dateText(DateTime? value, {bool time = true}) {
        if (value == null) return '—';
        return DateFormat(time ? 'dd MMM yyyy, hh:mm a' : 'dd MMM yyyy').format(value);
      }

      if (isAsset) {
        add('Asset ID', '#' + transaction['asset_id'].toString());
        add('Asset', transaction['asset_name']);
        add('Activity', transaction['asset_action'] == 'sale' ? 'Asset Sale' : 'Asset Purchase');
        add('Date & Time', dateText(date));
        add('Category', category);
        add('Payment Type', transaction['payment_type']);
        if (transaction['party_name'] != null) add('Party', transaction['party_name']);
        if (transaction['wallet_id'] != null) add('Wallet', walletName(transaction['wallet_id']));
        add(transaction['asset_action'] == 'sale' ? 'Sale Amount' : 'Purchase Amount', currency + ' ' + amount.toStringAsFixed(2));
        add('Description', transaction['asset_description']);
        add('Notes', transaction['asset_notes']);
      } else if (isLoan) {
        add('Loan ID', '#' + transaction['loan_id'].toString());
        add('Party', transaction['party_name']);
        add('Loan Type', category);
        add('Created At', dateText(date));
        add('Lending Date', dateText(DateTime.tryParse(transaction['lending_date']?.toString() ?? ''), time: false));
        add('Due Date', dateText(DateTime.tryParse(transaction['due_date']?.toString() ?? ''), time: false));
        if (transaction['wallet_id'] != null) add('Wallet', walletName(transaction['wallet_id']));
        add('Amount', currency + ' ' + amount.toStringAsFixed(2));
        add('Remaining Amount', currency + ' ' + (((transaction['remaining_amount'] as num?)?.toDouble() ?? amount).toStringAsFixed(2)));
        add('Status', transaction['status']);
        add('Description', description);
        add('Notes', transaction['note']);
      } else if (isRepayment) {
        add('Loan ID', '#' + transaction['loan_id'].toString());
        add('Party', transaction['party_name']);
        if (isAssetRepayment) add('Asset', transaction['asset_name']);
        add('Loan Type', category);
        add('Date & Time', dateText(date));
        add('Repayment Date', dateText(DateTime.tryParse(transaction['repayment_date']?.toString() ?? ''), time: false));
        add('Wallet', walletName(transaction['wallet_id']));
        add('Amount', currency + ' ' + amount.toStringAsFixed(2));
        if (transaction['original_amount'] is num) add('Loan Currency Amount', transaction['original_currency'].toString() + ' ' + (transaction['original_amount'] as num).toDouble().toStringAsFixed(2));
        if (transaction['exchange_rate'] is num) add('Applied Rate', transaction['exchange_rate'].toString());
        add('Payment Method', transaction['payment_method']);
        add('Notes', transaction['note']);
      } else {
        add('Type', type);
        add('Date & Time', dateText(date));
        if (isTransfer) {
          add('From Wallet', walletName(transaction['wallet_id']));
          add('To Wallet', walletName(transaction['to_wallet_id']));
        } else {
          add('Wallet', walletName(transaction['wallet_id']));
        }
        if (isCommitteeTransfer) {
          final delta = (transaction['balance_delta'] as num?)?.toDouble();
          add('Transfer link', delta != null && delta < 0
              ? 'Personal Wallet → Committee Ledger'
              : 'Committee Ledger → Personal Wallet');
        }
        add('Category', category.isEmpty ? (isTransfer ? 'Transfer' : 'No category') : category);
        add('Description', description);
        add('Notes', transaction['note']);
        if (transaction['original_amount'] is num) add('Original loan amount', transaction['original_currency'].toString() + ' ' + (transaction['original_amount'] as num).toDouble().toStringAsFixed(2));
        if (transaction['exchange_rate'] is num && transaction['original_currency']?.toString().toUpperCase() != currency.toUpperCase()) {
          add('Applied rate', '1 ' + transaction['original_currency'].toString() + ' = ' + currency + ' ' + (transaction['exchange_rate'] as num).toDouble().toStringAsFixed(4));
        }
        if (isIncome && transaction['foreign_amount'] is num) add('Foreign amount', transaction['foreign_currency'].toString() + ' ' + (transaction['foreign_amount'] as num).toDouble().toStringAsFixed(2));
        if (isIncome && transaction['foreign_exchange_rate'] is num) add('Exchange rate', '1 ' + transaction['foreign_currency'].toString() + ' = ' + currency + ' ' + (transaction['foreign_exchange_rate'] as num).toDouble().toStringAsFixed(4));
        if (isIncome && transaction['foreign_rate_source'] != null) add('Rate source', transaction['foreign_rate_source']);
      }

      final balanceDelta = (transaction['balance_delta'] as num?)?.toDouble();
      final displayAmount = (isAdjustment || isCommitteeTransfer) ? (balanceDelta?.abs() ?? amount) : amount;
      final amountSign = isIncome ? '+ ' : isExpense ? '- ' :
          (isAdjustment || isCommitteeTransfer) ? ((balanceDelta ?? 0) >= 0 ? '+ ' : '- ') : '';
      final receiptType = isAsset
          ? (transaction['asset_action'] == 'sale' ? 'Asset Sale' : 'Asset Purchase')
          : isLoanActivity ? (transaction['category']?.toString() ?? type) : type;
      final doc = pw.Document();
      final pageHeight = 195 + rows.length * 30;
      doc.addPage(pw.Page(
        pageFormat: PdfPageFormat(595, pageHeight.toDouble(), marginAll: 34),
        build: (pdfContext) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Row(children: [
              pw.Container(
                width: 34, height: 34, alignment: pw.Alignment.center,
                decoration: pw.BoxDecoration(color: PdfColor.fromInt(0xFF17474A), borderRadius: pw.BorderRadius.circular(7)),
                child: pw.Text('MF', style: pw.TextStyle(color: PdfColors.white, fontSize: 17, fontWeight: pw.FontWeight.bold)),
              ),
              pw.SizedBox(width: 10),
              pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text('MY FINANCE', style: pw.TextStyle(color: PdfColor.fromInt(0xFF17474A), fontSize: 15, fontWeight: pw.FontWeight.bold)),
                
              ])),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: pw.BoxDecoration(color: PdfColor.fromInt(0xFFE8F1EE), borderRadius: pw.BorderRadius.circular(10)),
                child: pw.Text(receiptType.toUpperCase(),
                  style: pw.TextStyle(color: PdfColor.fromInt(0xFF245E50), fontSize: 10, fontWeight: pw.FontWeight.bold)),
              ),
            ]),
            pw.SizedBox(height: 15),
            pw.Container(
              padding: const pw.EdgeInsets.all(13),
              decoration: pw.BoxDecoration(color: PdfColor.fromInt(0xFFF1F5F4), borderRadius: pw.BorderRadius.circular(8)),
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.center, children: [
                  pw.Expanded(child: pw.Text('Transaction Receipt',
                    style: pw.TextStyle(color: PdfColor.fromInt(0xFF647776), fontSize: 10.5, letterSpacing: 0.6))),
                  pw.Text('(Transaction ID: #' + (transaction['id'] ?? transaction['loan_id'] ?? transaction['asset_id'] ?? '—').toString() + ')',
                    style: pw.TextStyle(color: PdfColor.fromInt(0xFF647776), fontSize: 10.5)),
                ]),
                pw.SizedBox(height: 5),
                pw.Text(amountSign + currency + ' ' + displayAmount.toStringAsFixed(2),
                  style: pw.TextStyle(color: PdfColor.fromInt(0xFF173F43), fontSize: 21, fontWeight: pw.FontWeight.bold)),
              ]),
            ),
            pw.SizedBox(height: 14),
            pw.Text('Transaction Information', style: pw.TextStyle(color: PdfColor.fromInt(0xFF173F43), fontSize: 13, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 5),
            ...rows.map((row) => pw.Container(
              padding: const pw.EdgeInsets.symmetric(vertical: 5),
              decoration: pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: PdfColor.fromInt(0xFFEDF0F0), width: 0.6))),
              child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Expanded(flex: 4, child: pw.Text(row.key, style: pw.TextStyle(color: PdfColor.fromInt(0xFF788789), fontSize: 10.5))),
                pw.SizedBox(width: 10),
                pw.Expanded(flex: 6, child: pw.Text(row.value, textAlign: pw.TextAlign.right,
                  style: pw.TextStyle(color: PdfColor.fromInt(0xFF263C3E), fontSize: 10.5, fontWeight: pw.FontWeight.bold))),
              ]),
            )),
            pw.SizedBox(height: 14),
            pw.Text(
              'This is a system-generated receipt and does not require a signature.',
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(color: PdfColor.fromInt(0xFF788789), fontSize: 8),
            ),
          ],
        ),
      ));
      final receiptId = (transaction['id'] ?? transaction['loan_id'] ?? transaction['asset_id'] ?? 'entry').toString();
      await Printing.sharePdf(bytes: await doc.save(), filename: 'transaction_receipt_' + receiptId + '.pdf');
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Unable to share receipt: ' + error.toString())));
    }
  }

  Widget _detailSection(
    BuildContext context, {
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(icon, size: 19, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 8),
            Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }

  Widget _detailRow(BuildContext context, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: Text(label, style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 6,
            child: Text(value, textAlign: TextAlign.end,
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}
