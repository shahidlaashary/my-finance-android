import 'dart:convert';
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:my_finance/core/database/database_manager.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/finance/services/category_service.dart';
import 'package:my_finance/modules/finance/services/transactions_service.dart';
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
    final h = rows.first.map(norm).toSet();
    if (!h.contains('date') || !h.contains('amount')) throw Exception('Date and Amount columns were not detected.');
    detected = h.contains('wallet') || h.contains('account') ? 'Money Manager / compatible finance CSV' : 'Generic finance CSV / Excel';
    rowCount = rows.length - 1;
    shownHeaders = rows.first;
    selectedRows = rows;
    return rows;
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
    try {
      final rows = selectedRows.isNotEmpty ? selectedRows : await readFile();
      if (rows.isEmpty) return;
      final headers = rows.first.map(norm).toList();
      final db = DatabaseManager.instance.database;
      for (final row in rows.skip(1)) {
        try {
          final rawType = value(headers, row, ['type', 'transaction type', 'income/expense', 'income expense', 'transactiontype']).toLowerCase();
          var type = '';
          if (['income', 'credit', 'deposit', 'earning', 'received', 'money in', 'cash in'].contains(rawType)) type = 'Income';
          if (['expense', 'debit', 'withdrawal', 'spending', 'paid', 'money out', 'cash out'].contains(rawType)) type = 'Expense';
          if (['transfer', 'fund transfer', 'internal transfer'].contains(rawType)) type = 'Transfer';
          final incomeText = value(headers, row, ['income', 'credit amount', 'money in']);
          final expenseText = value(headers, row, ['expense', 'debit amount', 'money out']);
          if (type.isEmpty) {
            final income = incomeText.isNotEmpty && (parseAmount(incomeText) ?? 0) != 0;
            final expense = expenseText.isNotEmpty && (parseAmount(expenseText) ?? 0) != 0;
            if (income && !expense) type = 'Income';
            if (expense && !income) type = 'Expense';
          }
          final date = parseDate(value(headers, row, ['date', 'transaction date', 'entry date', 'time', 'datetime']));
          final amountText = value(headers, row, ['amount', 'value', 'transaction amount', 'sum']);
          final rawAmount = amountText.isNotEmpty ? amountText : (type == 'Income' ? incomeText : expenseText);
          final parsedAmount = parseAmount(rawAmount);
          if (type.isEmpty && parsedAmount != null && parsedAmount < 0) type = 'Expense';
          final amount = parsedAmount?.abs();
          if (type.isEmpty || date == null || amount == null || amount <= 0) { skipped++; continue; }
          final currencyRaw = value(headers, row, ['currency', 'currency code', 'currency name', 'ccy']);
          final currency = currencyRaw.isEmpty ? 'PKR' : currencyRaw.toUpperCase();
          final walletName = value(headers, row, ['wallet', 'account', 'account name', 'wallet name', 'account title', 'payment account']);
          final walletId = await getWallet(db, walletName, currency);
          int? destinationId;
          if (type == 'Transfer') {
            final destName = value(headers, row, ['destination wallet', 'to wallet', 'to account', 'transfer to']);
            if (destName.isEmpty) { skipped++; continue; }
            destinationId = await getWallet(db, destName, currency);
          }
          final category = value(headers, row, ['category', 'subcategory', 'category name', 'expense category', 'income category']);
          final note = value(headers, row, ['memo', 'notes', 'note', 'description', 'remark', 'comment', 'details']);
          final dateText = date.toIso8601String().split('T').first;
          final duplicate = await db.query('transactions',
            columns: ['id'],
            where: 'type = ? AND amount = ? AND wallet_id = ? AND date LIKE ? AND COALESCE(note, \'\') = ?',
            whereArgs: [type, amount, walletId, dateText + '%', note], limit: 1);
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
      message('Imported ' + imported.toString() + ' record(s); ' + skipped.toString() + ' skipped. Wallets and categories were matched or created automatically.');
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
          Text('Supported currently: Income, Expense and Transfer. Wallets and categories are matched or created automatically. Loan, asset and report formats need their own app-specific mapping and will not be imported as transactions.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
        ],
      ),
    );
  }
}
