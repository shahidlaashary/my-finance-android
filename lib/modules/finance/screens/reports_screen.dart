
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart' as pdf;
import 'package:printing/printing.dart';
import 'package:my_finance/core/preferences/general_preferences.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:intl/intl.dart';

import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/finance/services/reports_service.dart';

/// Income, expenses aur financial trends ki reports dikhata hai.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  final ReportsService _service = ReportsService();

  DateTime _startDate = DateTime(
    DateTime.now().year,
    DateTime.now().month,
    1,
  );

  DateTime _endDate = DateTime.now();

  String? _selectedCurrency;

  bool _loading = false;
  bool _refreshInProgress = false;
  bool _refreshPending = false;
  bool _hideBalances = false;
  String? _error;

  List<String> _currencies = [];
  List<Map<String, dynamic>> _summary = [];
  List<Map<String, dynamic>> _trend = [];
  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _wallets = [];
  List<Map<String, dynamic>> _balances = [];
  List<Map<String, dynamic>> _history = [];
  List<Map<String, dynamic>> _loanInterest = [];

  @override
  void initState() {
    super.initState();
    GeneralPreferences.instance.revision.addListener(_onPreferencesChanged);
    AppRefreshController.revision.addListener(_onAppDataChanged);
    _loadReports();
  }

  void _onAppDataChanged() {
    if (mounted) _refreshInBackground();
  }

  Future<void> _refreshInBackground() async {
    if (!mounted) return;
    if (_refreshInProgress) { _refreshPending = true; return; }
    _refreshInProgress = true;
    try { await _loadReports(showLoading: false); }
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

  Future<void> _loadReports({bool showLoading = false}) async {
    if (!mounted) return;

    if (showLoading) {
      setState(() { _loading = true; _error = null; });
    }

    try {
      final hideBalances = await GeneralPreferences.instance.hideBalances;
      final results = await Future.wait([
        _service.getAvailableCurrencies(),
        _service.getSummary(
          startDate: _startDate,
          endDate: _endDate,
        ),
        _service.getMonthlyTrend(
          startDate: _startDate,
          endDate: _endDate,
          currency: _selectedCurrency,
        ),
        _service.getCategoryBreakdown(
          startDate: _startDate,
          endDate: _endDate,
          type: 'expense',
          currency: _selectedCurrency,
        ),
        _service.getWalletBreakdown(
          startDate: _startDate,
          endDate: _endDate,
        ),
        _service.getBalancesByCurrency(),
        _service.getTransactionHistory(
          startDate: _startDate,
          endDate: _endDate,
          currency: _selectedCurrency,
        ),
        _service.getLoanInterestReport(
          startDate: _startDate,
          endDate: _endDate,
          currency: _selectedCurrency,
        ),
      ]);

      if (!mounted) return;

      setState(() {
        _hideBalances = hideBalances;
        _currencies = results[0] as List<String>;
        _summary = results[1] as List<Map<String, dynamic>>;
        _trend = results[2] as List<Map<String, dynamic>>;
        _categories = results[3] as List<Map<String, dynamic>>;
        _wallets = results[4] as List<Map<String, dynamic>>;
        _balances = results[5] as List<Map<String, dynamic>>;
        _history = results[6] as List<Map<String, dynamic>>;
        _loanInterest = results[7] as List<Map<String, dynamic>>;

        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _loading = false;
        if (showLoading) _error = e.toString();
      });
    }
  }

  double _number(dynamic value) {
    return (value as num?)?.toDouble() ?? 0.0;
  }

  String _money(dynamic amount, [String? currency]) {
    final value = NumberFormat('#,##0.00').format(_number(amount));
    final display = _hideBalances ? '••••••' : value;
    return '${currency ?? _selectedCurrency ?? 'PKR'} $display';
  }

  String _dateFormat(DateTime date) {
    return DateFormat('dd MMM yyyy').format(date);
  }

  Future<void> _pickStartDate() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime(2000),
      lastDate: _endDate,
    );

    if (selected == null) return;

    setState(() {
      _startDate = selected;
    });

    _loadReports();
  }

  Future<void> _pickEndDate() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _endDate,
      firstDate: _startDate,
      lastDate: DateTime(2100),
    );

    if (selected == null) return;

    setState(() {
      _endDate = selected;
    });

    _loadReports();
  }

  void _setPeriod(String period) {
    final now = DateTime.now();

    setState(() {
      if (period == 'This Month') {
        _startDate = DateTime(now.year, now.month, 1);
        _endDate = now;
      } else if (period == 'Last Month') {
        _startDate = DateTime(now.year, now.month - 1, 1);
        _endDate = DateTime(now.year, now.month, 0);
      } else if (period == 'Last 30 Days') {
        _startDate = now.subtract(const Duration(days: 29));
        _endDate = now;
      } else if (period == 'This Year') {
        _startDate = DateTime(now.year, 1, 1);
        _endDate = now;
      }
    });

    _loadReports();
  }

  List<Map<String, dynamic>> get _filteredSummary {
    if (_selectedCurrency == null) {
      return _summary;
    }

    return _summary
        .where(
          (item) => item['currency'] == _selectedCurrency,
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(appText(context, 'Reports & Analytics', 'رپورٹس اور تجزیات')),
        actions: [
          IconButton(
            tooltip: appText(context, 'Export PDF Report', 'PDF رپورٹ برآمد کریں'),
            onPressed: _exportPdfReport,
            icon: Icon(Icons.picture_as_pdf_outlined),
          ),
          IconButton(
            tooltip: appText(context, 'Share PDF Statement', 'PDF اسٹیٹمنٹ شیئر کریں'),
            onPressed: _sharePdfStatement,
            icon: Icon(Icons.share_outlined),
          ),
          IconButton(
            onPressed: _loadReports,
            icon: Icon(Icons.refresh),
            tooltip: appText(context, 'Refresh reports', 'رپورٹس تازہ کریں'),
          ),
        ],
      ),
      body: Column(
        children: [
          // PDF actions ko top par fixed rakhein taake reports load hote waqt bhi visible rahen.
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 12, AppPagePadding.defaultHorizontal, 8),
            color: Theme.of(context).scaffoldBackgroundColor,
            child: Card(
              elevation: 2,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(appText(context, 'Export / Share PDF', 'PDF برآمد / شیئر کریں'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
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
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? _buildError()
                    : RefreshIndicator(
                        onRefresh: _loadReports,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 16),
                          children: [
                      const SizedBox(height: 4),
                      _buildFilters(),
                      SizedBox(height: 20),
                      _buildSummaryCards(),
                      SizedBox(height: 24),
                      _buildLoanInterestSection(),
                      SizedBox(height: 24),
                      _buildBalanceSection(),
                      SizedBox(height: 24),
                      _buildMonthlyTrend(theme),
                      SizedBox(height: 24),
                      _buildCategorySection(),
                      SizedBox(height: 24),
                      _buildWalletSection(),
                      SizedBox(height: 24),
                      _buildTransactionHistory(),
                      SizedBox(height: 4),
                        ],
                      ),
                    ),
          ),
        ],
      ),
    );
  }


  Future<Uint8List> _buildPdf({required bool statementOnly}) async {
    final document = pw.Document();
    final pdfWalletStatement = appText(context, 'Wallet Statement', 'والٹ اسٹیٹمنٹ');
    final pdfFinancialReport = appText(context, 'Financial Report', 'مالیاتی رپورٹ');
    final pdfPeriod = appText(context, 'Period', 'مدت');
    final pdfFinancialSummary = appText(context, 'Financial Summary', 'مالیاتی خلاصہ');
    final pdfTransactionDetails = appText(context, 'Transaction Details', 'لین دین کی تفصیلات');
    final pdfNoTransactions = appText(context, 'No transactions found for this period.', 'اس مدت کے لیے کوئی لین دین نہیں ملا۔');
    final pdfGeneratedBy = appText(context, 'Generated by My Finance', 'مائی فنانس کے ذریعے تیار کردہ');
    final dateRange = '${DateFormat('dd MMM yyyy').format(_startDate)} - ${DateFormat('dd MMM yyyy').format(_endDate)}';
    final rows = <List<String>>[];
    for (final item in _history) {
      final currency = item['currency']?.toString() ?? '';
      final amount = NumberFormat('#,##0.00').format(_number(item['amount']));
      rows.add([
        item['date']?.toString().split('T').first ?? '',
        item['type']?.toString() ?? '',
        item['note']?.toString().isNotEmpty == true ? item['note'].toString() : (item['category_name']?.toString() ?? ''),
        item['wallet_name']?.toString() ?? '',
        '$currency $amount',
      ]);
    }
    document.addPage(pw.MultiPage(
      build: (context) => [
        pw.Text(statementOnly ? 'My Finance - $pdfWalletStatement' : 'My Finance - $pdfFinancialReport',
          style: pw.TextStyle(fontSize: 21, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 6),
        pw.Text('$pdfPeriod: $dateRange'),
        pw.SizedBox(height: 16),
        if (!statementOnly) ...[
          pw.Text(pdfFinancialSummary, style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 7),
          pw.TableHelper.fromTextArray(
            headers: ['Currency', 'Income', 'Expense', 'Transfers', 'Net'],
            data: _filteredSummary.map((item) => [
              item['currency']?.toString() ?? '',
              NumberFormat('#,##0.00').format(_number(item['income'])),
              NumberFormat('#,##0.00').format(_number(item['expense'])),
              NumberFormat('#,##0.00').format(_number(item['transfers'])),
              NumberFormat('#,##0.00').format(_number(item['net'])),
            ]).toList(),
          ),
          pw.SizedBox(height: 18),
        ],
        if (!statementOnly) ...[
          pw.Text('Accrued Loan Interest (Non-Cash)', style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 7),
          if (_loanInterest.isEmpty) pw.Text('No accrued loan interest for this period.'),
          if (_loanInterest.isNotEmpty)
            pw.TableHelper.fromTextArray(
              headers: ['Currency', 'Type', 'Total', 'Entries'],
              data: _loanInterest.map((item) => [
                item['currency']?.toString() ?? '',
                item['label']?.toString() ?? '',
                NumberFormat('#,##0.00').format(_number(item['total'])),
                item['entry_count']?.toString() ?? '0',
              ]).toList(),
            ),
          pw.SizedBox(height: 18),
        ],
                pw.Text(pdfTransactionDetails, style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
        pw.SizedBox(height: 7),
        if (rows.isEmpty) pw.Text(pdfNoTransactions),
        if (rows.isNotEmpty) pw.TableHelper.fromTextArray(
          headers: ['Date', 'Type', 'Description', 'Wallet', 'Amount'],
          data: rows,
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          cellStyle: const pw.TextStyle(fontSize: 8),
          headerDecoration: const pw.BoxDecoration(color: pdf.PdfColor.fromInt(0xFFE5EEE9)),
        ),
        pw.SizedBox(height: 18),
        pw.Text(pdfGeneratedBy, style: const pw.TextStyle(fontSize: 9)),
      ],
    ));
    return document.save();
  }

  Future<void> _exportPdfReport() async {
    try {
      final bytes = await _buildPdf(statementOnly: false);
      await Printing.layoutPdf(
        name: 'My-Finance-Report.pdf',
        onLayout: (_) async => bytes,
      );
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${appText(context, 'PDF report could not be created', 'PDF رپورٹ تیار نہیں ہو سکی')}: $error')));
    }
  }

  Future<void> _sharePdfStatement() async {
    try {
      final bytes = await _buildPdf(statementOnly: true);
      await Printing.sharePdf(bytes: bytes, filename: 'My-Finance-Statement.pdf');
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${appText(context, 'PDF statement could not be shared', 'PDF اسٹیٹمنٹ شیئر نہیں ہو سکی')}: $error')));
    }
  }

  Widget _buildLoanInterestSection() {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Accrued Loan Interest',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('Expected income and expense, not yet received or paid.',
              style: TextStyle(fontSize: 11, color: theme.hintColor)),
            const SizedBox(height: 12),
            if (_loanInterest.isEmpty)
              Text('No accrued loan interest in this period.',
                style: TextStyle(fontSize: 12, color: theme.hintColor))
            else
              ..._loanInterest.map((item) {
                final isIncome = item['report_type'] == 'interest_income';
                final color = isIncome ? theme.colorScheme.tertiary : theme.colorScheme.error;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Icon(isIncome ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                        size: 19, color: color),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item['label']?.toString() ?? '',
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                            Text('${item['currency']} • ${item['entry_count']} entries',
                              style: TextStyle(fontSize: 10, color: theme.hintColor)),
                          ],
                        ),
                      ),
                      Text(_money(item['total'], item['currency']?.toString()),
                        style: TextStyle(fontWeight: FontWeight.w800, color: color)),
                    ],
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline,
              size: 48,
              color: Theme.of(context).colorScheme.error,
            ),
            SizedBox(height: 12),
            Text(appText(context, "Unable to load reports", "رپورٹس لوڈ نہیں ہو سکیں"),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 8),
            Text(
              _error!,
              textAlign: TextAlign.center,
            ),
            SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _loadReports,
              icon: Icon(Icons.refresh),
              label: Text(appText(context, 'Try Again', 'دوبارہ کوشش کریں')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilters() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(appText(context, "Report Filters", "رپورٹ فلٹرز"),
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 14),

            DropdownButtonFormField<String?>(
              value: _selectedCurrency,
              decoration: InputDecoration(
                labelText: appText(context, 'Currency', 'کرنسی'),
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.currency_exchange),
              ),
              items: [
                DropdownMenuItem<String?>(
                  value: null,
                  child: Text(appText(context, 'All Currencies', 'تمام کرنسیاں')),
                ),
                ..._currencies.map(
                  (currency) => DropdownMenuItem<String?>(
                    value: currency,
                    child: Text(currency),
                  ),
                ),
              ],
              onChanged: (value) {
                setState(() {
                  _selectedCurrency = value;
                });
                _loadReports();
              },
            ),

            SizedBox(height: 14),

            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickStartDate,
                    icon: Icon(Icons.calendar_today),
                    label: Text(
                      _dateFormat(_startDate),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickEndDate,
                    icon: Icon(Icons.event),
                    label: Text(
                      _dateFormat(_endDate),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),

            SizedBox(height: 12),

            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                'This Month',
                'Last Month',
                'Last 30 Days',
                'This Year',
              ].map((period) {
                return ActionChip(
                  label: Text(period),
                  onPressed: () => _setPeriod(period),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  // Currency ke mutabiq mali khulasa.
  Widget _buildSummaryCards() {
    final currencies = _filteredSummary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(appText(context, "Financial Summary", "مالیاتی خلاصہ"),
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        SizedBox(height: 12),

        if (currencies.isEmpty)
          _emptyMessage('No financial summary available'),

        ...currencies.map((item) {
          final currency =
              item['currency']?.toString() ?? 'PKR';

          final income = _number(item['income']);
          final expense = _number(item['expense']);
          final transfers = _number(item['transfers']);
          final net = income - expense;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(
                  top: 8,
                  bottom: 8,
                ),
                child: Text(
                  'Currency: $currency',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),

              _summaryCard(
                title: appText(context, 'Total Income', 'کل آمدنی'),
                amount: income,
                currency: currency,
                color: Theme.of(context).colorScheme.secondary,
                icon: Icons.trending_up,
              ),

              _summaryCard(
                title: appText(context, 'Total Expenses', 'کل اخراجات'),
                amount: expense,
                currency: currency,
                color: Theme.of(context).colorScheme.error,
                icon: Icons.trending_down,
              ),

              _summaryCard(
                title: appText(context, 'Net Balance', 'خالص بیلنس'),
                amount: net,
                currency: currency,
                color: net >= 0
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.tertiary,
                icon: Icons.account_balance_wallet,
              ),

              _summaryCard(
                title: appText(context, 'Transfers', 'منتقلی'),
                amount: transfers,
                currency: currency,
                color: Theme.of(context).colorScheme.tertiary,
                icon: Icons.swap_horiz,
              ),
            ],
          );
        }),
      ],
    );
  }

  Widget _summaryCard({
    required String title,
    required double amount,
    required String currency,
    required Color color,
    required IconData icon,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withOpacity(0.12),
          child: Icon(icon, color: color),
        ),
        title: Text(title),
        subtitle: Text(
          _money(amount, currency),
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
      ),
    );
  }

  Widget _buildBalanceSection() {
    final items = _selectedCurrency == null
        ? _balances
        : _balances
            .where(
              (item) =>
                  item['currency'] == _selectedCurrency,
            )
            .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(appText(context, "Current Wallet Balances", "موجودہ والٹ بیلنس"),
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        SizedBox(height: 10),

        if (items.isEmpty)
          _emptyMessage('No wallet balances available'),

        ...items.map((item) {
          final currency = item['currency']?.toString() ?? '';

          return Card(
            child: ListTile(
              leading: CircleAvatar(
                child: Icon(Icons.account_balance),
              ),
              title: Text(currency),
              subtitle: Text(
                '${item['wallet_count']} wallets',
              ),
              trailing: Text(
                _money(
                  item['total_balance'],
                  currency,
                ),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildMonthlyTrend(ThemeData theme) {
    final data = _trend;

    // Har currency ke liye alag scale istemal karein.
    final currencyGroups = <String, List<Map<String, dynamic>>>{};

    for (final item in data) {
      final currency = item['currency']?.toString() ?? '';
      currencyGroups.putIfAbsent(currency, () => []).add(item);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(appText(context, "Monthly Income & Expense Trend", "ماہانہ آمدنی اور اخراجات کا رجحان"),
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        SizedBox(height: 10),

        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    _legend('Income', Theme.of(context).colorScheme.secondary),
                    SizedBox(width: 20),
                    _legend('Expense', Theme.of(context).colorScheme.error),
                  ],
                ),
                SizedBox(height: 20),

                if (data.isEmpty)
                  _emptyMessage('No monthly data available')
                else
                  ...currencyGroups.entries.map((group) {
                    final currency = group.key;
                    final currencyData = group.value;

                    final maximum = currencyData.fold<double>(
                      0,
                      (value, item) {
                        final income = _number(item['income']);
                        final expense = _number(item['expense']);
                        final current = income > expense
                            ? income
                            : expense;

                        return current > value ? current : value;
                      },
                    );

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(
                            bottom: 12,
                            top: 8,
                          ),
                          child: Text(
                            currency.isEmpty
                                ? 'Currency'
                                : currency,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                        ),

                        ...currencyData.map((item) {
                          final income = _number(item['income']);
                          final expense = _number(item['expense']);

                          return Padding(
                            padding: const EdgeInsets.only(
                              bottom: 18,
                            ),
                            child: Column(
                              crossAxisAlignment:
                                  CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item['month']?.toString() ?? '',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                SizedBox(height: 8),

                                _trendBar(
                                  label: 'Income',
                                  amount: income,
                                  maximum: maximum,
                                  color: Theme.of(context).colorScheme.secondary,
                                ),

                                SizedBox(height: 6),

                                _trendBar(
                                  label: 'Expense',
                                  amount: expense,
                                  maximum: maximum,
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    );
                  }),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _legend(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 11,
          height: 11,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        SizedBox(width: 6),
        Text(label),
      ],
    );
  }

  Widget _trendBar({
    required String label,
    required double amount,
    required double maximum,
    required Color color,
  }) {
    final progress = maximum <= 0
        ? 0.0
        : (amount / maximum).clamp(0.0, 1.0);

    return Row(
      children: [
        SizedBox(
          width: 65,
          child: Text(
            label,
            style: TextStyle(fontSize: 12),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 10,
              color: color,
              backgroundColor: color.withOpacity(0.12),
            ),
          ),
        ),
        SizedBox(width: 8),
        Text(
          NumberFormat.compact().format(amount),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildCategorySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(appText(context, "Expense by Category", "زمرے کے لحاظ سے اخراجات"),
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        SizedBox(height: 10),

        if (_categories.isEmpty)
          _emptyMessage('No category expenses found'),

        ..._categories.map((item) {
          final currency =
              item['currency']?.toString() ?? '';

          return Card(
            child: ListTile(
              leading: CircleAvatar(
                child: Icon(Icons.category),
              ),
              title: Text(
                item['category_name']?.toString() ??
                    'Uncategorized',
              ),
              subtitle: Text(
                '${item['transaction_count']} transactions',
              ),
              trailing: Text(
                _money(item['total'], currency),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildWalletSection() {
    final items = _selectedCurrency == null
        ? _wallets
        : _wallets
            .where(
              (item) =>
                  item['currency'] == _selectedCurrency,
            )
            .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(appText(context, "Wallet-wise Summary", "والٹ کے لحاظ سے خلاصہ"),
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        SizedBox(height: 10),

        if (items.isEmpty)
          _emptyMessage('No wallet activity found'),

        ...items.map((item) {
          final currency =
              item['currency']?.toString() ?? '';

          return Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  Text(
                    item['wallet_name']?.toString() ??
                        'Wallet',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 10),

                  _walletValue(
                    'Income',
                    item['income'],
                    currency,
                    Theme.of(context).colorScheme.secondary,
                  ),

                  _walletValue(
                    'Expense',
                    item['expense'],
                    currency,
                    Theme.of(context).colorScheme.error,
                  ),

                  _walletValue(
                    'Transfers',
                    item['transfers'],
                    currency,
                    Theme.of(context).colorScheme.tertiary,
                  ),

                  const Divider(),

                  _walletValue(
                    'Net',
                    item['net'],
                    currency,
                    Theme.of(context).colorScheme.primary,
                  ),

                  SizedBox(height: 4),

                  Text(
                    '${item['transaction_count']} transactions',
                    style: TextStyle(
                      color: Theme.of(context).hintColor,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _walletValue(
    String label,
    dynamic amount,
    String currency,
    Color color,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment:
            MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Text(
            _money(amount, currency),
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionHistory() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(appText(context, "Transaction History", "لین دین کی تاریخ"),
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        SizedBox(height: 10),

        if (_history.isEmpty)
          _emptyMessage('No transactions found'),

        ..._history.map((item) {
          final type = item['type']?.toString() ?? '';
          final normalized = type.toLowerCase();

          final isIncome = normalized == 'income';
          final isExpense = normalized == 'expense';

          final color = isIncome
              ? Theme.of(context).colorScheme.secondary
              : isExpense
                  ? Theme.of(context).colorScheme.error
                  : Theme.of(context).colorScheme.tertiary;

          final icon = isIncome
              ? Icons.arrow_downward
              : isExpense
                  ? Icons.arrow_upward
                  : Icons.swap_horiz;

          final currency =
              item['currency']?.toString() ?? '';

          final amount = _money(
            item['amount'],
            currency,
          );

          final dateText = item['date'] == null
              ? ''
              : item['date'].toString().split('T').first;

          final note = item['note']?.toString() ?? '';

          final category =
              item['category_name']?.toString() ?? '';

          final wallet =
              item['wallet_name']?.toString() ?? '';

          return Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: color.withOpacity(0.12),
                child: Icon(icon, color: color),
              ),
              title: Text(
                note.isNotEmpty ? note : type,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                [
                  wallet,
                  if (category.isNotEmpty) category,
                  dateText,
                ].where((value) => value.isNotEmpty).join(' • '),
                maxLines: 2,
              ),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    amount,
                    style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    type,
                    style: TextStyle(
                      color: color,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _emptyMessage(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).hintColor.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: Theme.of(context).hintColor,
        ),
      ),
    );
  }
}
