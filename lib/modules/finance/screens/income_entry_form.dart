import 'package:flutter/material.dart' hide BottomSheet;
import 'package:my_finance/shared/widgets/local_attachment_preview_grid.dart';
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/core/theme/app_colors.dart';
import 'package:my_finance/modules/finance/utils/finance_icon_resolver.dart';
import 'package:my_finance/modules/finance/navigation/finance_navigation.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:my_finance/core/preferences/general_preferences.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';

import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/finance/services/category_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'package:my_finance/core/files/attachment_service.dart';
import 'package:my_finance/modules/finance/services/transactions_service.dart';
import 'package:my_finance/modules/finance/services/currency_service.dart';
import 'package:my_finance/core/currency/currency_catalog.dart';
import 'package:my_finance/modules/finance/screens/categories_management_screen.dart' show CategoriesPage;
import 'package:my_finance/modules/finance/models/recurring_transaction_model.dart';
import 'package:my_finance/modules/finance/services/recurring_transaction_service.dart';

/// Naya income transaction enter aur save karne ka form.
class IncomeEntryForm extends StatefulWidget {
  const IncomeEntryForm({super.key});

  @override
  State<IncomeEntryForm> createState() => _IncomeEntryFormState();
}

class _IncomeEntryFormState extends State<IncomeEntryForm> {
  final formKey = GlobalKey<FormState>();

  final amountController = TextEditingController();
  final destinationAmountController = TextEditingController();
  final transferFeeController = TextEditingController();
  final foreignAmountController = TextEditingController();
  final exchangeRateController = TextEditingController();
  final descriptionController = TextEditingController();
  final noteController = TextEditingController();

  final ImagePicker _imagePicker = ImagePicker();

  List<Map<String, dynamic>> wallets = [];
  List<Map<String, dynamic>> transactionCategories = [];
  List<String> foreignCurrencyOptions = [];

  int? selectedWalletId;
  int? selectedDestinationWalletId;

  DateTime selectedDate = DateTime.now();
  String selectedRecurring = 'None';
  final List<XFile> selectedNoteImages = [];
  final List<PlatformFile> selectedNotePdfs = [];

  bool saving = false;
  bool loading = false;
  bool transferFeeEnabled = false;
  bool foreignIncomeEnabled = false;
  bool _foreignRateManuallyEdited = false;
  int _foreignRateRequest = 0;
  String? selectedForeignCurrency;
  String foreignRateSource = 'Automatic';

  String selectedCategory = '';
  String _dateFormat = 'dd/MM/yyyy';
  String _weekStart = 'Monday';

  bool get isTransfer => 'Income' == 'Transfer';

  @override
  void initState() {
    super.initState();
    AppRefreshController.revision.addListener(_onAppDataChanged);
    loadWallets();
  }

  void _onAppDataChanged() {
    if (mounted) loadWallets(preserveSelections: true);
  }

  @override
  void dispose() {
    AppRefreshController.revision.removeListener(_onAppDataChanged);
    amountController.dispose();
    destinationAmountController.dispose();
    transferFeeController.dispose();
    foreignAmountController.dispose();
    exchangeRateController.dispose();
    descriptionController.dispose();
    noteController.dispose();
    super.dispose();
  }

  Future<void> loadWallets({bool preserveSelections = false}) async {
    final previousWalletId = selectedWalletId;
    final previousDestinationWalletId = selectedDestinationWalletId;
    final previousWalletCurrency = selectedWallet?['currency']?.toString().toUpperCase();
    final previousDate = selectedDate;
    final values = await Future.wait<dynamic>([
      SharedPreferences.getInstance(),
      GeneralPreferences.instance.rememberWallet,
      GeneralPreferences.instance.defaultDate,
      GeneralPreferences.instance.weekStart,
      WalletService.getWallets(),
      isTransfer
          ? Future.value(<Map<String, dynamic>>[])
          : CategoryService.getActiveCategoryMaps('Income'),
      CurrencyService.getExchangeRates(),
      CurrencyService.getManualCurrencyPairs(),
      CurrencyService.getBaseCurrency(),
    ]);
    final prefs = values[0] as SharedPreferences;
    final rememberWallet = values[1] as bool;
    final defaultDate = values[2] as String;
    final weekStart = values[3] as String;
    final savedDate = prefs.getString('general_last_transaction_date');
    final result = values[4] as List<Map<String, dynamic>>;
    final categories = values[5] as List<Map<String, dynamic>>;
    final rates = values[6] as List<Map<String, dynamic>>;
    final pairs = values[7] as List<Map<String, dynamic>>;
    final baseCurrency = values[8] as String;
    final currencySet = <String>{
      ...result.map((w) => (w['currency'] ?? '').toString().toUpperCase()),
      ...rates.map((r) => (r['currency'] ?? '').toString().toUpperCase()),
      ...pairs.expand((p) => [p['from_currency'], p['to_currency']].map((v) => (v ?? '').toString().toUpperCase())),
      baseCurrency,
    }..addAll(CurrencyCatalog.supported)
      ..removeWhere((code) => code.isEmpty);

    if (!mounted) return;

    setState(() {
      wallets = result;
      foreignCurrencyOptions = currencySet.toList()..sort();
      transactionCategories = categories;
      loading = false;

      _dateFormat = prefs.getString('general_date_format') ?? 'dd/MM/yyyy';
      _weekStart = weekStart;
      if (preserveSelections) {
        selectedDate = previousDate;
      } else if (defaultDate == 'Last Selected Date' && savedDate != null) {
        selectedDate = DateTime.tryParse(savedDate) ?? DateTime.now();
      }
      if (wallets.isNotEmpty) {
        final savedWalletId = rememberWallet ? prefs.getInt('general_last_wallet_id') : null;
        final preferredWalletId = preserveSelections ? previousWalletId : savedWalletId;
        selectedWalletId = wallets.any((w) => w['id'] == preferredWalletId)
            ? preferredWalletId : wallets.first['id'] as int;
        if (isTransfer && wallets.length > 1) {
          final preferredDestinationId = preserveSelections
              ? previousDestinationWalletId : wallets[1]['id'] as int;
          selectedDestinationWalletId = wallets.any((w) => w['id'] == preferredDestinationId)
              ? preferredDestinationId : wallets.firstWhere((w) => w['id'] != selectedWalletId)['id'] as int;
        }
      }

      final selectedWalletCode =
          (selectedWallet?['currency'] ?? 'PKR').toString().toUpperCase();
      final walletCurrencyChanged =
          previousWalletCurrency != null && previousWalletCurrency != selectedWalletCode;
      if (!preserveSelections ||
          previousWalletId != selectedWalletId ||
          walletCurrencyChanged ||
          selectedForeignCurrency == null ||
          !foreignCurrencyOptions.contains(selectedForeignCurrency)) {
        selectedForeignCurrency = selectedWalletCode;
      }

      if (transactionCategories.isNotEmpty &&
          !transactionCategories.any(
            (category) => category['name'] == selectedCategory,
          )) {
        selectedCategory = transactionCategories.first['name'] as String;
      }
    });
  }

  Map<String, dynamic>? get selectedWallet {
    for (final wallet in wallets) {
      if (wallet['id'] == selectedWalletId) return wallet;
    }
    return null;
  }

  Map<String, dynamic>? get selectedDestinationWallet {
    for (final wallet in wallets) {
      if (wallet['id'] == selectedDestinationWalletId) return wallet;
    }
    return null;
  }

  InputDecoration decoration(String label, {IconData? icon, bool multiline = false, bool shiftTextLeft = false}) {
    final base = InputDecoration(
      labelText: shiftTextLeft ? null : label,
      label: shiftTextLeft
          ? Transform.translate(
              offset: const Offset(8, 0),
              child: Text(label),
            )
          : null,
      prefixIcon: icon == null ? null : Icon(icon),
    );
    final shared = BottomSheet.fieldDecoration(context, base, multiline: multiline);
    if (!shiftTextLeft) return shared;
    final padding = shared.contentPadding as EdgeInsets? ?? BottomSheet.fieldContentPadding;
    return shared.copyWith(
      contentPadding: EdgeInsets.fromLTRB(
        (padding.left - 8).clamp(0.0, padding.left),
        padding.top,
        padding.right,
        padding.bottom,
      ),
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: selectedDate,
      locale: _weekStart == 'Sunday' ? const Locale('en', 'US') : const Locale('en', 'GB'),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );

    if (picked == null || !mounted) return;

    setState(() {
      selectedDate = DateTime(
        picked.year,
        picked.month,
        picked.day,
        selectedDate.hour,
        selectedDate.minute,
      );
    });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(selectedDate),
    );

    if (picked == null || !mounted) return;

    setState(() {
      selectedDate = DateTime(
        selectedDate.year,
        selectedDate.month,
        selectedDate.day,
        picked.hour,
        picked.minute,
      );
    });
  }

  Future<void> _showRecurringOptions() async {
    const options = ['None', 'Daily', 'Weekly', 'Monthly', 'Yearly'];

    final selected = await BottomSheet.show<String>(
      context: context,
      title: appText(context, "Recurring", "بار بار ہونے والا"),
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ...options.map(
            (option) => ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: AppPagePadding.defaultHorizontal),
              title: Text(option),
              trailing: selectedRecurring == option
                  ? Icon(Icons.check_circle, color: Theme.of(context).colorScheme.primary)
                  : Icon(Icons.circle_outlined, color: Theme.of(context).hintColor),
              onTap: () => Navigator.pop(sheetContext, option),
            ),
          ),
        ],
      ),
    );

    if (selected != null && mounted) {
      setState(() => selectedRecurring = selected);
    }
  }

  Widget _buildDateTimeRecurringBox() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border.all(color: Theme.of(context).colorScheme.outline),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 1,
            child: InkWell(
              onTap: _pickDate,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(appText(context, "Date", "تاریخ"), style: TextStyle(fontSize: 10, color: Theme.of(context).hintColor)),
                    SizedBox(height: 3),
                    Row(
                      children: [
                        const Icon(Icons.calendar_today_outlined, size: 15),
                        SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            DateFormat(_dateFormat).format(selectedDate),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          Container(width: 1, height: 30, color: Theme.of(context).dividerColor),
          Expanded(
            flex: 1,
            child: InkWell(
              onTap: _pickTime,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text(appText(context, "Time", "وقت"), style: TextStyle(fontSize: 10, color: Theme.of(context).hintColor)),
                    SizedBox(height: 3),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.access_time_rounded, size: 15),
                        SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            DateFormat('h:mm a').format(selectedDate),
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          Container(width: 1, height: 30, color: Theme.of(context).dividerColor),
          Expanded(
            flex: 1,
            child: InkWell(
              onTap: _showRecurringOptions,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(appText(context, "Recurring", "بار بار ہونے والا"), style: TextStyle(fontSize: 10, color: Theme.of(context).hintColor)),
                    SizedBox(height: 3),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        const Icon(Icons.repeat_rounded, size: 15),
                        SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            selectedRecurring,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _amountField() {
    return BottomSheet.validatedTextFormField(
      context: context,
      controller: amountController,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: decoration('Amount', icon: Icons.payments_outlined),
      textLeftShift: 8,
      validator: (value) {
        final amount = double.tryParse(value?.trim() ?? '');
        if (amount == null || !amount.isFinite || amount <= 0) {
          return 'Valid amount enter karein.';
        }
        return null;
      },
    );
  }

  Widget _walletField() {
    return DropdownButtonFormField<int>(
      value: selectedWalletId,
      isExpanded: true,
      decoration: decoration(
        isTransfer ? 'From Wallet' : 'Wallet',
        icon: Icons.account_balance_wallet_outlined,
      ),
      items: wallets.map((wallet) => DropdownMenuItem<int>(
        value: wallet['id'] as int,
        child: Text(
          '${wallet['name']} (${wallet['currency']})',
          overflow: TextOverflow.ellipsis,
        ),
      )).toList(),
      onChanged: (value) {
        setState(() {
          selectedWalletId = value;
          if (value != null) {
            final wallet = wallets.firstWhere((item) => item['id'] == value);
            selectedForeignCurrency =
                (wallet['currency'] ?? 'PKR').toString().toUpperCase();
          }
        });
        if (foreignIncomeEnabled) _refreshForeignConversion();
      },
    );
  }

  Widget _destinationWalletField() {
    return DropdownButtonFormField<int>(
      value: selectedDestinationWalletId,
      isExpanded: true,
      decoration: decoration(
        'To Wallet',
        icon: Icons.account_balance_outlined,
      ),
      items: wallets.where((wallet) => wallet['id'] != selectedWalletId)
          .map((wallet) => DropdownMenuItem<int>(
            value: wallet['id'] as int,
            child: Text(
              '${wallet['name']} (${wallet['currency']})',
              overflow: TextOverflow.ellipsis,
            ),
          )).toList(),
      onChanged: (value) => setState(() => selectedDestinationWalletId = value),
    );
  }

  Future<void> _manageCategories() async {
    await financeNavigator(context).push<void>(
      MaterialPageRoute(
        builder: (_) => CategoriesPage(initialType: 'Income'),
      ),
    );

    if (!mounted) return;
    final categories = await CategoryService.getCategoryMaps(
      'Income',
    );
    if (!mounted) return;

    setState(() {
      transactionCategories = categories;
      if (!categories.any(
        (category) => category['name'] == selectedCategory,
      )) {
        selectedCategory = categories.isEmpty
            ? ''
            : categories.first['name'] as String;
      }
    });
  }

  Widget _categoryField() {
    return DropdownButtonFormField<String>(
      value: transactionCategories.any(
        (category) => category['name'] == selectedCategory,
      ) ? selectedCategory : null,
      isExpanded: true,
      decoration: decoration('Category', icon: Icons.category_outlined).copyWith(
        suffixIcon: IconButton(
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 32, height: 48),
          alignment: Alignment.centerRight,
          tooltip: appText(context, 'Manage Categories', 'زمرے منظم کریں'),
          icon: const Icon(Icons.tune_rounded),
          onPressed: _manageCategories,
        ),
      ),
      hint: Text(appText(context, 'Select Category', 'زمرہ منتخب کریں')),
      selectedItemBuilder: (context) {
        return transactionCategories.map((category) {
          final iconCode = category['icon'] as int;
          return Transform.translate(
            offset: const Offset(-8, 0),
            child: Row(
              children: [
                Icon(
                  FinanceIconResolver.fromCodePoint(iconCode),
                  size: 19,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    category['name'] as String,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          );
        }).toList();
      },
      items: transactionCategories.map((category) {
        final iconCode = category['icon'] as int;
        return DropdownMenuItem<String>(
          value: category['name'] as String,
          child: Row(
            children: [
              Icon(
                FinanceIconResolver.fromCodePoint(iconCode),
                size: 19,
                color: Theme.of(context).colorScheme.primary,
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  category['name'] as String,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        );
      }).toList(),
      onChanged: (value) {
        if (value != null) setState(() => selectedCategory = value);
      },
    );
  }

  Widget _categoryAndForeignToggleRow() {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: _categoryField(),
        ),
        const SizedBox(width: 7),
        SizedBox(
          width: 98,
          height: 48,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 26,
                  child: Transform.scale(
                    scale: 0.8,
                    child: Switch.adaptive(
                      value: foreignIncomeEnabled,
                      activeColor: scheme.primary,
                      activeTrackColor: scheme.primary,
                      activeThumbColor: Colors.white,
                      onChanged: (value) async {
                        setState(() {
                          foreignIncomeEnabled = value;
                          _foreignRateRequest++;
                          _foreignRateManuallyEdited = false;
                          // The same Amount field is used in both modes.
                          // Clear any normal/manual amount when switching modes.
                          amountController.clear();
                          if (value) {
                            foreignAmountController.clear();
                            exchangeRateController.clear();
                            selectedForeignCurrency = _walletCurrency;
                          } else {
                            foreignAmountController.clear();
                            exchangeRateController.clear();
                          }
                        });
                        if (value) await _refreshForeignConversion();
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 1),
                const Text(
                  'Foreign Income',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  String get _walletCurrency =>
      (selectedWallet?['currency'] ?? 'PKR').toString().toUpperCase();

  bool get _sameForeignWalletCurrency =>
      selectedForeignCurrency != null &&
      selectedForeignCurrency!.toUpperCase() == _walletCurrency;

  void _recalculateWalletAmount() {
    final foreign = double.tryParse(foreignAmountController.text.trim());
    final rate = _sameForeignWalletCurrency
        ? 1.0
        : double.tryParse(exchangeRateController.text.trim());
    if (foreign == null || !foreign.isFinite || foreign <= 0 ||
        rate == null || !rate.isFinite || rate <= 0) {
      amountController.clear();
      return;
    }
    final value = foreign * rate;
    amountController.value = TextEditingValue(
      text: value.toStringAsFixed(2),
      selection: TextSelection.collapsed(offset: value.toStringAsFixed(2).length),
    );
  }

  Future<void> _refreshForeignConversion() async {
    if (!foreignIncomeEnabled || selectedWallet == null ||
        selectedForeignCurrency == null) return;
    final requestId = ++_foreignRateRequest;
    final from = selectedForeignCurrency!.toUpperCase();
    final to = _walletCurrency;
    if (from == to) {
      if (!mounted) return;
      setState(() {
        exchangeRateController.text = '1';
        foreignRateSource = 'Same Currency';
      });
      _recalculateWalletAmount();
      return;
    }

    // Purana pair rate clear karein; refresh background mein hota hai aur
    // form par koi loading indicator ya blocking wait nahi dikhaya jata.
    setState(() {
      _foreignRateManuallyEdited = false;
      exchangeRateController.clear();
      amountController.clear();
    });

    try {
      final online = await CurrencyService.isOnline(forceRefresh: true);
      if (online) {
        // Existing saved automatic rates ko bhi fresh online rates se update karein.
        await CurrencyService.refreshMissingExchangeRatesOnline(
          currencies: [from, to],
          forceRefresh: true,
        );
      }

      // Offline ya online refresh fail hone par pehle saved automatic pair use karein.
      final fromBaseRate = await CurrencyService.getExchangeRate(from);
      final toBaseRate = await CurrencyService.getExchangeRate(to);
      double? rate;
      var source = 'Automatic';
      if (fromBaseRate != null && toBaseRate != null && toBaseRate > 0) {
        final savedRate = fromBaseRate / toBaseRate;
        if (savedRate.isFinite && savedRate > 0) rate = savedRate;
      }

      // Automatic saved pair na mile to user ke saved manual pairs ka fallback.
      if (rate == null) {
        rate = await CurrencyService.getManualPairRate(from, to);
        source = 'Manual';
      }

      if (!mounted || requestId != _foreignRateRequest) return;
      setState(() {
        // Agar user refresh ke dauran khud rate type kar chuka ho to usay overwrite na karein.
        if (!_foreignRateManuallyEdited && rate != null &&
            rate.isFinite && rate > 0) {
          exchangeRateController.text = rate.toString();
          foreignRateSource = source;
        } else if (!_foreignRateManuallyEdited) {
          exchangeRateController.clear();
          foreignRateSource = 'Manual';
        }
      });
      _recalculateWalletAmount();
    } catch (_) {
      // Rate unavailable ho to existing editable field user ke manual input ke liye khali rahe.
    }
  }

  Widget _foreignCurrencyField() {
    return DropdownButtonFormField<String>(
      value: foreignCurrencyOptions.contains(selectedForeignCurrency)
          ? selectedForeignCurrency : null,
      isExpanded: true,
      decoration: decoration('Foreign Currency', icon: Icons.currency_exchange_rounded),
      items: foreignCurrencyOptions.map((code) =>
        DropdownMenuItem(value: code, child: Text(code))).toList(),
      onChanged: (value) {
        setState(() {
          selectedForeignCurrency = value;
          _foreignRateManuallyEdited = false;
        });
        _refreshForeignConversion();
      },
      validator: (value) => foreignIncomeEnabled && value == null
          ? 'Select foreign currency.' : null,
    );
  }

  Widget _foreignAmountField() {
    return TextFormField(
      controller: foreignAmountController,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: decoration('Foreign Amount', icon: Icons.public),
      onChanged: (_) => _recalculateWalletAmount(),
      validator: (value) {
        if (!foreignIncomeEnabled) return null;
        final amount = double.tryParse(value?.trim() ?? '');
        return amount == null || !amount.isFinite || amount <= 0
            ? 'Enter a valid foreign amount.' : null;
      },
    );
  }

  Widget _walletAmountField() {
    return TextFormField(
      controller: amountController,
      readOnly: _sameForeignWalletCurrency,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: decoration('Amount', icon: Icons.payments_outlined),
      onChanged: (value) {
        if (!foreignIncomeEnabled || _sameForeignWalletCurrency) return;
        final foreign = double.tryParse(foreignAmountController.text.trim());
        final wallet = double.tryParse(value.trim());
        if (foreign != null && foreign > 0 && wallet != null && wallet > 0) {
          final rate = wallet / foreign;
          exchangeRateController.text = rate.toString();
          _foreignRateManuallyEdited = true;
          foreignRateSource = 'Manual';
        }
      },
      validator: (value) {
        final amount = double.tryParse(value?.trim() ?? '');
        if (amount == null || !amount.isFinite || amount <= 0) return 'Valid amount enter karein.';
        return null;
      },
    );
  }

  Widget _foreignRateField() {
    if (!foreignIncomeEnabled || _sameForeignWalletCurrency) return const SizedBox.shrink();
    return TextFormField(
      controller: exchangeRateController,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: decoration(
        'Exchange Rate (1 ${selectedForeignCurrency ?? ''} = ${_walletCurrency})',
        icon: Icons.swap_horiz_rounded,
      ),
      onChanged: (_) {
        _foreignRateManuallyEdited = true;
        foreignRateSource = 'Manual';
        _recalculateWalletAmount();
      },
      validator: (value) {
        if (!foreignIncomeEnabled || _sameForeignWalletCurrency) return null;
        final rate = double.tryParse(value?.trim() ?? '');
        return rate == null || !rate.isFinite || rate <= 0 ? 'Enter a valid exchange rate.' : null;
      },
    );
  }

  Widget _descriptionField() {
    return TextFormField(
      controller: descriptionController,
      maxLines: 1,
      decoration: decoration('Description', icon: Icons.description_outlined, shiftTextLeft: true),
    );
  }

  Widget _notesField() {
    return TextFormField(
      controller: noteController,
      maxLines: 2,
      decoration: decoration('Notes', icon: Icons.notes_rounded, multiline: true, shiftTextLeft: true).copyWith(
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



  DateTime _nextRecurringDate(DateTime date, String frequency) {
    final current = DateTime(date.year, date.month, date.day);
    switch (frequency.toLowerCase()) {
      case 'daily': return current.add(const Duration(days: 1));
      case 'weekly': return current.add(const Duration(days: 7));
      case 'monthly':
        final next = DateTime(current.year, current.month + 1, 1);
        final last = DateTime(next.year, next.month + 1, 0).day;
        return DateTime(next.year, next.month, current.day > last ? last : current.day);
      case 'yearly':
        final year = current.year + 1;
        final last = DateTime(year, current.month + 1, 0).day;
        return DateTime(year, current.month, current.day > last ? last : current.day);
      default: return current;
    }
  }

  Future<void> _createRecurringSchedule({
    required double amount,
    required double transferFee,
  }) async {
    if (selectedRecurring == 'None') return;
    final type = 'income';
    final frequency = selectedRecurring.toLowerCase();
    final title = selectedCategory.trim().isNotEmpty
        ? selectedCategory.trim()
        : noteController.text.trim().isNotEmpty
            ? noteController.text.trim()
            : 'Recurring Income';
    final schedule = RecurringTransactionModel(
      title: title,
      type: type,
      amount: amount,
      transferFee: type == 'transfer' ? transferFee : 0,
      walletId: selectedWalletId!,
      toWalletId: type == 'transfer' ? selectedDestinationWalletId : null,
      category: type == 'transfer' ? null : selectedCategory,
      note: noteController.text.trim(),
      frequency: frequency,
      startDate: selectedDate,
      nextRunDate: _nextRecurringDate(selectedDate, frequency),
      isActive: true,
      createdAt: DateTime.now(),
    );
    await RecurringTransactionService().addRecurringTransaction(schedule);
  }

  Future<void> save() => _saveTransaction();

  Future<void> _saveTransaction() async {
    if (!formKey.currentState!.validate()) return;

    final amount = double.tryParse(amountController.text.trim());
    if (amount == null || !amount.isFinite || amount <= 0) return;

    if (selectedWalletId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(appText(context, "Select a wallet.", "والٹ منتخب کریں۔"))),
      );
      return;
    }

    double? destinationAmount;
    double transferFee = 0;

    if (isTransfer) {
      if (transferFeeEnabled) {
        transferFee = double.tryParse(transferFeeController.text.trim()) ?? 0;
        if (!transferFee.isFinite || transferFee <= 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(appText(context, "Enter a valid transfer fee.", "منتقلی کی درست فیس درج کریں۔"))),
          );
          return;
        }
      }
      if (selectedDestinationWalletId == null ||
          selectedDestinationWalletId == selectedWalletId) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(appText(context, "Select a different destination wallet.", "منزل کے لیے دوسرا والٹ منتخب کریں۔"))),
        );
        return;
      }

      final sourceCurrency = selectedWallet?['currency'];
      final destinationCurrency = selectedDestinationWallet?['currency'];

      if (sourceCurrency != destinationCurrency) {
        destinationAmount = double.tryParse(destinationAmountController.text.trim());
        if (destinationAmount == null || destinationAmount <= 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(appText(context, "Enter a destination amount.", "منزل کی رقم درج کریں۔"))),
          );
          return;
        }
      }
    }

    setState(() => saving = true);

    try {
      final preferences = await SharedPreferences.getInstance();
      if (await GeneralPreferences.instance.rememberWallet) {
        await preferences.setInt('general_last_wallet_id', selectedWalletId!);
      }
      await preferences.setString('general_last_transaction_date', selectedDate.toIso8601String());
      if (await GeneralPreferences.instance.hapticFeedback) {
        await HapticFeedback.selectionClick();
      }
      final foreignAmount = foreignIncomeEnabled
          ? double.tryParse(foreignAmountController.text.trim()) : null;
      final foreignRate = foreignIncomeEnabled
          ? (_sameForeignWalletCurrency ? 1.0 : double.tryParse(exchangeRateController.text.trim())) : null;
      if (foreignIncomeEnabled && (foreignAmount == null || foreignRate == null ||
          !foreignAmount.isFinite || foreignAmount <= 0 || !foreignRate.isFinite || foreignRate <= 0)) {
        throw Exception('Foreign income amount and exchange rate must be valid.');
      }
      final transactionId = await TransactionsService.addTransaction(
        type: 'Income',
        amount: amount,
        walletId: selectedWalletId!,
        toWalletId: isTransfer ? selectedDestinationWalletId : null,
        toAmount: destinationAmount,
        transferFee: transferFee,
        category: isTransfer ? '' : selectedCategory,
        note: noteController.text.trim(),
        description: descriptionController.text.trim(),
        date: selectedDate.toIso8601String(),
        foreignCurrency: foreignIncomeEnabled ? selectedForeignCurrency : null,
        foreignAmount: foreignAmount,
        foreignExchangeRate: foreignRate,
        foreignRateSource: foreignIncomeEnabled ? (_sameForeignWalletCurrency ? 'Same Currency' : foreignRateSource) : null,
      );

      String? scheduleWarning;
      if (selectedRecurring != 'None') {
        try {
          await _createRecurringSchedule(
            amount: amount,
            transferFee: transferFee,
          );
        } catch (e) {
          scheduleWarning = e.toString().replaceFirst('Exception: ', '');
        }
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
            ownerType: AttachmentOwnerTypes.transaction,
            ownerId: transactionId,
            sourcePath: attachment.path,
            originalFileName: attachment.name,
          );
        } catch (e) {
          attachmentWarning ??= e.toString().replaceFirst('Exception: ', '');
        }
      }

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            scheduleWarning == null
                ? (attachmentWarning == null
                    ? 'Transaction successfully saved.'
                    : 'Transaction saved, but an attachment could not be added: $attachmentWarning')
                : (attachmentWarning == null
                    ? 'Transaction saved, but recurring schedule could not be created: $scheduleWarning'
                    : 'Transaction saved. Attachment and recurring schedule warnings: $attachmentWarning; $scheduleWarning'),
          ),
        ),
      );

      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
        ),
      );

      setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isIncome = 'Income' == 'Income';
    final accentColor = isIncome
        ? AppColors.incomeOf(context)
        : isTransfer
            ? Theme.of(context).colorScheme.primary
            : AppColors.expenseOf(context);

    if (loading) {
      return Center(child: CircularProgressIndicator());
    }
    if (wallets.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(appText(context, "Add a wallet first.", "پہلے ایک والٹ شامل کریں۔")),
        ),
      );
    }

    return Form(
      key: formKey,
      child: AppBottomSheetScrollView(
        primary: false,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildDateTimeRecurringBox(),
            SizedBox(height: BottomSheet.fieldVerticalGap),
            if (isTransfer) ...[
              Row(
                children: [
                  Expanded(child: _walletField()),
                  SizedBox(width: BottomSheet.fieldHorizontalGap),
                  Expanded(child: _destinationWalletField()),
                ],
              ),
              SizedBox(height: BottomSheet.fieldVerticalGap),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: SizedBox(
                      height: BottomSheet.fieldHeight,
                      child: _amountField(),
                    ),
                  ),
                  SizedBox(width: BottomSheet.fieldHorizontalGap),
                  Expanded(
                    child: SizedBox(
                      height: BottomSheet.fieldHeight,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    appText(context, "Transfer Fee", "منتقلی کی فیس"),
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    appText(context, "Add fee (Optional)", "فیس شامل کریں (اختیاری)"),
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: Theme.of(context).hintColor,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            Transform.scale(
                              scale: 0.8,
                              child: Switch.adaptive(
                                value: transferFeeEnabled,
                                activeColor: Theme.of(context).colorScheme.primary,
                                onChanged: (value) => setState(() {
                                  transferFeeEnabled = value;
                                  if (!value) transferFeeController.clear();
                                }),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (transferFeeEnabled) ...[
                SizedBox(height: BottomSheet.fieldVerticalGap),
                TextFormField(
                  controller: transferFeeController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: decoration(
                    'Fee Amount (${selectedWallet?['currency'] ?? ''})',
                    icon: Icons.payments_outlined,
                  ),
                ),
              ],
              if (selectedWallet != null &&
                  selectedDestinationWallet != null &&
                  selectedWallet!['currency'] != selectedDestinationWallet!['currency']) ...[
                SizedBox(height: BottomSheet.fieldVerticalGap),
                TextFormField(
                  controller: destinationAmountController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: decoration(
                    'Destination Amount (${selectedDestinationWallet!['currency']})',
                    icon: Icons.currency_exchange_rounded,
                  ),
                ),
              ],
              SizedBox(height: BottomSheet.fieldVerticalGap),
              _descriptionField(),
              SizedBox(height: BottomSheet.fieldVerticalGap),
              _notesField(),
              LocalAttachmentPreviewGrid(
        images: selectedNoteImages,
        pdfs: selectedNotePdfs,
        onRemoveImage: (index) => setState(() => selectedNoteImages.removeAt(index)),
        onRemovePdf: (index) => setState(() => selectedNotePdfs.removeAt(index)),
      ),
            ] else ...[
              foreignIncomeEnabled ? _walletAmountField() : _amountField(),
              const SizedBox(height: BottomSheet.fieldVerticalGap),
              _descriptionField(),
              const SizedBox(height: BottomSheet.fieldVerticalGap),
              _walletField(),
              const SizedBox(height: BottomSheet.fieldVerticalGap),
              _categoryAndForeignToggleRow(),
              if (foreignIncomeEnabled) ...[
                const SizedBox(height: BottomSheet.fieldVerticalGap),
                Row(
                  children: [
                    Expanded(child: _foreignCurrencyField()),
                    const SizedBox(width: BottomSheet.fieldHorizontalGap),
                    Expanded(child: _foreignAmountField()),
                  ],
                ),
                if (!_sameForeignWalletCurrency) ...[
                  const SizedBox(height: BottomSheet.fieldVerticalGap),
                  _foreignRateField(),
                ],
              ],
              const SizedBox(height: BottomSheet.fieldVerticalGap),
              _notesField(),
              LocalAttachmentPreviewGrid(
        images: selectedNoteImages,
        pdfs: selectedNotePdfs,
        onRemoveImage: (index) => setState(() => selectedNoteImages.removeAt(index)),
        onRemovePdf: (index) => setState(() => selectedNotePdfs.removeAt(index)),
      ),
            ],
            SizedBox(height: 20),
            FilledButton(
              onPressed: saving ? null : save,
              style: FilledButton.styleFrom(
                backgroundColor: accentColor,
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: saving
                  ? SizedBox(
                      height: 21,
                      width: 21,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : Text(appText(context, "Save Transaction", "لین دین محفوظ کریں"),
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
