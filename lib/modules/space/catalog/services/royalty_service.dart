import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:my_finance/modules/space/services/my_space_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'package:my_finance/modules/finance/services/transactions_service.dart';

class RoyaltyService {
  RoyaltyService({Future<Database> Function()? databaseProvider})
      : _databaseProvider = databaseProvider ?? (() async => MySpaceService.instance.database);

  final Future<Database> Function() _databaseProvider;
  Future<Database> get _db => _databaseProvider();

  String _id(String prefix) =>
      '$prefix${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(99999)}';
  String _now() => DateTime.now().toUtc().toIso8601String();

  Future<List<Map<String, Object?>>> receivedRecords() async =>
      (await _db).query('royalty_received', orderBy: 'received_date DESC, created_at DESC');

  Future<List<Map<String, Object?>>> allRecords() async =>
      (await receivedRecords()).map((row) => <String, Object?>{...row, 'record_type': 'received'}).toList()
        ..sort((a, b) => (b['created_at']?.toString() ?? '').compareTo(a['created_at']?.toString() ?? ''));

  Future<String?> _copyStatement(String? sourcePath) async {
    if (sourcePath == null || sourcePath.trim().isEmpty) return null;
    final source = File(sourcePath);
    if (!await source.exists()) throw StateError('The selected royalty statement could not be found.');
    final directory = await MySpaceService.instance.filesDirectory;
    final extension = p.extension(sourcePath).isEmpty ? '.pdf' : p.extension(sourcePath);
    final destination = File(p.join(directory.path, 'royalty_statement_${DateTime.now().microsecondsSinceEpoch}$extension'));
    await source.copy(destination.path);
    return destination.path;
  }

  Future<int> _validateWallet(int walletId, String currency) async {
    final wallets = await WalletService.getWallets();
    final matches = wallets.where((row) => (row['id'] as num).toInt() == walletId).toList();
    if (matches.isEmpty) throw ArgumentError('Select a valid wallet.');
    final wallet = matches.first;
    final walletCurrency = (wallet['currency'] ?? 'PKR').toString().toUpperCase();
    if (walletCurrency != currency.toUpperCase()) {
      throw ArgumentError('The selected wallet uses $walletCurrency. Select a $currency wallet so the royalty is recorded without an incorrect conversion.');
    }
    return walletId;
  }

  Future<String> createReceived({
    required String sourceName,
    required String sourceType,
    String? labelName,
    required String periodStart,
    required String periodEnd,
    required String receivedDate,
    required double grossAmount,
    required double deductions,
    required String currencyCode,
    required int walletId,
    String? statementPath,
    String? reference,
    String? notes,
  }) async {
    final source = sourceName.trim();
    final currency = currencyCode.trim().toUpperCase();
    if (source.isEmpty || currency.length != 3) throw ArgumentError('Distributor / publisher and currency are required.');
    if (!{'distributor', 'publisher'}.contains(sourceType)) throw ArgumentError('Select a valid distributor or publisher.');
    if (!grossAmount.isFinite || !deductions.isFinite || grossAmount <= 0 || deductions < 0 || deductions >= grossAmount) {
      throw ArgumentError('Enter valid amounts. Deductions must be less than gross amount.');
    }
    final start = DateTime.tryParse(periodStart);
    final end = DateTime.tryParse(periodEnd);
    final received = DateTime.tryParse(receivedDate);
    if (start == null || end == null || received == null || end.isBefore(start)) {
      throw ArgumentError('Enter a valid royalty period and received date.');
    }
    await _validateWallet(walletId, currency);
    final db = await _db;
    final id = _id('royalty_received');
    final statement = await _copyStatement(statementPath);
    final net = grossAmount - deductions;
    try {
      await db.insert('royalty_received', {
        'id': id,
        'distributor': sourceType == 'distributor' ? source : null,
        'publisher': sourceType == 'publisher' ? source : null,
        'type': sourceType,
        'label_name': labelName?.trim().isEmpty == true ? null : labelName?.trim(),
        'period_start': periodStart, 'period_end': periodEnd, 'received_date': receivedDate,
        'gross_amount': grossAmount, 'deductions': deductions, 'net_amount': net,
        'currency_code': currency, 'wallet_id': walletId, 'statement_path': statement,
        'transaction_id': null, 'reference': reference?.trim(), 'notes': notes?.trim(),
        'created_at': _now(), 'updated_at': _now(),
      });
      final transactionId = await TransactionsService.addTransaction(
        type: 'Income', amount: net, walletId: walletId, category: 'Royalty',
        note: 'Royalty received from $source${(labelName ?? '').trim().isEmpty ? '' : ' • $labelName'}',
        date: receivedDate,
      );
      await db.update('royalty_received', {'transaction_id': transactionId},
          where: 'id = ?', whereArgs: [id]);
      return id;
    } catch (_) {
      await db.delete('royalty_received', where: 'id = ?', whereArgs: [id]);
      if (statement != null) { try { await File(statement).delete(); } catch (_) {} }
      rethrow;
    }
  }

  Future<String> createPaid({
    required String recipientType,
    required String recipientId,
    required String recipientName,
    required double grossAmount,
    required double commissionAmount,
    required String paymentDate,
    required String currencyCode,
    required int walletId,
    String? reference,
    String? notes,
  }) async {
    final recipient = recipientName.trim();
    final type = recipientType.trim().toLowerCase();
    final currency = currencyCode.trim().toUpperCase();
    final date = DateTime.tryParse(paymentDate);
    if (recipient.isEmpty || recipientId.trim().isEmpty ||
        !{'artist', 'label', 'rights_holder'}.contains(type) ||
        currency.length != 3 || date == null || !grossAmount.isFinite || grossAmount <= 0 || !commissionAmount.isFinite || commissionAmount < 0 || commissionAmount >= grossAmount) {
      throw ArgumentError('Enter valid recipient, payment date, amount and currency.');
    }
    final preferences = await SharedPreferences.getInstance();
    final minimumPayout = preferences.getDouble('workspace_royalty_minimum_payout') ?? 0;
    final requireReference = preferences.getBool('workspace_royalty_require_payment_reference') ?? false;
    final roundingDecimals = preferences.getInt('workspace_royalty_rounding_decimals') ?? 2;
    final roundedGross = double.parse(grossAmount.toStringAsFixed(roundingDecimals));
    final roundedCommission = double.parse(commissionAmount.toStringAsFixed(roundingDecimals));
    if (roundedGross <= 0 || roundedCommission < 0 || roundedCommission >= roundedGross) {
      throw ArgumentError('Rounded gross amount must remain positive and commission must be lower than gross after rounding.');
    }
    final netPaidForValidation = roundedGross - roundedCommission;
    if (minimumPayout > 0 && netPaidForValidation < minimumPayout) {
      throw ArgumentError('Net payout is below the configured minimum of $minimumPayout.');
    }
    if (requireReference && (reference == null || reference.trim().isEmpty)) {
      throw ArgumentError('A payment reference is required.');
    }
    await _validateWallet(walletId, currency);
    final walletRows = await WalletService.getWallets();
    final wallet = walletRows.firstWhere((row) => (row['id'] as num).toInt() == walletId);
    final walletName = (wallet['name'] ?? 'Wallet').toString();
    final netPaid = roundedGross - roundedCommission;
    final transactionId = await TransactionsService.addTransaction(
      type: 'Expense', amount: netPaid, walletId: walletId,
      category: 'Royalty Payout',
      note: 'Royalty paid to $recipient (${type.replaceAll('_', ' ')})', date: paymentDate,
    );
    final id = _id('royalty_payment');
    final now = DateTime.now();
    final dateCode = (now.year % 100).toString().padLeft(2, '0') + now.month.toString().padLeft(2, '0') + now.day.toString().padLeft(2, '0');
    final generatedReceiptNumber = 'SL-' + dateCode + '-' + Random.secure().nextInt(100000).toString().padLeft(5, '0');
    final suppliedReference = reference?.trim() ?? '';
    final receiptNumber = suppliedReference.startsWith('SL-') ? suppliedReference : generatedReceiptNumber;
    try {
      await (await _db).insert('royalty_payments', {
        'id': id, 'amount': netPaid, 'gross_amount': roundedGross, 'commission_amount': roundedCommission, 'payment_date': paymentDate,
        'wallet_id': walletId, 'transaction_id': transactionId,
        'reference': reference?.trim(), 'notes': notes?.trim(),
        'receipt_number': receiptNumber, 'recipient_type': type,
        'recipient_id': recipientId.trim(), 'recipient_name': recipient,
        'wallet_name': walletName,
        'currency_code': currency, 'created_at': _now(),
      });
      return id;
    } catch (_) {
      await TransactionsService.deleteTransaction(transactionId);
      rethrow;
    }
  }

  Future<List<Map<String, Object?>>> allPayments() async =>
      (await _db).query('royalty_payments', orderBy: 'payment_date DESC, created_at DESC');

  Future<void> updatePaid({
    required String id,
    required String recipientType,
    required String recipientId,
    required String recipientName,
    required double grossAmount,
    required double commissionAmount,
    required String paymentDate,
    required String currencyCode,
    required int walletId,
    String? reference,
    String? notes,
  }) async {
    final db = await _db;
    final rows = await db.query('royalty_payments', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) throw ArgumentError('Paid royalty record was not found.');
    final currency = currencyCode.trim().toUpperCase();
    final date = DateTime.tryParse(paymentDate);
    final type = recipientType.trim().toLowerCase();
    if (recipientName.trim().isEmpty || recipientId.trim().isEmpty ||
        !{'artist', 'label', 'rights_holder'}.contains(type) ||
        currency.length != 3 ||
        date == null || !grossAmount.isFinite || grossAmount <= 0 || !commissionAmount.isFinite || commissionAmount < 0 || commissionAmount >= grossAmount) {
      throw ArgumentError('Enter valid recipient, payment date, amount and currency.');
    }
    final preferences = await SharedPreferences.getInstance();
    final minimumPayout = preferences.getDouble('workspace_royalty_minimum_payout') ?? 0;
    final requireReference = preferences.getBool('workspace_royalty_require_payment_reference') ?? false;
    final roundingDecimals = preferences.getInt('workspace_royalty_rounding_decimals') ?? 2;
    final roundedGross = double.parse(grossAmount.toStringAsFixed(roundingDecimals));
    final roundedCommission = double.parse(commissionAmount.toStringAsFixed(roundingDecimals));
    if (roundedGross <= 0 || roundedCommission < 0 || roundedCommission >= roundedGross) {
      throw ArgumentError('Rounded gross amount must remain positive and commission must be lower than gross after rounding.');
    }
    final netPaidForValidation = roundedGross - roundedCommission;
    if (minimumPayout > 0 && netPaidForValidation < minimumPayout) {
      throw ArgumentError('Net payout is below the configured minimum of $minimumPayout.');
    }
    if (requireReference && (reference == null || reference.trim().isEmpty)) {
      throw ArgumentError('A payment reference is required.');
    }
    await _validateWallet(walletId, currency);
    final old = rows.first;
    final transactionId = (old['transaction_id'] as num?)?.toInt();
    if (transactionId == null) throw StateError('The linked expense transaction is missing.');
    final walletRows = await WalletService.getWallets();
    final wallet = walletRows.firstWhere((row) => (row['id'] as num).toInt() == walletId);
    final netPaid = roundedGross - roundedCommission;
    await TransactionsService.updateTransaction(
      id: transactionId, type: 'Expense', amount: netPaid, walletId: walletId,
      category: 'Royalty Payout',
      note: 'Royalty paid to ${recipientName.trim()} (${type.replaceAll('_', ' ')})',
      date: paymentDate,
    );
    await db.update('royalty_payments', {
      'amount': netPaid, 'gross_amount': roundedGross, 'commission_amount': roundedCommission, 'payment_date': paymentDate,
      'reference': reference?.trim(), 'notes': notes?.trim(),
      'recipient_type': type, 'recipient_id': recipientId.trim(),
      'recipient_name': recipientName.trim(),
      'wallet_name': (wallet['name'] ?? 'Wallet').toString(),
      'currency_code': currency,
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deletePayment(Map<String, Object?> payment) async {
    final db = await _db;
    final id = payment['id'].toString();
    final rows = await db.query('royalty_payments', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isNotEmpty && rows.first['transaction_id'] != null) {
      await TransactionsService.deleteTransaction((rows.first['transaction_id'] as num).toInt());
    }
    await db.delete('royalty_payments', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> updateReceived({
    required String id,
    required String sourceName,
    required String sourceType,
    String? labelName,
    required String periodStart,
    required String periodEnd,
    required String receivedDate,
    required double grossAmount,
    required double deductions,
    required String currencyCode,
    required int walletId,
    String? statementPath,
    String? reference,
    String? notes,
  }) async {
    final db = await _db;
    final rows = await db.query('royalty_received', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) throw ArgumentError('Received royalty record was not found.');
    final old = rows.first;
    final currency = currencyCode.trim().toUpperCase();
    if (sourceName.trim().isEmpty || !{'distributor', 'publisher'}.contains(sourceType) ||
        currency.length != 3 || !grossAmount.isFinite || grossAmount <= 0 ||
        !deductions.isFinite || deductions < 0 || deductions >= grossAmount) {
      throw ArgumentError('Enter valid distributor / publisher royalty details.');
    }
    final start = DateTime.tryParse(periodStart), end = DateTime.tryParse(periodEnd), date = DateTime.tryParse(receivedDate);
    if (start == null || end == null || date == null || end.isBefore(start)) throw ArgumentError('Enter a valid royalty period and received date.');
    await _validateWallet(walletId, currency);
    final oldStatement = old['statement_path']?.toString();
    final newStatement = statementPath == oldStatement ? oldStatement : await _copyStatement(statementPath);
    final net = grossAmount - deductions;
    try {
      final transactionId = (old['transaction_id'] as num?)?.toInt();
      if (transactionId != null) {
        await TransactionsService.updateTransaction(
          id: transactionId, type: 'Income', amount: net, walletId: walletId,
          category: 'Royalty', note: 'Royalty received from ${sourceName.trim()}',
          date: receivedDate,
        );
      } else {
        throw StateError('The linked income transaction is missing. Delete and recreate this received record.');
      }
      await db.update('royalty_received', {
        'distributor': sourceType == 'distributor' ? sourceName.trim() : null,
      'publisher': sourceType == 'publisher' ? sourceName.trim() : null,
      'type': sourceType,
        'label_name': labelName?.trim().isEmpty == true ? null : labelName?.trim(),
        'period_start': periodStart, 'period_end': periodEnd, 'received_date': receivedDate,
        'gross_amount': grossAmount, 'deductions': deductions, 'net_amount': net,
        'currency_code': currency, 'wallet_id': walletId, 'statement_path': newStatement,
        'reference': reference?.trim(), 'notes': notes?.trim(), 'updated_at': _now(),
      }, where: 'id = ?', whereArgs: [id]);
      if (oldStatement != null && oldStatement != newStatement) {
        try { await File(oldStatement).delete(); } catch (_) {}
      }
    } catch (_) {
      if (newStatement != null && newStatement != oldStatement) {
        try { await File(newStatement).delete(); } catch (_) {}
      }
      rethrow;
    }
  }

  Future<void> deleteRecord(Map<String, Object?> record) async {
    final db = await _db;
    final id = record['id'].toString();
    final rows = await db.query('royalty_received', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isNotEmpty && rows.first['transaction_id'] != null) {
      await TransactionsService.deleteTransaction((rows.first['transaction_id'] as num).toInt());
    }
    if (rows.isNotEmpty && rows.first['statement_path'] != null) {
      try { await File(rows.first['statement_path'].toString()).delete(); } catch (_) {}
    }
    await db.delete('royalty_received', where: 'id = ?', whereArgs: [id]);
  }
}
