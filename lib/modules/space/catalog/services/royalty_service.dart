import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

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

  Future<List<Map<String, Object?>>> payableRecords() async =>
      (await _db).query('royalty_payable', orderBy: 'created_at DESC');

  Future<List<Map<String, Object?>>> allRecords() async {
    final received = await receivedRecords();
    final payable = await payableRecords();
    return [
      ...received.map((row) => <String, Object?>{...row, 'record_type': 'received'}),
      ...payable.map((row) => <String, Object?>{...row, 'record_type': 'payable'}),
    ]..sort((a, b) => (b['created_at']?.toString() ?? '').compareTo(a['created_at']?.toString() ?? ''));
  }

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

  Future<String> createPayable({
    String? receivedId,
    required String recipientType,
    required String recipientId,
    required String recipientName,
    required String assetType,
    required String assetId,
    required String assetName,
    required double sharePercent,
    required double payableAmount,
    required String currencyCode,
    String? notes,
  }) async {
    final recipient = recipientName.trim();
    final type = recipientType.trim().toLowerCase();
    final recipientKey = recipientId.trim();
    final asset = assetType.trim().toLowerCase();
    final assetKey = assetId.trim();
    final currency = currencyCode.trim().toUpperCase();
    if (recipient.isEmpty || recipientKey.isEmpty || !{'artist', 'label', 'rights_holder'}.contains(type) ||
        asset.isEmpty || assetKey.isEmpty || assetName.trim().isEmpty || currency.length != 3) {
      throw ArgumentError('Recipient, catalog asset and currency are required.');
    }
    if (!sharePercent.isFinite || sharePercent <= 0 || sharePercent > 100 ||
        !payableAmount.isFinite || payableAmount <= 0) {
      throw ArgumentError('Enter a valid share percentage and payable amount.');
    }
    final db = await _db;
    if (receivedId != null && receivedId.isNotEmpty) {
      final linked = await db.query('royalty_received', columns: ['id', 'currency_code'],
          where: 'id = ?', whereArgs: [receivedId], limit: 1);
      if (linked.isEmpty) throw ArgumentError('The linked received royalty record was not found.');
      if (linked.first['currency_code']?.toString().toUpperCase() != currency) {
        throw ArgumentError('The payable currency must match the linked received royalty currency.');
      }
    }
    final id = _id('royalty_payable');
    await db.insert('royalty_payable', {
      'id': id, 'received_id': receivedId?.isEmpty == true ? null : receivedId,
      'recipient_type': type, 'recipient_id': recipientKey, 'recipient_name': recipient,
      'asset_type': asset, 'asset_id': assetKey, 'asset_name': assetName.trim(),
      'share_percent': sharePercent, 'payable_amount': payableAmount,
      'paid_amount': 0.0, 'remaining_amount': payableAmount,
      'currency_code': currency, 'status': 'pending', 'notes': notes?.trim(),
      'created_at': _now(), 'updated_at': _now(),
    });
    return id;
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

  Future<void> updatePayable({
    required String id,
    String? receivedId,
    required String recipientType,
    required String recipientId,
    required String recipientName,
    required String assetType,
    required String assetId,
    required String assetName,
    required double sharePercent,
    required double payableAmount,
    required String currencyCode,
    String? notes,
  }) async {
    final db = await _db;
    final rows = await db.query('royalty_payable', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) throw ArgumentError('Payable royalty record was not found.');
    final paid = (rows.first['paid_amount'] as num).toDouble();
    final currency = currencyCode.trim().toUpperCase();
    final recipient = recipientName.trim();
    final type = recipientType.trim().toLowerCase();
    final recipientKey = recipientId.trim();
    if (recipient.isEmpty || recipientKey.isEmpty || !{'artist', 'label', 'rights_holder'}.contains(type) ||
        assetType.trim().isEmpty || assetId.trim().isEmpty ||
        assetName.trim().isEmpty || currency.length != 3 || !sharePercent.isFinite ||
        sharePercent <= 0 || sharePercent > 100 || !payableAmount.isFinite || payableAmount < paid) {
      throw ArgumentError('Enter valid payable details. Total payable cannot be lower than amounts already paid.');
    }
    if (receivedId != null && receivedId.isNotEmpty) {
      final linked = await db.query('royalty_received', columns: ['id', 'currency_code'], where: 'id = ?', whereArgs: [receivedId], limit: 1);
      if (linked.isEmpty) throw ArgumentError('The linked received royalty record was not found.');
      if (linked.first['currency_code']?.toString().toUpperCase() != currency) {
        throw ArgumentError('The payable currency must match the linked received royalty currency.');
      }
    }
    final remaining = payableAmount - paid;
    await db.update('royalty_payable', {
      'received_id': receivedId?.isEmpty == true ? null : receivedId,
      'recipient_type': type, 'recipient_id': recipientKey, 'recipient_name': recipient,
      'asset_type': assetType.trim().toLowerCase(), 'asset_id': assetId.trim(),
      'asset_name': assetName.trim(), 'share_percent': sharePercent,
      'payable_amount': payableAmount, 'remaining_amount': remaining,
      'currency_code': currency, 'status': remaining <= 0.000001 ? 'paid' : paid > 0 ? 'partial' : 'pending',
      'notes': notes?.trim(), 'updated_at': _now(),
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> addPayment({
    required String payableId,
    required double amount,
    required String paymentDate,
    required int walletId,
    String? reference,
    String? notes,
  }) async {
    if (!amount.isFinite || amount <= 0) throw ArgumentError('Enter a valid payout amount.');
    final date = DateTime.tryParse(paymentDate);
    if (date == null) throw ArgumentError('Enter a valid payment date.');
    final db = await _db;
    final rows = await db.query('royalty_payable',
        where: 'id = ?', whereArgs: [payableId], limit: 1);
    if (rows.isEmpty) throw ArgumentError('Payable royalty record was not found.');
    final record = rows.first;
    final currency = record['currency_code'].toString().toUpperCase();
    await _validateWallet(walletId, currency);
    final remaining = (record['remaining_amount'] as num).toDouble();
    if (amount > remaining + 0.000001) throw ArgumentError('Payout cannot exceed the remaining payable balance.');
    final walletRows = await WalletService.getWallets();
    final selectedWallet = walletRows.where((row) => (row['id'] as num).toInt() == walletId).toList();
    final walletName = selectedWallet.isEmpty ? 'Wallet' : (selectedWallet.first['name'] ?? 'Wallet').toString();
    final transactionId = await TransactionsService.addTransaction(
      type: 'Expense', amount: amount, walletId: walletId,
      category: 'Royalty Payout',
      note: 'Royalty payout to ${record['recipient_name']} • ${record['asset_name']}',
      date: paymentDate,
    );
    try {
      await db.transaction((txn) async {
        final paidBefore = (record['paid_amount'] as num).toDouble();
        final totalPayable = (record['payable_amount'] as num).toDouble();
        final paid = paidBefore + amount;
        final left = totalPayable - paid;
        final paymentId = _id('royalty_payment');
        final receiptNumber = 'RCP-${DateTime.now().microsecondsSinceEpoch}';
        await txn.insert('royalty_payments', {
          'id': paymentId, 'payable_id': payableId,
          'amount': amount, 'payment_date': paymentDate, 'wallet_id': walletId,
          'transaction_id': transactionId, 'reference': reference?.trim(),
          'notes': notes?.trim(), 'receipt_number': receiptNumber,
          'recipient_type': record['recipient_type'],
          'recipient_name': record['recipient_name'],
          'asset_name': record['asset_name'],
          'wallet_name': walletName,
          'total_payable': totalPayable, 'paid_before': paidBefore,
          'remaining_after': left < 0.000001 ? 0.0 : left,
          'created_at': _now(),
        });
        await txn.update('royalty_payable', {
          'paid_amount': paid, 'remaining_amount': left < 0.000001 ? 0.0 : left,
          'status': left < 0.000001 ? 'paid' : 'partial', 'updated_at': _now(),
        }, where: 'id = ?', whereArgs: [payableId]);
      });
    } catch (_) {
      await TransactionsService.deleteTransaction(transactionId);
      rethrow;
    }
  }

  Future<List<Map<String, Object?>>> payments(String payableId) async =>
      (await _db).query('royalty_payments', where: 'payable_id = ?', whereArgs: [payableId],
          orderBy: 'payment_date DESC, created_at DESC');

  Future<List<Map<String, Object?>>> allPayments() async =>
      (await _db).rawQuery('''
        SELECT p.*, r.currency_code
        FROM royalty_payments p
        INNER JOIN royalty_payable r ON r.id = p.payable_id
        ORDER BY p.payment_date DESC, p.created_at DESC
      ''');

  Future<void> deleteRecord(Map<String, Object?> record) async {
    final db = await _db;
    final id = record['id'].toString();
    if (record['record_type'] == 'received') {
      final linked = await db.query('royalty_payable', columns: ['id'],
          where: 'received_id = ?', whereArgs: [id], limit: 1);
      if (linked.isNotEmpty) throw StateError('This received royalty has linked artist payables. Delete or unlink those records first.');
      final rows = await db.query('royalty_received',
          where: 'id = ?', whereArgs: [id], limit: 1);
      if (rows.isNotEmpty && rows.first['transaction_id'] != null) {
        await TransactionsService.deleteTransaction((rows.first['transaction_id'] as num).toInt());
      }
      if (rows.isNotEmpty && rows.first['statement_path'] != null) {
        try { await File(rows.first['statement_path'].toString()).delete(); } catch (_) {}
      }
      await db.delete('royalty_received', where: 'id = ?', whereArgs: [id]);
      return;
    }
    final payments = await db.query('royalty_payments', where: 'payable_id = ?', whereArgs: [id]);
    if (payments.isNotEmpty) throw StateError('This payable has payout history. Keep the record to preserve its finance transactions.');
    await db.delete('royalty_payable', where: 'id = ?', whereArgs: [id]);
  }
}
