import 'package:my_finance/shared/widgets/attachment_section.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart' hide BottomSheet;
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:my_finance/shared/widgets/local_attachment_preview_grid.dart';
import 'package:my_finance/core/files/attachment_service.dart';
import 'package:my_finance/modules/finance/utils/finance_icon_resolver.dart';
import 'package:my_finance/modules/finance/navigation/finance_navigation.dart';
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:flutter/services.dart';
import 'package:my_finance/core/preferences/general_preferences.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:my_finance/core/currency/currency_catalog.dart';
import 'package:intl/intl.dart';

import 'package:my_finance/core/localization/app_text.dart';

import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'package:my_finance/modules/finance/services/currency_service.dart';
import 'package:my_finance/features/dashboard/services/dashboard_data_service.dart';
import 'package:my_finance/modules/finance/screens/transactions_screen.dart';

// Wallet ke options
// ============================================================

const List<String> walletTypes = [
  'Cash',
  'Bank',
  'Credit Card',
  'Debit Card',
  'Digital Wallet',
  'Investment',
  'Other',
  'Custom',
];

const List<IconData> walletIcons = [
  Icons.account_balance_wallet_outlined,
  Icons.account_balance_outlined,
  Icons.savings_outlined,
  Icons.credit_card_outlined,
  Icons.money_outlined,
  Icons.phone_android_outlined,
  Icons.trending_up_outlined,
  Icons.attach_money,
  Icons.payments_outlined,
  Icons.wallet_outlined,
  Icons.business_center_outlined,
  Icons.shopping_bag_outlined,
  Icons.currency_exchange_outlined,
  Icons.home_work_outlined,
  Icons.storefront_outlined,
  Icons.local_atm_outlined,
];

// ============================================================
// Wallets ka safha
// ============================================================

class _WalletWavePainter extends CustomPainter {
  final Color color;
  const _WalletWavePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width, 0);
    canvas.scale(-1, 1);

    Path wave(double offset) => Path()
      ..moveTo(0, size.height * 0.43 + offset + 1.0)
      ..quadraticBezierTo(size.width * 0.28, size.height * 0.03 - offset, size.width * 0.52, size.height * 0.43)
      ..quadraticBezierTo(size.width * 0.78, size.height * 0.88 + offset, size.width, size.height * 0.20)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(wave(2), Paint()..color = color.withValues(alpha: 0.22));
    canvas.drawPath(wave(0), Paint()..color = color.withValues(alpha: 0.55));
    canvas.drawPath(wave(-2), Paint()..color = color);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _WalletWavePainter oldDelegate) => oldDelegate.color != color;
}

/// Shows Finance wallets and provides the wallet creation and management flows.
/// Wallet balance changes are sourced from the ledger rather than display-only state.
class WalletsPage extends StatefulWidget {
  const WalletsPage({super.key});

  @override
  State<WalletsPage> createState() => _WalletsPageState();
}

class _WalletsPageState extends State<WalletsPage> {
  List<Map<String, dynamic>> wallets = [];
  Map<String, double> _walletTotalsByCurrency = {};
  String _baseCurrency = 'PKR';
  bool loading = false;
  bool _refreshInProgress = false;
  bool _refreshPending = false;
  bool hideBalances = false;
  bool _walletsExpanded = true;
  String numberFormat = '1,234.56';

  @override
  void initState() {
    super.initState();
    GeneralPreferences.instance.revision.addListener(_onPreferencesChanged);
    AppRefreshController.revision.addListener(_onAppDataChanged);
    loadWallets();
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
      await loadWallets(showLoading: false);
    } finally {
      _refreshInProgress = false;
      if (mounted && _refreshPending) {
        _refreshPending = false;
        _refreshInBackground();
      }
    }
  }

  void _onPreferencesChanged() {
    if (mounted) loadWallets(showLoading: false);
  }

  @override
  void dispose() {
    GeneralPreferences.instance.revision.removeListener(_onPreferencesChanged);
    AppRefreshController.revision.removeListener(_onAppDataChanged);
    super.dispose();
  }

  Future<void> loadWallets({bool showLoading = false}) async {
    if (!mounted) return;
    if (showLoading) setState(() => loading = true);
    try {
      final hide = await GeneralPreferences.instance.hideBalances;
      final format = await GeneralPreferences.instance.numberFormat;
      final result = List<Map<String, dynamic>>.from(
        await WalletService.getWallets(),
      );
      final totals = await DashboardDataService.getWalletTotalsByCurrency();
      final baseCurrency = await CurrencyService.getBaseCurrency();
      final values = await WalletService.getWalletDisplaySettings();
      Set<int> hidden = {};
      List<int> order = [];
      try {
        hidden = (jsonDecode(values['hidden_wallet_ids'] ?? '[]') as List)
            .map((e) => (e as num).toInt()).toSet();
      } catch (_) {}
      try {
        order = (jsonDecode(values['wallet_display_order'] ?? '[]') as List)
            .map((e) => (e as num).toInt()).toList();
      } catch (_) {}
      result.removeWhere((w) => hidden.contains((w['id'] as num).toInt()));
      result.sort((a, b) {
        final ai = order.indexOf((a['id'] as num).toInt());
        final bi = order.indexOf((b['id'] as num).toInt());
        if (ai < 0 && bi < 0) return 0;
        if (ai < 0) return 1;
        if (bi < 0) return -1;
        return ai.compareTo(bi);
      });
      if (!mounted) return;
      setState(() {
        wallets = result;
        _walletTotalsByCurrency = totals;
        _baseCurrency = baseCurrency;
        hideBalances = hide;
        numberFormat = format;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => loading = false);
      if (showLoading) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${appText(context, 'Wallets load nahi ho sake:', 'والٹس لوڈ نہیں ہو سکے:')} ${e.toString()}')),
      );
      }
    }
  }

  String formatMoney(double amount, String currency) {
    if (hideBalances) return '$currency ******';
    final locale = numberFormat == '1.234,56' ? 'de_DE' : 'en_US';
    return '$currency ${NumberFormat('#,##0.00', locale).format(amount)}';
  }

  Future<void> openWalletForm([
    Map<String, dynamic>? wallet,
  ]) async {
    // Wallet ka form aik behtar bottom sheet mein kholta hai.
    final saved = await BottomSheet.show<bool>(
      context: context,
      title: wallet != null ? 'Edit Wallet' : 'Add Wallet',
      builder: (_) => WalletFormDialog(wallet: wallet),
      backgroundColor: Theme.of(context).colorScheme.surface,
    );

    if (saved == true) {
      await loadWallets(showLoading: false);
    }
  }

  Future<void> adjustWalletBalance(Map<String, dynamic> wallet) async {
    final controller = TextEditingController(
      text: ((wallet['balance'] as num?)?.toDouble() ?? 0).toStringAsFixed(2),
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
            child: Text(appText(context, 'Cancel', 'منسوخ کریں')),
          ),
          FilledButton(
            onPressed: () {
              final value = double.tryParse(controller.text.trim());
              if (value == null || !value.isFinite) return;
              Navigator.pop(dialogContext, value);
            },
            child: Text(appText(context, 'Save', 'محفوظ کریں')),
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
        notes: wallet['notes']?.toString() ?? '',
        accountHolder: wallet['account_holder'] as String?,
        accountNoIban: wallet['account_no_iban'] as String?,
        swiftBicCode: wallet['swift_bic_code'] as String?,
        localBankCode: wallet['local_bank_code'] as String?,
        iconCode: (wallet['icon_code'] as num).toInt(),
        excludeTotal: (wallet['exclude_total'] as num? ?? 0).toInt() == 1,
      );
      await loadWallets(showLoading: false);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(appText(
          context,
          'Balance adjusted. Adjustment transaction added.',
          'بیلنس ایڈجسٹ ہو گیا۔ ایڈجسٹمنٹ کا لین دین شامل ہو گیا۔',
        ))),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> deleteWallet(Map<String, dynamic> wallet) async {
    final requireConfirmation = await GeneralPreferences.instance.deleteConfirmation;
    final confirmed = requireConfirmation ? await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(appText(context, 'Delete Wallet?', 'والٹ حذف کریں؟')),
        content: Text(
          'Kya aap "${wallet['name']}" wallet delete karna chahte hain?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(appText(context, 'Cancel', 'منسوخ کریں')), 
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(appText(context, 'Delete', 'حذف کریں')), 
          ),
        ],
      ),
    ) : true;

    if (confirmed != true) return;

    try {
      await WalletService.deleteWallet(wallet['id'] as int);
      if (await GeneralPreferences.instance.hapticFeedback) {        await HapticFeedback.selectionClick();
      }
      await loadWallets(showLoading: false);
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.toString().replaceFirst('Exception: ', ''),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      floatingActionButton: FloatingActionButton(
        onPressed: () => openWalletForm(),
        tooltip: appText(context, 'Add Wallet', 'والٹ شامل کریں'),
        mini: true,
        child: const Icon(Icons.add_rounded),
      ),
            body: RefreshIndicator(
              onRefresh: loadWallets,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: Column(
                  children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppPagePadding.defaultHorizontal, 8,
                    AppPagePadding.defaultHorizontal, 0,
                  ),
                  child: Card(
                    margin: EdgeInsets.zero,
                    elevation: 0,
                    color: Theme.of(context).colorScheme.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(
                        color: Theme.of(context).dividerColor.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      appText(context, 'Base Currency Total', 'بنیادی کرنسی کا کل'),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: 0.72),
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      formatMoney(
                                        _walletTotalsByCurrency[_baseCurrency] ?? 0,
                                        _baseCurrency,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 19,
                                        fontWeight: FontWeight.w900,
                                        color: Theme.of(context).colorScheme.onPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (_walletTotalsByCurrency.keys.any((code) => code != _baseCurrency))
                                const SizedBox(width: 12),
                              if (_walletTotalsByCurrency.keys.any((code) => code != _baseCurrency))
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        appText(context, 'Other Currencies', 'دیگر کرنسیاں'),
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: 0.72),
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      ...(_walletTotalsByCurrency.entries
                                        .where((entry) => entry.key != _baseCurrency)
                                        .toList()
                                        ..sort((a, b) => a.key.compareTo(b.key)))
                                        .take(3)
                                        .map((entry) => Padding(
                                          padding: const EdgeInsets.only(bottom: 2),
                                          child: Text(
                                            formatMoney(entry.value, entry.key),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                              color: Theme.of(context).colorScheme.onPrimary,
                                            ),
                                          ),
                                        )),
                                      if (_walletTotalsByCurrency.keys.where((code) => code != _baseCurrency).length > 3)
                                        Text(
                                          '+${_walletTotalsByCurrency.keys.where((code) => code != _baseCurrency).length - 3} more',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: Theme.of(context).colorScheme.onPrimary,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppPagePadding.defaultHorizontal, 6,
                    AppPagePadding.defaultHorizontal, 0,
                  ),
                  child: Row(
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => setState(
                          () => _walletsExpanded = !_walletsExpanded,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 6,
                            horizontal: 2,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _walletsExpanded
                                    ? Icons.keyboard_arrow_down_rounded
                                    : Icons.keyboard_arrow_right_rounded,
                                size: 23,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              const SizedBox(width: 2),
                              Text(
                                appText(context, 'Wallets', 'والٹس'),
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const Spacer(),
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(0, 32),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () async {
                          await financeNavigator(context).push(
                            MaterialPageRoute(
                              builder: (_) => WalletManagementPage(
                                hideBalances: hideBalances,
                                numberFormat: numberFormat,
                              ),
                            ),
                          );
                          await loadWallets(showLoading: false);
                        },
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.tune_rounded, size: 18),
                          const SizedBox(width: 2),
                          Text(
                            appText(context, 'Manage', 'انتظام کریں'),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ]),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: double.infinity,
                  child: AnimatedSize(
                    duration: const Duration(milliseconds: 650),
                    curve: Curves.easeInOutCubic,
                    alignment: Alignment.topCenter,
                    clipBehavior: Clip.hardEdge,
                    child: ClipRect(
                      child: Align(
                        alignment: Alignment.topCenter,
                        heightFactor: _walletsExpanded ? 1 : 0,
                        child: wallets.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Center(
                            child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.account_balance_wallet_outlined, size: 48, color: Theme.of(context).colorScheme.primary),
                              SizedBox(height: BottomSheet.fieldVerticalGap),
                              Text(
                                appText(context, 'No wallets added yet',
                                    'ابھی کوئی والٹ شامل نہیں کیا گیا'),
                                textAlign: TextAlign.center,
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                              ],
                            ),
                          ),
                        )
                      : GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 7, AppPagePadding.defaultHorizontal, 16),
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              crossAxisSpacing: 10,
                              mainAxisSpacing: 10,
                              childAspectRatio: 1.88,
                            ),
                            itemCount: wallets.length,                            itemBuilder: (context, index) {
                      final wallet = wallets[index];
                      final balance = (wallet['balance'] as num).toDouble();
                      final currency = wallet['currency'] as String;
                      final iconCode = wallet['icon_code'] as int;
                      final rawWalletType = (wallet['type'] as String?) ?? 'Wallet';
                      final customWalletType = wallet['custom_type']?.toString().trim() ?? '';
                      final walletType = rawWalletType == 'Custom' && customWalletType.isNotEmpty
                          ? customWalletType
                          : rawWalletType;
                      final excluded = (wallet['exclude_total'] as int) == 1;

                      return Card(
                        color: Theme.of(context).colorScheme.surface,
                        elevation: 0,
                        margin: EdgeInsets.zero,
                        clipBehavior: Clip.antiAlias,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: const BorderSide(color: Color(0xFFE5ECE8)),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => financeNavigator(context).push(
      MaterialPageRoute(
                            builder: (_) => TransactionsScreen(
                              walletId: wallet['id'] as int,
                              walletName: wallet['name'] as String,
                            ),
                          )),
                          child: Stack(
                          children: [
                            Positioned.fill(
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: FractionallySizedBox(
                                  widthFactor: 1,
                                  heightFactor: 0.72,
                                  child: CustomPaint(
                                    painter: _WalletWavePainter(Theme.of(context).colorScheme.primary),
                                  ),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(10, 9, 8, 10),
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        width: 34, height: 34,
                                        decoration: BoxDecoration(
                                          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(9),
                                        ),
                                        child: Icon(FinanceIconResolver.fromCodePoint(iconCode),
                                            color: Theme.of(context).colorScheme.primary, size: 20),
                                      ),
                                      SizedBox(width: 5),
                                      Expanded(
                                        child: Column(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(wallet['name'] as String,
                                              maxLines: 1, overflow: TextOverflow.ellipsis,
                                              style: TextStyle(fontSize: 11.5,
                                                fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurface)),
                                            SizedBox(height: 2),
                                            Text(walletType, maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(fontSize: 10,
                                                fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.primary)),
                                          ],
                                        ),
                                      ),
                                      PopupMenuButton<String>(
                                        tooltip: appText(context, 'Wallet actions', 'والٹ کے ایکشنز'),
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                                        onSelected: (action) {
                                          if (action == 'adjust') {
                                            adjustWalletBalance(wallet);
                                          } else if (action == 'edit') {
                                            openWalletForm(wallet);
                                          }
                                        },
                                        itemBuilder: (menuContext) => [
                                          PopupMenuItem(
                                            value: 'adjust',
                                            child: Row(
                                              children: [
                                                const Icon(Icons.account_balance_wallet_outlined, size: 19),
                                                const SizedBox(width: 10),
                                                Text(appText(menuContext, 'Adjust Balance', 'بیلنس ایڈجسٹ کریں')),
                                              ],
                                            ),
                                          ),
                                          PopupMenuItem(
                                            value: 'edit',
                                            child: Row(
                                              children: [
                                                const Icon(Icons.edit_outlined, size: 19),
                                                const SizedBox(width: 10),
                                                Text(appText(menuContext, 'Edit', 'ترمیم کریں')),
                                              ],
                                            ),
                                          ),
                                        ],
                                        icon: const Icon(Icons.more_vert_rounded, size: 20),
                                      ),
                                      if (excluded) Padding(
                                        padding: const EdgeInsets.only(bottom: 8),
                                        child: Icon(
                                          Icons.remove_circle_outline_rounded,
                                          size: 17,
                                          color: Theme.of(context).colorScheme.error,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const Spacer(),
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.center,
                                    children: [
                                      SizedBox(
                                        width: 47,
                                        child: Text(appText(context, 'BALANCE', 'بیلنس'), textAlign: TextAlign.left,
                                          style: TextStyle(fontSize: 9,
                                            fontWeight: FontWeight.w800, color: Colors.white)),
                                      ),
                                      Expanded(
                                        child: Text(formatMoney(balance, currency),
                                          maxLines: 1, textAlign: TextAlign.end,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontSize: 12,
                                            fontWeight: FontWeight.w900, color: Theme.of(context).colorScheme.surface,
                                            letterSpacing: -0.2)),
                                      ),
                                      if (excluded) ...[
                                        SizedBox(width: 3),
                                        const Icon(Icons.visibility_off_outlined,
                                          size: 11, color: Colors.white),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                          ),
                        ),
                      );
                            },
                          ),
                      ),
                    ),
                  ),
                ),
                  ],
                ),
              ),
            ),
    );
  }
}

// ============================================================
// Wallet add ya edit karne ka form
// ============================================================

/// Naya wallet create ya existing wallet edit karne ka form hai.
class WalletFormDialog extends StatefulWidget {
  final Map<String, dynamic>? wallet;

  const WalletFormDialog({
    super.key,
    this.wallet,
  });

  @override
  State<WalletFormDialog> createState() => _WalletFormDialogState();
}

class _WalletFormDialogState extends State<WalletFormDialog> {
  final formKey = GlobalKey<FormState>();

  late final TextEditingController nameController;
  late final TextEditingController customTypeController;
  late final TextEditingController openingController;
  late final TextEditingController currentController;
  late final TextEditingController accountHolderController;
  late final TextEditingController accountNoIbanController;
  late final TextEditingController swiftBicCodeController;
  late final TextEditingController localBankCodeController;
  late final TextEditingController notesController;
  final ImagePicker _imagePicker = ImagePicker();
  final List<XFile> selectedNoteImages = [];
  final List<PlatformFile> selectedNotePdfs = [];

  late String selectedType;
  late String selectedCurrency;
  late int selectedIcon;
  late bool excludeTotal;

  bool saving = false;
  final GlobalKey _currencyPickerKey = GlobalKey();
  final GlobalKey _walletIconPickerKey = GlobalKey();

  bool get isEditing => widget.wallet != null;

  @override
  void initState() {
    super.initState();

    final wallet = widget.wallet;
        nameController = TextEditingController(
      text: wallet?['name'] as String? ?? '',
    );
    customTypeController = TextEditingController(
      text: wallet?['custom_type'] as String? ?? '',
    );
    openingController = TextEditingController(
      text: (wallet?['opening_balance'] ?? 0).toString(),
    );
    currentController = TextEditingController(
      text: (wallet?['balance'] ?? 0).toString(),
    );
    accountHolderController = TextEditingController(text: wallet?['account_holder'] as String? ?? '');
    accountNoIbanController = TextEditingController(text: wallet?['account_no_iban'] as String? ?? '');
    swiftBicCodeController = TextEditingController(text: wallet?['swift_bic_code'] as String? ?? '');
    localBankCodeController = TextEditingController(text: wallet?['local_bank_code'] as String? ?? '');
    notesController = TextEditingController(text: wallet?['notes'] as String? ?? '');

    selectedType = wallet?['type'] as String? ?? 'Cash';
    selectedCurrency = wallet?['currency'] as String? ?? 'PKR';
    _loadBaseCurrencyAsDefault();

    if (!walletTypes.contains(selectedType)) selectedType = 'Other';
    if (!CurrencyCatalog.supported.contains(selectedCurrency) && !isEditing) {
      selectedCurrency = 'PKR';
    }

    selectedIcon =
        wallet?['icon_code'] as int? ?? walletIcons.first.codePoint;
    excludeTotal = (wallet?['exclude_total'] as int? ?? 0) == 1;
  }

  Future<void> _loadBaseCurrencyAsDefault() async {
    if (isEditing) return;
    try {
      final baseCurrency = await CurrencyService.getBaseCurrency();
      if (!mounted || !CurrencyCatalog.supported.contains(baseCurrency)) return;
      setState(() => selectedCurrency = baseCurrency);
    } catch (_) {
      // Keep PKR as a safe default if preferences cannot be read.
    }
  }

  @override
  void dispose() {
    nameController.dispose();
    customTypeController.dispose();
    openingController.dispose();
    currentController.dispose();
    accountHolderController.dispose();
    accountNoIbanController.dispose();
    swiftBicCodeController.dispose();
    localBankCodeController.dispose();
    notesController.dispose();
    super.dispose();
  }

  double readAmount(TextEditingController controller) {
    return double.tryParse(controller.text.trim()) ?? 0;
  }

  void _selectZeroAmountOnTap(TextEditingController controller) {
    if ((double.tryParse(controller.text.trim()) ?? double.nan) == 0) {
      controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: controller.text.length,
      );
    }
  }
  Future<void> saveWallet() async {
    if (!formKey.currentState!.validate()) return;

    setState(() => saving = true);

    try {
      final int walletId;
      if (isEditing) {
        await WalletService.updateWallet(
          id: widget.wallet!['id'] as int,
          name: nameController.text,
          type: selectedType,
          customType: selectedType == 'Custom'
              ? customTypeController.text.trim()
              : null,
          currency: selectedCurrency,
          requestedCurrentBalance: readAmount(currentController),
          accountHolder: accountHolderController.text.trim().isEmpty ? null : accountHolderController.text.trim(),
          accountNoIban: accountNoIbanController.text.trim().isEmpty ? null : accountNoIbanController.text.trim(),
          swiftBicCode: swiftBicCodeController.text.trim().isEmpty ? null : swiftBicCodeController.text.trim(),
          localBankCode: localBankCodeController.text.trim().isEmpty ? null : localBankCodeController.text.trim(),
          notes: notesController.text.trim(),
          iconCode: selectedIcon,
          excludeTotal: excludeTotal,
        );
        walletId = widget.wallet!['id'] as int;
      } else {
        walletId = await WalletService.addWallet(
          name: nameController.text,
          type: selectedType,
          customType: selectedType == 'Custom'
              ? customTypeController.text.trim()
              : null,
          currency: selectedCurrency,
          openingBalance: readAmount(openingController),
          accountHolder: accountHolderController.text.trim().isEmpty ? null : accountHolderController.text.trim(),
          accountNoIban: accountNoIbanController.text.trim().isEmpty ? null : accountNoIbanController.text.trim(),
          swiftBicCode: swiftBicCodeController.text.trim().isEmpty ? null : swiftBicCodeController.text.trim(),
          localBankCode: localBankCodeController.text.trim().isEmpty ? null : localBankCodeController.text.trim(),
          notes: notesController.text.trim(),
          iconCode: selectedIcon,
          excludeTotal: excludeTotal,
        );
      }

      String? attachmentWarning;
      final selectedAttachments = <({String path, String name})>[];
      for (final image in selectedNoteImages) {
        selectedAttachments.add((path: image.path, name: image.name));
      }
      for (final pdf in selectedNotePdfs) {
        if (pdf.path != null) selectedAttachments.add((path: pdf.path!, name: pdf.name));
      }
      for (final attachment in selectedAttachments) {
        try {
          await AttachmentService.addAttachment(
            ownerType: AttachmentOwnerTypes.wallet,
            ownerId: walletId,
            sourcePath: attachment.path,
            originalFileName: attachment.name,
          );
        } catch (e) {
          attachmentWarning ??= e.toString().replaceFirst('Exception: ', '');
        }
      }

      if (await GeneralPreferences.instance.hapticFeedback) {
        await HapticFeedback.selectionClick();
      }
      if (!mounted) return;
      if (attachmentWarning != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Wallet saved, but an attachment could not be added: $attachmentWarning')),
        );
      }
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.toString().replaceFirst('Exception: ', ''),
          ),
        ),
      );
      setState(() => saving = false);
    }
  }

  static const Map<String,String> _walletCurrencyFlags = {'PKR':'🇵🇰','USD':'🇺🇸','GBP':'🇬🇧','EUR':'🇪🇺','AED':'🇦🇪','SAR':'🇸🇦','INR':'🇮🇳','CAD':'🇨🇦','AUD':'🇦🇺','JPY':'🇯🇵','CNY':'🇨🇳','CHF':'🇨🇭','SGD':'🇸🇬','NZD':'🇳🇿','KWD':'🇰🇼','QAR':'🇶🇦','BHD':'🇧🇭','OMR':'🇴🇲','MYR':'🇲🇾','TRY':'🇹🇷','ZAR':'🇿🇦','HKD':'🇭🇰','IDR':'🇮🇩','KRW':'🇰🇷','THB':'🇹🇭'};
  static const Map<String,String> _walletCurrencyNames = {'PKR':'Pakistani Rupee','USD':'US Dollar','GBP':'British Pound','EUR':'Euro','AED':'UAE Dirham','SAR':'Saudi Riyal','INR':'Indian Rupee','CAD':'Canadian Dollar','AUD':'Australian Dollar','JPY':'Japanese Yen','CNY':'Chinese Yuan','CHF':'Swiss Franc','SGD':'Singapore Dollar','NZD':'New Zealand Dollar','KWD':'Kuwaiti Dinar','QAR':'Qatari Riyal','BHD':'Bahraini Dinar','OMR':'Omani Rial','MYR':'Malaysian Ringgit','TRY':'Turkish Lira','ZAR':'South African Rand','HKD':'Hong Kong Dollar','IDR':'Indonesian Rupiah','KRW':'South Korean Won','THB':'Thai Baht'};

  static const Map<String, IconData> _walletTypeIcons = {
    'Cash': Icons.payments_outlined,
    'Bank': Icons.account_balance_outlined,
    'Credit Card': Icons.credit_card_outlined,
    'Debit Card': Icons.credit_card_rounded,
    'Digital Wallet': Icons.account_balance_wallet_outlined,
    'Investment': Icons.trending_up_rounded,
    'Other': Icons.category_outlined,
    'Custom': Icons.tune_rounded,
  };

  Offset _pickerAnchorCenter(GlobalKey key) {
    final renderObject = key.currentContext?.findRenderObject();
    if (renderObject is RenderBox && renderObject.hasSize) {
      final topLeft = renderObject.localToGlobal(Offset.zero);
      return Offset(topLeft.dx + renderObject.size.width / 2, topLeft.dy);
    }
    final size = MediaQuery.sizeOf(context);
    return Offset(size.width / 2, size.height * .65);
  }

  Alignment _dialogAlignmentCenteredOnAnchor(Offset anchor, Size screen) {
    final centerX = anchor.dx.clamp(12.0, screen.width - 12.0);
    final centerY = anchor.dy.clamp(12.0, screen.height - 12.0);
    return Alignment(
      (centerX / screen.width) * 2 - 1,
      (centerY / screen.height) * 2 - 1,
    );
  }

  Alignment _dialogAlignmentAbove(Offset anchor, Size screen, double height) {
    final centerX = anchor.dx.clamp(12.0, screen.width - 12.0);
    final top = (anchor.dy - height - 8).clamp(8.0, screen.height - height - 8);
    final centerY = top + height / 2;
    return Alignment(
      (centerX / screen.width) * 2 - 1,
      (centerY / screen.height) * 2 - 1,
    );
  }

  Widget _notesField() {
    return TextFormField(
      controller: notesController,
      enabled: !saving,
      maxLines: 2,
      decoration: _fieldDecoration('Notes', icon: Icons.notes_rounded, multiline: true).copyWith(
        suffixIcon: PopupMenuButton<String>(
          tooltip: appText(context, 'Add attachment', 'منسلک فائل شامل کریں'),
          icon: Icon(Icons.attach_file_rounded, color: Theme.of(context).colorScheme.primary),
          onSelected: (value) {
            if (value == 'camera') {
              _pickNoteImage(ImageSource.camera);
            } else if (value == 'gallery') {
              _pickNoteImage(ImageSource.gallery);
            } else if (value == 'pdf') {
              _pickNotePdfs();
            }
          },
          itemBuilder: (context) => [
            PopupMenuItem(value: 'camera', child: Text(appText(context, 'Camera', 'کیمرہ'))),
            PopupMenuItem(value: 'gallery', child: Text(appText(context, 'Gallery', 'گیلری'))),
            PopupMenuItem(value: 'pdf', child: Text(appText(context, 'Add PDFs', 'PDF فائلیں شامل کریں'))),
          ],
        ),
      ),
    );
  }

  Future<void> _pickNoteImage(ImageSource source) async {
    try {
      if (source == ImageSource.gallery) {
        final pickedImages = await _imagePicker.pickMultiImage(imageQuality: 85);
        if (pickedImages.isNotEmpty && mounted) {
          setState(() => selectedNoteImages.addAll(pickedImages));
        }
      } else {
        final picked = await _imagePicker.pickImage(source: source, imageQuality: 85);
        if (picked != null && mounted) {
          setState(() => selectedNoteImages.add(picked));
        }
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${appText(context, 'Image could not be selected', 'تصویر منتخب نہیں ہو سکی')}: $e')),
      );
    }
  }

  Future<void> _pickNotePdfs() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
        allowMultiple: true,
      );
      if (result != null && mounted) {
        setState(() => selectedNotePdfs.addAll(result.files.where((file) => file.path != null)));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${appText(context, 'PDF could not be selected', 'PDF منتخب نہیں ہو سکی')}: $e')),
      );
    }
  }

  Future<void> _showWalletIconPicker() async {
    final theme = Theme.of(context);
    final screen = MediaQuery.sizeOf(context);
    final anchor = _pickerAnchorCenter(_walletIconPickerKey);
    final popupWidth = (screen.width - 32).clamp(220.0, 280.0).toDouble();
    const popupHeight = 190.0;
    final picked = await showDialog<int>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => Dialog(
        insetPadding: EdgeInsets.zero,
        alignment: _dialogAlignmentCenteredOnAnchor(anchor, screen),
        backgroundColor: theme.colorScheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        constraints: BoxConstraints.tightFor(width: popupWidth, height: popupHeight),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: walletIcons.map((icon) {
              final selected = selectedIcon == icon.codePoint;
              return InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => Navigator.pop(dialogContext, icon.codePoint),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  width: 48,
                  height: 34,
                  decoration: BoxDecoration(
                    color: selected
                        ? theme.colorScheme.primary.withValues(alpha: 0.12)
                        : theme.colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: selected
                          ? theme.colorScheme.primary
                          : theme.colorScheme.outlineVariant,
                      width: selected ? 1.5 : 1,
                    ),
                  ),
                  child: Icon(
                    icon,
                    size: 20,
                    color: selected
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurfaceVariant,
                  ),                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
    if (picked != null && mounted) {
      setState(() => selectedIcon = picked);
    }
  }


  Future<void> _showWalletCurrencyPicker() async {
    final theme = Theme.of(context);
    final screen = MediaQuery.sizeOf(context);
    final anchor = _pickerAnchorCenter(_currencyPickerKey);
    final availableAbove = (anchor.dy - 12).clamp(180.0, screen.height * .82);
    final popupHeight = availableAbove.toDouble();
    final popupWidth = (screen.width - 32).clamp(210.0, 232.0).toDouble();
    final picked = await showDialog<String>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        var query = '';
        return StatefulBuilder(builder: (context, setDialogState) {
          final currencies = CurrencyCatalog.supported.toList()..sort();
          final filtered = currencies.where((code) {
            final name = _walletCurrencyNames[code] ?? code;
            final q = query.trim().toLowerCase();
            return q.isEmpty || code.toLowerCase().contains(q) || name.toLowerCase().contains(q);
          }).toList();
          return Dialog(
            insetPadding: EdgeInsets.zero,
            alignment: _dialogAlignmentAbove(anchor, screen, popupHeight),
            backgroundColor: theme.colorScheme.surface,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            constraints: BoxConstraints.tightFor(width: popupWidth, height: popupHeight),
            child: SizedBox(
              width: popupWidth,
              height: popupHeight,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Center(child: Container(width: 34, height: 4, decoration: BoxDecoration(
                    color: theme.colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(4),
                  ))),
                  const SizedBox(height: 14),
                  Text(appText(context, 'Choose currency', 'کرنسی منتخب کریں'), maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(appText(context, 'Search by name or code', 'نام یا کوڈ سے تلاش کریں'), maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                  const SizedBox(height: BottomSheet.fieldVerticalGap),
                  TextField(
                    autofocus: true,
                    onChanged: (v) => setDialogState(() => query = v),
                    decoration: BottomSheet.fieldDecoration(context, InputDecoration(
                      hintText: appText(context, 'Search...', 'تلاش کریں...'),
                      prefixIcon: const Icon(Icons.search_rounded, size: 19),
                      prefixIconConstraints: const BoxConstraints(minWidth: 36),
                      filled: true,
                      fillColor: theme.colorScheme.surfaceContainerHighest,
                    )),
                  ),
                  const SizedBox(height: BottomSheet.fieldVerticalGap),
                  Expanded(child: ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 4),
                    itemBuilder: (context, index) {
                      final code = filtered[index];
                      final selected = code == selectedCurrency;
                      return Material(
                        color: selected
                            ? theme.colorScheme.primaryContainer.withOpacity(.65)
                            : theme.colorScheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => Navigator.pop(dialogContext, code),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                            child: Row(children: [
                              Text(_walletCurrencyFlags[code] ?? '🌐',
                                style: const TextStyle(fontSize: 21)),
                              const SizedBox(width: 7),
                              Expanded(child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(code, maxLines: 1, overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                                  Text(_walletCurrencyNames[code] ?? code,
                                    maxLines: 1, overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant, fontSize: 10),
                                  ),
                                ],
                              )),
                              if (selected) Icon(Icons.check_circle_rounded,
                                size: 17, color: theme.colorScheme.primary),
                            ]),
                          ),
                        ),
                      );
                    },
                  )),
                ]),
              ),
            ),
          );
        });
      },
    );
    if (picked != null && mounted) setState(() => selectedCurrency = picked);
  }

  InputDecoration _baseFieldDecoration(String label, {IconData? icon}) {
    return InputDecoration(
      labelText: label,
      prefixIcon: icon == null ? null : Icon(icon, size: 19),
    );
  }

  InputDecoration _fieldDecoration(
    String label, {
    IconData? icon,
    bool multiline = false,
  }) {
    return BottomSheet.fieldDecoration(
      context,
      _baseFieldDecoration(label, icon: icon),
      multiline: multiline,
    );
  }


  @override
  Widget build(BuildContext context) {
    return Form(
      key: formKey,
      child: AppBottomSheetScrollView(
        primary: false,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppPagePadding.defaultHorizontal,
          8,
          AppPagePadding.defaultHorizontal,
          16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Preserve the original two-row wallet field positions.
            // Only shared field sizing, spacing and decoration are standardized.
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  flex: 6,
                  child: SizedBox(
                    height: BottomSheet.fieldHeight,
                    child: BottomSheet.validatedTextFormField(
                      context: context,
                      controller: nameController,
                      enabled: !saving,
                      decoration: _baseFieldDecoration(
                        'Wallet Name',
                        icon: Icons.account_balance_wallet_outlined,
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Name required';
                        }
                        return null;
                      },
                    ),
                  ),
                ),
                SizedBox(width: BottomSheet.fieldHorizontalGap),
                Expanded(
                  flex: 3,
                  child: DropdownButtonFormField<String>(
                    value: selectedType,
                    isExpanded: true,
                    decoration: _fieldDecoration(
                      'Wallet Type',
                      icon: Icons.account_balance_wallet_outlined,
                    ),
                    items: walletTypes.map((type) => DropdownMenuItem<String>(
                      value: type,
                      child: Row(children: [
                        Icon(
                          _walletTypeIcons[type] ?? Icons.wallet_outlined,
                          size: 18,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            type,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ]),
                    )).toList(),
                    onChanged: saving
                        ? null
                        : (type) {
                            if (type != null) setState(() => selectedType = type);
                          },
                  ),
                ),
              ],
            ),
            SizedBox(height: BottomSheet.fieldVerticalGap),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  flex: 6,
                  child: SizedBox(
                    height: BottomSheet.fieldHeight,
                    child: BottomSheet.validatedTextFormField(
                      context: context,
                      controller: isEditing ? currentController : openingController,
                      enabled: !saving,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                        signed: true,
                      ),
                      onTap: () => _selectZeroAmountOnTap(
                        isEditing ? currentController : openingController,
                      ),
                      maxLines: 1,
                      minLines: 1,
                      decoration: _baseFieldDecoration(
                        isEditing ? 'Current Balance' : 'Opening Balance',
                        icon: Icons.payments_outlined,
                      ),
                      validator: (value) {
                        final amount = double.tryParse(value?.trim() ?? '');
                        if (amount == null || !amount.isFinite) {
                          return 'Enter valid amount';
                        }
                        return null;
                      },                    ),
                  ),
                ),
                SizedBox(width: BottomSheet.fieldHorizontalGap),
                Expanded(
                  flex: 3,
                  child: InkWell(
                    key: _walletIconPickerKey,
                    borderRadius: BorderRadius.circular(BottomSheet.fieldRadius),
                    onTap: saving ? null : _showWalletIconPicker,
                    child: InputDecorator(
                      isEmpty: false,
                      decoration: _fieldDecoration(
                        'Wallet Icon',
                        icon: Icons.widgets_outlined,
                      ),
                      child: SizedBox(
                        height: BottomSheet.fieldHeight - 2 * BottomSheet.fieldContentPadding.vertical,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Icon(
                              FinanceIconResolver.fromCodePoint(selectedIcon),
                              size: 19,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            const Spacer(),
                            const Icon(Icons.arrow_drop_down_rounded, size: 21),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),

                      if (selectedType == 'Bank') ...[
                        SizedBox(height: BottomSheet.fieldVerticalGap),
                        SizedBox(
                          height: BottomSheet.fieldHeight,
                          child: BottomSheet.validatedTextFormField(
                            context: context,
                            controller: accountHolderController,
                            enabled: !saving,
                            textCapitalization: TextCapitalization.words,
                            decoration: _baseFieldDecoration(
                              'Account Holder',
                              icon: Icons.person_outline_rounded,
                            ),
                          ),
                        ),
                        SizedBox(height: BottomSheet.fieldVerticalGap),
                        SizedBox(
                          height: BottomSheet.fieldHeight,
                          child: BottomSheet.validatedTextFormField(
                            context: context,
                            controller: accountNoIbanController,
                            enabled: !saving,
                            textCapitalization: TextCapitalization.characters,
                            decoration: _baseFieldDecoration(
                              'Account No / IBAN',
                              icon: Icons.account_balance_outlined,
                            ),
                          ),
                        ),
                        SizedBox(height: BottomSheet.fieldVerticalGap),
                        SizedBox(
                          height: BottomSheet.fieldHeight,
                          child: BottomSheet.validatedTextFormField(
                            context: context,
                            controller: swiftBicCodeController,
                            enabled: !saving,
                            textCapitalization: TextCapitalization.characters,
                            decoration: _baseFieldDecoration(
                              'SWIFT / BIC Code',
                              icon: Icons.code_rounded,
                            ),
                          ),
                        ),
                        SizedBox(height: BottomSheet.fieldVerticalGap),
                        SizedBox(
                          height: BottomSheet.fieldHeight,
                          child: BottomSheet.validatedTextFormField(
                            context: context,
                            controller: localBankCodeController,
                            enabled: !saving,
                            textCapitalization: TextCapitalization.characters,
                            decoration: _baseFieldDecoration(
                              'Local Bank Code',
                              icon: Icons.numbers_rounded,
                            ),
                          ),
                        ),
                      ],

                      if (selectedType == 'Custom') ...[
                        SizedBox(height: BottomSheet.fieldVerticalGap),
                        SizedBox(
                          height: BottomSheet.fieldHeight,
                          child: BottomSheet.validatedTextFormField(context: context,
                            controller: customTypeController,
                            enabled: !saving,
                            decoration: _baseFieldDecoration('Custom Wallet Type'),
                            validator: (value) {
                              if (selectedType == 'Custom' &&
                                  (value == null || value.trim().isEmpty)) {
                                return 'Custom type required';
                              }
                              return null;
                            },
                          ),
                        ),
                      ],



                      SizedBox(height: BottomSheet.fieldVerticalGap),
                      // Currency picker apni separate full-width row mein rahega.
                      SizedBox(
                        key: _currencyPickerKey,
                        width: double.infinity,
                        height: BottomSheet.fieldHeight,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(BottomSheet.fieldRadius),
                          onTap: saving ? null : _showWalletCurrencyPicker,
                          child: InputDecorator(
                            isEmpty: false,
                            decoration: _fieldDecoration('Currency'),
                            child: Row(children: [
                              Text(_walletCurrencyFlags[selectedCurrency] ?? '🌐',
                                style: const TextStyle(fontSize: 21)),
                              const SizedBox(width: 8),
                              Expanded(child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(selectedCurrency, maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                                  Text(_walletCurrencyNames[selectedCurrency] ?? selectedCurrency,
                                    maxLines: 1, overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 9,
                                      color: Theme.of(context).colorScheme.onSurfaceVariant)),
                                ],
                              )),
                              const Icon(Icons.unfold_more_rounded, size: 18),
                            ]),
                          ),
                        ),
                      ),

                      SizedBox(height: BottomSheet.fieldVerticalGap),
                      _notesField(),
                      LocalAttachmentPreviewGrid(
                        images: selectedNoteImages,
                        pdfs: selectedNotePdfs,
                        onRemoveImage: (index) => setState(() => selectedNoteImages.removeAt(index)),
                        onRemovePdf: (index) => setState(() => selectedNotePdfs.removeAt(index)),
                      ),
                      if (widget.wallet != null)
                        AttachmentSection(
                          ownerType: AttachmentOwnerTypes.wallet,
                          ownerId: widget.wallet!['id'] as int,
                          allowAdd: false,
                          thumbnailGrid: true,
                          thumbnailCard: true,
                        ),
                      SizedBox(height: BottomSheet.fieldVerticalGap),
                      // Label aur standard toggle aik hi seedhi line mein.
                      Row(
                        children: [
                          Expanded(
                            child: Text(appText(context, "Exclude from Total Balance", "کل بیلنس میں شامل نہ کریں"),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                          ),
                          SizedBox(
                            height: 26,
                            child: Transform.scale(
                              scale: 0.8,
                              child: Switch.adaptive(
                                value: excludeTotal,
                                activeColor: Theme.of(context).colorScheme.primary,
                                activeTrackColor: Theme.of(context).colorScheme.primary,
                                activeThumbColor: Colors.white,
                                onChanged: (value) {
                                  setState(() => excludeTotal = value);
                                },
                              ),
                            ),
                          ),
                        ],
                      ),

                      SizedBox(height: BottomSheet.fieldVerticalGap),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: saving
                                  ? null
                                  : () => Navigator.pop(context, false),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(48),
                                foregroundColor: Theme.of(context).colorScheme.onSurface,
                                side: const BorderSide(
                                  color: Color(0xFFDDE5E0),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(13),
                                ),
                              ),
                              child: Text(appText(context, 'Cancel', 'منسوخ کریں')), 
                            ),
                          ),
                          SizedBox(width: BottomSheet.fieldHorizontalGap),
                          Expanded(
                            child: FilledButton(
                              onPressed: saving ? null : saveWallet,
                              style: FilledButton.styleFrom(
                                backgroundColor: Theme.of(context).colorScheme.primary,
                                minimumSize: const Size.fromHeight(48),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(13),
                                ),
                              ),
                              child: saving
                                  ? SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Text(appText(context, "Save Wallet", "والٹ محفوظ کریں"),
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ),
                      SizedBox(height: 4),
          ],
        ),
      ),
    );
  }
}

// ============================================================

// ============================================================
// Wallet management: ordering, archive/restore and delete
// ============================================================
/// Wallets ki detailed management aur bank-card presentation handle karta hai.
class WalletManagementPage extends StatefulWidget {
  final bool hideBalances;
  final String numberFormat;
  const WalletManagementPage({super.key, required this.hideBalances, required this.numberFormat});
  @override
  State<WalletManagementPage> createState() => _WalletManagementPageState();
}

class _WalletManagementPageState extends State<WalletManagementPage> with SingleTickerProviderStateMixin {
  List<Map<String, dynamic>> _active = [];
  List<Map<String, dynamic>> _hidden = [];
  List<Map<String, dynamic>> _archived = [];
  Set<int> _hiddenWalletIds = {};
  bool _loading = false;
  bool _refreshInProgress = false;
  bool _refreshPending = false;
  String? _loadError;
  bool _showEditAction = true;
  bool _showDeleteAction = true;
  bool _showHideAction = true;
  bool _showArchiveAction = true;
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
    AppRefreshController.revision.addListener(_onAppDataChanged);
    _loadActionSettings();
    _load();
  }

  Future<void> _loadActionSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _showEditAction = prefs.getBool('manage_wallets_show_edit') ?? true;
      _showDeleteAction = prefs.getBool('manage_wallets_show_delete') ?? true;
      _showHideAction = prefs.getBool('manage_wallets_show_hide') ?? true;
      _showArchiveAction = prefs.getBool('manage_wallets_show_archive') ?? true;
    });
  }

  Future<void> _showActionControls() async {
    var showEdit = _showEditAction;
    var showDelete = _showDeleteAction;
    var showHide = _showHideAction;
    var showArchive = _showArchiveAction;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(appText(context, 'Wallet Actions', 'والٹ کے ایکشنز')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      appText(context, 'Edit', 'ترمیم'),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 26,
                    child: Transform.scale(
                      scale: 0.66,
                      child: Switch.adaptive(
                        value: showEdit,
                    activeTrackColor: Theme.of(context).colorScheme.primary,
                        onChanged: (value) => setDialogState(() => showEdit = value),
                      ),
                    ),
                  ),
                ],
              ),

              Row(
                children: [
                  Expanded(
                    child: Text(
                      appText(context, 'Delete', 'حذف'),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 26,
                    child: Transform.scale(
                      scale: 0.66,
                      child: Switch.adaptive(
                        value: showDelete,
                    activeTrackColor: Theme.of(context).colorScheme.primary,
                        onChanged: (value) => setDialogState(() => showDelete = value),
                      ),
                    ),
                  ),
                ],
              ),

              Row(
                children: [
                  Expanded(
                    child: Text(
                      appText(context, 'Hide', 'پوشیدہ کریں'),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 26,
                    child: Transform.scale(
                      scale: 0.66,
                      child: Switch.adaptive(
                        value: showHide,
                    activeTrackColor: Theme.of(context).colorScheme.primary,
                        onChanged: (value) => setDialogState(() => showHide = value),
                      ),
                    ),
                  ),
                ],
              ),

              Row(
                children: [
                  Expanded(
                    child: Text(
                      appText(context, 'Archive', 'آرکائیو'),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 26,
                    child: Transform.scale(
                      scale: 0.66,
                      child: Switch.adaptive(
                        value: showArchive,
                    activeTrackColor: Theme.of(context).colorScheme.primary,
                        onChanged: (value) => setDialogState(() => showArchive = value),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(appText(context, 'Cancel', 'منسوخ کریں')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(appText(context, 'Save', 'محفوظ کریں')),
            ),
          ],
        ),
      ),
    );

    if (saved != true || !mounted) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('manage_wallets_show_edit', showEdit);
    await prefs.setBool('manage_wallets_show_delete', showDelete);
    await prefs.setBool('manage_wallets_show_hide', showHide);
    await prefs.setBool('manage_wallets_show_archive', showArchive);
    if (!mounted) return;
    setState(() {
      _showEditAction = showEdit;
      _showDeleteAction = showDelete;
      _showHideAction = showHide;
      _showArchiveAction = showArchive;
    });
  }

  void _onAppDataChanged() { if (mounted) _refreshInBackground(); }

  Future<void> _refreshInBackground() async {
    if (!mounted) return;
    if (_refreshInProgress) { _refreshPending = true; return; }
    _refreshInProgress = true;
    try { await _load(showLoading: false); }
    finally { _refreshInProgress = false; if (mounted && _refreshPending) { _refreshPending = false; _refreshInBackground(); } }
  }

  @override
  void dispose() {
    AppRefreshController.revision.removeListener(_onAppDataChanged);
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _saveIds(String key, List<int> ids) async {
    await WalletService.saveWalletIdSettings(key, ids);
  }

  Future<void> _load({bool showLoading = false}) async {
    if (!mounted) return;
    if (showLoading) setState(() { _loading = true; _loadError = null; });
    try {
      final results = await Future.wait<dynamic>([
        WalletService.getWallets(includeArchived: true),
        WalletService.getWalletDisplaySettings(),
      ]);
      final all = List<Map<String, dynamic>>.from(results[0] as List);
      final values = results[1] as Map<String, String>;
      List<int> hidden = [], order = [];
      try { hidden = (jsonDecode(values['hidden_wallet_ids'] ?? '[]') as List).map((e)=>(e as num).toInt()).toList(); } catch (_) {}
      try { order = (jsonDecode(values['wallet_display_order'] ?? '[]') as List).map((e)=>(e as num).toInt()).toList(); } catch (_) {}
      all.sort((a,b) {
        final ai=order.indexOf((a['id'] as num).toInt());
        final bi=order.indexOf((b['id'] as num).toInt());
        if(ai<0&&bi<0)return 0; if(ai<0)return 1; if(bi<0)return -1;
        return ai.compareTo(bi);
      });
      if (!mounted) return;
      setState(() {
        _hiddenWalletIds = hidden.toSet();
        _active = all.where((w)=>(w['is_archived'] as num? ?? 0).toInt() == 0 && !hidden.contains((w['id'] as num).toInt())).toList();
        _hidden = all.where((w)=>(w['is_archived'] as num? ?? 0).toInt() == 0 && hidden.contains((w['id'] as num).toInt())).toList();
        _archived = all.where((w)=>(w['is_archived'] as num? ?? 0).toInt() == 1).toList();
        _loading = false;
        _loadError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _loading = false; if (showLoading) _loadError = e.toString(); });
    }
  }

  String _money(Map<String,dynamic> w) {
    if (widget.hideBalances) return '${w['currency']} ******';    final locale = widget.numberFormat == '1.234,56' ? 'de_DE' : 'en_US';
    return "${w['currency']} ${NumberFormat('#,##0.00', locale).format((w['balance'] as num).toDouble())}";
  }

  Future<void> _setWalletHidden(Map<String,dynamic> wallet, bool hidden) async {
    final id=(wallet['id'] as num).toInt();
    final values = await WalletService.getWalletDisplaySettings();
    List<int> ids = [];
    try { ids = (jsonDecode(values['hidden_wallet_ids'] ?? '[]') as List).map((e)=>(e as num).toInt()).toList(); } catch (_) {}
    if (hidden) { if(!ids.contains(id)) ids.add(id); } else { ids.remove(id); }
    await _saveIds('hidden_wallet_ids', ids);
    await _load(showLoading: false);
  }

  Future<void> _setWalletArchived(Map<String,dynamic> wallet, bool archived) async {
    final id = (wallet['id'] as num).toInt();
    await WalletService.setWalletArchived(id, archived);
    if (!archived) {
      final values = await WalletService.getWalletDisplaySettings();
      List<int> ids = [];
      try { ids = (jsonDecode(values['hidden_wallet_ids'] ?? '[]') as List).map((e)=>(e as num).toInt()).toList(); } catch (_) {}
      ids.remove(id);
      await _saveIds('hidden_wallet_ids', ids);
      _tabs.animateTo(0);
    }
    await _load(showLoading: false);
  }

  Future<void> _edit(Map<String, dynamic> wallet) async {
    final saved = await BottomSheet.show<bool>(
      context: context,
      title: 'Edit Wallet',
      builder: (_) => WalletFormDialog(wallet: wallet),
      backgroundColor: Theme.of(context).colorScheme.surface,
    );
    if (saved == true) await _load(showLoading: false);
  }

  Future<void> _delete(Map<String,dynamic> wallet) async {
    final yes=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(
      title: Text(appText(context,'Delete Wallet?','والٹ حذف کریں؟')),
      content: Text('${appText(context, 'Delete', 'حذف کریں')} "${wallet['name']}"؟ ${appText(context, 'This cannot be undone here.', 'یہ عمل یہاں واپس نہیں ہو سکتا۔')}'),
      actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:Text(appText(context,'Cancel','منسوخ کریں'))),
        FilledButton(onPressed:()=>Navigator.pop(c,true),child:Text(appText(context,'Delete','حذف کریں')))]));
    if(yes!=true)return;
    try { await WalletService.deleteWallet((wallet['id'] as num).toInt()); await _load(showLoading: false); }
    catch(e) { if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString().replaceFirst('Exception: ','')))); }
  }

  Widget _walletTile(Map<String,dynamic> w,{required bool hidden, bool archived = false, bool isLast = false, Widget? leading}) {
    final icon=FinanceIconResolver.fromCodePoint((w['icon_code'] as num).toInt());
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: ListTile(
      dense: true,
      visualDensity: const VisualDensity(horizontal: -2, vertical: -1),
      minVerticalPadding: 6,
      contentPadding: const EdgeInsets.only(left: 12, right: 0, top: 0, bottom: 0),
      leading: leading ?? Icon(icon,color:Theme.of(context).colorScheme.primary,size:21),
      title: Column(
        mainAxisSize: MainAxisSize.max,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(w['name']?.toString() ?? 'Wallet',style:const TextStyle(fontSize:13,fontWeight:FontWeight.w700)),
          Text(_money(w),style: const TextStyle(fontSize:11)),
        ],
      ),
      trailing: (_showEditAction || _showDeleteAction || _showHideAction || _showArchiveAction)
          ? PopupMenuButton<String>(
              tooltip: appText(context, 'Wallet actions', 'والٹ کے ایکشنز'),
              onSelected: (action) {
                switch (action) {
                  case 'edit':
                    _edit(w);
                    break;
                  case 'delete':
                    _delete(w);
                    break;
                  case 'hide':
                    _setWalletHidden(w, !hidden);
                    break;
                  case 'archive':
                    _setWalletArchived(w, !archived);
                    break;
                }
              },
              itemBuilder: (context) => [
                if (_showEditAction)
                  PopupMenuItem(
                    value: 'edit',
                    child: Row(
                      children: [
                        const Icon(Icons.edit_outlined, size: 20),
                        const SizedBox(width: 12),
                        Text(appText(context, 'Edit', 'ترمیم کریں')),
                      ],
                    ),
                  ),
                if (_showDeleteAction && _showEditAction)
                  const PopupMenuDivider(),
                if (_showDeleteAction)
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(
                      children: [
                        Icon(Icons.delete_outline, size: 20, color: Theme.of(context).colorScheme.error),
                        const SizedBox(width: 12),
                        Text(appText(context, 'Delete', 'حذف کریں')),
                      ],
                    ),
                  ),
                if (_showHideAction && (_showEditAction || _showDeleteAction))
                  const PopupMenuDivider(),
                if (_showHideAction)
                  PopupMenuItem(
                    value: 'hide',
                    child: Row(
                      children: [
                        Icon(hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20),
                        const SizedBox(width: 12),
                        Text(hidden ? 'Unhide' : 'Hide'),
                      ],
                    ),
                  ),
                if (_showArchiveAction && (_showEditAction || _showDeleteAction || _showHideAction))
                  const PopupMenuDivider(),
                if (_showArchiveAction)
                  PopupMenuItem(
                    value: 'archive',
                    child: Row(
                      children: [
                        Icon(archived ? Icons.unarchive_outlined : Icons.archive_outlined, size: 20),
                        const SizedBox(width: 12),
                        Text(archived ? 'Unarchive' : 'Archive'),
                      ],
                    ),
                  ),
              ],
              icon: const Icon(Icons.more_vert),
            )
          : null,
    ));
  }

  Widget _activeList() {
    if (_active.isEmpty) return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Center(child: Text(appText(context,'No active wallets','کوئی فعال والٹ موجود نہیں'))),
    );
    return ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(12,12,12,24),
      itemCount: _active.length,
      onReorder: (oldIndex,newIndex) async {
        if(newIndex>oldIndex)newIndex--;
        if(oldIndex<0 || oldIndex>=_active.length)return;
        final item=_active.removeAt(oldIndex);
        _active.insert(newIndex.clamp(0,_active.length).toInt(),item);
        setState((){});
        await _saveIds('wallet_display_order',
          _active.map((w)=>(w['id'] as num).toInt()).toList() +
          _hidden.map((w)=>(w['id'] as num).toInt()).toList());
      },
      itemBuilder: (context,index) {
        final w=_active[index];
        return Container(
          key: ValueKey('wallet_${w['id']}'),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _walletTile(
                w,
                hidden: false,
                isLast: index == _active.length - 1,
                leading: Row(mainAxisSize: MainAxisSize.min, children: [
                  ReorderableDragStartListener(
                    index: index,
                    child: Icon(Icons.reorder_rounded, color: Theme.of(context).hintColor, size: 18),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    FinanceIconResolver.fromCodePoint((w['icon_code'] as num).toInt()),
                    color: Theme.of(context).colorScheme.primary,
                    size: 21,
                  ),
                ]),
              ),

            ],
          ),
        );
      },
    );
  }

  Widget _hiddenList() {
    if (_hidden.isEmpty) return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Center(child: Text(appText(context,'No hidden wallets','کوئی پوشیدہ والٹ موجود نہیں'))),
    );
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      itemCount: _hidden.length,
      itemBuilder: (context, index) => _walletTile(
        _hidden[index],
        hidden: true,
        isLast: index == _hidden.length - 1,
      ),
    );
  }

  Widget _archivedList() {
    if (_archived.isEmpty) return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Center(child: Text(appText(context,'No archived wallets','کوئی آرکائیو والٹ موجود نہیں'))),
    );
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      itemCount: _archived.length,
      itemBuilder: (context, index) {
        final wallet = _archived[index];
        final id = (wallet['id'] as num).toInt();
        return _walletTile(
          wallet,
          hidden: _hiddenWalletIds.contains(id),
          archived: true,
          isLast: index == _archived.length - 1,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar:AppBar(
      title:Text(appText(context,'Manage Wallets','والٹس کا انتظام')),
      backgroundColor:Theme.of(context).colorScheme.surface,
      foregroundColor:Theme.of(context).colorScheme.onSurface,
      actions: [
        IconButton(
          tooltip: appText(context, 'Wallet action controls', 'والٹ ایکشنز کی ترتیبات'),
          onPressed: _showActionControls,
          icon: const Icon(Icons.tune_rounded),
        ),
      ],
      bottom:TabBar(
        controller:_tabs,
        labelColor:Theme.of(context).colorScheme.primary,
        unselectedLabelColor:Theme.of(context).hintColor,
        indicatorColor:Theme.of(context).colorScheme.primary,        tabs:[
          Tab(text:'Active (${_active.length})'),
          Tab(text:'Hidden (${_hidden.length})'),
          Tab(text:'Archived (${_archived.length})'),
        ],
      ),
    ),
    body:_loading
      ? const Center(child:CircularProgressIndicator())
      : _loadError != null
        ? Center(child:Padding(padding:const EdgeInsets.all(20),child:Column(
            mainAxisSize:MainAxisSize.min,children:[
              Text('${appText(context, 'Wallets could not be loaded:', 'والٹس لوڈ نہیں ہو سکے:')} $_loadError',textAlign:TextAlign.center),
              const SizedBox(height: BottomSheet.fieldVerticalGap),FilledButton(onPressed:_load,child:Text(appText(context, 'Retry', 'دوبارہ کوشش کریں'))),
            ])))
        : TabBarView(controller:_tabs,children:[_activeList(),_hiddenList(),_archivedList()]),
  );
}