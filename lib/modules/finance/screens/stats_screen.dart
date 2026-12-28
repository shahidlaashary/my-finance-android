import 'dart:math' as math;
import 'dart:typed_data';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:flutter/material.dart';
import 'package:my_finance/core/preferences/general_preferences.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:intl/intl.dart';

import 'package:my_finance/modules/finance/services/reports_service.dart';
import 'package:my_finance/modules/finance/services/assets_service.dart';
import 'package:my_finance/modules/finance/services/budgets_service.dart';
import 'package:my_finance/modules/finance/services/goals_service.dart';
import 'package:my_finance/modules/finance/services/loans_service.dart';
import 'package:my_finance/modules/finance/services/transactions_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'package:my_finance/modules/finance/models/assets_model.dart';
import 'package:my_finance/modules/finance/models/budgets_model.dart';
import 'package:my_finance/modules/finance/models/goals_model.dart';
import 'package:my_finance/modules/finance/models/loans_model.dart';
import 'package:my_finance/shared/widgets/shared_app_bar_actions.dart';

/// Finance data ke totals, trends aur summary statistics dikhata hai.
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  final ReportsService _reports = ReportsService();
  final NumberFormat _numberFormat = NumberFormat('#,##0.00');

  bool _loading = true;
  bool _refreshInProgress = false;
  bool _refreshPending = false;
  bool _hideBalances = false;
  String? _error;
  String _period = 'This Month';
  String _currency = 'PKR';
  String _trendView = 'Both';
  bool _showAllCategories = false;
  List<Color> get _chartColors => [
    Theme.of(context).colorScheme.primary,
    Theme.of(context).colorScheme.secondary,
    Theme.of(context).colorScheme.tertiary,
    Theme.of(context).colorScheme.error,
    Theme.of(context).colorScheme.primaryContainer,
    Theme.of(context).colorScheme.secondaryContainer,
    Theme.of(context).colorScheme.tertiaryContainer,
    Theme.of(context).colorScheme.outline,
  ];
  List<String> _currencies = [];
  List<Map<String, dynamic>> _balances = [];
  List<Map<String, dynamic>> _trend = [];
  List<Map<String, dynamic>> _categories = [];
  Map<String, double> _totals = {'income': 0, 'expense': 0, 'net': 0};
  int _transactionCount = 0;
  List<AssetsModel> _assets = [];
  List<BudgetsModel> _budgets = [];
  List<GoalsModel> _goals = [];
  List<LoansModel> _loans = [];
  List<Map<String, dynamic>> _wallets = [];

  DateTime get _startDate {
    final now = DateTime.now();
    switch (_period) {
      case 'Last Month':
        return DateTime(now.year, now.month - 1, 1);
      case 'This Year':
        return DateTime(now.year, 1, 1);
      case 'Last 6 Months':
        return DateTime(now.year, now.month - 5, 1);
      case 'All Time':
        return DateTime(2000, 1, 1);
      default:
        return DateTime(now.year, now.month, 1);
    }
  }

  DateTime get _endDate {
    final now = DateTime.now();
    if (_period == 'Last Month') {
      return DateTime(now.year, now.month, 0);
    }
    return DateTime(now.year, now.month, now.day);
  }

  @override
  void initState() {
    super.initState();
    GeneralPreferences.instance.revision.addListener(_onPreferencesChanged);
    AppRefreshController.revision.addListener(_onAppDataChanged);
    _loadData();
  }

  void _onAppDataChanged() {
    if (mounted) _refreshInBackground();
  }

  Future<void> _refreshInBackground() async {
    if (!mounted) return;
    if (_refreshInProgress) { _refreshPending = true; return; }
    _refreshInProgress = true;
    try { await _loadData(showLoading: false); }
    finally {
      _refreshInProgress = false;
      if (mounted && _refreshPending) { _refreshPending = false; _refreshInBackground(); }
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
      setState(() { _loading = true; _error = null; });
    }
    try {
      final hideBalances = await GeneralPreferences.instance.hideBalances;
      final currencies = await _reports.getAvailableCurrencies();
      final assets = await AssetsService().getAssets();
      final budgets = await BudgetsService.getBudgets();
      final goals = await GoalsService.getGoals();
      final loans = await LoansService.getLoans();
      final wallets = await WalletService.getWallets();
      final balances = await _reports.getBalancesByCurrency();
      final allCurrencies = <String>{
        ...currencies,
        ...balances.map((row) => row['currency'].toString()),
      }.where((value) => value.trim().isNotEmpty).toList()
        ..sort();

      final selected = allCurrencies.contains(_currency)
          ? _currency
          : (allCurrencies.isNotEmpty ? allCurrencies.first : 'PKR');

      final start = _startDate;
      final end = _endDate;
      final totals = await _reports.getIncomeExpenseTotals(
        startDate: start,
        endDate: end,
        currency: selected,
      );
      final summary = await _reports.getSummary(
        startDate: start,
        endDate: end,
      );
      final selectedSummary = summary.where(
        (row) => row['currency'].toString().toUpperCase() == selected.toUpperCase(),
      );
      final count = selectedSummary.isEmpty
          ? 0
          : (selectedSummary.first['transaction_count'] as num?)?.toInt() ?? 0;

      final trendStart = DateTime(DateTime.now().year, DateTime.now().month - 5, 1);
      final trend = await _reports.getMonthlyTrend(
        startDate: trendStart,
        endDate: DateTime.now(),
        currency: selected,
      );
      final categories = await _reports.getCategoryBreakdown(
        startDate: start,
        endDate: end,
        type: 'expense',
        currency: selected,
      );

      if (!mounted) return;
      setState(() {
        _hideBalances = hideBalances;
        _currencies = allCurrencies;
        _currency = selected;
        _balances = balances;
        _totals = totals;
        _transactionCount = count;
        _trend = trend;
        _categories = categories;
        _assets = assets;
        _budgets = budgets;
        _goals = goals;
        _loans = loans;
        _wallets = wallets;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        if (showLoading) _error = error.toString();
        _loading = false;
      });
    }
  }

  String _money(Object? value) => _hideBalances ? '••••••' : _numberFormat.format((value as num?)?.toDouble() ?? 0);

  Widget _metricCard({
    required String title,
    required String amount,
    required IconData icon,
    required Color color,
  }) {
    return Expanded(
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color, size: 21),
              const SizedBox(height: 9),
              Text(title, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12)),
              const SizedBox(height: 4),
              Text(
                amount,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(String title, {String? subtitle}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(child: Text(title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
          if (subtitle != null) Text(subtitle, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _buildTrend() {
    if (_trend.isEmpty) {
      return Text(appText(context, "No income or expense trend available yet.", "No income or expense trend available yet."), style: TextStyle(color: Theme.of(context).hintColor));
    }
    final maxValue = _trend.fold<double>(0, (maxValue, row) {
      final income = (row['income'] as num?)?.toDouble() ?? 0;
      final expense = (row['expense'] as num?)?.toDouble() ?? 0;
      final visible = _trendView == 'Income'
          ? income
          : _trendView == 'Expense'
              ? expense
              : math.max(income, expense).toDouble();
      return math.max(maxValue, visible).toDouble();
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 7,
          children: ['Both', 'Income', 'Expense'].map((view) {
            final selected = _trendView == view;
            return ChoiceChip(
              label: Text(view),
              selected: selected,
              showCheckmark: false,
              labelStyle: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: selected ? Theme.of(context).colorScheme.onPrimary : Theme.of(context).hintColor,
              ),
              selectedColor: Theme.of(context).colorScheme.primary,
              backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
              visualDensity: VisualDensity.compact,
              onSelected: (_) => setState(() => _trendView = view),
            );
          }).toList(),
        ),
        const SizedBox(height: 16),
        Container(
          height: 174,
          padding: const EdgeInsets.fromLTRB(10, 12, 10, 8),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _trend.map((row) {
              final month = DateTime.tryParse('${row['month']}-01');
              final label = month == null ? row['month'].toString() : DateFormat('MMM').format(month);
              final income = (row['income'] as num?)?.toDouble() ?? 0;
              final expense = (row['expense'] as num?)?.toDouble() ?? 0;
              final incomeFactor = maxValue <= 0 ? 0.0 : (income / maxValue).clamp(0.0, 1.0).toDouble();
              final expenseFactor = maxValue <= 0 ? 0.0 : (expense / maxValue).clamp(0.0, 1.0).toDouble();
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            if (_trendView != 'Expense')
                              Tooltip(
                                message: 'Income: $_currency ${_money(income)}',
                                child: Container(
                                  width: _trendView == 'Both' ? 11 : 19,
                                  height: math.max(3.0, 112 * incomeFactor),
                                  decoration: BoxDecoration(
                                    borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
                                    gradient: LinearGradient(
                                      begin: Alignment.bottomCenter,
                                      end: Alignment.topCenter,
                                      colors: [Theme.of(context).colorScheme.secondary, Theme.of(context).colorScheme.secondary],
                                    ),
                                  ),
                                ),
                              ),
                            if (_trendView == 'Both') const SizedBox(width: 4),
                            if (_trendView != 'Income')
                              Tooltip(
                                message: 'Expense: $_currency ${_money(expense)}',
                                child: Container(
                                  width: _trendView == 'Both' ? 11 : 19,
                                  height: math.max(3.0, 112 * expenseFactor),
                                  decoration: BoxDecoration(
                                    borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
                                    gradient: LinearGradient(
                                      begin: Alignment.bottomCenter,
                                      end: Alignment.topCenter,
                                      colors: [Theme.of(context).colorScheme.error, Theme.of(context).colorScheme.tertiary],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(label, style: TextStyle(fontSize: 10, color: Theme.of(context).hintColor, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 11),
        Wrap(
          spacing: 16,
          runSpacing: 6,
          children: [
            if (_trendView != 'Expense') _chartLegend(Theme.of(context).colorScheme.secondary, 'Income'),
            if (_trendView != 'Income') _chartLegend(Theme.of(context).colorScheme.error, 'Expense'),
          ],
        ),
      ],
    );
  }

  Widget _chartLegend(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 9, height: 9, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor, fontWeight: FontWeight.w600)),
      ],
    );
  }

  Widget _buildCategories() {
    if (_categories.isEmpty) {
      return Text(appText(context, "No expense categories recorded for this period.", "No expense categories recorded for this period."), style: TextStyle(color: Theme.of(context).hintColor));
    }
    final visibleCategories = _showAllCategories ? _categories : _categories.take(5).toList();
    final total = visibleCategories.fold<double>(
      0,
      (sum, row) => sum + ((row['total'] as num?)?.toDouble() ?? 0),
    );
    final values = visibleCategories.map((row) => (row['total'] as num?)?.toDouble() ?? 0).toList();
    final colors = List<Color>.generate(values.length, (index) => _chartColors[index % _chartColors.length]);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              _showAllCategories ? 'All categories' : 'Top 5 categories',
              style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor, fontWeight: FontWeight.w600),
            ),
            TextButton(
              onPressed: () => setState(() => _showAllCategories = !_showAllCategories),
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 8)),
              child: Text(_showAllCategories ? appText(context, 'Show top 5', 'Show top 5') : appText(context, 'View all', 'View all')),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            SizedBox(
              width: 142,
              height: 142,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CustomPaint(
                    size: const Size(142, 142),
                    painter: _DonutChartPainter(values: values, colors: colors),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(appText(context, "Total", "Total"), style: TextStyle(fontSize: 10, color: Theme.of(context).hintColor)),
                      const SizedBox(height: 3),
                      Text(
                        _money(total),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                      ),
                      Text(_currency, style: TextStyle(fontSize: 10, color: Theme.of(context).hintColor)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                children: List.generate(visibleCategories.length, (index) {
                  final row = visibleCategories[index];
                  final amount = values[index];
                  final percent = total <= 0 ? 0 : amount / total * 100;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Container(width: 9, height: 9, decoration: BoxDecoration(color: colors[index], shape: BoxShape.circle)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            row['category_name'].toString(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(width: 3),
                        Text('${percent.toStringAsFixed(0)}%', style: TextStyle(fontSize: 10, color: Theme.of(context).hintColor, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  );
                }),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ...List.generate(visibleCategories.length, (index) {
          final row = visibleCategories[index];
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Expanded(child: Text(row['category_name'].toString(), style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor))),
                Text('$_currency ${_money(values[index])}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildIncomeExpenseDonut() {
    final income = (_totals['income'] ?? 0).clamp(0.0, double.infinity).toDouble();
    final expense = (_totals['expense'] ?? 0).clamp(0.0, double.infinity).toDouble();
    final total = income + expense;
    return Row(children: [
      SizedBox(width: 142, height: 142, child: CustomPaint(
        painter: _DonutChartPainter(values: [income, expense], colors: [Theme.of(context).colorScheme.secondary, Theme.of(context).colorScheme.error]),
        child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(total > 0 ? '100%' : '0%', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          Text(appText(context, 'Total', 'Total'), style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor)),
        ])),
      )),
      const SizedBox(width: 18),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _chartLegend(Theme.of(context).colorScheme.secondary, 'Income'),
        const SizedBox(height: 10),
        Text('$_currency ${_money(income)}', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 14),
        _chartLegend(Theme.of(context).colorScheme.error, 'Expenses'),
        const SizedBox(height: 10),
        Text('$_currency ${_money(expense)}', style: TextStyle(fontWeight: FontWeight.w800)),
      ])),
    ]);
  }

  Widget _buildCashFlowWave() {
    if (_trend.isEmpty) return Text(appText(context, 'Add transactions to see your cash-flow wave.', 'کیش فلو گراف دیکھنے کے لیے لین دین شامل کریں۔'));
    final points = _trend.map((row) => (
      (row['income'] as num?)?.toDouble() ?? 0,
      (row['expense'] as num?)?.toDouble() ?? 0,
    )).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(height: 150, width: double.infinity, child: CustomPaint(
        painter: _CashFlowWavePainter(points: points, gridColor: Theme.of(context).colorScheme.outlineVariant, incomeColor: Theme.of(context).colorScheme.secondary, expenseColor: Theme.of(context).colorScheme.error),
      )),
      const SizedBox(height: 8),
      Wrap(spacing: 16, children: [
        _chartLegend(Theme.of(context).colorScheme.secondary, 'Income wave'),
        _chartLegend(Theme.of(context).colorScheme.error, 'Expense wave'),
      ]),
    ]);
  }

  Widget _buildBalances() {
    if (_balances.isEmpty) {
      return Text(appText(context, "Create a wallet to see wallet balances here.", "Create a wallet to see wallet balances here."), style: TextStyle(color: Theme.of(context).hintColor));
    }
    return Wrap(
      spacing: 9,
      runSpacing: 9,
      children: _balances.map((row) {
        return Container(
          width: 145,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(row['currency'].toString(), style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12, fontWeight: FontWeight.w700)),
            const SizedBox(height: 5),
            Text(_money(row['total_balance']), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            Text('${row['wallet_count']} ${appText(context, 'wallet(s)', 'wallet(s)')}', style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor)),
          ]),
        );
      }).toList(),
    );
  }

  Widget _buildOverviewSection(String title, IconData icon, List<Widget> details) {
    return Card(child: Padding(padding: const EdgeInsets.all(15), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [Icon(icon, color: Theme.of(context).colorScheme.primary, size: 21), const SizedBox(width: 9), Expanded(child: Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)))]),
      const SizedBox(height: 12),
      ...details,
    ])));
  }

  Widget _overviewLine(String label, String value) {
    return Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(children: [
      Expanded(child: Text(label, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13))),
      const SizedBox(width: 8),
      Text(value, textAlign: TextAlign.end, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
    ]));
  }

  List<Widget> _buildAdditionalStats() {
    final assetRows = _assets.where((asset) => !asset.isSold).toList();
    final assetValue = assetRows.fold<double>(0, (sum, asset) {
      final matches = _wallets.where((w) => (w['id'] as num).toInt() == asset.walletId);
      final currency = matches.isEmpty ? 'PKR' : (matches.first['currency']?.toString() ?? 'PKR');
      return sum + (currency.toUpperCase() == _currency.toUpperCase() ? asset.currentValue : 0);
    });
    final assetPurchase = assetRows.fold<double>(0, (sum, asset) {
      final matches = _wallets.where((w) => (w['id'] as num).toInt() == asset.walletId);
      final currency = matches.isEmpty ? 'PKR' : (matches.first['currency']?.toString() ?? 'PKR');
      return sum + (currency.toUpperCase() == _currency.toUpperCase() ? asset.purchasePrice : 0);
    });
    final currencyBudgets = _budgets.where((b) => b.currency.toUpperCase() == _currency.toUpperCase()).toList();
    final budgetLimit = currencyBudgets.fold<double>(0, (sum, b) => sum + b.limitAmount);
    final budgetSpent = currencyBudgets.fold<double>(0, (sum, b) => sum + b.spentAmount);
    final currencyGoals = _goals.where((goal) {
      if (goal.walletId == null) return _currency.toUpperCase() == 'PKR';
      final matches = _wallets.where((w) => (w['id'] as num).toInt() == goal.walletId);
      final currency = matches.isEmpty ? 'PKR' : (matches.first['currency']?.toString() ?? 'PKR');
      return currency.toUpperCase() == _currency.toUpperCase();
    }).toList();
    final goalTarget = currencyGoals.fold<double>(0, (sum, g) => sum + g.targetAmount);
    final goalSaved = currencyGoals.fold<double>(0, (sum, g) => sum + g.savedAmount);
    final currencyLoans = _loans.where((loan) =>
      loan.currency.toUpperCase() == _currency.toUpperCase()
    ).toList();
    final loanOutstanding = currencyLoans.fold<double>(0, (sum, l) => sum + l.remainingAmount);
    final loanRepaid = currencyLoans.fold<double>(0, (sum, l) => sum + l.repaidAmount);
    return [
      _buildOverviewSection('Assets', Icons.real_estate_agent_outlined, [
        _overviewLine('Active assets', assetRows.length.toString()),
        _overviewLine('Current asset value', '$_currency ${_money(assetValue)}'),
        _overviewLine('Purchase value', '$_currency ${_money(assetPurchase)}'),
      ]),
      const SizedBox(height: 12),
      _buildOverviewSection('Budgets', Icons.pie_chart_outline_rounded, [
        _overviewLine('Total budgets', currencyBudgets.length.toString()),
        _overviewLine('Budget limits', '$_currency ${_money(budgetLimit)}'),
        _overviewLine('Spent', '$_currency ${_money(budgetSpent)}'),
        _overviewLine('Remaining', '$_currency ${_money((budgetLimit - budgetSpent).clamp(0, double.infinity))}'),
      ]),
      const SizedBox(height: 12),
      _buildOverviewSection('Goals', Icons.flag_outlined, [
        _overviewLine('Total goals', currencyGoals.length.toString()),
        _overviewLine('Target amount', '$_currency ${_money(goalTarget)}'),
        _overviewLine('Saved amount', '$_currency ${_money(goalSaved)}'),
        _overviewLine('Remaining target', '$_currency ${_money((goalTarget - goalSaved).clamp(0, double.infinity))}'),
      ]),
      const SizedBox(height: 12),
      _buildOverviewSection('Loans', Icons.handshake_outlined, [
        _overviewLine('Total loans', currencyLoans.length.toString()),
        _overviewLine('Outstanding', '$_currency ${_money(loanOutstanding)}'),
        _overviewLine('Repaid', '$_currency ${_money(loanRepaid)}'),
        _overviewLine('Overdue loans', currencyLoans.where((l) => l.isOverdue).length.toString()),
      ]),
      const SizedBox(height: 12),
      _buildOverviewSection('Transactions', Icons.receipt_long_outlined, [
        _overviewLine('Transactions in period', _transactionCount.toString()),
        _overviewLine('Income', '$_currency ${_money(_totals['income'])}'),
        _overviewLine('Expenses', '$_currency ${_money(_totals['expense'])}'),
        _overviewLine('Net savings', '$_currency ${_money(_totals['net'])}'),
      ]),
    ];
  }
  Widget _buildAdvancedInsights() {
    final income = _totals['income'] ?? 0;
    final net = _totals['net'] ?? 0;
    final days = _endDate.difference(_startDate).inDays + 1;
    final expense = (_totals['expense'] ?? 0).clamp(0.0, double.infinity).toDouble();
    final savingsRate = income > 0 ? (net / income * 100) : 0.0;
    final expenseRatio = income > 0 ? (expense / income * 100) : 0.0;
    final averageDaily = days > 0 ? expense / days : 0.0;
    final topCategory = _categories.isEmpty ? 'No category data' : _categories.first['category_name'].toString();
    final topAmount = _categories.isEmpty ? 0.0 : (_categories.first['total'] as num?)?.toDouble() ?? 0.0;
    final budgetRows = _budgets.where((budget) => budget.currency.toUpperCase() == _currency.toUpperCase());
    final budgetLimit = budgetRows.fold<double>(0, (sum, budget) => sum + budget.limitAmount);
    final budgetSpent = budgetRows.fold<double>(0, (sum, budget) => sum + budget.spentAmount);
    final budgetUse = budgetLimit > 0
        ? (budgetSpent / budgetLimit * 100).clamp(0.0, double.infinity).toDouble()
        : 0.0;
    return _buildOverviewSection('Advanced Financial Insights', Icons.insights_rounded, [
      _overviewLine('Savings rate', '${savingsRate.toStringAsFixed(1)}%'),
      _overviewLine('Expenses as % of income', '${expenseRatio.toStringAsFixed(1)}%'),
      _overviewLine('Average daily spending', '$_currency ${_money(averageDaily)}'),
      _overviewLine('Highest expense category', topCategory),
      _overviewLine('Top category spending', '$_currency ${_money(topAmount)}'),
      _overviewLine('Budget utilization', budgetLimit > 0 ? '${budgetUse.toStringAsFixed(1)}%' : 'No budgets set'),
      _overviewLine('Net cash flow', '$_currency ${_money(net)}'),
    ]);
  }

  Future<Uint8List> _createPdf({required bool statementOnly}) async {
    final history = await _reports.getTransactionHistory(
      startDate: _startDate,
      endDate: _endDate,
      currency: _currency,
      limit: 5000,
    );
    final document = pw.Document();
    final pdfWalletStatement = appText(context, 'Wallet Statement', 'Wallet Statement');
    final pdfFinancialReport = appText(context, 'Financial Report', 'Financial Report');
    final pdfPeriod = appText(context, 'Period', 'Period');
    final pdfCurrency = appText(context, 'Currency', 'Currency');
    final pdfFinancialSummary = appText(context, 'Financial Summary', 'Financial Summary');
    final pdfTransactionDetails = appText(context, 'Transaction Details', 'Transaction Details');
    final pdfNoTransactions = appText(context, 'No transactions found for this period.', 'No transactions found for this period.');
    final pdfGeneratedBy = appText(context, 'Generated by My Finance', 'Generated by My Finance');
    final rows = history.map((item) => [
      item['date']?.toString().split('T').first ?? '',
      item['type']?.toString() ?? '',
      (item['note']?.toString().isNotEmpty == true)
          ? item['note'].toString()
          : (item['category_name']?.toString() ?? ''),
      item['wallet_name']?.toString() ?? '',
      '${item['currency'] ?? _currency} ${_numberFormat.format((item['amount'] as num?)?.toDouble() ?? 0)}',
    ]).toList();
    document.addPage(pw.MultiPage(build: (context) => [
      pw.Text(statementOnly ? 'My Finance - $pdfWalletStatement' : 'My Finance - $pdfFinancialReport',
        style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 8),
      pw.Text('$pdfPeriod: ${DateFormat('dd MMM yyyy').format(_startDate)} - ${DateFormat('dd MMM yyyy').format(_endDate)}'),
      pw.Text('$pdfCurrency: $_currency'),
      if (!statementOnly) ...[
        pw.SizedBox(height: 14),
        pw.Text(pdfFinancialSummary, style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
        pw.TableHelper.fromTextArray(headers: ['Income', 'Expenses', 'Net'],
          data: [[_numberFormat.format(_totals['income']), _numberFormat.format(_totals['expense']), _numberFormat.format(_totals['net'])]]),
      ],
      pw.SizedBox(height: 14),
      pw.Text(pdfTransactionDetails, style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
      if (rows.isEmpty) pw.Text(pdfNoTransactions),
      if (rows.isNotEmpty) pw.TableHelper.fromTextArray(
        headers: ['Date', 'Type', 'Description', 'Wallet', 'Amount'],
        data: rows, cellStyle: const pw.TextStyle(fontSize: 8)),
      pw.SizedBox(height: 16),
      pw.Text(pdfGeneratedBy, style: const pw.TextStyle(fontSize: 9)),
    ]));
    return document.save();
  }

  Future<void> _exportPdfReport() async {
    try {
      final bytes = await _createPdf(statementOnly: false);
      await Printing.layoutPdf(name: 'My-Finance-Report.pdf', onLayout: (_) async => bytes);
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('PDF report failed: $error')));
    }
  }

  Future<void> _sharePdfStatement() async {
    try {
      final bytes = await _createPdf(statementOnly: true);
      await Printing.sharePdf(bytes: bytes, filename: 'My-Finance-Statement.pdf');
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('PDF statement failed: $error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
            body: _loading
          ? Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.error_outline, size: 42, color: Theme.of(context).colorScheme.error),
                    const SizedBox(height: 10),
                    Text('Could not load stats: $_error', textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(onPressed: _loadData, icon: Icon(Icons.refresh), label: Text(appText(context, 'Try Again', 'دوبارہ کوشش کریں'))),
                  ]),
                ))
              : RefreshIndicator(
                  onRefresh: _loadData,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 16),
                    children: [
                      Card(
                        margin: const EdgeInsets.only(bottom: 14),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(appText(context, 'Export / Share PDF', 'PDF برآمد / شیئر کریں'), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 10),
                            Row(children: [
                              Expanded(child: FilledButton.icon(
                                onPressed: _exportPdfReport,
                                icon: Icon(Icons.picture_as_pdf_rounded),
                                label: Text(appText(context, 'PDF Report', 'PDF رپورٹ')),
                              )),
                              const SizedBox(width: 10),
                              Expanded(child: OutlinedButton.icon(
                                onPressed: _sharePdfStatement,
                                icon: Icon(Icons.share_rounded),
                                label: Text(appText(context, 'PDF Statement', 'PDF اسٹیٹمنٹ')),
                              )),
                            ]),
                          ]),
                        ),
                      ),
                      Row(children: [
                        Expanded(child: DropdownButtonFormField<String>(
                          value: _period,
                          isExpanded: true,
                          decoration: InputDecoration(labelText: appText(context, "Period", "Period"), prefixIcon: Icon(Icons.date_range), isDense: true),
                          items: const ['This Month', 'Last Month', 'Last 6 Months', 'This Year', 'All Time']
                              .map((value) => DropdownMenuItem(value: value, child: Text(value))).toList(),
                          onChanged: (value) { if (value != null) setState(() => _period = value); _loadData(); },
                        )),
                        const SizedBox(width: 10),
                        Expanded(child: DropdownButtonFormField<String>(
                          value: _currency,
                          isExpanded: true,
                          decoration: InputDecoration(labelText: appText(context, "Currency", "Currency"), prefixIcon: Icon(Icons.payments_outlined), isDense: true),
                          items: (_currencies.isEmpty ? <String>['PKR'] : _currencies)
                              .map((value) => DropdownMenuItem(value: value, child: Text(value))).toList(),
                          onChanged: (value) { if (value != null) setState(() => _currency = value); _loadData(); },
                        )),
                      ]),
                      const SizedBox(height: 14),
                      Text('$_currency overview', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 9),
                      Row(children: [
                        _metricCard(title: appText(context, 'Income', 'Income'), amount: _money(_totals['income']), icon: Icons.trending_up_rounded, color: Theme.of(context).colorScheme.secondary),
                        const SizedBox(width: 9),
                        _metricCard(title: appText(context, 'Expenses', 'Expenses'), amount: _money(_totals['expense']), icon: Icons.trending_down_rounded, color: Theme.of(context).colorScheme.error),
                      ]),
                      const SizedBox(height: 9),
                      Row(children: [
                        _metricCard(title: appText(context, 'Net Savings', 'Net Savings'), amount: _money(_totals['net']), icon: Icons.account_balance_wallet_outlined, color: Theme.of(context).colorScheme.primary),
                        const SizedBox(width: 9),
                        _metricCard(title: appText(context, 'Transactions', 'Transactions'), amount: _transactionCount.toString(), icon: Icons.receipt_long_outlined, color: Theme.of(context).colorScheme.secondary),
                      ]),
                      const SizedBox(height: 18),
                      Card(child: Padding(padding: const EdgeInsets.all(15), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        _sectionTitle(appText(context, 'Monthly Trend', 'Monthly Trend'), subtitle: appText(context, 'Last 6 months', 'Last 6 months')),
                        _buildTrend(),
                      ]))),
                      const SizedBox(height: 14),
                      Card(child: Padding(padding: const EdgeInsets.all(15), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        _sectionTitle(appText(context, 'Income vs Expenses', 'Income vs Expenses'), subtitle: appText(context, 'Circle breakdown', 'Circle breakdown')),
                        _buildIncomeExpenseDonut(),
                      ]))),
                      const SizedBox(height: 14),
                      Card(child: Padding(padding: const EdgeInsets.all(15), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        _sectionTitle(appText(context, 'Cash Flow Waves', 'Cash Flow Waves'), subtitle: appText(context, 'Last 6 months', 'Last 6 months')),
                        _buildCashFlowWave(),
                      ]))),
                      const SizedBox(height: 14),
                      Card(child: Padding(padding: const EdgeInsets.all(15), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        _sectionTitle('Expense by Category', subtitle: _period),
                        _buildCategories(),
                      ]))),
                      const SizedBox(height: 14),
                      Card(child: Padding(padding: const EdgeInsets.all(15), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        _sectionTitle('Wallet Balances'),
                        _buildBalances(),
                      ]))),
                      const SizedBox(height: 12),
                      _buildAdvancedInsights(),
                      const SizedBox(height: 12),
                      ..._buildAdditionalStats(),
                    ],
                  ),
                ),
    );
  }
}

class _DonutChartPainter extends CustomPainter {
  final List<double> values;
  final List<Color> colors;

  const _DonutChartPainter({required this.values, required this.colors});

  @override
  void paint(Canvas canvas, Size size) {
    final total = values.fold<double>(0, (sum, value) => sum + value);
    if (total <= 0 || values.isEmpty) return;

    final center = Offset(size.width / 2, size.height / 2);
    final strokeWidth = size.width * 0.19;
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.butt;

    var startAngle = -math.pi / 2;
    for (var i = 0; i < values.length; i++) {
      final sweep = values[i] / total * math.pi * 2;
      if (sweep <= 0) continue;
      paint.color = colors[i % colors.length];
      canvas.drawArc(rect, startAngle + 0.025, math.max(0.0, sweep - 0.05), false, paint);
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutChartPainter oldDelegate) {
    return oldDelegate.values != values || oldDelegate.colors != colors;
  }
}

class _CashFlowWavePainter extends CustomPainter {
  final List<(double, double)> points;
  final Color gridColor, incomeColor, expenseColor;
  const _CashFlowWavePainter({required this.points, required this.gridColor, required this.incomeColor, required this.expenseColor});

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final maxValue = points.fold<double>(0, (m, p) => math.max(m, math.max(p.$1, p.$2)));
    if (maxValue <= 0) return;
    final dx = points.length <= 1 ? size.width : size.width / (points.length - 1);
    Path makePath(bool income) {
      final path = Path();
      for (var i = 0; i < points.length; i++) {
        final value = income ? points[i].$1 : points[i].$2;
        final y = size.height - (value / maxValue * (size.height * 0.82)) - 5;
        final x = i * dx;
        if (i == 0) { path.moveTo(x, y); }
        else {
          final previousValue = income ? points[i - 1].$1 : points[i - 1].$2;
          final py = size.height - (previousValue / maxValue * (size.height * 0.82)) - 5;
          final mid = (x + (i - 1) * dx) / 2;
          path.cubicTo(mid, py, mid, y, x, y);
        }
      }
      return path;
    }
    final grid = Paint()..color = gridColor..strokeWidth = 1;
    for (var i = 1; i <= 3; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    canvas.drawPath(makePath(true), Paint()..color = incomeColor..style = PaintingStyle.stroke..strokeWidth = 3..strokeCap = StrokeCap.round);
    canvas.drawPath(makePath(false), Paint()..color = expenseColor..style = PaintingStyle.stroke..strokeWidth = 3..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(covariant _CashFlowWavePainter oldDelegate) => oldDelegate.points != points || oldDelegate.gridColor != gridColor || oldDelegate.incomeColor != incomeColor || oldDelegate.expenseColor != expenseColor;
}
