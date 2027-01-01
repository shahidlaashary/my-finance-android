import 'dart:convert';
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:my_finance/core/database/database_manager.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/finance/services/category_service.dart';
import 'package:my_finance/modules/finance/services/transactions_service.dart';
import 'package:my_finance/modules/finance/services/party_service.dart';
import 'package:my_finance/modules/finance/services/loans_service.dart';
import 'package:my_finance/modules/finance/services/assets_service.dart';
import 'package:my_finance/modules/finance/models/loans_model.dart';
import 'package:my_finance/modules/finance/models/repayment_model.dart';
import 'package:my_finance/modules/finance/models/assets_model.dart';
import 'package:sqflite/sqflite.dart';

class ImportFromOtherAppsScreen extends StatefulWidget {
  const ImportFromOtherAppsScreen({super.key});
  @override
  State<ImportFromOtherAppsScreen> createState() => _ImportFromOtherAppsScreenState();
}

class _ImportFromOtherAppsScreenState extends State<ImportFromOtherAppsScreen> {
  bool busy = false;
  String fileName = '';
  String detected = 'Not selected';
  int rowCount = 0;
  List<String> shownHeaders = [];
  List<List<String>> selectedRows = [];

  String norm(String s) => s.toLowerCase().trim().replaceAll(RegExp(r'[^a-z0-9]'), '');
  String decode(String s) => s.replaceAll('&amp;', '&').replaceAll('&lt;', '<').replaceAll('&gt;', '>').replaceAll('&quot;', '"').replaceAll('&apos;', "'");

  List<List<String>> csv(String source) {
    final result = <List<String>>[];
    var row = <String>[];
    final cell = StringBuffer();
    var quote = false;
    final firstLine = source.split(RegExp(r'[\r\n]')).first;
    var delimiter = ',';
    var delimiterCount = firstLine.split(',').length;
    for (final candidate in [';', '\t']) {
      final count = firstLine.split(candidate).length;
      if (count > delimiterCount) { delimiter = candidate; delimiterCount = count; }
    }
    for (var i = 0; i < source.length; i++) {
      final c = source[i];
      if (c == '"') {
        if (quote && i + 1 < source.length && source[i + 1] == '"') { cell.write('"'); i++; }
        else { quote = !quote; }
      } else if (c == delimiter && !quote) { row.add(cell.toString()); cell.clear(); }
      else if ((c == '\n' || c == '\r') && !quote) {
        if (c == '\r' && i + 1 < source.length && source[i + 1] == '\n') i++;
        row.add(cell.toString()); cell.clear();
        if (row.any((v) => v.trim().isNotEmpty)) result.add(row);
        row = <String>[];
      } else { cell.write(c); }
    }
    row.add(cell.toString());
    if (row.any((v) => v.trim().isNotEmpty)) result.add(row);
    return result;
  }

  List<List<String>> xlsx(List<int> bytes) {
    final a = ZipDecoder().decodeBytes(bytes);
    final sf = a.findFile('xl/worksheets/sheet1.xml');
    if (sf == null) throw Exception('Excel worksheet not found.');
    final shared = <String>[];
    final sh = a.findFile('xl/sharedStrings.xml');
    if (sh != null) {
      final x = utf8.decode(sh.content as List<int>);
      for (final m in RegExp(r'<si[^>]*>(.*?)</si>', dotAll: true).allMatches(x)) {
        shared.add(RegExp(r'<t[^>]*>(.*?)</t>', dotAll: true).allMatches(m.group(1)!).map((v) => decode(v.group(1)!)).join());
      }
    }
    final xml = utf8.decode(sf.content as List<int>);
    final out = <List<String>>[];
    for (final rm in RegExp(r'<row\b[^>]*>(.*?)</row>', dotAll: true).allMatches(xml)) {
      final cells = <int, String>{};
      for (final cm in RegExp(r'<c\b([^>]*)>(.*?)</c>', dotAll: true).allMatches(rm.group(1)!)) {
        final attrs = cm.group(1)!;
        final letters = RegExp(r'r="([A-Z]+)\d+"').firstMatch(attrs)?.group(1) ?? '';
        var col = 0;
        for (final n in letters.codeUnits) { col = col * 26 + n - 64; }
        final body = cm.group(2)!;
        final v = RegExp(r'<v>(.*?)</v>', dotAll: true).firstMatch(body)?.group(1) ?? '';
        final inline = RegExp(r'<t[^>]*>(.*?)</t>', dotAll: true).firstMatch(body)?.group(1);
        final index = int.tryParse(v);
        final sharedType = RegExp(r't="([^"]+)"').firstMatch(attrs)?.group(1) == 's';
        cells[col - 1] = sharedType && index != null && index < shared.length ? shared[index] : inline != null ? decode(inline) : decode(v);
      }
      if (cells.isNotEmpty) {
        final max = cells.keys.reduce((a, b) => a > b ? a : b);
        out.add(List.generate(max + 1, (i) => cells[i] ?? ''));
      }
    }
    return out;
  }

  String value(List<String> headers, List<String> row, List<String> aliases) {
    for (final alias in aliases) {
      final i = headers.indexOf(norm(alias));
      if (i >= 0 && i < row.length) return row[i].trim();
    }
    return '';
  }

  DateTime? parseDate(String s) {
    final raw = s.trim();
    final d = DateTime.tryParse(raw);
    if (d != null) return d;
    // Excel stores dates as the number of days since 1899-12-30.
    final serial = double.tryParse(raw);
    if (serial != null && serial >= 1 && serial < 100000) {
      return DateTime(1899, 12, 30).add(Duration(days: serial.floor()));
    }
    final m = RegExp(r'^(\d{1,2})[./-](\d{1,2})[./-](\d{2,4})').firstMatch(raw);
    if (m == null) return null;
    var y = int.parse(m.group(3)!);
    if (y < 100) y += y < 50 ? 2000 : 1900;
    final first = int.parse(m.group(1)!);
    final second = int.parse(m.group(2)!);
    // Ambiguous dates follow the common day/month/year export convention.
    var day = first;
    var month = second;
    if (second > 12 && first <= 12) {
      day = second;
      month = first;
    }
    try {
      final parsed = DateTime(y, month, day);
      if (parsed.year != y || parsed.month != month || parsed.day != day) return null;
      return parsed;
    } catch (_) { return null; }
  }

  String normalizeCurrency(String raw) {
    final value = raw.trim().toUpperCase().replaceAll('.', '');
    const aliases = {
      'RS': 'PKR', 'RS ': 'PKR', 'RUPEE': 'PKR', 'PAKISTANI RUPEE': 'PKR',
      '₨': 'PKR', '₹': 'INR', 'RUPEES': 'PKR',
      '\

  Future<int> getWallet(DatabaseExecutor db, String rawName, String currency) async {
    final name = rawName.trim().isEmpty ? 'Imported Wallet' : rawName.trim();
    final found = await db.query('wallets', columns: ['id', 'currency'], where: 'LOWER(name)=LOWER(?)', whereArgs: [name], limit: 1);
    if (found.isNotEmpty) {
      if (found.first['currency'].toString().toUpperCase() != currency.toUpperCase()) throw Exception('Wallet currency mismatch: ' + name);
      return (found.first['id'] as num).toInt();
    }
    return db.insert('wallets', {
      'name': name, 'type': 'Cash', 'currency': currency.toUpperCase(),
      'balance': 0, 'opening_balance': 0,
      'notes': 'Created automatically during import from another app.',
      'icon_code': Icons.account_balance_wallet_outlined.codePoint,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<List<List<String>>> readFile() async {
    final pick = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['csv', 'xlsx'], withData: true);
    if (pick == null || pick.files.single.bytes == null) return [];
    final f = pick.files.single;
    fileName = f.name;
    final rows = f.extension?.toLowerCase() == 'xlsx'
        ? xlsx(f.bytes!)
        : csv(utf8.decode(f.bytes!, allowMalformed: true).replaceFirst('\uFEFF', ''));
    if (rows.length < 2) throw Exception('No data rows found.');
    var headerIndex = -1;
    for (var i = 0; i < rows.length && i < 12; i++) {
      final candidate = rows[i].map(norm).toSet();
      final hasDate = ['date', 'transactiondate', 'entrydate', 'datetime', 'time'].any(candidate.contains);
      final hasValue = ['amount', 'value', 'transactionamount', 'income', 'expense', 'credit', 'debit', 'moneyin', 'moneyout'].any(candidate.contains);
      final hasName = ['name', 'wallet', 'account', 'party', 'partyname', 'category'].any(candidate.contains);
      final hasMasterFields = ['balance', 'openingbalance', 'phone', 'mobile', 'email', 'address', 'categorytype', 'currency'].any(candidate.contains);
      if ((hasDate && hasValue) || (hasName && hasMasterFields)) { headerIndex = i; break; }
    }
    if (headerIndex < 0) throw Exception('Could not identify a header row containing Date and an amount, Income or Expense column.');
    final normalizedRows = rows.sublist(headerIndex);
    final h = normalizedRows.first.map(norm).toSet();
    final fileLabel = f.name.toLowerCase();
    if (fileLabel.contains('money manager') || fileLabel.contains('moneymanager') || h.contains('wallet') || h.contains('account')) {
      detected = 'Money Manager / compatible finance export';
    } else if (h.contains('loan') || h.contains('party') || h.contains('repayment')) {
      detected = 'Finance app export (loans / parties / repayments)';
    } else if (h.contains('asset') || h.contains('purchase price')) {
      detected = 'Finance app export (assets)';
    } else {
      detected = 'Generic finance CSV / Excel';
    }
    rowCount = normalizedRows.length - 1;
    shownHeaders = normalizedRows.first;
    selectedRows = normalizedRows;
    return normalizedRows;
  }

  Future<void> chooseFile() async {
    setState(() => busy = true);
    try {
      final rows = await readFile();
      if (rows.isNotEmpty && mounted) setState(() {});
    } catch (e) { message('Unable to read file: ' + e.toString()); }
    finally { if (mounted) setState(() => busy = false); }
  }

  Future<void> importFile() async {
    setState(() => busy = true);
    var imported = 0, skipped = 0;
    final importedLoanIds = <int, int>{};
    try {
      final rows = selectedRows.isNotEmpty ? selectedRows : await readFile();
      if (rows.isEmpty) return;
      final headers = rows.first.map(norm).toList();
      final db = DatabaseManager.instance.database;

      Future<int> findOptionalWalletId(String name, String currency, {double minimumBalance = 0}) async {
        if (name.trim().isEmpty) return 0;
        final found = await db.query('wallets', columns: ['id', 'currency', 'balance'],
          where: 'LOWER(name)=LOWER(?)', whereArgs: [name.trim()], limit: 1);
        if (found.isEmpty) return 0;
        if ((found.first['currency']?.toString() ?? 'PKR').toUpperCase() != currency.toUpperCase()) {
          throw Exception('Wallet currency mismatch: $name');
        }
        final balance = (found.first['balance'] as num?)?.toDouble() ?? 0;
        if (minimumBalance > 0 && balance < minimumBalance) return 0;
        return (found.first['id'] as num).toInt();
      }

      Future<int> getPartyId(String name, String currency, List<String> row) async {
        final cleanName = name.trim();
        if (cleanName.isEmpty) throw Exception('Party name is missing');
        final found = await db.query('parties', columns: ['id', 'currency'],
          where: 'LOWER(TRIM(name))=LOWER(?)', whereArgs: [cleanName], limit: 1);
        if (found.isNotEmpty) {
          if ((found.first['currency']?.toString() ?? 'PKR').toUpperCase() != currency.toUpperCase()) {
            throw Exception('Party currency mismatch: $cleanName');
          }
          return (found.first['id'] as num).toInt();
        }
        return PartyService.addParty(
          name: cleanName,
          phone: value(headers, row, ['phone', 'mobile', 'contact']),
          currency: currency,
          notes: value(headers, row, ['notes', 'memo', 'description']),
          email: value(headers, row, ['email']),
          city: value(headers, row, ['city']),
          address: value(headers, row, ['address']),
        );
      }

      for (final row in rows.skip(1)) {
        try {
          final recordType = value(headers, row, ['_record_type', 'record type', 'record_type']).toLowerCase();
          final rawType = value(headers, row, ['type', 'transaction type', 'income/expense', 'income expense', 'transactiontype', 'record type']).toLowerCase();
          final currencyRaw = value(headers, row, ['currency', 'currency code', 'currency name', 'ccy']);
          var currency = currencyRaw.isEmpty ? 'PKR' : normalizeCurrency(currencyRaw);
          final name = value(headers, row, ['name', 'wallet', 'account', 'account name', 'party', 'party name']);

          // Master data is imported first and matched by natural name.
          if (recordType == 'wallets' || rawType == 'wallet' || rawType == 'account' ||
              (value(headers, row, ['name', 'wallet', 'account']).isNotEmpty &&
               headers.any((h) => ['balance', 'openingbalance'].contains(h)) &&
               headers.contains('currency'))) {
            final walletName = value(headers, row, ['name', 'wallet', 'account', 'account name']);
            if (walletName.isEmpty) { skipped++; continue; }
            final exists = await db.query('wallets', columns: ['id'], where: 'LOWER(name)=LOWER(?)', whereArgs: [walletName], limit: 1);
            if (exists.isNotEmpty) { skipped++; continue; }
            final opening = parseAmount(value(headers, row, ['opening_balance', 'opening balance', 'balance'])) ?? 0;
            await db.insert('wallets', {
              'name': walletName,
              'type': value(headers, row, ['wallet type', 'account type', 'type']).isEmpty ? 'Cash' : value(headers, row, ['wallet type', 'account type', 'type']),
              'currency': currency,
              'balance': opening,
              'opening_balance': opening,
              'notes': value(headers, row, ['notes', 'memo', 'description']),
              'icon_code': Icons.account_balance_wallet_outlined.codePoint,
              'created_at': DateTime.now().toIso8601String(),
            });
            imported++;
            continue;
          }
          if (recordType == 'parties' || rawType == 'party' || rawType == 'contact' ||
              (value(headers, row, ['name', 'party', 'party name']).isNotEmpty &&
               headers.any((h) => ['phone', 'mobile', 'email', 'address', 'city'].contains(h)))) {
            final partyName = value(headers, row, ['name', 'party', 'party name', 'contact']);
            if (partyName.isEmpty) { skipped++; continue; }
            final exists = await db.query('parties', columns: ['id'], where: 'LOWER(name)=LOWER(?)', whereArgs: [partyName], limit: 1);
            if (exists.isNotEmpty) { skipped++; continue; }
            await PartyService.addParty(
              name: partyName,
              phone: value(headers, row, ['phone', 'mobile']),
              currency: currency,
              notes: value(headers, row, ['notes', 'memo']),
              email: value(headers, row, ['email']),
              city: value(headers, row, ['city']),
              address: value(headers, row, ['address']),
              openingBalance: parseAmount(value(headers, row, ['opening balance', 'opening_balance'])) ?? 0,
            );
            imported++;
            continue;
          }
          if (recordType == 'categories' || rawType == 'category' ||
              (value(headers, row, ['name', 'category', 'category name']).isNotEmpty && (headers.contains('categorytype') || (headers.contains('type') && ['income', 'expense'].contains(rawType))))) {
            final category = value(headers, row, ['name', 'category', 'category name']);
            final categoryType = value(headers, row, ['category type', 'transaction type', 'type']).toLowerCase();
            final label = categoryType.contains('income') ? 'Income' : 'Expense';
            if (category.isEmpty) { skipped++; continue; }
            final items = await CategoryService.getCategoryMaps(label);
            if (!items.any((x) => x['name'].toString().toLowerCase() == category.toLowerCase())) {
              items.add({'name': category, 'icon': Icons.category_outlined.codePoint});
              await CategoryService.saveCategoryMaps(label, items);
              imported++;
            } else { skipped++; }
            continue;
          }

          final date = parseDate(value(headers, row, ['date', 'transaction date', 'entry date', 'time', 'datetime', 'lending date', 'repayment date', 'purchase date']));
          final amountText = value(headers, row, ['amount', 'value', 'transaction amount', 'sum', 'purchase price', 'total']);
          final incomeText = value(headers, row, ['income', 'credit amount', 'money in']);
          final expenseText = value(headers, row, ['expense', 'debit amount', 'money out']);
          final rawAmount = amountText.isNotEmpty ? amountText : (rawType.contains('income') ? incomeText : expenseText);
          final parsedAmount = parseAmount(rawAmount);
          final amount = parsedAmount?.abs();
          final note = value(headers, row, ['memo', 'notes', 'note', 'description', 'remark', 'comment', 'details']);
          var type = '';
          if (['income', 'credit', 'deposit', 'earning', 'received', 'money in', 'cash in'].contains(rawType)) type = 'Income';
          if (['expense', 'debit', 'withdrawal', 'spending', 'paid', 'money out', 'cash out'].contains(rawType)) type = 'Expense';
          if (['transfer', 'fund transfer', 'internal transfer', 'transfer out', 'transfer in'].contains(rawType)) type = 'Transfer';
          if (type.isEmpty) {
            final hasIncome = incomeText.isNotEmpty && (parseAmount(incomeText) ?? 0) != 0;
            final hasExpense = expenseText.isNotEmpty && (parseAmount(expenseText) ?? 0) != 0;
            if (hasIncome && !hasExpense) type = 'Income';
            if (hasExpense && !hasIncome) type = 'Expense';
          }
          if (type.isEmpty && parsedAmount != null && parsedAmount < 0) type = 'Expense';

          final loanRaw = rawType.replaceAll('_', ' ').trim();
          final isLoanGiven = recordType == 'loans' && value(headers, row, ['loan_type']).toLowerCase() == 'given' ||
              ['loan given', 'given', 'lend', 'lent', 'money lent'].contains(loanRaw);
          final isLoanTaken = recordType == 'loans' && value(headers, row, ['loan_type']).toLowerCase() == 'taken' ||
              ['loan taken', 'taken', 'borrow', 'borrowed', 'money borrowed'].contains(loanRaw);
          final repaymentDirection = value(headers, row, ['repayment type', 'direction', 'loan direction', 'loan_type']).toLowerCase();
          final isRepaymentMade = repaymentDirection == 'taken' || repaymentDirection == 'made' ||
              ['loan repayment made', 'repayment made', 'make repayment', 'paid repayment', 'loan paid'].contains(loanRaw);
          final isRepaymentReceived = (recordType == 'loan_repayments' && !isRepaymentMade && repaymentDirection != 'taken') ||
              ['loan repayment received', 'repayment received', 'receive repayment', 'received repayment', 'loan received'].contains(loanRaw);
          final isIncrease = recordType == 'loan_adjustments' ||
              ['loan increase', 'increase', 'interest', 'loan interest'].contains(loanRaw);
          final isAsset = recordType == 'assets' || loanRaw == 'asset' || loanRaw == 'fixed asset';

          if (isLoanGiven || isLoanTaken) {
            if (date == null || amount == null || amount <= 0) { skipped++; continue; }
            final loanType = isLoanTaken ? 'taken' : 'given';
            final partyName = value(headers, row, ['party', 'party name', 'contact', 'person']);
            final existingParty = await db.query('parties', columns: ['currency'], where: 'LOWER(name)=LOWER(?)', whereArgs: [partyName], limit: 1);
            final partyCurrency = currencyRaw.isEmpty && existingParty.isNotEmpty
                ? (existingParty.first['currency']?.toString() ?? 'PKR').toUpperCase()
                : currency;
            final partyId = await getPartyId(partyName, partyCurrency, row);
            final walletName = value(headers, row, ['wallet', 'account', 'wallet name']);
            final walletId = await findOptionalWalletId(walletName, partyCurrency, minimumBalance: loanType == 'given' ? amount : 0);
            final newId = await LoansService.addLoan(LoansModel(
              partyId: partyId,
              loanType: loanType,
              amount: amount,
              remainingAmount: parseAmount(value(headers, row, ['remaining amount', 'remaining_amount', 'outstanding']))?.clamp(0, amount).toDouble() ?? amount,
              walletId: walletId,
              currency: partyCurrency,
              lendingDate: date.toIso8601String().split('T').first,
              dueDate: parseDate(value(headers, row, ['due date', 'due_date']))?.toIso8601String().split('T').first,
              description: value(headers, row, ['description', 'title']),
              notes: note,
              createdAt: DateTime.now().toIso8601String(),
            ));
            final oldId = int.tryParse(value(headers, row, ['id', 'loan id', 'loan_id']));
            if (oldId != null) importedLoanIds[oldId] = newId;
            imported++;
            continue;
          }

          if (isRepaymentReceived || isRepaymentMade) {
            if (date == null || amount == null || amount <= 0) { skipped++; continue; }
            final partyName = value(headers, row, ['party', 'party name', 'contact']);
            final partyRows = await db.query('parties', columns: ['id'], where: 'LOWER(name)=LOWER(?)', whereArgs: [partyName], limit: 1);
            if (partyRows.isEmpty) throw Exception('Create or import the party before its repayments.');
            final oldLoanId = int.tryParse(value(headers, row, ['loan_id', 'loan id']));
            final mappedId = oldLoanId == null ? null : importedLoanIds[oldLoanId];
            final expectedType = isRepaymentReceived ? 'given' : 'taken';
            final loans = mappedId != null
                ? await db.query('loans', where: 'id=?', whereArgs: [mappedId], limit: 1)
                : await db.query('loans', where: "party_id=? AND loan_type=? AND COALESCE(source_type, '')=''", whereArgs: [partyRows.first['id'], expectedType], orderBy: 'id DESC');
            final eligible = loans.where((loan) => ((loan['remaining_amount'] as num?)?.toDouble() ?? 0) >= amount).toList();
            if (eligible.isEmpty) throw Exception('No open matching loan found for repayment.');
            final walletName = value(headers, row, ['wallet', 'account', 'wallet name']);
            if (walletName.isEmpty) throw Exception('Repayment wallet is required.');
            final walletId = await getWallet(db, walletName, currency);
            final walletRows = await db.query('wallets', columns: ['currency'], where: 'id=?', whereArgs: [walletId], limit: 1);
            final walletCurrency = walletRows.first['currency']?.toString().toUpperCase() ?? currency;
            final walletAmount = parseAmount(value(headers, row, ['wallet amount', 'wallet_amount'])) ?? amount;
            await LoansService.addRepayment(RepaymentModel(
              loanId: (eligible.first['id'] as num).toInt(),
              amount: amount,
              walletId: walletId,
              repaymentDate: date.toIso8601String().split('T').first,
              notes: note,
              createdAt: DateTime.now().toIso8601String(),
              walletCurrency: walletCurrency,
              walletAmount: walletAmount,
              exchangeRate: parseAmount(value(headers, row, ['exchange rate', 'exchange_rate'])) ?? 1,
              isManualRate: value(headers, row, ['is manual rate', 'is_manual_rate']) == '1',
              rateSource: value(headers, row, ['rate source', 'rate_source']).isEmpty ? 'Imported' : value(headers, row, ['rate source', 'rate_source']),
              baseCurrencyAtTime: value(headers, row, ['base currency at time', 'base_currency_at_time']).isEmpty ? 'PKR' : value(headers, row, ['base currency at time', 'base_currency_at_time']),
              baseExchangeRate: parseAmount(value(headers, row, ['base exchange rate', 'base_exchange_rate'])),
              baseConvertedAmount: parseAmount(value(headers, row, ['base converted amount', 'base_converted_amount'])),
              baseRateSource: value(headers, row, ['base rate source', 'base_rate_source']).isEmpty ? 'Imported' : value(headers, row, ['base rate source', 'base_rate_source']),
            ));
            imported++;
            continue;
          }

          if (isIncrease) {
            if (date == null || amount == null || amount <= 0) { skipped++; continue; }
            final partyName = value(headers, row, ['party', 'party name', 'contact']);
            final partyRows = await db.query('parties', columns: ['id'], where: 'LOWER(name)=LOWER(?)', whereArgs: [partyName], limit: 1);
            if (partyRows.isEmpty) throw Exception('Party is required for a loan adjustment.');
            final oldLoanId = int.tryParse(value(headers, row, ['loan_id', 'loan id']));
            final mappedId = oldLoanId == null ? null : importedLoanIds[oldLoanId];
            final loanType = value(headers, row, ['loan type', 'loan_type']).toLowerCase().contains('taken') ? 'taken' : 'given';
            final loans = mappedId != null
                ? await db.query('loans', where: 'id=?', whereArgs: [mappedId], limit: 1)
                : await db.query('loans', where: "party_id=? AND loan_type=? AND COALESCE(source_type, '')=''", whereArgs: [partyRows.first['id'], loanType], orderBy: 'id DESC', limit: 1);
            if (loans.isEmpty) throw Exception('Related loan not found.');
            final action = loanRaw.contains('interest') || value(headers, row, ['action type', 'action_type']).toLowerCase() == 'interest' ? 'interest' : 'increase';
            final walletName = value(headers, row, ['wallet', 'account', 'wallet name']);
            final walletId = action == 'interest' ? 0 : await findOptionalWalletId(walletName, currency, minimumBalance: amount);
            await LoansService.addLoanAdjustment(
              loanId: (loans.first['id'] as num).toInt(),
              actionType: action,
              amount: amount,
              walletId: walletId,
              actionDate: date.toIso8601String().split('T').first,
              notes: note,
            );
            imported++;
            continue;
          }

          if (isAsset) {
            if (date == null || amount == null || amount <= 0) { skipped++; continue; }
            final paymentType = value(headers, row, ['payment type', 'payment_type']).toLowerCase() == 'loan' ? 'Loan' : 'Wallet';
            final assetCurrency = currency;
            int assetWalletId = 0;
            int? assetPartyId;
            if (paymentType == 'Loan') {
              assetPartyId = await getPartyId(value(headers, row, ['party', 'party name', 'seller']), assetCurrency, row);
            } else {
              final walletName = value(headers, row, ['wallet', 'account', 'wallet name']);
              if (walletName.isEmpty) throw Exception('Asset wallet is required.');
              assetWalletId = await getWallet(db, walletName, assetCurrency);
            }
            final assetName = value(headers, row, ['name', 'asset', 'asset name', 'item']);
            final assetService = AssetsService();
            final assetId = await assetService.addAssetWithAttachments(AssetsModel(
              name: assetName,
              AssetType: value(headers, row, ['asset type', 'asset_type', 'category']).isEmpty ? 'Other' : value(headers, row, ['asset type', 'asset_type', 'category']),
              purchasePrice: amount,
              currentValue: parseAmount(value(headers, row, ['current value', 'current_value', 'valuation'])) ?? amount,
              purchaseDate: date,
              walletId: assetWalletId,
              paymentType: paymentType,
              partyId: assetPartyId,
              currency: assetCurrency,
              description: value(headers, row, ['description']),
              notes: note,
              includeInConsolidatedBalance: ['1', 'true', 'yes'].contains(value(headers, row, ['include in consolidated balance', 'include_in_consolidated_balance']).toLowerCase()),
              createdAt: DateTime.now(),
            ), const []);
            final sold = ['1', 'true', 'yes'].contains(value(headers, row, ['is sold', 'is_sold']).toLowerCase());
            if (sold) {
              final salePrice = parseAmount(value(headers, row, ['sale price', 'sale_price']));
              final saleDate = parseDate(value(headers, row, ['sale date', 'sale_date']));
              if (salePrice == null || saleDate == null) throw Exception('Sold asset requires sale price and date.');
              final saleLoan = value(headers, row, ['sale payment type', 'sale_payment_type']).toLowerCase() == 'loan';
              int saleWalletId = 0;
              int? buyerPartyId;
              if (saleLoan) {
                buyerPartyId = await getPartyId(value(headers, row, ['sale party', 'sale_party', 'buyer']), assetCurrency, row);
              } else {
                final saleWalletName = value(headers, row, ['sale wallet', 'sale_wallet']);
                if (saleWalletName.isEmpty) throw Exception('Sale wallet is required.');
                saleWalletId = await getWallet(db, saleWalletName, assetCurrency);
              }
              await assetService.sellAsset(
                assetId: assetId,
                salePrice: salePrice,
                saleDate: saleDate,
                saleWalletId: saleWalletId,
                paymentType: saleLoan ? 'Loan' : 'Wallet',
                partyId: buyerPartyId,
                walletAmount: parseAmount(value(headers, row, ['sale wallet amount', 'sale_wallet_amount'])),
                walletCurrency: value(headers, row, ['sale wallet currency', 'sale_wallet_currency']).isEmpty ? assetCurrency : value(headers, row, ['sale wallet currency', 'sale_wallet_currency']),
                exchangeRate: parseAmount(value(headers, row, ['sale exchange rate', 'sale_exchange_rate'])) ?? 1,
                isManualRate: value(headers, row, ['sale is manual rate', 'sale_is_manual_rate']) == '1',
              );
            }
            imported++;
            continue;
          }

          if (recordType.contains('report')) { skipped++; continue; }
          if (type.isEmpty || date == null || amount == null || amount <= 0) { skipped++; continue; }
          final walletName = value(headers, row, ['wallet', 'account', 'account name', 'wallet name', 'account title', 'payment account']);
          if (currencyRaw.isEmpty && walletName.isNotEmpty) {
            final existingWallet = await db.query('wallets', columns: ['currency'], where: 'LOWER(name)=LOWER(?)', whereArgs: [walletName], limit: 1);
            if (existingWallet.isNotEmpty) currency = (existingWallet.first['currency']?.toString() ?? 'PKR').toUpperCase();
          }
          final walletId = await getWallet(db, walletName, currency);
          int? destinationId;
          if (type == 'Transfer') {
            final destName = value(headers, row, ['destination wallet', 'to wallet', 'to account', 'transfer to']);
            if (destName.isEmpty) { skipped++; continue; }
            destinationId = await getWallet(db, destName, currency);
          }
          final category = value(headers, row, ['category', 'subcategory', 'category name', 'expense category', 'income category']);
          final duplicate = await db.query('transactions',
            columns: ['id'],
            where: "type = ? AND amount = ? AND wallet_id = ? AND date LIKE ? AND COALESCE(note, '') = ?",
            whereArgs: [type, amount, walletId, date.toIso8601String().split('T').first + '%', note], limit: 1);
          if (duplicate.isNotEmpty) { skipped++; continue; }
          if (category.isNotEmpty && type != 'Transfer') {
            final list = await CategoryService.getCategoryMaps(type);
            if (!list.any((x) => x['name'].toString().toLowerCase() == category.toLowerCase())) {
              list.add({'name': category, 'icon': Icons.category_outlined.codePoint});
              await CategoryService.saveCategoryMaps(type, list);
            }
          }
          await db.transaction((txn) async {
            await TransactionsService.createModuleLedgerEntry(txn,
              type: type, amount: amount, walletId: walletId,
              toWalletId: destinationId, category: category, note: note,
              date: date.toIso8601String());
          });
          imported++;
        } catch (_) { skipped++; }
      }
      message('Imported $imported record(s); $skipped skipped. Transactions, wallets, parties, categories, loans, repayments and assets were mapped to their My Finance sections where the source file contained the required details.');
    } catch (e) { message('Import failed: ' + e.toString()); }
    finally { if (mounted) setState(() => busy = false); }
  }

  void message(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Import from Other Apps')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 16, AppPagePadding.defaultHorizontal, 24),
        children: [
          Card(child: Padding(padding: const EdgeInsets.all(16), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.auto_awesome_rounded, color: colors.primary, size: 26),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Automatic file recognition', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 5),
              Text('Choose a CSV or Excel export. My Finance detects common column names, dates, transaction types, currencies, wallets and categories, then organizes supported records.', style: Theme.of(context).textTheme.bodySmall),
            ])),
          ]))),
          const SizedBox(height: 14),
          Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(fileName.isEmpty ? 'No file selected' : fileName, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 7),
            Text('Detected format: ' + detected),
            if (rowCount > 0) ...[
              const SizedBox(height: 6),
              Text('Rows found: ' + rowCount.toString()),
              const SizedBox(height: 6),
              Text('Columns: ' + shownHeaders.join(', '), style: Theme.of(context).textTheme.bodySmall),
            ],
            const SizedBox(height: 12),
            SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: busy ? null : chooseFile, icon: const Icon(Icons.attach_file), label: const Text('Choose CSV / Excel File'))),
          ]))),
          const SizedBox(height: 12),
          SizedBox(height: 48, child: FilledButton.icon(onPressed: busy ? null : importFile, icon: const Icon(Icons.move_to_inbox_outlined), label: const Text('Import and Organize Records'))),
          const SizedBox(height: 10),
          Text('Supported: Income, Expense, Transfer, Wallets, Parties, Categories, Loans Given/Taken, Repayments, Loan Increase/Interest and Assets. Source columns are detected automatically; linked records require matching party, wallet and loan details. Unsupported or incomplete rows are skipped.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
        ],
      ),
    );
  }
}
: 'USD', 'US\

  Future<int> getWallet(DatabaseExecutor db, String rawName, String currency) async {
    final name = rawName.trim().isEmpty ? 'Imported Wallet' : rawName.trim();
    final found = await db.query('wallets', columns: ['id', 'currency'], where: 'LOWER(name)=LOWER(?)', whereArgs: [name], limit: 1);
    if (found.isNotEmpty) {
      if (found.first['currency'].toString().toUpperCase() != currency.toUpperCase()) throw Exception('Wallet currency mismatch: ' + name);
      return (found.first['id'] as num).toInt();
    }
    return db.insert('wallets', {
      'name': name, 'type': 'Cash', 'currency': currency.toUpperCase(),
      'balance': 0, 'opening_balance': 0,
      'notes': 'Created automatically during import from another app.',
      'icon_code': Icons.account_balance_wallet_outlined.codePoint,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<List<List<String>>> readFile() async {
    final pick = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['csv', 'xlsx'], withData: true);
    if (pick == null || pick.files.single.bytes == null) return [];
    final f = pick.files.single;
    fileName = f.name;
    final rows = f.extension?.toLowerCase() == 'xlsx'
        ? xlsx(f.bytes!)
        : csv(utf8.decode(f.bytes!, allowMalformed: true).replaceFirst('\uFEFF', ''));
    if (rows.length < 2) throw Exception('No data rows found.');
    var headerIndex = -1;
    for (var i = 0; i < rows.length && i < 12; i++) {
      final candidate = rows[i].map(norm).toSet();
      final hasDate = ['date', 'transactiondate', 'entrydate', 'datetime', 'time'].any(candidate.contains);
      final hasValue = ['amount', 'value', 'transactionamount', 'income', 'expense', 'credit', 'debit', 'moneyin', 'moneyout'].any(candidate.contains);
      final hasName = ['name', 'wallet', 'account', 'party', 'partyname', 'category'].any(candidate.contains);
      final hasMasterFields = ['balance', 'openingbalance', 'phone', 'mobile', 'email', 'address', 'categorytype'].any(candidate.contains);
      if ((hasDate && hasValue) || (hasName && hasMasterFields)) { headerIndex = i; break; }
    }
    if (headerIndex < 0) throw Exception('Could not identify a header row containing Date and an amount, Income or Expense column.');
    final normalizedRows = rows.sublist(headerIndex);
    final h = normalizedRows.first.map(norm).toSet();
    final fileLabel = f.name.toLowerCase();
    if (fileLabel.contains('money manager') || fileLabel.contains('moneymanager') || h.contains('wallet') || h.contains('account')) {
      detected = 'Money Manager / compatible finance export';
    } else if (h.contains('loan') || h.contains('party') || h.contains('repayment')) {
      detected = 'Finance app export (loans / parties / repayments)';
    } else if (h.contains('asset') || h.contains('purchase price')) {
      detected = 'Finance app export (assets)';
    } else {
      detected = 'Generic finance CSV / Excel';
    }
    rowCount = normalizedRows.length - 1;
    shownHeaders = normalizedRows.first;
    selectedRows = normalizedRows;
    return normalizedRows;
  }

  Future<void> chooseFile() async {
    setState(() => busy = true);
    try {
      final rows = await readFile();
      if (rows.isNotEmpty && mounted) setState(() {});
    } catch (e) { message('Unable to read file: ' + e.toString()); }
    finally { if (mounted) setState(() => busy = false); }
  }

  Future<void> importFile() async {
    setState(() => busy = true);
    var imported = 0, skipped = 0;
    final importedLoanIds = <int, int>{};
    try {
      final rows = selectedRows.isNotEmpty ? selectedRows : await readFile();
      if (rows.isEmpty) return;
      final headers = rows.first.map(norm).toList();
      final db = DatabaseManager.instance.database;

      Future<int> findOptionalWalletId(String name, String currency, {double minimumBalance = 0}) async {
        if (name.trim().isEmpty) return 0;
        final found = await db.query('wallets', columns: ['id', 'currency', 'balance'],
          where: 'LOWER(name)=LOWER(?)', whereArgs: [name.trim()], limit: 1);
        if (found.isEmpty) return 0;
        if ((found.first['currency']?.toString() ?? 'PKR').toUpperCase() != currency.toUpperCase()) {
          throw Exception('Wallet currency mismatch: $name');
        }
        final balance = (found.first['balance'] as num?)?.toDouble() ?? 0;
        if (minimumBalance > 0 && balance < minimumBalance) return 0;
        return (found.first['id'] as num).toInt();
      }

      Future<int> getPartyId(String name, String currency, List<String> row) async {
        final cleanName = name.trim();
        if (cleanName.isEmpty) throw Exception('Party name is missing');
        final found = await db.query('parties', columns: ['id', 'currency'],
          where: 'LOWER(TRIM(name))=LOWER(?)', whereArgs: [cleanName], limit: 1);
        if (found.isNotEmpty) {
          if ((found.first['currency']?.toString() ?? 'PKR').toUpperCase() != currency.toUpperCase()) {
            throw Exception('Party currency mismatch: $cleanName');
          }
          return (found.first['id'] as num).toInt();
        }
        return PartyService.addParty(
          name: cleanName,
          phone: value(headers, row, ['phone', 'mobile', 'contact']),
          currency: currency,
          notes: value(headers, row, ['notes', 'memo', 'description']),
          email: value(headers, row, ['email']),
          city: value(headers, row, ['city']),
          address: value(headers, row, ['address']),
        );
      }

      for (final row in rows.skip(1)) {
        try {
          final recordType = value(headers, row, ['_record_type', 'record type', 'record_type']).toLowerCase();
          final rawType = value(headers, row, ['type', 'transaction type', 'income/expense', 'income expense', 'transactiontype', 'record type']).toLowerCase();
          final currencyRaw = value(headers, row, ['currency', 'currency code', 'currency name', 'ccy']);
          var currency = currencyRaw.isEmpty ? 'PKR' : currencyRaw.toUpperCase();
          final name = value(headers, row, ['name', 'wallet', 'account', 'account name', 'party', 'party name']);

          // Master data is imported first and matched by natural name.
          if (recordType == 'wallets' || rawType == 'wallet' || rawType == 'account' ||
              (value(headers, row, ['name', 'wallet', 'account']).isNotEmpty &&
               headers.any((h) => ['balance', 'openingbalance'].contains(h)) &&
               headers.contains('currency'))) {
            final walletName = value(headers, row, ['name', 'wallet', 'account', 'account name']);
            if (walletName.isEmpty) { skipped++; continue; }
            final exists = await db.query('wallets', columns: ['id'], where: 'LOWER(name)=LOWER(?)', whereArgs: [walletName], limit: 1);
            if (exists.isNotEmpty) { skipped++; continue; }
            final opening = parseAmount(value(headers, row, ['opening_balance', 'opening balance', 'balance'])) ?? 0;
            await db.insert('wallets', {
              'name': walletName,
              'type': value(headers, row, ['wallet type', 'account type', 'type']).isEmpty ? 'Cash' : value(headers, row, ['wallet type', 'account type', 'type']),
              'currency': currency,
              'balance': opening,
              'opening_balance': opening,
              'notes': value(headers, row, ['notes', 'memo', 'description']),
              'icon_code': Icons.account_balance_wallet_outlined.codePoint,
              'created_at': DateTime.now().toIso8601String(),
            });
            imported++;
            continue;
          }
          if (recordType == 'parties' || rawType == 'party' || rawType == 'contact' ||
              (value(headers, row, ['name', 'party', 'party name']).isNotEmpty &&
               headers.any((h) => ['phone', 'mobile', 'email', 'address', 'city'].contains(h)))) {
            final partyName = value(headers, row, ['name', 'party', 'party name', 'contact']);
            if (partyName.isEmpty) { skipped++; continue; }
            final exists = await db.query('parties', columns: ['id'], where: 'LOWER(name)=LOWER(?)', whereArgs: [partyName], limit: 1);
            if (exists.isNotEmpty) { skipped++; continue; }
            await PartyService.addParty(
              name: partyName,
              phone: value(headers, row, ['phone', 'mobile']),
              currency: currency,
              notes: value(headers, row, ['notes', 'memo']),
              email: value(headers, row, ['email']),
              city: value(headers, row, ['city']),
              address: value(headers, row, ['address']),
              openingBalance: parseAmount(value(headers, row, ['opening balance', 'opening_balance'])) ?? 0,
            );
            imported++;
            continue;
          }
          if (recordType == 'categories' || rawType == 'category' ||
              (value(headers, row, ['name', 'category', 'category name']).isNotEmpty && headers.contains('categorytype'))) {
            final category = value(headers, row, ['name', 'category', 'category name']);
            final categoryType = value(headers, row, ['category type', 'transaction type', 'type']).toLowerCase();
            final label = categoryType.contains('income') ? 'Income' : 'Expense';
            if (category.isEmpty) { skipped++; continue; }
            final items = await CategoryService.getCategoryMaps(label);
            if (!items.any((x) => x['name'].toString().toLowerCase() == category.toLowerCase())) {
              items.add({'name': category, 'icon': Icons.category_outlined.codePoint});
              await CategoryService.saveCategoryMaps(label, items);
              imported++;
            } else { skipped++; }
            continue;
          }

          final date = parseDate(value(headers, row, ['date', 'transaction date', 'entry date', 'time', 'datetime', 'lending date', 'repayment date', 'purchase date']));
          final amountText = value(headers, row, ['amount', 'value', 'transaction amount', 'sum', 'purchase price', 'total']);
          final incomeText = value(headers, row, ['income', 'credit amount', 'money in']);
          final expenseText = value(headers, row, ['expense', 'debit amount', 'money out']);
          final rawAmount = amountText.isNotEmpty ? amountText : (rawType.contains('income') ? incomeText : expenseText);
          final parsedAmount = parseAmount(rawAmount);
          final amount = parsedAmount?.abs();
          final note = value(headers, row, ['memo', 'notes', 'note', 'description', 'remark', 'comment', 'details']);
          var type = '';
          if (['income', 'credit', 'deposit', 'earning', 'received', 'money in', 'cash in'].contains(rawType)) type = 'Income';
          if (['expense', 'debit', 'withdrawal', 'spending', 'paid', 'money out', 'cash out'].contains(rawType)) type = 'Expense';
          if (['transfer', 'fund transfer', 'internal transfer'].contains(rawType)) type = 'Transfer';
          if (type.isEmpty) {
            final hasIncome = incomeText.isNotEmpty && (parseAmount(incomeText) ?? 0) != 0;
            final hasExpense = expenseText.isNotEmpty && (parseAmount(expenseText) ?? 0) != 0;
            if (hasIncome && !hasExpense) type = 'Income';
            if (hasExpense && !hasIncome) type = 'Expense';
          }
          if (type.isEmpty && parsedAmount != null && parsedAmount < 0) type = 'Expense';

          final loanRaw = rawType.replaceAll('_', ' ').trim();
          final isLoanGiven = recordType == 'loans' && value(headers, row, ['loan_type']).toLowerCase() == 'given' ||
              ['loan given', 'given', 'lend', 'lent', 'money lent'].contains(loanRaw);
          final isLoanTaken = recordType == 'loans' && value(headers, row, ['loan_type']).toLowerCase() == 'taken' ||
              ['loan taken', 'taken', 'borrow', 'borrowed', 'money borrowed'].contains(loanRaw);
          final repaymentDirection = value(headers, row, ['repayment type', 'direction', 'loan direction', 'loan_type']).toLowerCase();
          final isRepaymentMade = repaymentDirection == 'taken' || repaymentDirection == 'made' ||
              ['loan repayment made', 'repayment made', 'make repayment', 'paid repayment', 'loan paid'].contains(loanRaw);
          final isRepaymentReceived = (recordType == 'loan_repayments' && !isRepaymentMade && repaymentDirection != 'taken') ||
              ['loan repayment received', 'repayment received', 'receive repayment', 'received repayment', 'loan received'].contains(loanRaw);
          final isIncrease = recordType == 'loan_adjustments' ||
              ['loan increase', 'increase', 'interest', 'loan interest'].contains(loanRaw);
          final isAsset = recordType == 'assets' || loanRaw == 'asset' || loanRaw == 'fixed asset';

          if (isLoanGiven || isLoanTaken) {
            if (date == null || amount == null || amount <= 0) { skipped++; continue; }
            final loanType = isLoanTaken ? 'taken' : 'given';
            final partyName = value(headers, row, ['party', 'party name', 'contact', 'person']);
            final existingParty = await db.query('parties', columns: ['currency'], where: 'LOWER(name)=LOWER(?)', whereArgs: [partyName], limit: 1);
            final partyCurrency = currencyRaw.isEmpty && existingParty.isNotEmpty
                ? (existingParty.first['currency']?.toString() ?? 'PKR').toUpperCase()
                : currency;
            final partyId = await getPartyId(partyName, partyCurrency, row);
            final walletName = value(headers, row, ['wallet', 'account', 'wallet name']);
            final walletId = await findOptionalWalletId(walletName, partyCurrency, minimumBalance: loanType == 'given' ? amount : 0);
            final newId = await LoansService.addLoan(LoansModel(
              partyId: partyId,
              loanType: loanType,
              amount: amount,
              remainingAmount: parseAmount(value(headers, row, ['remaining amount', 'remaining_amount', 'outstanding']))?.clamp(0, amount).toDouble() ?? amount,
              walletId: walletId,
              currency: partyCurrency,
              lendingDate: date.toIso8601String().split('T').first,
              dueDate: parseDate(value(headers, row, ['due date', 'due_date']))?.toIso8601String().split('T').first,
              description: value(headers, row, ['description', 'title']),
              notes: note,
              createdAt: DateTime.now().toIso8601String(),
            ));
            final oldId = int.tryParse(value(headers, row, ['id', 'loan id', 'loan_id']));
            if (oldId != null) importedLoanIds[oldId] = newId;
            imported++;
            continue;
          }

          if (isRepaymentReceived || isRepaymentMade) {
            if (date == null || amount == null || amount <= 0) { skipped++; continue; }
            final partyName = value(headers, row, ['party', 'party name', 'contact']);
            final partyRows = await db.query('parties', columns: ['id'], where: 'LOWER(name)=LOWER(?)', whereArgs: [partyName], limit: 1);
            if (partyRows.isEmpty) throw Exception('Create or import the party before its repayments.');
            final oldLoanId = int.tryParse(value(headers, row, ['loan_id', 'loan id']));
            final mappedId = oldLoanId == null ? null : importedLoanIds[oldLoanId];
            final expectedType = isRepaymentReceived ? 'given' : 'taken';
            final loans = mappedId != null
                ? await db.query('loans', where: 'id=?', whereArgs: [mappedId], limit: 1)
                : await db.query('loans', where: "party_id=? AND loan_type=? AND COALESCE(source_type, '')=''", whereArgs: [partyRows.first['id'], expectedType], orderBy: 'id DESC');
            final eligible = loans.where((loan) => ((loan['remaining_amount'] as num?)?.toDouble() ?? 0) >= amount).toList();
            if (eligible.isEmpty) throw Exception('No open matching loan found for repayment.');
            final walletName = value(headers, row, ['wallet', 'account', 'wallet name']);
            if (walletName.isEmpty) throw Exception('Repayment wallet is required.');
            final walletId = await getWallet(db, walletName, currency);
            final walletRows = await db.query('wallets', columns: ['currency'], where: 'id=?', whereArgs: [walletId], limit: 1);
            final walletCurrency = walletRows.first['currency']?.toString().toUpperCase() ?? currency;
            final walletAmount = parseAmount(value(headers, row, ['wallet amount', 'wallet_amount'])) ?? amount;
            await LoansService.addRepayment(RepaymentModel(
              loanId: (eligible.first['id'] as num).toInt(),
              amount: amount,
              walletId: walletId,
              repaymentDate: date.toIso8601String().split('T').first,
              notes: note,
              createdAt: DateTime.now().toIso8601String(),
              walletCurrency: walletCurrency,
              walletAmount: walletAmount,
              exchangeRate: parseAmount(value(headers, row, ['exchange rate', 'exchange_rate'])) ?? 1,
              isManualRate: value(headers, row, ['is manual rate', 'is_manual_rate']) == '1',
              rateSource: value(headers, row, ['rate source', 'rate_source']).isEmpty ? 'Imported' : value(headers, row, ['rate source', 'rate_source']),
              baseCurrencyAtTime: value(headers, row, ['base currency at time', 'base_currency_at_time']).isEmpty ? 'PKR' : value(headers, row, ['base currency at time', 'base_currency_at_time']),
              baseExchangeRate: parseAmount(value(headers, row, ['base exchange rate', 'base_exchange_rate'])),
              baseConvertedAmount: parseAmount(value(headers, row, ['base converted amount', 'base_converted_amount'])),
              baseRateSource: value(headers, row, ['base rate source', 'base_rate_source']).isEmpty ? 'Imported' : value(headers, row, ['base rate source', 'base_rate_source']),
            ));
            imported++;
            continue;
          }

          if (isIncrease) {
            if (date == null || amount == null || amount <= 0) { skipped++; continue; }
            final partyName = value(headers, row, ['party', 'party name', 'contact']);
            final partyRows = await db.query('parties', columns: ['id'], where: 'LOWER(name)=LOWER(?)', whereArgs: [partyName], limit: 1);
            if (partyRows.isEmpty) throw Exception('Party is required for a loan adjustment.');
            final oldLoanId = int.tryParse(value(headers, row, ['loan_id', 'loan id']));
            final mappedId = oldLoanId == null ? null : importedLoanIds[oldLoanId];
            final loanType = value(headers, row, ['loan type', 'loan_type']).toLowerCase().contains('taken') ? 'taken' : 'given';
            final loans = mappedId != null
                ? await db.query('loans', where: 'id=?', whereArgs: [mappedId], limit: 1)
                : await db.query('loans', where: "party_id=? AND loan_type=? AND COALESCE(source_type, '')=''", whereArgs: [partyRows.first['id'], loanType], orderBy: 'id DESC', limit: 1);
            if (loans.isEmpty) throw Exception('Related loan not found.');
            final action = loanRaw.contains('interest') || value(headers, row, ['action type', 'action_type']).toLowerCase() == 'interest' ? 'interest' : 'increase';
            final walletName = value(headers, row, ['wallet', 'account', 'wallet name']);
            final walletId = action == 'interest' ? 0 : await findOptionalWalletId(walletName, currency, minimumBalance: amount);
            await LoansService.addLoanAdjustment(
              loanId: (loans.first['id'] as num).toInt(),
              actionType: action,
              amount: amount,
              walletId: walletId,
              actionDate: date.toIso8601String().split('T').first,
              notes: note,
            );
            imported++;
            continue;
          }

          if (isAsset) {
            if (date == null || amount == null || amount <= 0) { skipped++; continue; }
            final paymentType = value(headers, row, ['payment type', 'payment_type']).toLowerCase() == 'loan' ? 'Loan' : 'Wallet';
            final assetCurrency = currency;
            int assetWalletId = 0;
            int? assetPartyId;
            if (paymentType == 'Loan') {
              assetPartyId = await getPartyId(value(headers, row, ['party', 'party name', 'seller']), assetCurrency, row);
            } else {
              final walletName = value(headers, row, ['wallet', 'account', 'wallet name']);
              if (walletName.isEmpty) throw Exception('Asset wallet is required.');
              assetWalletId = await getWallet(db, walletName, assetCurrency);
            }
            final assetName = value(headers, row, ['name', 'asset', 'asset name', 'item']);
            final assetService = AssetsService();
            final assetId = await assetService.addAssetWithAttachments(AssetsModel(
              name: assetName,
              AssetType: value(headers, row, ['asset type', 'asset_type', 'category']).isEmpty ? 'Other' : value(headers, row, ['asset type', 'asset_type', 'category']),
              purchasePrice: amount,
              currentValue: parseAmount(value(headers, row, ['current value', 'current_value', 'valuation'])) ?? amount,
              purchaseDate: date,
              walletId: assetWalletId,
              paymentType: paymentType,
              partyId: assetPartyId,
              currency: assetCurrency,
              description: value(headers, row, ['description']),
              notes: note,
              includeInConsolidatedBalance: ['1', 'true', 'yes'].contains(value(headers, row, ['include in consolidated balance', 'include_in_consolidated_balance']).toLowerCase()),
              createdAt: DateTime.now(),
            ), const []);
            final sold = ['1', 'true', 'yes'].contains(value(headers, row, ['is sold', 'is_sold']).toLowerCase());
            if (sold) {
              final salePrice = parseAmount(value(headers, row, ['sale price', 'sale_price']));
              final saleDate = parseDate(value(headers, row, ['sale date', 'sale_date']));
              if (salePrice == null || saleDate == null) throw Exception('Sold asset requires sale price and date.');
              final saleLoan = value(headers, row, ['sale payment type', 'sale_payment_type']).toLowerCase() == 'loan';
              int saleWalletId = 0;
              int? buyerPartyId;
              if (saleLoan) {
                buyerPartyId = await getPartyId(value(headers, row, ['sale party', 'sale_party', 'buyer']), assetCurrency, row);
              } else {
                final saleWalletName = value(headers, row, ['sale wallet', 'sale_wallet']);
                if (saleWalletName.isEmpty) throw Exception('Sale wallet is required.');
                saleWalletId = await getWallet(db, saleWalletName, assetCurrency);
              }
              await assetService.sellAsset(
                assetId: assetId,
                salePrice: salePrice,
                saleDate: saleDate,
                saleWalletId: saleWalletId,
                paymentType: saleLoan ? 'Loan' : 'Wallet',
                partyId: buyerPartyId,
                walletAmount: parseAmount(value(headers, row, ['sale wallet amount', 'sale_wallet_amount'])),
                walletCurrency: value(headers, row, ['sale wallet currency', 'sale_wallet_currency']).isEmpty ? assetCurrency : value(headers, row, ['sale wallet currency', 'sale_wallet_currency']),
                exchangeRate: parseAmount(value(headers, row, ['sale exchange rate', 'sale_exchange_rate'])) ?? 1,
                isManualRate: value(headers, row, ['sale is manual rate', 'sale_is_manual_rate']) == '1',
              );
            }
            imported++;
            continue;
          }

          if (recordType.contains('report')) { skipped++; continue; }
          if (type.isEmpty || date == null || amount == null || amount <= 0) { skipped++; continue; }
          final walletName = value(headers, row, ['wallet', 'account', 'account name', 'wallet name', 'account title', 'payment account']);
          if (currencyRaw.isEmpty && walletName.isNotEmpty) {
            final existingWallet = await db.query('wallets', columns: ['currency'], where: 'LOWER(name)=LOWER(?)', whereArgs: [walletName], limit: 1);
            if (existingWallet.isNotEmpty) currency = (existingWallet.first['currency']?.toString() ?? 'PKR').toUpperCase();
          }
          final walletId = await getWallet(db, walletName, currency);
          int? destinationId;
          if (type == 'Transfer') {
            final destName = value(headers, row, ['destination wallet', 'to wallet', 'to account', 'transfer to']);
            if (destName.isEmpty) { skipped++; continue; }
            destinationId = await getWallet(db, destName, currency);
          }
          final category = value(headers, row, ['category', 'subcategory', 'category name', 'expense category', 'income category']);
          final duplicate = await db.query('transactions',
            columns: ['id'],
            where: "type = ? AND amount = ? AND wallet_id = ? AND date LIKE ? AND COALESCE(note, '') = ?",
            whereArgs: [type, amount, walletId, date.toIso8601String().split('T').first + '%', note], limit: 1);
          if (duplicate.isNotEmpty) { skipped++; continue; }
          if (category.isNotEmpty && type != 'Transfer') {
            final list = await CategoryService.getCategoryMaps(type);
            if (!list.any((x) => x['name'].toString().toLowerCase() == category.toLowerCase())) {
              list.add({'name': category, 'icon': Icons.category_outlined.codePoint});
              await CategoryService.saveCategoryMaps(type, list);
            }
          }
          await db.transaction((txn) async {
            await TransactionsService.createModuleLedgerEntry(txn,
              type: type, amount: amount, walletId: walletId,
              toWalletId: destinationId, category: category, note: note,
              date: date.toIso8601String());
          });
          imported++;
        } catch (_) { skipped++; }
      }
      message('Imported $imported record(s); $skipped skipped. Transactions, wallets, parties, categories, loans, repayments and assets were mapped to their My Finance sections where the source file contained the required details.');
    } catch (e) { message('Import failed: ' + e.toString()); }
    finally { if (mounted) setState(() => busy = false); }
  }

  void message(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Import from Other Apps')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 16, AppPagePadding.defaultHorizontal, 24),
        children: [
          Card(child: Padding(padding: const EdgeInsets.all(16), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.auto_awesome_rounded, color: colors.primary, size: 26),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Automatic file recognition', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 5),
              Text('Choose a CSV or Excel export. My Finance detects common column names, dates, transaction types, currencies, wallets and categories, then organizes supported records.', style: Theme.of(context).textTheme.bodySmall),
            ])),
          ]))),
          const SizedBox(height: 14),
          Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(fileName.isEmpty ? 'No file selected' : fileName, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 7),
            Text('Detected format: ' + detected),
            if (rowCount > 0) ...[
              const SizedBox(height: 6),
              Text('Rows found: ' + rowCount.toString()),
              const SizedBox(height: 6),
              Text('Columns: ' + shownHeaders.join(', '), style: Theme.of(context).textTheme.bodySmall),
            ],
            const SizedBox(height: 12),
            SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: busy ? null : chooseFile, icon: const Icon(Icons.attach_file), label: const Text('Choose CSV / Excel File'))),
          ]))),
          const SizedBox(height: 12),
          SizedBox(height: 48, child: FilledButton.icon(onPressed: busy ? null : importFile, icon: const Icon(Icons.move_to_inbox_outlined), label: const Text('Import and Organize Records'))),
          const SizedBox(height: 10),
          Text('Supported: Income, Expense, Transfer, Wallets, Parties, Categories, Loans Given/Taken, Repayments, Loan Increase/Interest and Assets. Source columns are detected automatically; linked records require matching party, wallet and loan details. Unsupported or incomplete rows are skipped.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
        ],
      ),
    );
  }
}
: 'USD', 'US DOLLAR': 'USD', 'DOLLAR': 'USD',
      '€': 'EUR', 'EURO': 'EUR', '£': 'GBP', 'POUND': 'GBP',
      'د.إ': 'AED', 'DIRHAM': 'AED', 'SAR': 'SAR', 'RIYAL': 'SAR',
    };
    final mapped = aliases[value] ?? value;
    return RegExp(r'^[A-Z]{3}

  Future<int> getWallet(DatabaseExecutor db, String rawName, String currency) async {
    final name = rawName.trim().isEmpty ? 'Imported Wallet' : rawName.trim();
    final found = await db.query('wallets', columns: ['id', 'currency'], where: 'LOWER(name)=LOWER(?)', whereArgs: [name], limit: 1);
    if (found.isNotEmpty) {
      if (found.first['currency'].toString().toUpperCase() != currency.toUpperCase()) throw Exception('Wallet currency mismatch: ' + name);
      return (found.first['id'] as num).toInt();
    }
    return db.insert('wallets', {
      'name': name, 'type': 'Cash', 'currency': currency.toUpperCase(),
      'balance': 0, 'opening_balance': 0,
      'notes': 'Created automatically during import from another app.',
      'icon_code': Icons.account_balance_wallet_outlined.codePoint,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<List<List<String>>> readFile() async {
    final pick = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['csv', 'xlsx'], withData: true);
    if (pick == null || pick.files.single.bytes == null) return [];
    final f = pick.files.single;
    fileName = f.name;
    final rows = f.extension?.toLowerCase() == 'xlsx'
        ? xlsx(f.bytes!)
        : csv(utf8.decode(f.bytes!, allowMalformed: true).replaceFirst('\uFEFF', ''));
    if (rows.length < 2) throw Exception('No data rows found.');
    var headerIndex = -1;
    for (var i = 0; i < rows.length && i < 12; i++) {
      final candidate = rows[i].map(norm).toSet();
      final hasDate = ['date', 'transactiondate', 'entrydate', 'datetime', 'time'].any(candidate.contains);
      final hasValue = ['amount', 'value', 'transactionamount', 'income', 'expense', 'credit', 'debit', 'moneyin', 'moneyout'].any(candidate.contains);
      final hasName = ['name', 'wallet', 'account', 'party', 'partyname', 'category'].any(candidate.contains);
      final hasMasterFields = ['balance', 'openingbalance', 'phone', 'mobile', 'email', 'address', 'categorytype'].any(candidate.contains);
      if ((hasDate && hasValue) || (hasName && hasMasterFields)) { headerIndex = i; break; }
    }
    if (headerIndex < 0) throw Exception('Could not identify a header row containing Date and an amount, Income or Expense column.');
    final normalizedRows = rows.sublist(headerIndex);
    final h = normalizedRows.first.map(norm).toSet();
    final fileLabel = f.name.toLowerCase();
    if (fileLabel.contains('money manager') || fileLabel.contains('moneymanager') || h.contains('wallet') || h.contains('account')) {
      detected = 'Money Manager / compatible finance export';
    } else if (h.contains('loan') || h.contains('party') || h.contains('repayment')) {
      detected = 'Finance app export (loans / parties / repayments)';
    } else if (h.contains('asset') || h.contains('purchase price')) {
      detected = 'Finance app export (assets)';
    } else {
      detected = 'Generic finance CSV / Excel';
    }
    rowCount = normalizedRows.length - 1;
    shownHeaders = normalizedRows.first;
    selectedRows = normalizedRows;
    return normalizedRows;
  }

  Future<void> chooseFile() async {
    setState(() => busy = true);
    try {
      final rows = await readFile();
      if (rows.isNotEmpty && mounted) setState(() {});
    } catch (e) { message('Unable to read file: ' + e.toString()); }
    finally { if (mounted) setState(() => busy = false); }
  }

  Future<void> importFile() async {
    setState(() => busy = true);
    var imported = 0, skipped = 0;
    final importedLoanIds = <int, int>{};
    try {
      final rows = selectedRows.isNotEmpty ? selectedRows : await readFile();
      if (rows.isEmpty) return;
      final headers = rows.first.map(norm).toList();
      final db = DatabaseManager.instance.database;

      Future<int> findOptionalWalletId(String name, String currency, {double minimumBalance = 0}) async {
        if (name.trim().isEmpty) return 0;
        final found = await db.query('wallets', columns: ['id', 'currency', 'balance'],
          where: 'LOWER(name)=LOWER(?)', whereArgs: [name.trim()], limit: 1);
        if (found.isEmpty) return 0;
        if ((found.first['currency']?.toString() ?? 'PKR').toUpperCase() != currency.toUpperCase()) {
          throw Exception('Wallet currency mismatch: $name');
        }
        final balance = (found.first['balance'] as num?)?.toDouble() ?? 0;
        if (minimumBalance > 0 && balance < minimumBalance) return 0;
        return (found.first['id'] as num).toInt();
      }

      Future<int> getPartyId(String name, String currency, List<String> row) async {
        final cleanName = name.trim();
        if (cleanName.isEmpty) throw Exception('Party name is missing');
        final found = await db.query('parties', columns: ['id', 'currency'],
          where: 'LOWER(TRIM(name))=LOWER(?)', whereArgs: [cleanName], limit: 1);
        if (found.isNotEmpty) {
          if ((found.first['currency']?.toString() ?? 'PKR').toUpperCase() != currency.toUpperCase()) {
            throw Exception('Party currency mismatch: $cleanName');
          }
          return (found.first['id'] as num).toInt();
        }
        return PartyService.addParty(
          name: cleanName,
          phone: value(headers, row, ['phone', 'mobile', 'contact']),
          currency: currency,
          notes: value(headers, row, ['notes', 'memo', 'description']),
          email: value(headers, row, ['email']),
          city: value(headers, row, ['city']),
          address: value(headers, row, ['address']),
        );
      }

      for (final row in rows.skip(1)) {
        try {
          final recordType = value(headers, row, ['_record_type', 'record type', 'record_type']).toLowerCase();
          final rawType = value(headers, row, ['type', 'transaction type', 'income/expense', 'income expense', 'transactiontype', 'record type']).toLowerCase();
          final currencyRaw = value(headers, row, ['currency', 'currency code', 'currency name', 'ccy']);
          var currency = currencyRaw.isEmpty ? 'PKR' : currencyRaw.toUpperCase();
          final name = value(headers, row, ['name', 'wallet', 'account', 'account name', 'party', 'party name']);

          // Master data is imported first and matched by natural name.
          if (recordType == 'wallets' || rawType == 'wallet' || rawType == 'account' ||
              (value(headers, row, ['name', 'wallet', 'account']).isNotEmpty &&
               headers.any((h) => ['balance', 'openingbalance'].contains(h)) &&
               headers.contains('currency'))) {
            final walletName = value(headers, row, ['name', 'wallet', 'account', 'account name']);
            if (walletName.isEmpty) { skipped++; continue; }
            final exists = await db.query('wallets', columns: ['id'], where: 'LOWER(name)=LOWER(?)', whereArgs: [walletName], limit: 1);
            if (exists.isNotEmpty) { skipped++; continue; }
            final opening = parseAmount(value(headers, row, ['opening_balance', 'opening balance', 'balance'])) ?? 0;
            await db.insert('wallets', {
              'name': walletName,
              'type': value(headers, row, ['wallet type', 'account type', 'type']).isEmpty ? 'Cash' : value(headers, row, ['wallet type', 'account type', 'type']),
              'currency': currency,
              'balance': opening,
              'opening_balance': opening,
              'notes': value(headers, row, ['notes', 'memo', 'description']),
              'icon_code': Icons.account_balance_wallet_outlined.codePoint,
              'created_at': DateTime.now().toIso8601String(),
            });
            imported++;
            continue;
          }
          if (recordType == 'parties' || rawType == 'party' || rawType == 'contact' ||
              (value(headers, row, ['name', 'party', 'party name']).isNotEmpty &&
               headers.any((h) => ['phone', 'mobile', 'email', 'address', 'city'].contains(h)))) {
            final partyName = value(headers, row, ['name', 'party', 'party name', 'contact']);
            if (partyName.isEmpty) { skipped++; continue; }
            final exists = await db.query('parties', columns: ['id'], where: 'LOWER(name)=LOWER(?)', whereArgs: [partyName], limit: 1);
            if (exists.isNotEmpty) { skipped++; continue; }
            await PartyService.addParty(
              name: partyName,
              phone: value(headers, row, ['phone', 'mobile']),
              currency: currency,
              notes: value(headers, row, ['notes', 'memo']),
              email: value(headers, row, ['email']),
              city: value(headers, row, ['city']),
              address: value(headers, row, ['address']),
              openingBalance: parseAmount(value(headers, row, ['opening balance', 'opening_balance'])) ?? 0,
            );
            imported++;
            continue;
          }
          if (recordType == 'categories' || rawType == 'category' ||
              (value(headers, row, ['name', 'category', 'category name']).isNotEmpty && headers.contains('categorytype'))) {
            final category = value(headers, row, ['name', 'category', 'category name']);
            final categoryType = value(headers, row, ['category type', 'transaction type', 'type']).toLowerCase();
            final label = categoryType.contains('income') ? 'Income' : 'Expense';
            if (category.isEmpty) { skipped++; continue; }
            final items = await CategoryService.getCategoryMaps(label);
            if (!items.any((x) => x['name'].toString().toLowerCase() == category.toLowerCase())) {
              items.add({'name': category, 'icon': Icons.category_outlined.codePoint});
              await CategoryService.saveCategoryMaps(label, items);
              imported++;
            } else { skipped++; }
            continue;
          }

          final date = parseDate(value(headers, row, ['date', 'transaction date', 'entry date', 'time', 'datetime', 'lending date', 'repayment date', 'purchase date']));
          final amountText = value(headers, row, ['amount', 'value', 'transaction amount', 'sum', 'purchase price', 'total']);
          final incomeText = value(headers, row, ['income', 'credit amount', 'money in']);
          final expenseText = value(headers, row, ['expense', 'debit amount', 'money out']);
          final rawAmount = amountText.isNotEmpty ? amountText : (rawType.contains('income') ? incomeText : expenseText);
          final parsedAmount = parseAmount(rawAmount);
          final amount = parsedAmount?.abs();
          final note = value(headers, row, ['memo', 'notes', 'note', 'description', 'remark', 'comment', 'details']);
          var type = '';
          if (['income', 'credit', 'deposit', 'earning', 'received', 'money in', 'cash in'].contains(rawType)) type = 'Income';
          if (['expense', 'debit', 'withdrawal', 'spending', 'paid', 'money out', 'cash out'].contains(rawType)) type = 'Expense';
          if (['transfer', 'fund transfer', 'internal transfer'].contains(rawType)) type = 'Transfer';
          if (type.isEmpty) {
            final hasIncome = incomeText.isNotEmpty && (parseAmount(incomeText) ?? 0) != 0;
            final hasExpense = expenseText.isNotEmpty && (parseAmount(expenseText) ?? 0) != 0;
            if (hasIncome && !hasExpense) type = 'Income';
            if (hasExpense && !hasIncome) type = 'Expense';
          }
          if (type.isEmpty && parsedAmount != null && parsedAmount < 0) type = 'Expense';

          final loanRaw = rawType.replaceAll('_', ' ').trim();
          final isLoanGiven = recordType == 'loans' && value(headers, row, ['loan_type']).toLowerCase() == 'given' ||
              ['loan given', 'given', 'lend', 'lent', 'money lent'].contains(loanRaw);
          final isLoanTaken = recordType == 'loans' && value(headers, row, ['loan_type']).toLowerCase() == 'taken' ||
              ['loan taken', 'taken', 'borrow', 'borrowed', 'money borrowed'].contains(loanRaw);
          final repaymentDirection = value(headers, row, ['repayment type', 'direction', 'loan direction', 'loan_type']).toLowerCase();
          final isRepaymentMade = repaymentDirection == 'taken' || repaymentDirection == 'made' ||
              ['loan repayment made', 'repayment made', 'make repayment', 'paid repayment', 'loan paid'].contains(loanRaw);
          final isRepaymentReceived = (recordType == 'loan_repayments' && !isRepaymentMade && repaymentDirection != 'taken') ||
              ['loan repayment received', 'repayment received', 'receive repayment', 'received repayment', 'loan received'].contains(loanRaw);
          final isIncrease = recordType == 'loan_adjustments' ||
              ['loan increase', 'increase', 'interest', 'loan interest'].contains(loanRaw);
          final isAsset = recordType == 'assets' || loanRaw == 'asset' || loanRaw == 'fixed asset';

          if (isLoanGiven || isLoanTaken) {
            if (date == null || amount == null || amount <= 0) { skipped++; continue; }
            final loanType = isLoanTaken ? 'taken' : 'given';
            final partyName = value(headers, row, ['party', 'party name', 'contact', 'person']);
            final existingParty = await db.query('parties', columns: ['currency'], where: 'LOWER(name)=LOWER(?)', whereArgs: [partyName], limit: 1);
            final partyCurrency = currencyRaw.isEmpty && existingParty.isNotEmpty
                ? (existingParty.first['currency']?.toString() ?? 'PKR').toUpperCase()
                : currency;
            final partyId = await getPartyId(partyName, partyCurrency, row);
            final walletName = value(headers, row, ['wallet', 'account', 'wallet name']);
            final walletId = await findOptionalWalletId(walletName, partyCurrency, minimumBalance: loanType == 'given' ? amount : 0);
            final newId = await LoansService.addLoan(LoansModel(
              partyId: partyId,
              loanType: loanType,
              amount: amount,
              remainingAmount: parseAmount(value(headers, row, ['remaining amount', 'remaining_amount', 'outstanding']))?.clamp(0, amount).toDouble() ?? amount,
              walletId: walletId,
              currency: partyCurrency,
              lendingDate: date.toIso8601String().split('T').first,
              dueDate: parseDate(value(headers, row, ['due date', 'due_date']))?.toIso8601String().split('T').first,
              description: value(headers, row, ['description', 'title']),
              notes: note,
              createdAt: DateTime.now().toIso8601String(),
            ));
            final oldId = int.tryParse(value(headers, row, ['id', 'loan id', 'loan_id']));
            if (oldId != null) importedLoanIds[oldId] = newId;
            imported++;
            continue;
          }

          if (isRepaymentReceived || isRepaymentMade) {
            if (date == null || amount == null || amount <= 0) { skipped++; continue; }
            final partyName = value(headers, row, ['party', 'party name', 'contact']);
            final partyRows = await db.query('parties', columns: ['id'], where: 'LOWER(name)=LOWER(?)', whereArgs: [partyName], limit: 1);
            if (partyRows.isEmpty) throw Exception('Create or import the party before its repayments.');
            final oldLoanId = int.tryParse(value(headers, row, ['loan_id', 'loan id']));
            final mappedId = oldLoanId == null ? null : importedLoanIds[oldLoanId];
            final expectedType = isRepaymentReceived ? 'given' : 'taken';
            final loans = mappedId != null
                ? await db.query('loans', where: 'id=?', whereArgs: [mappedId], limit: 1)
                : await db.query('loans', where: "party_id=? AND loan_type=? AND COALESCE(source_type, '')=''", whereArgs: [partyRows.first['id'], expectedType], orderBy: 'id DESC');
            final eligible = loans.where((loan) => ((loan['remaining_amount'] as num?)?.toDouble() ?? 0) >= amount).toList();
            if (eligible.isEmpty) throw Exception('No open matching loan found for repayment.');
            final walletName = value(headers, row, ['wallet', 'account', 'wallet name']);
            if (walletName.isEmpty) throw Exception('Repayment wallet is required.');
            final walletId = await getWallet(db, walletName, currency);
            final walletRows = await db.query('wallets', columns: ['currency'], where: 'id=?', whereArgs: [walletId], limit: 1);
            final walletCurrency = walletRows.first['currency']?.toString().toUpperCase() ?? currency;
            final walletAmount = parseAmount(value(headers, row, ['wallet amount', 'wallet_amount'])) ?? amount;
            await LoansService.addRepayment(RepaymentModel(
              loanId: (eligible.first['id'] as num).toInt(),
              amount: amount,
              walletId: walletId,
              repaymentDate: date.toIso8601String().split('T').first,
              notes: note,
              createdAt: DateTime.now().toIso8601String(),
              walletCurrency: walletCurrency,
              walletAmount: walletAmount,
              exchangeRate: parseAmount(value(headers, row, ['exchange rate', 'exchange_rate'])) ?? 1,
              isManualRate: value(headers, row, ['is manual rate', 'is_manual_rate']) == '1',
              rateSource: value(headers, row, ['rate source', 'rate_source']).isEmpty ? 'Imported' : value(headers, row, ['rate source', 'rate_source']),
              baseCurrencyAtTime: value(headers, row, ['base currency at time', 'base_currency_at_time']).isEmpty ? 'PKR' : value(headers, row, ['base currency at time', 'base_currency_at_time']),
              baseExchangeRate: parseAmount(value(headers, row, ['base exchange rate', 'base_exchange_rate'])),
              baseConvertedAmount: parseAmount(value(headers, row, ['base converted amount', 'base_converted_amount'])),
              baseRateSource: value(headers, row, ['base rate source', 'base_rate_source']).isEmpty ? 'Imported' : value(headers, row, ['base rate source', 'base_rate_source']),
            ));
            imported++;
            continue;
          }

          if (isIncrease) {
            if (date == null || amount == null || amount <= 0) { skipped++; continue; }
            final partyName = value(headers, row, ['party', 'party name', 'contact']);
            final partyRows = await db.query('parties', columns: ['id'], where: 'LOWER(name)=LOWER(?)', whereArgs: [partyName], limit: 1);
            if (partyRows.isEmpty) throw Exception('Party is required for a loan adjustment.');
            final oldLoanId = int.tryParse(value(headers, row, ['loan_id', 'loan id']));
            final mappedId = oldLoanId == null ? null : importedLoanIds[oldLoanId];
            final loanType = value(headers, row, ['loan type', 'loan_type']).toLowerCase().contains('taken') ? 'taken' : 'given';
            final loans = mappedId != null
                ? await db.query('loans', where: 'id=?', whereArgs: [mappedId], limit: 1)
                : await db.query('loans', where: "party_id=? AND loan_type=? AND COALESCE(source_type, '')=''", whereArgs: [partyRows.first['id'], loanType], orderBy: 'id DESC', limit: 1);
            if (loans.isEmpty) throw Exception('Related loan not found.');
            final action = loanRaw.contains('interest') || value(headers, row, ['action type', 'action_type']).toLowerCase() == 'interest' ? 'interest' : 'increase';
            final walletName = value(headers, row, ['wallet', 'account', 'wallet name']);
            final walletId = action == 'interest' ? 0 : await findOptionalWalletId(walletName, currency, minimumBalance: amount);
            await LoansService.addLoanAdjustment(
              loanId: (loans.first['id'] as num).toInt(),
              actionType: action,
              amount: amount,
              walletId: walletId,
              actionDate: date.toIso8601String().split('T').first,
              notes: note,
            );
            imported++;
            continue;
          }

          if (isAsset) {
            if (date == null || amount == null || amount <= 0) { skipped++; continue; }
            final paymentType = value(headers, row, ['payment type', 'payment_type']).toLowerCase() == 'loan' ? 'Loan' : 'Wallet';
            final assetCurrency = currency;
            int assetWalletId = 0;
            int? assetPartyId;
            if (paymentType == 'Loan') {
              assetPartyId = await getPartyId(value(headers, row, ['party', 'party name', 'seller']), assetCurrency, row);
            } else {
              final walletName = value(headers, row, ['wallet', 'account', 'wallet name']);
              if (walletName.isEmpty) throw Exception('Asset wallet is required.');
              assetWalletId = await getWallet(db, walletName, assetCurrency);
            }
            final assetName = value(headers, row, ['name', 'asset', 'asset name', 'item']);
            final assetService = AssetsService();
            final assetId = await assetService.addAssetWithAttachments(AssetsModel(
              name: assetName,
              AssetType: value(headers, row, ['asset type', 'asset_type', 'category']).isEmpty ? 'Other' : value(headers, row, ['asset type', 'asset_type', 'category']),
              purchasePrice: amount,
              currentValue: parseAmount(value(headers, row, ['current value', 'current_value', 'valuation'])) ?? amount,
              purchaseDate: date,
              walletId: assetWalletId,
              paymentType: paymentType,
              partyId: assetPartyId,
              currency: assetCurrency,
              description: value(headers, row, ['description']),
              notes: note,
              includeInConsolidatedBalance: ['1', 'true', 'yes'].contains(value(headers, row, ['include in consolidated balance', 'include_in_consolidated_balance']).toLowerCase()),
              createdAt: DateTime.now(),
            ), const []);
            final sold = ['1', 'true', 'yes'].contains(value(headers, row, ['is sold', 'is_sold']).toLowerCase());
            if (sold) {
              final salePrice = parseAmount(value(headers, row, ['sale price', 'sale_price']));
              final saleDate = parseDate(value(headers, row, ['sale date', 'sale_date']));
              if (salePrice == null || saleDate == null) throw Exception('Sold asset requires sale price and date.');
              final saleLoan = value(headers, row, ['sale payment type', 'sale_payment_type']).toLowerCase() == 'loan';
              int saleWalletId = 0;
              int? buyerPartyId;
              if (saleLoan) {
                buyerPartyId = await getPartyId(value(headers, row, ['sale party', 'sale_party', 'buyer']), assetCurrency, row);
              } else {
                final saleWalletName = value(headers, row, ['sale wallet', 'sale_wallet']);
                if (saleWalletName.isEmpty) throw Exception('Sale wallet is required.');
                saleWalletId = await getWallet(db, saleWalletName, assetCurrency);
              }
              await assetService.sellAsset(
                assetId: assetId,
                salePrice: salePrice,
                saleDate: saleDate,
                saleWalletId: saleWalletId,
                paymentType: saleLoan ? 'Loan' : 'Wallet',
                partyId: buyerPartyId,
                walletAmount: parseAmount(value(headers, row, ['sale wallet amount', 'sale_wallet_amount'])),
                walletCurrency: value(headers, row, ['sale wallet currency', 'sale_wallet_currency']).isEmpty ? assetCurrency : value(headers, row, ['sale wallet currency', 'sale_wallet_currency']),
                exchangeRate: parseAmount(value(headers, row, ['sale exchange rate', 'sale_exchange_rate'])) ?? 1,
                isManualRate: value(headers, row, ['sale is manual rate', 'sale_is_manual_rate']) == '1',
              );
            }
            imported++;
            continue;
          }

          if (recordType.contains('report')) { skipped++; continue; }
          if (type.isEmpty || date == null || amount == null || amount <= 0) { skipped++; continue; }
          final walletName = value(headers, row, ['wallet', 'account', 'account name', 'wallet name', 'account title', 'payment account']);
          if (currencyRaw.isEmpty && walletName.isNotEmpty) {
            final existingWallet = await db.query('wallets', columns: ['currency'], where: 'LOWER(name)=LOWER(?)', whereArgs: [walletName], limit: 1);
            if (existingWallet.isNotEmpty) currency = (existingWallet.first['currency']?.toString() ?? 'PKR').toUpperCase();
          }
          final walletId = await getWallet(db, walletName, currency);
          int? destinationId;
          if (type == 'Transfer') {
            final destName = value(headers, row, ['destination wallet', 'to wallet', 'to account', 'transfer to']);
            if (destName.isEmpty) { skipped++; continue; }
            destinationId = await getWallet(db, destName, currency);
          }
          final category = value(headers, row, ['category', 'subcategory', 'category name', 'expense category', 'income category']);
          final duplicate = await db.query('transactions',
            columns: ['id'],
            where: "type = ? AND amount = ? AND wallet_id = ? AND date LIKE ? AND COALESCE(note, '') = ?",
            whereArgs: [type, amount, walletId, date.toIso8601String().split('T').first + '%', note], limit: 1);
          if (duplicate.isNotEmpty) { skipped++; continue; }
          if (category.isNotEmpty && type != 'Transfer') {
            final list = await CategoryService.getCategoryMaps(type);
            if (!list.any((x) => x['name'].toString().toLowerCase() == category.toLowerCase())) {
              list.add({'name': category, 'icon': Icons.category_outlined.codePoint});
              await CategoryService.saveCategoryMaps(type, list);
            }
          }
          await db.transaction((txn) async {
            await TransactionsService.createModuleLedgerEntry(txn,
              type: type, amount: amount, walletId: walletId,
              toWalletId: destinationId, category: category, note: note,
              date: date.toIso8601String());
          });
          imported++;
        } catch (_) { skipped++; }
      }
      message('Imported $imported record(s); $skipped skipped. Transactions, wallets, parties, categories, loans, repayments and assets were mapped to their My Finance sections where the source file contained the required details.');
    } catch (e) { message('Import failed: ' + e.toString()); }
    finally { if (mounted) setState(() => busy = false); }
  }

  void message(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Import from Other Apps')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 16, AppPagePadding.defaultHorizontal, 24),
        children: [
          Card(child: Padding(padding: const EdgeInsets.all(16), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.auto_awesome_rounded, color: colors.primary, size: 26),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Automatic file recognition', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 5),
              Text('Choose a CSV or Excel export. My Finance detects common column names, dates, transaction types, currencies, wallets and categories, then organizes supported records.', style: Theme.of(context).textTheme.bodySmall),
            ])),
          ]))),
          const SizedBox(height: 14),
          Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(fileName.isEmpty ? 'No file selected' : fileName, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 7),
            Text('Detected format: ' + detected),
            if (rowCount > 0) ...[
              const SizedBox(height: 6),
              Text('Rows found: ' + rowCount.toString()),
              const SizedBox(height: 6),
              Text('Columns: ' + shownHeaders.join(', '), style: Theme.of(context).textTheme.bodySmall),
            ],
            const SizedBox(height: 12),
            SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: busy ? null : chooseFile, icon: const Icon(Icons.attach_file), label: const Text('Choose CSV / Excel File'))),
          ]))),
          const SizedBox(height: 12),
          SizedBox(height: 48, child: FilledButton.icon(onPressed: busy ? null : importFile, icon: const Icon(Icons.move_to_inbox_outlined), label: const Text('Import and Organize Records'))),
          const SizedBox(height: 10),
          Text('Supported: Income, Expense, Transfer, Wallets, Parties, Categories, Loans Given/Taken, Repayments, Loan Increase/Interest and Assets. Source columns are detected automatically; linked records require matching party, wallet and loan details. Unsupported or incomplete rows are skipped.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
        ],
      ),
    );
  }
}
).hasMatch(mapped) ? mapped : 'PKR';
  }

  double? parseAmount(String s) => double.tryParse(s.replaceAll(',', '').replaceAll(RegExp(r'[^0-9.\-]'), '').trim());

  Future<int> getWallet(DatabaseExecutor db, String rawName, String currency) async {
    final name = rawName.trim().isEmpty ? 'Imported Wallet' : rawName.trim();
    final found = await db.query('wallets', columns: ['id', 'currency'], where: 'LOWER(name)=LOWER(?)', whereArgs: [name], limit: 1);
    if (found.isNotEmpty) {
      if (found.first['currency'].toString().toUpperCase() != currency.toUpperCase()) throw Exception('Wallet currency mismatch: ' + name);
      return (found.first['id'] as num).toInt();
    }
    return db.insert('wallets', {
      'name': name, 'type': 'Cash', 'currency': currency.toUpperCase(),
      'balance': 0, 'opening_balance': 0,
      'notes': 'Created automatically during import from another app.',
      'icon_code': Icons.account_balance_wallet_outlined.codePoint,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<List<List<String>>> readFile() async {
    final pick = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['csv', 'xlsx'], withData: true);
    if (pick == null || pick.files.single.bytes == null) return [];
    final f = pick.files.single;
    fileName = f.name;
    final rows = f.extension?.toLowerCase() == 'xlsx'
        ? xlsx(f.bytes!)
        : csv(utf8.decode(f.bytes!, allowMalformed: true).replaceFirst('\uFEFF', ''));
    if (rows.length < 2) throw Exception('No data rows found.');
    var headerIndex = -1;
    for (var i = 0; i < rows.length && i < 12; i++) {
      final candidate = rows[i].map(norm).toSet();
      final hasDate = ['date', 'transactiondate', 'entrydate', 'datetime', 'time'].any(candidate.contains);
      final hasValue = ['amount', 'value', 'transactionamount', 'income', 'expense', 'credit', 'debit', 'moneyin', 'moneyout'].any(candidate.contains);
      final hasName = ['name', 'wallet', 'account', 'party', 'partyname', 'category'].any(candidate.contains);
      final hasMasterFields = ['balance', 'openingbalance', 'phone', 'mobile', 'email', 'address', 'categorytype'].any(candidate.contains);
      if ((hasDate && hasValue) || (hasName && hasMasterFields)) { headerIndex = i; break; }
    }
    if (headerIndex < 0) throw Exception('Could not identify a header row containing Date and an amount, Income or Expense column.');
    final normalizedRows = rows.sublist(headerIndex);
    final h = normalizedRows.first.map(norm).toSet();
    final fileLabel = f.name.toLowerCase();
    if (fileLabel.contains('money manager') || fileLabel.contains('moneymanager') || h.contains('wallet') || h.contains('account')) {
      detected = 'Money Manager / compatible finance export';
    } else if (h.contains('loan') || h.contains('party') || h.contains('repayment')) {
      detected = 'Finance app export (loans / parties / repayments)';
    } else if (h.contains('asset') || h.contains('purchase price')) {
      detected = 'Finance app export (assets)';
    } else {
      detected = 'Generic finance CSV / Excel';
    }
    rowCount = normalizedRows.length - 1;
    shownHeaders = normalizedRows.first;
    selectedRows = normalizedRows;
    return normalizedRows;
  }

  Future<void> chooseFile() async {
    setState(() => busy = true);
    try {
      final rows = await readFile();
      if (rows.isNotEmpty && mounted) setState(() {});
    } catch (e) { message('Unable to read file: ' + e.toString()); }
    finally { if (mounted) setState(() => busy = false); }
  }

  Future<void> importFile() async {
    setState(() => busy = true);
    var imported = 0, skipped = 0;
    final importedLoanIds = <int, int>{};
    try {
      final rows = selectedRows.isNotEmpty ? selectedRows : await readFile();
      if (rows.isEmpty) return;
      final headers = rows.first.map(norm).toList();
      final db = DatabaseManager.instance.database;

      Future<int> findOptionalWalletId(String name, String currency, {double minimumBalance = 0}) async {
        if (name.trim().isEmpty) return 0;
        final found = await db.query('wallets', columns: ['id', 'currency', 'balance'],
          where: 'LOWER(name)=LOWER(?)', whereArgs: [name.trim()], limit: 1);
        if (found.isEmpty) return 0;
        if ((found.first['currency']?.toString() ?? 'PKR').toUpperCase() != currency.toUpperCase()) {
          throw Exception('Wallet currency mismatch: $name');
        }
        final balance = (found.first['balance'] as num?)?.toDouble() ?? 0;
        if (minimumBalance > 0 && balance < minimumBalance) return 0;
        return (found.first['id'] as num).toInt();
      }

      Future<int> getPartyId(String name, String currency, List<String> row) async {
        final cleanName = name.trim();
        if (cleanName.isEmpty) throw Exception('Party name is missing');
        final found = await db.query('parties', columns: ['id', 'currency'],
          where: 'LOWER(TRIM(name))=LOWER(?)', whereArgs: [cleanName], limit: 1);
        if (found.isNotEmpty) {
          if ((found.first['currency']?.toString() ?? 'PKR').toUpperCase() != currency.toUpperCase()) {
            throw Exception('Party currency mismatch: $cleanName');
          }
          return (found.first['id'] as num).toInt();
        }
        return PartyService.addParty(
          name: cleanName,
          phone: value(headers, row, ['phone', 'mobile', 'contact']),
          currency: currency,
          notes: value(headers, row, ['notes', 'memo', 'description']),
          email: value(headers, row, ['email']),
          city: value(headers, row, ['city']),
          address: value(headers, row, ['address']),
        );
      }

      for (final row in rows.skip(1)) {
        try {
          final recordType = value(headers, row, ['_record_type', 'record type', 'record_type']).toLowerCase();
          final rawType = value(headers, row, ['type', 'transaction type', 'income/expense', 'income expense', 'transactiontype', 'record type']).toLowerCase();
          final currencyRaw = value(headers, row, ['currency', 'currency code', 'currency name', 'ccy']);
          var currency = currencyRaw.isEmpty ? 'PKR' : currencyRaw.toUpperCase();
          final name = value(headers, row, ['name', 'wallet', 'account', 'account name', 'party', 'party name']);

          // Master data is imported first and matched by natural name.
          if (recordType == 'wallets' || rawType == 'wallet' || rawType == 'account' ||
              (value(headers, row, ['name', 'wallet', 'account']).isNotEmpty &&
               headers.any((h) => ['balance', 'openingbalance'].contains(h)) &&
               headers.contains('currency'))) {
            final walletName = value(headers, row, ['name', 'wallet', 'account', 'account name']);
            if (walletName.isEmpty) { skipped++; continue; }
            final exists = await db.query('wallets', columns: ['id'], where: 'LOWER(name)=LOWER(?)', whereArgs: [walletName], limit: 1);
            if (exists.isNotEmpty) { skipped++; continue; }
            final opening = parseAmount(value(headers, row, ['opening_balance', 'opening balance', 'balance'])) ?? 0;
            await db.insert('wallets', {
              'name': walletName,
              'type': value(headers, row, ['wallet type', 'account type', 'type']).isEmpty ? 'Cash' : value(headers, row, ['wallet type', 'account type', 'type']),
              'currency': currency,
              'balance': opening,
              'opening_balance': opening,
              'notes': value(headers, row, ['notes', 'memo', 'description']),
              'icon_code': Icons.account_balance_wallet_outlined.codePoint,
              'created_at': DateTime.now().toIso8601String(),
            });
            imported++;
            continue;
          }
          if (recordType == 'parties' || rawType == 'party' || rawType == 'contact' ||
              (value(headers, row, ['name', 'party', 'party name']).isNotEmpty &&
               headers.any((h) => ['phone', 'mobile', 'email', 'address', 'city'].contains(h)))) {
            final partyName = value(headers, row, ['name', 'party', 'party name', 'contact']);
            if (partyName.isEmpty) { skipped++; continue; }
            final exists = await db.query('parties', columns: ['id'], where: 'LOWER(name)=LOWER(?)', whereArgs: [partyName], limit: 1);
            if (exists.isNotEmpty) { skipped++; continue; }
            await PartyService.addParty(
              name: partyName,
              phone: value(headers, row, ['phone', 'mobile']),
              currency: currency,
              notes: value(headers, row, ['notes', 'memo']),
              email: value(headers, row, ['email']),
              city: value(headers, row, ['city']),
              address: value(headers, row, ['address']),
              openingBalance: parseAmount(value(headers, row, ['opening balance', 'opening_balance'])) ?? 0,
            );
            imported++;
            continue;
          }
          if (recordType == 'categories' || rawType == 'category' ||
              (value(headers, row, ['name', 'category', 'category name']).isNotEmpty && headers.contains('categorytype'))) {
            final category = value(headers, row, ['name', 'category', 'category name']);
            final categoryType = value(headers, row, ['category type', 'transaction type', 'type']).toLowerCase();
            final label = categoryType.contains('income') ? 'Income' : 'Expense';
            if (category.isEmpty) { skipped++; continue; }
            final items = await CategoryService.getCategoryMaps(label);
            if (!items.any((x) => x['name'].toString().toLowerCase() == category.toLowerCase())) {
              items.add({'name': category, 'icon': Icons.category_outlined.codePoint});
              await CategoryService.saveCategoryMaps(label, items);
              imported++;
            } else { skipped++; }
            continue;
          }

          final date = parseDate(value(headers, row, ['date', 'transaction date', 'entry date', 'time', 'datetime', 'lending date', 'repayment date', 'purchase date']));
          final amountText = value(headers, row, ['amount', 'value', 'transaction amount', 'sum', 'purchase price', 'total']);
          final incomeText = value(headers, row, ['income', 'credit amount', 'money in']);
          final expenseText = value(headers, row, ['expense', 'debit amount', 'money out']);
          final rawAmount = amountText.isNotEmpty ? amountText : (rawType.contains('income') ? incomeText : expenseText);
          final parsedAmount = parseAmount(rawAmount);
          final amount = parsedAmount?.abs();
          final note = value(headers, row, ['memo', 'notes', 'note', 'description', 'remark', 'comment', 'details']);
          var type = '';
          if (['income', 'credit', 'deposit', 'earning', 'received', 'money in', 'cash in'].contains(rawType)) type = 'Income';
          if (['expense', 'debit', 'withdrawal', 'spending', 'paid', 'money out', 'cash out'].contains(rawType)) type = 'Expense';
          if (['transfer', 'fund transfer', 'internal transfer'].contains(rawType)) type = 'Transfer';
          if (type.isEmpty) {
            final hasIncome = incomeText.isNotEmpty && (parseAmount(incomeText) ?? 0) != 0;
            final hasExpense = expenseText.isNotEmpty && (parseAmount(expenseText) ?? 0) != 0;
            if (hasIncome && !hasExpense) type = 'Income';
            if (hasExpense && !hasIncome) type = 'Expense';
          }
          if (type.isEmpty && parsedAmount != null && parsedAmount < 0) type = 'Expense';

          final loanRaw = rawType.replaceAll('_', ' ').trim();
          final isLoanGiven = recordType == 'loans' && value(headers, row, ['loan_type']).toLowerCase() == 'given' ||
              ['loan given', 'given', 'lend', 'lent', 'money lent'].contains(loanRaw);
          final isLoanTaken = recordType == 'loans' && value(headers, row, ['loan_type']).toLowerCase() == 'taken' ||
              ['loan taken', 'taken', 'borrow', 'borrowed', 'money borrowed'].contains(loanRaw);
          final repaymentDirection = value(headers, row, ['repayment type', 'direction', 'loan direction', 'loan_type']).toLowerCase();
          final isRepaymentMade = repaymentDirection == 'taken' || repaymentDirection == 'made' ||
              ['loan repayment made', 'repayment made', 'make repayment', 'paid repayment', 'loan paid'].contains(loanRaw);
          final isRepaymentReceived = (recordType == 'loan_repayments' && !isRepaymentMade && repaymentDirection != 'taken') ||
              ['loan repayment received', 'repayment received', 'receive repayment', 'received repayment', 'loan received'].contains(loanRaw);
          final isIncrease = recordType == 'loan_adjustments' ||
              ['loan increase', 'increase', 'interest', 'loan interest'].contains(loanRaw);
          final isAsset = recordType == 'assets' || loanRaw == 'asset' || loanRaw == 'fixed asset';

          if (isLoanGiven || isLoanTaken) {
            if (date == null || amount == null || amount <= 0) { skipped++; continue; }
            final loanType = isLoanTaken ? 'taken' : 'given';
            final partyName = value(headers, row, ['party', 'party name', 'contact', 'person']);
            final existingParty = await db.query('parties', columns: ['currency'], where: 'LOWER(name)=LOWER(?)', whereArgs: [partyName], limit: 1);
            final partyCurrency = currencyRaw.isEmpty && existingParty.isNotEmpty
                ? (existingParty.first['currency']?.toString() ?? 'PKR').toUpperCase()
                : currency;
            final partyId = await getPartyId(partyName, partyCurrency, row);
            final walletName = value(headers, row, ['wallet', 'account', 'wallet name']);
            final walletId = await findOptionalWalletId(walletName, partyCurrency, minimumBalance: loanType == 'given' ? amount : 0);
            final newId = await LoansService.addLoan(LoansModel(
              partyId: partyId,
              loanType: loanType,
              amount: amount,
              remainingAmount: parseAmount(value(headers, row, ['remaining amount', 'remaining_amount', 'outstanding']))?.clamp(0, amount).toDouble() ?? amount,
              walletId: walletId,
              currency: partyCurrency,
              lendingDate: date.toIso8601String().split('T').first,
              dueDate: parseDate(value(headers, row, ['due date', 'due_date']))?.toIso8601String().split('T').first,
              description: value(headers, row, ['description', 'title']),
              notes: note,
              createdAt: DateTime.now().toIso8601String(),
            ));
            final oldId = int.tryParse(value(headers, row, ['id', 'loan id', 'loan_id']));
            if (oldId != null) importedLoanIds[oldId] = newId;
            imported++;
            continue;
          }

          if (isRepaymentReceived || isRepaymentMade) {
            if (date == null || amount == null || amount <= 0) { skipped++; continue; }
            final partyName = value(headers, row, ['party', 'party name', 'contact']);
            final partyRows = await db.query('parties', columns: ['id'], where: 'LOWER(name)=LOWER(?)', whereArgs: [partyName], limit: 1);
            if (partyRows.isEmpty) throw Exception('Create or import the party before its repayments.');
            final oldLoanId = int.tryParse(value(headers, row, ['loan_id', 'loan id']));
            final mappedId = oldLoanId == null ? null : importedLoanIds[oldLoanId];
            final expectedType = isRepaymentReceived ? 'given' : 'taken';
            final loans = mappedId != null
                ? await db.query('loans', where: 'id=?', whereArgs: [mappedId], limit: 1)
                : await db.query('loans', where: "party_id=? AND loan_type=? AND COALESCE(source_type, '')=''", whereArgs: [partyRows.first['id'], expectedType], orderBy: 'id DESC');
            final eligible = loans.where((loan) => ((loan['remaining_amount'] as num?)?.toDouble() ?? 0) >= amount).toList();
            if (eligible.isEmpty) throw Exception('No open matching loan found for repayment.');
            final walletName = value(headers, row, ['wallet', 'account', 'wallet name']);
            if (walletName.isEmpty) throw Exception('Repayment wallet is required.');
            final walletId = await getWallet(db, walletName, currency);
            final walletRows = await db.query('wallets', columns: ['currency'], where: 'id=?', whereArgs: [walletId], limit: 1);
            final walletCurrency = walletRows.first['currency']?.toString().toUpperCase() ?? currency;
            final walletAmount = parseAmount(value(headers, row, ['wallet amount', 'wallet_amount'])) ?? amount;
            await LoansService.addRepayment(RepaymentModel(
              loanId: (eligible.first['id'] as num).toInt(),
              amount: amount,
              walletId: walletId,
              repaymentDate: date.toIso8601String().split('T').first,
              notes: note,
              createdAt: DateTime.now().toIso8601String(),
              walletCurrency: walletCurrency,
              walletAmount: walletAmount,
              exchangeRate: parseAmount(value(headers, row, ['exchange rate', 'exchange_rate'])) ?? 1,
              isManualRate: value(headers, row, ['is manual rate', 'is_manual_rate']) == '1',
              rateSource: value(headers, row, ['rate source', 'rate_source']).isEmpty ? 'Imported' : value(headers, row, ['rate source', 'rate_source']),
              baseCurrencyAtTime: value(headers, row, ['base currency at time', 'base_currency_at_time']).isEmpty ? 'PKR' : value(headers, row, ['base currency at time', 'base_currency_at_time']),
              baseExchangeRate: parseAmount(value(headers, row, ['base exchange rate', 'base_exchange_rate'])),
              baseConvertedAmount: parseAmount(value(headers, row, ['base converted amount', 'base_converted_amount'])),
              baseRateSource: value(headers, row, ['base rate source', 'base_rate_source']).isEmpty ? 'Imported' : value(headers, row, ['base rate source', 'base_rate_source']),
            ));
            imported++;
            continue;
          }

          if (isIncrease) {
            if (date == null || amount == null || amount <= 0) { skipped++; continue; }
            final partyName = value(headers, row, ['party', 'party name', 'contact']);
            final partyRows = await db.query('parties', columns: ['id'], where: 'LOWER(name)=LOWER(?)', whereArgs: [partyName], limit: 1);
            if (partyRows.isEmpty) throw Exception('Party is required for a loan adjustment.');
            final oldLoanId = int.tryParse(value(headers, row, ['loan_id', 'loan id']));
            final mappedId = oldLoanId == null ? null : importedLoanIds[oldLoanId];
            final loanType = value(headers, row, ['loan type', 'loan_type']).toLowerCase().contains('taken') ? 'taken' : 'given';
            final loans = mappedId != null
                ? await db.query('loans', where: 'id=?', whereArgs: [mappedId], limit: 1)
                : await db.query('loans', where: "party_id=? AND loan_type=? AND COALESCE(source_type, '')=''", whereArgs: [partyRows.first['id'], loanType], orderBy: 'id DESC', limit: 1);
            if (loans.isEmpty) throw Exception('Related loan not found.');
            final action = loanRaw.contains('interest') || value(headers, row, ['action type', 'action_type']).toLowerCase() == 'interest' ? 'interest' : 'increase';
            final walletName = value(headers, row, ['wallet', 'account', 'wallet name']);
            final walletId = action == 'interest' ? 0 : await findOptionalWalletId(walletName, currency, minimumBalance: amount);
            await LoansService.addLoanAdjustment(
              loanId: (loans.first['id'] as num).toInt(),
              actionType: action,
              amount: amount,
              walletId: walletId,
              actionDate: date.toIso8601String().split('T').first,
              notes: note,
            );
            imported++;
            continue;
          }

          if (isAsset) {
            if (date == null || amount == null || amount <= 0) { skipped++; continue; }
            final paymentType = value(headers, row, ['payment type', 'payment_type']).toLowerCase() == 'loan' ? 'Loan' : 'Wallet';
            final assetCurrency = currency;
            int assetWalletId = 0;
            int? assetPartyId;
            if (paymentType == 'Loan') {
              assetPartyId = await getPartyId(value(headers, row, ['party', 'party name', 'seller']), assetCurrency, row);
            } else {
              final walletName = value(headers, row, ['wallet', 'account', 'wallet name']);
              if (walletName.isEmpty) throw Exception('Asset wallet is required.');
              assetWalletId = await getWallet(db, walletName, assetCurrency);
            }
            final assetName = value(headers, row, ['name', 'asset', 'asset name', 'item']);
            final assetService = AssetsService();
            final assetId = await assetService.addAssetWithAttachments(AssetsModel(
              name: assetName,
              AssetType: value(headers, row, ['asset type', 'asset_type', 'category']).isEmpty ? 'Other' : value(headers, row, ['asset type', 'asset_type', 'category']),
              purchasePrice: amount,
              currentValue: parseAmount(value(headers, row, ['current value', 'current_value', 'valuation'])) ?? amount,
              purchaseDate: date,
              walletId: assetWalletId,
              paymentType: paymentType,
              partyId: assetPartyId,
              currency: assetCurrency,
              description: value(headers, row, ['description']),
              notes: note,
              includeInConsolidatedBalance: ['1', 'true', 'yes'].contains(value(headers, row, ['include in consolidated balance', 'include_in_consolidated_balance']).toLowerCase()),
              createdAt: DateTime.now(),
            ), const []);
            final sold = ['1', 'true', 'yes'].contains(value(headers, row, ['is sold', 'is_sold']).toLowerCase());
            if (sold) {
              final salePrice = parseAmount(value(headers, row, ['sale price', 'sale_price']));
              final saleDate = parseDate(value(headers, row, ['sale date', 'sale_date']));
              if (salePrice == null || saleDate == null) throw Exception('Sold asset requires sale price and date.');
              final saleLoan = value(headers, row, ['sale payment type', 'sale_payment_type']).toLowerCase() == 'loan';
              int saleWalletId = 0;
              int? buyerPartyId;
              if (saleLoan) {
                buyerPartyId = await getPartyId(value(headers, row, ['sale party', 'sale_party', 'buyer']), assetCurrency, row);
              } else {
                final saleWalletName = value(headers, row, ['sale wallet', 'sale_wallet']);
                if (saleWalletName.isEmpty) throw Exception('Sale wallet is required.');
                saleWalletId = await getWallet(db, saleWalletName, assetCurrency);
              }
              await assetService.sellAsset(
                assetId: assetId,
                salePrice: salePrice,
                saleDate: saleDate,
                saleWalletId: saleWalletId,
                paymentType: saleLoan ? 'Loan' : 'Wallet',
                partyId: buyerPartyId,
                walletAmount: parseAmount(value(headers, row, ['sale wallet amount', 'sale_wallet_amount'])),
                walletCurrency: value(headers, row, ['sale wallet currency', 'sale_wallet_currency']).isEmpty ? assetCurrency : value(headers, row, ['sale wallet currency', 'sale_wallet_currency']),
                exchangeRate: parseAmount(value(headers, row, ['sale exchange rate', 'sale_exchange_rate'])) ?? 1,
                isManualRate: value(headers, row, ['sale is manual rate', 'sale_is_manual_rate']) == '1',
              );
            }
            imported++;
            continue;
          }

          if (recordType.contains('report')) { skipped++; continue; }
          if (type.isEmpty || date == null || amount == null || amount <= 0) { skipped++; continue; }
          final walletName = value(headers, row, ['wallet', 'account', 'account name', 'wallet name', 'account title', 'payment account']);
          if (currencyRaw.isEmpty && walletName.isNotEmpty) {
            final existingWallet = await db.query('wallets', columns: ['currency'], where: 'LOWER(name)=LOWER(?)', whereArgs: [walletName], limit: 1);
            if (existingWallet.isNotEmpty) currency = (existingWallet.first['currency']?.toString() ?? 'PKR').toUpperCase();
          }
          final walletId = await getWallet(db, walletName, currency);
          int? destinationId;
          if (type == 'Transfer') {
            final destName = value(headers, row, ['destination wallet', 'to wallet', 'to account', 'transfer to']);
            if (destName.isEmpty) { skipped++; continue; }
            destinationId = await getWallet(db, destName, currency);
          }
          final category = value(headers, row, ['category', 'subcategory', 'category name', 'expense category', 'income category']);
          final duplicate = await db.query('transactions',
            columns: ['id'],
            where: "type = ? AND amount = ? AND wallet_id = ? AND date LIKE ? AND COALESCE(note, '') = ?",
            whereArgs: [type, amount, walletId, date.toIso8601String().split('T').first + '%', note], limit: 1);
          if (duplicate.isNotEmpty) { skipped++; continue; }
          if (category.isNotEmpty && type != 'Transfer') {
            final list = await CategoryService.getCategoryMaps(type);
            if (!list.any((x) => x['name'].toString().toLowerCase() == category.toLowerCase())) {
              list.add({'name': category, 'icon': Icons.category_outlined.codePoint});
              await CategoryService.saveCategoryMaps(type, list);
            }
          }
          await db.transaction((txn) async {
            await TransactionsService.createModuleLedgerEntry(txn,
              type: type, amount: amount, walletId: walletId,
              toWalletId: destinationId, category: category, note: note,
              date: date.toIso8601String());
          });
          imported++;
        } catch (_) { skipped++; }
      }
      message('Imported $imported record(s); $skipped skipped. Transactions, wallets, parties, categories, loans, repayments and assets were mapped to their My Finance sections where the source file contained the required details.');
    } catch (e) { message('Import failed: ' + e.toString()); }
    finally { if (mounted) setState(() => busy = false); }
  }

  void message(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Import from Other Apps')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 16, AppPagePadding.defaultHorizontal, 24),
        children: [
          Card(child: Padding(padding: const EdgeInsets.all(16), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.auto_awesome_rounded, color: colors.primary, size: 26),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Automatic file recognition', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 5),
              Text('Choose a CSV or Excel export. My Finance detects common column names, dates, transaction types, currencies, wallets and categories, then organizes supported records.', style: Theme.of(context).textTheme.bodySmall),
            ])),
          ]))),
          const SizedBox(height: 14),
          Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(fileName.isEmpty ? 'No file selected' : fileName, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 7),
            Text('Detected format: ' + detected),
            if (rowCount > 0) ...[
              const SizedBox(height: 6),
              Text('Rows found: ' + rowCount.toString()),
              const SizedBox(height: 6),
              Text('Columns: ' + shownHeaders.join(', '), style: Theme.of(context).textTheme.bodySmall),
            ],
            const SizedBox(height: 12),
            SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: busy ? null : chooseFile, icon: const Icon(Icons.attach_file), label: const Text('Choose CSV / Excel File'))),
          ]))),
          const SizedBox(height: 12),
          SizedBox(height: 48, child: FilledButton.icon(onPressed: busy ? null : importFile, icon: const Icon(Icons.move_to_inbox_outlined), label: const Text('Import and Organize Records'))),
          const SizedBox(height: 10),
          Text('Supported: Income, Expense, Transfer, Wallets, Parties, Categories, Loans Given/Taken, Repayments, Loan Increase/Interest and Assets. Source columns are detected automatically; linked records require matching party, wallet and loan details. Unsupported or incomplete rows are skipped.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
        ],
      ),
    );
  }
}
