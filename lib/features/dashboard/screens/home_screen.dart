import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart' hide BottomSheet;
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/modules/finance/navigation/finance_navigation.dart';
import 'package:my_finance/app/theme/app_theme.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:intl/intl.dart';
import 'package:my_finance/core/preferences/general_preferences.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';

import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/finance/services/currency_service.dart';
import 'package:my_finance/features/dashboard/services/dashboard_data_service.dart';
import 'package:my_finance/modules/finance/models/budgets_model.dart';
import 'package:my_finance/modules/finance/services/budgets_service.dart';
import 'package:my_finance/modules/finance/services/assets_service.dart';
import 'package:my_finance/modules/finance/services/loans_service.dart';
import 'package:my_finance/modules/finance/screens/budgets_screen.dart';
import 'package:my_finance/modules/finance/models/goals_model.dart';
import 'package:my_finance/modules/finance/services/goals_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';

/// Finance dashboard combining account totals, trends and actionable summaries.
/// Data is read from Finance services and refreshed in place without replacing the active page.
class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.featurePageBuilder, required this.onSelectTab});

  final Widget Function(String title) featurePageBuilder;
  final ValueChanged<int> onSelectTab;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with AutomaticKeepAliveClientMixin<HomePage> {
  @override
  bool get wantKeepAlive => true;
  double totalBalance = 0;
  double baseCurrencyWalletTotal = 0;
  Map<String, double> otherCurrencyTotals = {};
  double monthlyIncome = 0;
  double monthlyExpense = 0;
  double currentAssetsPKR = 0;
  double loansReceivablePKR = 0;
  double loansPayablePKR = 0;
  double consolidatedIncludedAssetsPKR = 0;
  String baseCurrency = 'PKR';
  List<BudgetsModel> budgetAlerts = [];
  List<GoalsModel> goalPreviews = [];
  Map<int, String> goalCurrencies = {};
  List<Map<String, dynamic>> recentTransactions = [];
  bool loading = false;
  bool _refreshInProgress = false;
  bool _refreshPending = false;
  bool hideBalances = false;
  String numberFormat = '1,234.56';

  @override
  void initState() {
    super.initState();
    GeneralPreferences.instance.revision.addListener(_onPreferencesChanged);
    AppRefreshController.revision.addListener(_onAppDataChanged);
    loadDashboard();
  }

  void _onAppDataChanged() { if (mounted) _refreshInBackground(); }

  Future<void> _refreshInBackground() async {
    if (!mounted) return;
    if (_refreshInProgress) { _refreshPending = true; return; }
    _refreshInProgress = true;
    try { await loadDashboard(showLoading: false); }
    finally { _refreshInProgress = false; if (mounted && _refreshPending) { _refreshPending = false; _refreshInBackground(); } }
  }

  void _onPreferencesChanged() {
    if (mounted) loadDashboard(showLoading: false);
  }

  @override
  void dispose() {
    GeneralPreferences.instance.revision.removeListener(_onPreferencesChanged);
    AppRefreshController.revision.removeListener(_onAppDataChanged);
    super.dispose();
  }

  Future<void> loadDashboard({bool showLoading = false}) async {
    if (mounted && showLoading) setState(() => loading = true);
    try {
      final preferences = await Future.wait<dynamic>([
        GeneralPreferences.instance.hideBalances,
        GeneralPreferences.instance.numberFormat,
        CurrencyService.getBaseCurrency(),
      ]);
      final hide = preferences[0] as bool;
      final format = preferences[1] as String;
      final selectedBaseCurrency = preferences[2] as String;
      final rateSettings = await Future.wait<dynamic>([
        CurrencyService.getExchangeRate(selectedBaseCurrency),
        CurrencyService.isOnline(),
      ]);
      final baseRate = (rateSettings[0] as num?)?.toDouble() ?? 1.0;
      final useManualRates = !(rateSettings[1] as bool);
      final now = DateTime.now();
      final monthStart = DateTime(now.year, now.month, 1);
      final nextMonth = DateTime(now.year, now.month + 1, 1);
      final dashboardData = await Future.wait<dynamic>([
        DashboardDataService.getMonthlyIncomeExpense(
          baseRate: baseRate,
          baseCurrency: selectedBaseCurrency,
          useManualRates: useManualRates,
          monthStart: monthStart,
          nextMonth: nextMonth,
        ),
        CurrencyService.getTotalBalanceInBaseCurrency(online: !useManualRates),
        AssetsService().getConsolidatedIncludedCurrentValueByCurrency(),
        DashboardDataService.getWalletTotalsByCurrency(),
        AssetsService().getTotalCurrentValueByCurrency(),
        LoansService.getTotalOutstandingByCurrency(),
        BudgetsService.getBudgets(activeOnly: true),
        GoalsService.getGoals(includeCompleted: false),
        WalletService.getWalletCurrencyMap(),
        DashboardDataService.getRecentTransactions(limit: 5),
      ]);
      final totals = dashboardData[0] as List<Map<String, dynamic>>;
      final balance = dashboardData[1] as double;
      final includedAssetValues = dashboardData[2] as Map<String, double>;
      final walletTotalsByCurrency =
          dashboardData[3] as Map<String, double>;
      final assetsByCurrency = dashboardData[4] as Map<String, double>;
      final outstandingLoans = dashboardData[5] as Map<String, double>;
      final budgets = dashboardData[6] as List<BudgetsModel>;
      final goals = dashboardData[7] as List<GoalsModel>;
      final walletCurrencyMap = dashboardData[8] as Map<int, String>;
      final recent = dashboardData[9] as List<Map<String, dynamic>>;

      double income = 0;
      double expense = 0;
      for (final row in totals) {
        final value = (row['total'] as num?)?.toDouble() ?? 0;
        if (row['type'] == 'INCOME') income = value;
        if (row['type'] == 'EXPENSE') expense = value;
      }

      final baseCurrencyBalance =
          walletTotalsByCurrency[selectedBaseCurrency.trim().toUpperCase()] ?? 0;
      final foreignBalances = Map<String, double>.from(walletTotalsByCurrency)
        ..remove(selectedBaseCurrency.trim().toUpperCase());
      final receivableByCurrency = <String, double>{};
      final payableByCurrency = <String, double>{};
      for (final entry in outstandingLoans.entries) {
        final parts = entry.key.split(' • ');
        if (parts.length != 2) continue;
        final currency = parts.first.trim().toUpperCase();
        final loanType = parts.last.trim().toLowerCase();
        if (loanType == 'receivable') {
          receivableByCurrency[currency] =
              (receivableByCurrency[currency] ?? 0) + entry.value;
        } else if (loanType == 'payable') {
          payableByCurrency[currency] =
              (payableByCurrency[currency] ?? 0) + entry.value;
        }
      }
      final currenciesToConvert = <String>{
        ...includedAssetValues.keys,
        ...assetsByCurrency.keys,
        ...receivableByCurrency.keys,
        ...payableByCurrency.keys,
      }.map((currency) => currency.toUpperCase()).toSet().toList();
      final rateValues = await Future.wait<double?>(
        currenciesToConvert.map(CurrencyService.getExchangeRate),
      );
      final exchangeRates = <String, double?>{
        for (var index = 0; index < currenciesToConvert.length; index++)
          currenciesToConvert[index]: rateValues[index],
      };
      final convertedValues = [
        _convertValuesToPKR(includedAssetValues, baseRate, exchangeRates),
        _convertValuesToPKR(assetsByCurrency, baseRate, exchangeRates),
        _convertValuesToPKR(receivableByCurrency, baseRate, exchangeRates),
        _convertValuesToPKR(payableByCurrency, baseRate, exchangeRates),
      ];
      final includedAssetsInBaseCurrency = convertedValues[0];
      final assetsValue = convertedValues[1];
      final receivableValue = convertedValues[2];
      final payableValue = convertedValues[3];
      final activeGoals = goals
          .where((goal) => !goal.isCompleted && goal.targetAmount > goal.savedAmount)
          .toList()
        ..sort((a, b) => (b.createdAt ?? DateTime(2000))
            .compareTo(a.createdAt ?? DateTime(2000)));
      final newBudgetNotifications = await _checkBudgetThresholds(budgets);
      final alerts = budgets
          .where((budget) =>
              budget.isCurrentlyActive &&
              budget.limitAmount > 0 &&
              budget.spentAmount / budget.limitAmount >= 0.5)
          .toList()
        ..sort((a, b) =>
            (b.spentAmount / b.limitAmount)
                .compareTo(a.spentAmount / a.limitAmount));

      if (!mounted) return;
      setState(() {
        hideBalances = hide;
        numberFormat = format;
        baseCurrency = selectedBaseCurrency;
        totalBalance = balance + includedAssetsInBaseCurrency;
        baseCurrencyWalletTotal = baseCurrencyBalance;
        otherCurrencyTotals = foreignBalances;
        monthlyIncome = income;
        monthlyExpense = expense;
        currentAssetsPKR = assetsValue;
        loansReceivablePKR = receivableValue;
        loansPayablePKR = payableValue;
        consolidatedIncludedAssetsPKR = includedAssetsInBaseCurrency;
        budgetAlerts = alerts;
        goalPreviews = activeGoals.take(2).toList();
        goalCurrencies = {
          for (final goal in activeGoals.take(2))
            if (goal.walletId != null)
              goal.id!: walletCurrencyMap[goal.walletId!] ?? baseCurrency,
        };
        recentTransactions = recent;
        loading = false;
      });
      if (newBudgetNotifications.isNotEmpty && mounted) {
        final first = newBudgetNotifications.first;
        final extraCount = newBudgetNotifications.length - 1;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(extraCount > 0
                ? '$first (+$extraCount more budget alert(s))'
                : first),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => loading = false);
      if (showLoading) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${appText(context, 'Dashboard update failed:', 'ڈیش بورڈ اپ ڈیٹ نہیں ہو سکا:')} $error')),
        );
      }
    }
  }

  Future<List<String>> _checkBudgetThresholds(
    List<BudgetsModel> budgets,
  ) async {
    final activeBudgets = budgets
        .where((budget) =>
            budget.isCurrentlyActive &&
            budget.id != null &&
            budget.limitAmount > 0)
        .toList();
    if (activeBudgets.isEmpty) return [];

    final previousLevels = await Future.wait<int>(
      activeBudgets.map(
        (budget) => DashboardDataService.getBudgetAlertLevel(budget.id!),
      ),
    );
    final notifications = <String>[];
    final updates = <Future<void>>[];

    for (var index = 0; index < activeBudgets.length; index++) {
      final budget = activeBudgets[index];
      final percent = budget.spentAmount / budget.limitAmount * 100;
      final currentLevel = percent >= 100
          ? 100
          : percent >= 90
              ? 90
              : percent >= 75
                  ? 75
                  : percent >= 50
                      ? 50
                      : 0;
      final previousLevel = previousLevels[index];

      if (currentLevel > previousLevel) {
        final status = currentLevel >= 100
            ? 'has reached its limit'
            : 'has used $currentLevel% of its budget';
        notifications.add('${budget.name} $status.');
      }

      if (currentLevel != previousLevel) {
        updates.add(DashboardDataService.saveBudgetAlertLevel(
          budget.id!,
          currentLevel,
        ));
      }
    }
    await Future.wait(updates);
    return notifications;
  }

  double _convertValuesToPKR(
    Map<String, double> values,
    double baseRate,
    Map<String, double?> exchangeRates,
  ) {
    double total = 0;
    for (final entry in values.entries) {
      final rate = exchangeRates[entry.key.toUpperCase()];
      if (rate != null) total += entry.value * rate / baseRate;
    }
    return total;
  }

  double get estimatedNetWorth =>
      totalBalance +
      currentAssetsPKR -
      consolidatedIncludedAssetsPKR +
      loansReceivablePKR -
      loansPayablePKR;

  String money(double amount) {
    if (hideBalances) return '$baseCurrency ******';
    final locale = numberFormat == '1.234,56' ? 'de_DE' : 'en_US';
    return '$baseCurrency ${NumberFormat('#,##0.00', locale).format(amount)}';
  }

  String _currencyAmount(String currency, double amount) {
    if (hideBalances) return '$currency ******';
    final locale = numberFormat == '1.234,56' ? 'de_DE' : 'en_US';
    return '$currency ${NumberFormat('#,##0.00', locale).format(amount)}';
  }

  MapEntry<String, double>? get firstOtherCurrency {
    if (otherCurrencyTotals.isEmpty) return null;
    final entries = otherCurrencyTotals.entries
        .where((entry) =>
            entry.key.trim().toUpperCase() != baseCurrency.trim().toUpperCase())
        .toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return entries.first;
  }

  String _currencyFlag(String currency) {
    const flags = {
      'PKR': '🇵🇰', 'USD': '🇺🇸', 'GBP': '🇬🇧', 'EUR': '🇪🇺',
      'AED': '🇦🇪', 'SAR': '🇸🇦', 'INR': '🇮🇳', 'CAD': '🇨🇦',
      'AUD': '🇦🇺', 'JPY': '🇯🇵', 'CNY': '🇨🇳', 'CHF': '🇨🇭',
      'SGD': '🇸🇬', 'NZD': '🇳🇿', 'KWD': '🇰🇼', 'QAR': '🇶🇦',
      'BHD': '🇧🇭', 'OMR': '🇴🇲', 'MYR': '🇲🇾', 'TRY': '🇹🇷',
      'ZAR': '🇿🇦', 'HKD': '🇭🇰', 'IDR': '🇮🇩', 'KRW': '🇰🇷',
      'THB': '🇹🇭', 'BDT': '🇧🇩', 'LKR': '🇱🇰', 'NPR': '🇳🇵',
      'AFN': '🇦🇫', 'IRR': '🇮🇷', 'RUB': '🇷🇺',
    };
    return flags[currency.toUpperCase()] ?? '🌐';
  }

  String _currencyCountry(String currency) {
    const countries = {
      'PKR': 'Pakistan', 'USD': 'United States', 'GBP': 'United Kingdom',
      'EUR': 'European Union', 'AED': 'United Arab Emirates',
      'SAR': 'Saudi Arabia', 'INR': 'India', 'CAD': 'Canada',
      'AUD': 'Australia', 'JPY': 'Japan', 'CNY': 'China',
      'CHF': 'Switzerland', 'SGD': 'Singapore', 'NZD': 'New Zealand',
      'KWD': 'Kuwait', 'QAR': 'Qatar', 'BHD': 'Bahrain',
      'OMR': 'Oman', 'MYR': 'Malaysia', 'TRY': 'Türkiye',
      'ZAR': 'South Africa', 'HKD': 'Hong Kong', 'IDR': 'Indonesia',
      'KRW': 'South Korea', 'THB': 'Thailand', 'BDT': 'Bangladesh',
      'LKR': 'Sri Lanka', 'NPR': 'Nepal', 'AFN': 'Afghanistan',
      'IRR': 'Iran', 'RUB': 'Russia',
    };
    return countries[currency.toUpperCase()] ?? 'Other region';
  }

  Future<void> _showAllCurrencies() async {
    final entries = otherCurrencyTotals.entries
        .where((entry) =>
            entry.key.trim().toUpperCase() != baseCurrency.trim().toUpperCase())
        .toList()
      ..sort((a, b) => a.key.compareTo(b.key));

    // Exchange Rates screen khulne par missing rates refresh hoti hain.
    // Dashboard summary us screen par jaye baghair bhi khul sakti hai, is liye
    // saved table read karne se pehle zaroori rates fetch karein.
    final requiredCurrencies = <String>{
      ...entries.map((entry) => entry.key.trim().toUpperCase()),
      baseCurrency.trim().toUpperCase(),
    }..remove(baseCurrency.trim().toUpperCase());

    final savedRates = await CurrencyService.getExchangeRates();
    final availableCurrencies = savedRates
        .map((row) => row['currency']?.toString().trim().toUpperCase() ?? '')
        .where((code) => code.isNotEmpty)
        .toSet();
    final missingBeforeRefresh =
        requiredCurrencies.difference(availableCurrencies);

    if (missingBeforeRefresh.isNotEmpty) {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 15);
      try {
        final request = await client
            .getUrl(Uri.parse('https://open.er-api.com/v6/latest/PKR'))
            .timeout(const Duration(seconds: 20));
        request.headers.set(HttpHeaders.acceptHeader, 'application/json');
        final response =
            await request.close().timeout(const Duration(seconds: 20));
        if (response.statusCode == HttpStatus.ok) {
          final body = await response
              .transform(utf8.decoder)
              .join()
              .timeout(const Duration(seconds: 20));
          final payload = jsonDecode(body) as Map<String, dynamic>;
          final providerRates = payload['rates'] as Map<String, dynamic>?;
          if (payload['result'] == 'success' && providerRates != null) {
            final baseProviderRate = baseCurrency == 'PKR'
                ? 1.0
                : providerRates[baseCurrency];
            if (baseProviderRate is num && baseProviderRate > 0) {
              for (final currency in missingBeforeRefresh) {
                final rawRate = providerRates[currency];
                if (rawRate is! num || rawRate <= 0) continue;
                // Provider PKR reference deta hai; app ki Base Currency mein save karein.
                final basePerUnit =
                    baseProviderRate.toDouble() / rawRate.toDouble();
                if (!basePerUnit.isFinite || basePerUnit <= 0) continue;
                await CurrencyService.saveExchangeRate(
                  currency,
                  basePerUnit,
                  source: 'automatic',
                );
              }
            }
          }
        }
      } catch (_) {
        // Summary ko offline bhi usable rakhein; missing rates neeche show hoti hain.
      } finally {
        client.close(force: true);
      }
    }

    final savedRateRows = await CurrencyService.getExchangeRates();
    final ratesByCurrency = <String, double>{};
    for (final row in savedRateRows) {
      final code = row['currency']?.toString().trim().toUpperCase() ?? '';
      final rawRate = row['rate'];
      if (code.isEmpty || rawRate is! num) continue;
      final rate = rawRate.toDouble();
      if (rate.isFinite && rate > 0) {
        ratesByCurrency[code] = rate;
      }
    }
    ratesByCurrency[baseCurrency.trim().toUpperCase()] = 1.0;

    final selectedBaseRate = ratesByCurrency[baseCurrency.trim().toUpperCase()];
    final convertedByCurrency = <String, double>{};
    final missingRates = <String>[];
    double foreignTotalInBaseCurrency = 0;
    for (final entry in entries) {
      final currency = entry.key.trim().toUpperCase();
      final rate = ratesByCurrency[currency];
      if (rate == null) {
        missingRates.add(currency);
        continue;
      }
      // Exchange rates selected Base Currency ke mutabiq save hoti hain.
      foreignTotalInBaseCurrency += entry.value * rate;
      if (selectedBaseRate != null && selectedBaseRate > 0) {
        convertedByCurrency[currency] =
            entry.value * rate / selectedBaseRate;
      }
    }
    if (!mounted) return;
    BottomSheet.show<void>(
      title: appText(context, 'Foreign Currencies Summary',
                  'غیر ملکی کرنسیوں کا خلاصہ'),
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            
              Flexible(
                child: entries.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(28),
                        child: Text(
                          appText(context, 'No other currency wallets.',
                              'دیگر کرنسی کے والٹس موجود نہیں۔'),
                          style: TextStyle(color: Theme.of(context).hintColor),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 8),
                        itemCount: entries.length,
                        separatorBuilder: (_, __) => Divider(
                            height: 1, color: Theme.of(context).dividerColor),
                        itemBuilder: (context, index) {
                          final entry = entries[index];
                          final converted = convertedByCurrency[
                              entry.key.trim().toUpperCase()];
                          final amountText = _currencyAmount(
                            entry.key,
                            entry.value,
                          );
                          final convertedText = hideBalances
                              ? '$baseCurrency ******'
                              : converted == null
                                  ? 'Rate missing'
                                  : _currencyAmount(baseCurrency, converted);
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 22,
                                  child: Text(
                                    _currencyFlag(entry.key),
                                    style: TextStyle(fontSize: Theme.of(context).textTheme.titleMedium?.fontSize),
                                  ),
                                ),
                                SizedBox(width: 6),
                                Expanded(
                                  flex: 3,
                                  child: Text(
                                    _currencyCountry(entry.key),
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: Theme.of(context).textTheme.bodySmall?.fontSize,
                                      fontWeight: FontWeight.w700,
                                      color: Theme.of(context).colorScheme.onSurface,
                                    ),
                                  ),
                                ),
                                SizedBox(width: 0),
                                Expanded(
                                  flex: 8,
                                  child: Row(
                                    children: [
                                      Expanded(
                                        flex: 5,
                                        child: Align(
                                          alignment: Alignment.centerRight,
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            alignment: Alignment.centerRight,
                                            child: Text(
                                              amountText,
                                            maxLines: 1,
                                            softWrap: false,
                                            textAlign: TextAlign.right,
                                            style: TextStyle(
                                              fontSize: Theme.of(context).textTheme.bodySmall?.fontSize,
                                              fontWeight: FontWeight.w800,
                                              color: Theme.of(context).colorScheme.onSurface,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      SizedBox(width: 2),
                                      Expanded(
                                        flex: 7,
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerRight,
                                          child: Text(
                                            '= $convertedText',
                                            maxLines: 1,
                                            softWrap: false,
                                            textAlign: TextAlign.right,
                                            style: TextStyle(
                                              fontSize: Theme.of(context).textTheme.bodySmall?.fontSize,
                                              fontWeight: FontWeight.w800,
                                              color: converted == null
                                                  ? Theme.of(context).colorScheme.error
                                                  : Theme.of(context).colorScheme.primary,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              if (entries.isNotEmpty)
                Container(
                  margin: const EdgeInsets.fromLTRB(0, 8, 0, 16),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Total of foreign currencies in $baseCurrency',
                          style: TextStyle(
                            fontSize: Theme.of(context).textTheme.bodySmall?.fontSize,
                            fontWeight: FontWeight.w700,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ),
                      SizedBox(width: 8),
                      Text(
                        hideBalances
                            ? '$baseCurrency ******'
                            : missingRates.isNotEmpty
                                ? 'Rate needed: ${missingRates.join(', ')}'
                                : selectedBaseRate == null ||
                                        selectedBaseRate <= 0
                                    ? '$baseCurrency —'
                                    : _currencyAmount(
                                        baseCurrency,
                                        foreignTotalInBaseCurrency / selectedBaseRate,
                                      ),
                        style: TextStyle(
                          fontSize: Theme.of(context).textTheme.bodyMedium?.fontSize,
                          fontWeight: FontWeight.w900,
                          color: Theme.of(context).colorScheme.primary,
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

  double get monthlySavings => monthlyIncome - monthlyExpense;

  double get savingsRate => monthlyIncome <= 0
      ? 0
      : ((monthlySavings / monthlyIncome) * 100);

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Scaffold(
            body: RefreshIndicator(
        onRefresh: loadDashboard,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 16),
          children: [
            // Primary wallet ka balance.
            Container(
              height: 110,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              decoration: BoxDecoration(
                gradient: AppTheme.sectionCardGradient(context),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('$baseCurrency Wallets Total',
                          style: TextStyle(color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: .82), fontSize: Theme.of(context).textTheme.labelSmall?.fontSize, fontWeight: FontWeight.w700, letterSpacing: .5)),
                        SizedBox(height: 5),
                        loading ? SizedBox(height: 25, width: 25,
                          child: CircularProgressIndicator(color: Theme.of(context).colorScheme.onPrimary, strokeWidth: 2))
                          : SizedBox(
                              height: 30,
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(_currencyAmount(baseCurrency, baseCurrencyWalletTotal),
                                    maxLines: 1,
                                    softWrap: false,
                                    style: TextStyle(color: Theme.of(context).colorScheme.onPrimary, fontSize: Theme.of(context).textTheme.headlineSmall?.fontSize, fontWeight: FontWeight.w800)),
                                ),
                              ),
                            ),
                      ])),
                      SizedBox(width: 14),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(appText(context, 'Other Currencies', 'دیگر کرنسیاں'),
                          style: TextStyle(color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: .78), fontSize: Theme.of(context).textTheme.labelSmall?.fontSize, fontWeight: FontWeight.w700)),
                        SizedBox(height: 3),
                        if (loading)
                          SizedBox(height: 25, width: 25,
                            child: CircularProgressIndicator(color: Theme.of(context).colorScheme.onPrimary, strokeWidth: 2))
                        else if (firstOtherCurrency == null)
                          Text(appText(context, 'No other currencies', 'کوئی دوسری کرنسی نہیں'),
                            style: TextStyle(color: Theme.of(context).colorScheme.onPrimary, fontSize: Theme.of(context).textTheme.bodySmall?.fontSize))
                        else ...[
                          SizedBox(
                            height: 20,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(_currencyAmount(firstOtherCurrency!.key, firstOtherCurrency!.value),
                                  maxLines: 1,
                                  softWrap: false,
                                  style: TextStyle(color: Theme.of(context).colorScheme.onPrimary, fontSize: Theme.of(context).textTheme.titleMedium?.fontSize, fontWeight: FontWeight.w800)),
                              ),
                            ),
                          ),
                          if (otherCurrencyTotals.length > 1)
                            Padding(padding: const EdgeInsets.only(top: 1),
                              child: Text('+${otherCurrencyTotals.length - 1} ${appText(context, 'more currencies', 'مزید کرنسیاں')}',
                                style: TextStyle(color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: .78), fontSize: Theme.of(context).textTheme.labelSmall?.fontSize))),
                          TextButton(onPressed: _showAllCurrencies,
                            style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.onPrimary,
                              padding: const EdgeInsets.symmetric(vertical: 0), minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                            child: Text(appText(context, 'View All Currencies', 'تمام کرنسیاں دیکھیں'),
                              style: TextStyle(fontSize: Theme.of(context).textTheme.labelSmall?.fontSize, fontWeight: FontWeight.w700))),
                        ],
                      ])),
                    ],
                  ),
                  SizedBox(height: 2),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                    decoration: BoxDecoration(color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(12)),
                    child: Row(children: [
                      Expanded(child: Text('${appText(context, 'Consolidated in', 'میں مجموعی حساب')} $baseCurrency',
                        style: TextStyle(color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: .78), fontSize: Theme.of(context).textTheme.labelSmall?.fontSize, fontWeight: FontWeight.w600))),
                      SizedBox(width: 8),
                      loading ? SizedBox(height: 18, width: 18,
                        child: CircularProgressIndicator(color: Theme.of(context).colorScheme.onPrimary, strokeWidth: 2))
                        : Flexible(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight,
                            child: Text(money(totalBalance),
                              style: TextStyle(color: Theme.of(context).colorScheme.onPrimary, fontSize: Theme.of(context).textTheme.titleLarge?.fontSize, fontWeight: FontWeight.w900)))),
                    ]),
                  ),
                ],
              ),
            ),
            SizedBox(height: 18),
            Text(appText(context, 'Financial Snapshot', 'مالیاتی جائزہ'),
                style: TextStyle(fontSize: Theme.of(context).textTheme.titleMedium?.fontSize, fontWeight: FontWeight.w800,
                    color: Theme.of(context).colorScheme.onSurface)),
            SizedBox(height: 10),
            Container(
              height: 57,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainer,
                borderRadius: BorderRadius.circular(17),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              child: Row(
                children: [
                  Icon(Icons.real_estate_agent_outlined,
                      color: Theme.of(context).colorScheme.tertiary, size: 25),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(appText(context, 'My Assets', 'میرے اثاثے'),
                        style: TextStyle(fontWeight: FontWeight.w700,
                            color: Theme.of(context).colorScheme.onSurface, fontSize: Theme.of(context).textTheme.bodyMedium?.fontSize)),
                  ),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        loading ? '...' : money(currentAssetsPKR),
                        style: TextStyle(fontWeight: FontWeight.w800,
                            color: Theme.of(context).colorScheme.tertiary, fontSize: Theme.of(context).textTheme.titleMedium?.fontSize),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _metricCard(
                    title: appText(context, 'Receivable', 'وصول طلب'),
                    value: loansReceivablePKR,
                    icon: Icons.call_received_rounded,
                    color: Theme.of(context).colorScheme.secondary,
                  ),
                ),
                SizedBox(width: 8),
                Expanded(
                  child: _metricCard(
                    title: appText(context, 'Payable', 'قابلِ ادائیگی'),
                    value: loansPayablePKR,
                    icon: Icons.call_made_rounded,
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ],
            ),
            SizedBox(height: 10),
            Container(
              height: 57,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainer,
                borderRadius: BorderRadius.circular(17),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              child: Row(
                children: [
                  Icon(Icons.account_balance_wallet_outlined,
                      color: Theme.of(context).colorScheme.primary, size: 25),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(appText(context, 'Estimated Net Worth', 'تخمینی خالص مالیت'),
                        style: TextStyle(fontWeight: FontWeight.w700,
                            color: Theme.of(context).colorScheme.onSurface, fontSize: Theme.of(context).textTheme.bodyMedium?.fontSize)),
                  ),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        loading ? '...' : money(estimatedNetWorth),
                        style: TextStyle(fontWeight: FontWeight.w800,
                            color: Theme.of(context).colorScheme.primary, fontSize: Theme.of(context).textTheme.titleMedium?.fontSize),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: 18),
            Text(appText(context, 'This Month', 'اس ماہ'),
                style: TextStyle(fontSize: Theme.of(context).textTheme.titleMedium?.fontSize, fontWeight: FontWeight.w800,
                    color: Theme.of(context).colorScheme.onSurface)),
            SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _metricCard(
                    title: appText(context, 'Income', 'آمدنی'),
                    value: monthlyIncome,
                    icon: Icons.south_west_rounded,
                    color: Theme.of(context).colorScheme.secondary,
                  ),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: _metricCard(
                    title: appText(context, 'Expenses', 'اخراجات'),
                    value: monthlyExpense,
                    icon: Icons.north_east_rounded,
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ],
            ),
            SizedBox(height: 10),
            Container(
              height: 57,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainer,
                borderRadius: BorderRadius.circular(17),
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
              child: Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(Icons.savings_outlined,
                        color: Theme.of(context).colorScheme.primary),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(appText(context, 'Net Monthly Savings', 'ماہانہ خالص بچت'),
                            style: TextStyle(fontSize: Theme.of(context).textTheme.bodySmall?.fontSize,
                                color: Theme.of(context).hintColor,
                                fontWeight: FontWeight.w600)),
                        SizedBox(height: 3),
                        Text(money(monthlySavings),
                            style: TextStyle(fontSize: Theme.of(context).textTheme.titleMedium?.fontSize,
                                fontWeight: FontWeight.w800,
                                color: monthlySavings >= 0
                                    ? Theme.of(context).colorScheme.secondary
                                    : Theme.of(context).colorScheme.error)),
                      ],
                    ),
                  ),
                  Text(
                    '${savingsRate.toStringAsFixed(1)}%',
                    style: TextStyle(fontSize: Theme.of(context).textTheme.titleMedium?.fontSize,
                        fontWeight: FontWeight.w800,
                        color: Theme.of(context).colorScheme.primary),
                  ),
                ],
              ),
            ),
            SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: Text(appText(context, 'Budget Alerts', 'بجٹ الرٹس'),
                      style: TextStyle(fontSize: Theme.of(context).textTheme.titleMedium?.fontSize,
                          fontWeight: FontWeight.w800,
                          color: Theme.of(context).colorScheme.onSurface)),
                ),
                if (budgetAlerts.isNotEmpty)
                  TextButton(
                    onPressed: () => financeNavigator(context).push(
      MaterialPageRoute(builder: (_) => const BudgetsScreen())),
                    child: Text(appText(context, 'View Budgets', 'بجٹ دیکھیں')),
                  ),
              ],
            ),
            SizedBox(height: 10),
            if (loading)
              Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              )
            else if (budgetAlerts.isEmpty)
              Container(
                height: 57,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Theme.of(context).dividerColor),
                ),
                child: Row(
                  children: [
                    Icon(Icons.check_circle_outline_rounded,
                        color: Theme.of(context).colorScheme.secondary),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(appText(context, 'No budget alerts. Your active budgets are below 50%.', 'کوئی بجٹ الرٹ نہیں۔ آپ کے فعال بجٹ 50 فیصد سے کم ہیں۔'),
                          style: TextStyle(fontSize: Theme.of(context).textTheme.bodySmall?.fontSize,
                              color: Theme.of(context).hintColor)),
                    ),
                  ],
                ),
              )
            else
              ...budgetAlerts.take(4).map(_budgetAlertCard),
            SizedBox(height: 22),
            _sectionHeading(
              title: appText(context, 'Goals Progress', 'اہداف کی پیش رفت'),
              actionLabel: appText(context, 'View All', 'سب دیکھیں'),
              onTap: () => widget.onSelectTab(3),
            ),
            SizedBox(height: 10),
            _buildGoalsPreview(),
            SizedBox(height: 20),
            _sectionHeading(
              title: appText(context, 'Recent Transactions', 'حالیہ لین دین'),
              actionLabel: appText(context, 'View All', 'سب دیکھیں'),
              onTap: () => widget.onSelectTab(6),
            ),
            SizedBox(height: 10),
            _buildRecentTransactions(),
          ],
        ),
      ),
    );
  }


  Widget _sectionHeading({
    required String title,
    required String actionLabel,
    required VoidCallback onTap,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(title, style: TextStyle(
            fontSize: Theme.of(context).textTheme.titleMedium?.fontSize,
            fontWeight: FontWeight.w800,
            color: Theme.of(context).colorScheme.onSurface,
          )),
        ),
        TextButton(
          onPressed: onTap,
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(actionLabel, style: TextStyle(fontSize: Theme.of(context).textTheme.bodySmall?.fontSize, fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }

  Widget _buildGoalsPreview() {
    if (loading) {
      return _previewLoading();
    }
    if (goalPreviews.isEmpty) {
      return _emptyPreview(
        icon: Icons.flag_outlined,
        message: appText(context, 'No active goals.', 'Koi active goal mojood nahi.'),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        children: goalPreviews.map((goal) {
          final progress = goal.progress;
          final currency = goalCurrencies[goal.id] ?? baseCurrency;
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(child: Text(goal.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: Theme.of(context).textTheme.bodyMedium?.fontSize, fontWeight: FontWeight.w800,
                      color: Theme.of(context).colorScheme.onSurface))),
                  Text('${(progress * 100).toStringAsFixed(0)}%',
                    style: TextStyle(fontSize: Theme.of(context).textTheme.bodySmall?.fontSize, fontWeight: FontWeight.w800,
                      color: Theme.of(context).colorScheme.primary)),
                ]),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 6,
                    backgroundColor: Theme.of(context).dividerColor,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 5),
                Row(children: [
                  Expanded(child: Text(
                    '${money(goal.savedAmount)} / ${money(goal.targetAmount)} $currency',
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: Theme.of(context).textTheme.labelSmall?.fontSize, fontWeight: FontWeight.w700,
                      color: Theme.of(context).hintColor))),
                  Text(appText(context, 'Saved', 'محفوظ'),
                    style: TextStyle(fontSize: Theme.of(context).textTheme.labelSmall?.fontSize, color: Theme.of(context).hintColor)),
                ]),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildRecentTransactions() {
    if (loading) return _previewLoading();
    if (recentTransactions.isEmpty) {
      return _emptyPreview(
        icon: Icons.receipt_long_outlined,
        message: appText(context, 'No transactions yet.', 'Abhi koi transaction nahi.'),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        children: recentTransactions.asMap().entries.map((entry) {
          final item = entry.value;
          final type = (item['type'] ?? '').toString().toLowerCase();
          final amount = (item['amount'] as num?)?.toDouble() ?? 0;
          final delta = (item['balance_delta'] as num?)?.toDouble();
          final isIncome = type == 'income';
          final isExpense = type == 'expense';
          final isAdjustment = type == 'adjustment';
          final color = isIncome
              ? Theme.of(context).colorScheme.secondary
              : isExpense
                  ? Theme.of(context).colorScheme.error
                  : Theme.of(context).colorScheme.primary;
          final icon = isIncome
              ? Icons.south_west_rounded
              : isExpense
                  ? Icons.north_east_rounded
                  : type == 'transfer'
                      ? Icons.swap_horiz_rounded
                      : Icons.tune_rounded;
          final title = (item['note']?.toString().trim().isNotEmpty ?? false)
              ? item['note'].toString().trim()
              : (item['category']?.toString().trim().isNotEmpty ?? false)
                  ? item['category'].toString().trim()
                  : appText(context, 'Transaction', 'لین دین');
          final date = DateTime.tryParse(item['date']?.toString() ?? '');
          final dateLabel = date == null ? '' : DateFormat('dd MMM yyyy').format(date);
          final currency = item['wallet_currency']?.toString() ?? baseCurrency;
          final amountText = isAdjustment && delta != null
              ? '${delta >= 0 ? '+' : '−'}${_currencyAmount(currency, delta.abs())}'
              : '${isIncome ? '+' : isExpense ? '−' : ''}${_currencyAmount(currency, amount)}';
          return Column(children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(children: [
                Container(
                  width: 34, height: 34,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(icon, size: 18, color: color),
                ),
                const SizedBox(width: 10),
                Expanded(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: Theme.of(context).textTheme.bodySmall?.fontSize, fontWeight: FontWeight.w700,
                        color: Theme.of(context).colorScheme.onSurface)),
                    const SizedBox(height: 2),
                    Text('${type.isEmpty ? '' : type[0].toUpperCase() + type.substring(1)}${dateLabel.isEmpty ? '' : ' • $dateLabel'}',
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: Theme.of(context).textTheme.labelSmall?.fontSize, color: Theme.of(context).hintColor)),
                  ],
                )),
                const SizedBox(width: 8),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text(amountText, maxLines: 1, overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: TextStyle(fontSize: Theme.of(context).textTheme.labelSmall?.fontSize, fontWeight: FontWeight.w800, color: color)),
                  ),
                ),
              ]),
            ),
            if (entry.key != recentTransactions.length - 1)
              Divider(height: 1, color: Theme.of(context).dividerColor),
          ]);
        }).toList(),
      ),
    );
  }

  Widget _previewLoading() => Container(
    height: 66,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainer,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Theme.of(context).dividerColor),
    ),
    child: const SizedBox(width: 20, height: 20,
      child: CircularProgressIndicator(strokeWidth: 2)),
  );

  Widget _emptyPreview({required IconData icon, required String message}) {
    return Container(
      height: 58,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Row(children: [
        Icon(icon, size: 20, color: Theme.of(context).hintColor),
        const SizedBox(width: 9),
        Expanded(child: Text(message, style: TextStyle(
          fontSize: Theme.of(context).textTheme.labelSmall?.fontSize, color: Theme.of(context).hintColor))),
      ]),
    );
  }

  Widget _metricCard({
    required String title,
    required double value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      height: 57,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(icon, color: color, size: 15),
            SizedBox(width: 4),
            Expanded(
              child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: Theme.of(context).textTheme.labelSmall?.fontSize,
                      color: Theme.of(context).hintColor, fontWeight: FontWeight.w600)),
            ),
          ]),
          SizedBox(height: 3),
          loading
              ? SizedBox(height: 15, width: 15,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(money(value),
                      maxLines: 1,
                      style: TextStyle(fontSize: Theme.of(context).textTheme.bodyMedium?.fontSize,
                          fontWeight: FontWeight.w800, color: color)),
                ),
        ],
      ),
    );
  }

  Widget _budgetAlertCard(BudgetsModel budget) {
    final ratio = budget.spentAmount / budget.limitAmount;
    final percent = ratio * 100;
    final exceeded = ratio >= 1;
    final color = exceeded
        ? Theme.of(context).colorScheme.error
        : ratio >= 0.9
            ? Theme.of(context).colorScheme.tertiary
            : ratio >= 0.75
                ? Theme.of(context).colorScheme.tertiary
                : Theme.of(context).colorScheme.primary;
    final status = exceeded
        ? 'Budget limit reached'
        : ratio >= 0.9
            ? 'Almost exceeded'
            : ratio >= 0.75
                ? '75% used'
                : '50% used';
    return Container(
      height: 57,
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text(budget.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w800,
                      fontSize: Theme.of(context).textTheme.bodySmall?.fontSize, color: Theme.of(context).colorScheme.onSurface)),
            ),
            SizedBox(width: 8),
            Text('${percent.toStringAsFixed(0)}%',
                style: TextStyle(fontSize: Theme.of(context).textTheme.bodySmall?.fontSize,
                    fontWeight: FontWeight.w800, color: color)),
          ]),
          SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: ratio.clamp(0.0, 1.0).toDouble(),
              minHeight: 5,
              backgroundColor: Theme.of(context).dividerColor,
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
          SizedBox(height: 3),
          Row(children: [
            Expanded(
              child: Text(status, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: Theme.of(context).textTheme.labelSmall?.fontSize,
                      fontWeight: FontWeight.w700, color: color)),
            ),
            SizedBox(width: 6),
            Flexible(
              child: Text(
                '${budget.currency} ${NumberFormat('#,##0.00').format(budget.spentAmount)} / ${NumberFormat('#,##0.00').format(budget.limitAmount)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: TextStyle(fontSize: Theme.of(context).textTheme.labelSmall?.fontSize, color: Theme.of(context).hintColor),
              ),
            ),
          ]),
        ],
      ),
    );
  }

}