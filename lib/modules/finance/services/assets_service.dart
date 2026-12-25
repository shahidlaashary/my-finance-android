import 'package:my_finance/core/database/database_manager.dart';
import 'dart:convert';
import 'package:sqflite/sqflite.dart';
import 'package:my_finance/modules/finance/models/assets_model.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:my_finance/core/files/attachment_service.dart';
import 'package:my_finance/core/services/recycle_bin_archive_service.dart';
import 'package:my_finance/modules/finance/services/loans_service.dart';
import 'package:my_finance/modules/parties/services/party_service.dart';
/// Asset records, valuations, sales and their linked finance records manage karta hai.
///
/// Purchase/sale operations coordinate wallet ledger entries and linked loans;
/// related writes must stay inside the caller's SQLite transaction.
class AssetsService {
  /// Check karta hai ke wallet kisi asset ki purchase ya sale mein linked hai ya nahi.
  /// Asset table ki lookup AssetsService khud manage karta hai.
  /// Asset table expose kiye baghair linked loan reference validate karta hai.
  static Future<bool> hasLinkedLoanReference(
    Transaction txn, {
    required int assetId,
    required int loanId,
    required String sourceType,
  }) async {
    if (sourceType != 'asset_purchase' && sourceType != 'asset_sale') {
      return false;
    }
    final rows = await txn.query(
      'assets',
      columns: ['linked_loan_id', 'sale_linked_loan_id'],
      where: 'id = ?',
      whereArgs: [assetId],
      limit: 1,
    );
    if (rows.isEmpty) return false;
    final column = sourceType == 'asset_purchase'
        ? 'linked_loan_id'
        : 'sale_linked_loan_id';
    return (rows.first[column] as num?)?.toInt() == loanId;
  }

  static Future<bool> hasWalletReferences(Transaction txn, int walletId) async {
    final table = await txn.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'assets'",
    );
    if (table.isEmpty) return false;
    final rows = await txn.query(
      'assets',
      columns: ['id'],
      where: 'wallet_id = ? OR sale_wallet_id = ?',
      whereArgs: [walletId, walletId],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<Database> get _database async {
    return DatabaseManager.instance.database;
  }
  Future<Map<int, String>> getAssetNames() async {
    final db = await _database;
    final rows = await db.query('assets', columns: ['id', 'name']);
    return {
      for (final row in rows)
        (row['id'] as num).toInt(): row['name']?.toString() ?? 'Asset',
    };
  }

  Future<void> _createTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS assets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        category TEXT NOT NULL DEFAULT 'Other',
        purchase_price REAL NOT NULL,
        current_value REAL NOT NULL,
        purchase_date TEXT NOT NULL,
        wallet_id INTEGER NOT NULL,
        payment_type TEXT NOT NULL DEFAULT 'Wallet',
        party_id INTEGER,
        currency TEXT NOT NULL DEFAULT 'PKR',
        linked_loan_id INTEGER,
        notes TEXT NOT NULL DEFAULT '',
        is_sold INTEGER NOT NULL DEFAULT 0,
        include_in_consolidated_balance INTEGER NOT NULL DEFAULT 0,
        sale_date TEXT,
        sale_price REAL,
        sale_wallet_id INTEGER,
        sale_wallet_amount REAL,
        sale_wallet_currency TEXT NOT NULL DEFAULT 'PKR',
        sale_exchange_rate REAL NOT NULL DEFAULT 1,
        sale_is_manual_rate INTEGER NOT NULL DEFAULT 0,
        sale_rate_source TEXT NOT NULL DEFAULT 'Unknown',
        sale_base_currency_at_time TEXT,
        sale_base_exchange_rate REAL,
        sale_base_converted_amount REAL,
        sale_base_rate_source TEXT,
        purchase_base_currency_at_time TEXT,
        purchase_base_exchange_rate REAL,
        purchase_base_converted_amount REAL,
        purchase_base_rate_source TEXT,
        sale_payment_type TEXT NOT NULL DEFAULT 'Wallet',
        sale_party_id INTEGER,
        sale_linked_loan_id INTEGER,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_assets_account
      ON assets(wallet_id)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_assets_sold
      ON assets(is_sold)
    ''');
  }
  Future<void> _ensureTables(Database db) async {
    await _createTables(db);
    // Asset ke linked loans LoansService manage karta hai; uska schema bhi wahi initialize kare.
    await LoansService.ensureTables(db);
    await db.execute('CREATE INDEX IF NOT EXISTS idx_assets_linked_loan ON assets(linked_loan_id, sale_linked_loan_id)');
  }
  Future<Map<String, dynamic>> _getWallet(
    Transaction txn,
    int walletId,
  ) async {
    final rows = await txn.query(
      'wallets',
      columns: ['id', 'balance', 'currency'],
      where: 'id = ?',
      whereArgs: [walletId],
      limit: 1,
    );
    if (rows.isEmpty) {
      throw Exception('Selected wallet was not found.');
    }
    return rows.first;
  }
  Future<double> _getBalance(
    Transaction txn,
    int walletId,
  ) async {
    final wallet = await _getWallet(txn, walletId);
    return (wallet['balance'] as num).toDouble();
  }
  /// Transaction ke andar sirf usi transaction handle se currency snapshot read karta hai.
  /// Separate DatabaseManager queries transaction lock ko dobara acquire karne ki koshish
  /// kar sakti hain aur SQLite "database is locked" / timeout ka sabab ban sakti hain.
  Future<Map<String, Object?>> _baseSnapshot(
    Transaction txn,
    String currency,
    double amount,
  ) async {
    final settings = await txn.query(
      'app_settings',
      columns: ['setting_value'],
      where: 'setting_key = ?',
      whereArgs: ['main_currency'],
      limit: 1,
    );
    final base = (settings.isEmpty
            ? 'PKR'
            : settings.first['setting_value']?.toString() ?? 'PKR')
        .toUpperCase();
    final code = currency.trim().toUpperCase();
    if (code == base) {
      return {'currency': base, 'rate': 1.0, 'amount': amount, 'source': 'Same Currency'};
    }

    final automaticRows = await txn.query(
      'exchange_rates',
      columns: ['currency', 'rate'],
      where: 'UPPER(currency) IN (?, ?)',
      whereArgs: [code, base],
    );
    double? rateFor(String target) {
      for (final row in automaticRows) {
        if (row['currency'].toString().toUpperCase() == target) {
          final value = (row['rate'] as num?)?.toDouble();
          if (value != null && value.isFinite && value > 0) return value;
        }
      }
      return null;
    }
    final sourceRate = rateFor(code);
    final baseRate = rateFor(base);
    if (sourceRate != null && baseRate != null && baseRate > 0) {
      final automaticRate = sourceRate / baseRate;
      if (automaticRate.isFinite && automaticRate > 0) {
        return {
          'currency': base,
          'rate': automaticRate,
          'amount': amount * automaticRate,
          'source': 'Automatic',
        };
      }
    }

    final pairRows = await txn.query('manual_currency_pairs');
    final graph = <String, List<MapEntry<String, double>>>{};
    for (final row in pairRows) {
      final from = row['from_currency'].toString().toUpperCase();
      final to = row['to_currency'].toString().toUpperCase();
      final pairRate = (row['rate'] as num?)?.toDouble();
      if (pairRate == null || !pairRate.isFinite || pairRate <= 0) continue;
      graph.putIfAbsent(from, () => []).add(MapEntry(to, pairRate));
      graph.putIfAbsent(to, () => []).add(MapEntry(from, 1 / pairRate));
    }
    final queue = <(String, double)>[(code, 1.0)];
    final visited = <String>{code};
    double? manualRate;
    while (queue.isNotEmpty) {
      final current = queue.removeAt(0);
      for (final edge in graph[current.$1] ?? const <MapEntry<String, double>>[]) {
        if (!visited.add(edge.key)) continue;
        final combined = current.$2 * edge.value;
        if (!combined.isFinite || combined <= 0) continue;
        if (edge.key == base) {
          manualRate = combined;
          queue.clear();
          break;
        }
        queue.add((edge.key, combined));
      }
    }
    if (manualRate == null) {
      return {'currency': base, 'rate': null, 'amount': null, 'source': 'Unavailable'};
    }
    return {
      'currency': base,
      'rate': manualRate,
      'amount': amount * manualRate,
      'source': 'Manual',
    };
  }

  Future<void> _changeBalance(
    Transaction txn, {
    required int walletId,
    required double amount,
  }) async {
    if (!amount.isFinite) {
      throw Exception('Wallet balance change must be a valid number.');
    }
    final changed = await txn.rawUpdate(
      '''
      UPDATE wallets
      SET balance = balance + ?
      WHERE id = ?
      ''',
      [amount, walletId],
    );
    if (changed != 1) {
      throw Exception('The linked wallet no longer exists. Restore the wallet first.');
    }
  }
  void _validateAsset(AssetsModel asset) {
    if (asset.name.trim().isEmpty) {
      throw Exception('Asset name is required.');
    }
    if (asset.paymentType.toLowerCase() != 'loan' && asset.walletId <= 0) {
      throw Exception('Please select a valid wallet.');
    }
    if (!asset.purchasePrice.isFinite ||
        asset.purchasePrice <= 0) {
      throw Exception('Purchase price must be greater than zero.');
    }
    if (!asset.currentValue.isFinite ||
        asset.currentValue < 0) {
      throw Exception('Current value cannot be negative.');
    }
    if (asset.isSold) {
      if (asset.salePrice == null ||
          !asset.salePrice!.isFinite ||
          asset.salePrice! < 0) {
        throw Exception('Please enter a valid sale price.');
      }
      if (asset.saleDate == null) {
        throw Exception('Sale date is required.');
      }
      if (asset.saleDate!.isBefore(asset.purchaseDate)) {
        throw Exception(
          'Sale date cannot be before purchase date.',
        );
      }
    }
  }
  /// Asset, linked loan aur tamam attachments ko all-or-nothing save karta hai.
  /// Files pehle temporary location mein tayyar hoti hain; phir finance records aur
  /// attachment metadata aik hi SQLite transaction mein commit hote hain.
  Future<int> addAssetWithAttachments(
    AssetsModel asset,
    List<Map<String, String>> attachmentSources,
  ) async {
    _validateAsset(asset);
    if (asset.isSold) throw Exception('Please add the asset first, then record its sale.');

    final prepared = await AttachmentService.prepareAssetAttachments(attachmentSources);
    final createdPaths = <String>[];
    try {
      final db = await _database;
      await _ensureTables(db);
      final isLoan = asset.paymentType.toLowerCase() == 'loan';
      var assetWalletId = asset.walletId;
      var currency = asset.currency.toUpperCase();

      if (isLoan) {
        if (asset.partyId == null) throw Exception('Please select a party for this loan purchase.');
        assetWalletId = 0;
      }

      final assetId = await db.transaction((txn) async {
        if (isLoan) {
          final party = await PartyService.getPartyById(
            txn,
            asset.partyId!,
            columns: ['id', 'currency'],
          );
          if (party == null) throw Exception('Selected party was not found.');
          currency = (party['currency']?.toString() ?? 'PKR').toUpperCase();
        } else {
          final wallet = await _getWallet(txn, assetWalletId);
          currency = (wallet['currency'] ?? 'PKR').toString().toUpperCase();
          if ((wallet['balance'] as num).toDouble() < asset.purchasePrice) {
            throw Exception('Insufficient wallet balance.');
          }
        }

        final purchaseSnapshot = await _baseSnapshot(txn, currency, asset.purchasePrice);
        final assetMap = asset.copyWith(
          purchaseBaseCurrencyAtTime: purchaseSnapshot['currency'] as String,
          purchaseBaseExchangeRate: purchaseSnapshot['rate'] as double?,
          purchaseBaseConvertedAmount: purchaseSnapshot['amount'] as double?,
          purchaseBaseRateSource: purchaseSnapshot['source'] as String,
          walletId: assetWalletId,
          currency: currency,
          name: asset.name.trim(),
          category: asset.category.trim().isEmpty ? 'Other' : asset.category.trim(),
          createdAt: asset.createdAt ?? DateTime.now(),
        ).toMap()..remove('id');
        final id = await txn.insert('assets', assetMap);
        if (!isLoan) {
          await _changeBalance(
            txn,
            walletId: assetWalletId,
            amount: -asset.purchasePrice,
          );
        } else {
          final loanId = await LoansService.createAssetLinkedLoan(
            txn,
            partyId: asset.partyId!,
            loanType: 'taken',
            amount: asset.purchasePrice,
            currency: currency,
            sourceType: 'asset_purchase',
            sourceId: id,
            lendingDate: asset.purchaseDate,
            notes: 'Asset purchase: ${asset.name}',
          );
          await txn.update('assets', {'linked_loan_id': loanId}, where: 'id = ?', whereArgs: [id]);
        }

        await AttachmentService.insertPreparedAssetAttachments(
          txn: txn,
          assetId: id,
          prepared: prepared,
          createdPaths: createdPaths,
        );
        return id;
      });

      AppRefreshController.notifyChanged();
      return assetId;
    } catch (_) {
      await AttachmentService.cleanupCreatedAssetAttachmentFiles(createdPaths);
      rethrow;
    } finally {
      await AttachmentService.cleanupPreparedAssetAttachments(prepared);
    }
  }

  Future<List<AssetsModel>> getAssets({
    bool includeSold = true,
  }) async {
    final db = await _database;
    await _ensureTables(db);
    final rows = await db.query(
      'assets',
      where: includeSold ? null : 'is_sold = 0',
      orderBy: 'purchase_date DESC, id DESC',
    );
    return rows.map(AssetsModel.fromMap).toList();
  }
  Future<AssetsModel?> getAssetById(int assetId) async {
    final db = await _database;
    await _ensureTables(db);
    final rows = await db.query(
      'assets',
      where: 'id = ?',
      whereArgs: [assetId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return AssetsModel.fromMap(rows.first);
  }
  Future<void> updateCurrentValue(
    int assetId,
    double newValue,
  ) async {
    if (!newValue.isFinite || newValue < 0) {
      throw Exception('Current value cannot be negative.');
    }
    final db = await _database;
    await _ensureTables(db);
    final result = await db.update(
      'assets',
      {'current_value': newValue},
      where: 'id = ? AND is_sold = 0',
      whereArgs: [assetId],
    );
    if (result != 1) {
      throw Exception('Asset not found or already sold.');
    }
    AppRefreshController.notifyChanged();
  }
  Future<void> sellAsset({
    required int assetId,
    required double salePrice,
    required DateTime saleDate,
    required int saleWalletId,
    String paymentType = 'Wallet',
    int? partyId,
    double? walletAmount,
    String? walletCurrency,
    double exchangeRate = 1.0,
    bool isManualRate = false,
  }) async {
    if (!salePrice.isFinite || salePrice < 0) {
      throw Exception('Please enter a valid sale price.');
    }

    final db = await _database;
    await _ensureTables(db);

    await db.transaction((txn) async {
      final rows = await txn.query(
        'assets',
        where: 'id = ?',
        whereArgs: [assetId],
        limit: 1,
      );
      if (rows.isEmpty) throw Exception('Asset was not found.');

      final asset = AssetsModel.fromMap(rows.first);
      if (asset.isSold) throw Exception('This asset has already been sold.');
      if (saleDate.isBefore(asset.purchaseDate)) {
        throw Exception('Sale date cannot be before purchase date.');
      }

      final isLoan = paymentType.toLowerCase() == 'loan';
      if (isLoan && salePrice <= 0) {
        throw Exception('Loan sale price must be greater than zero.');
      }

      var actualWalletAmount = walletAmount ?? salePrice;
      var actualWalletCurrency = (walletCurrency ?? asset.currency).toUpperCase();
      var appliedExchangeRate = exchangeRate;
      int? linkedLoanId;
      var anchorWalletId = saleWalletId;

      if (isLoan) {
        if (partyId == null) throw Exception('Please select the buyer party.');
        final party = await PartyService.getPartyById(
          txn,
          partyId,
          columns: ['id', 'currency'],
        );
        if (party == null) throw Exception('Selected buyer party was not found.');
        final buyerCurrency =
            (party['currency']?.toString() ?? 'PKR').toUpperCase();
        if (buyerCurrency != asset.currency.toUpperCase()) {
          throw Exception(
            'Buyer party currency must match the asset currency (${asset.currency}).',
          );
        }

        anchorWalletId = 0;
        actualWalletAmount = 0;
        actualWalletCurrency = asset.currency.toUpperCase();
        appliedExchangeRate = 1.0;
        linkedLoanId = await LoansService.createAssetLinkedLoan(
          txn,
          partyId: partyId,
          loanType: 'given',
          amount: salePrice,
          currency: buyerCurrency,
          sourceType: 'asset_sale',
          sourceId: assetId,
          lendingDate: saleDate,
          notes: 'Asset sale: ${asset.name}',
        );
      } else {
        final saleWallet = await _getWallet(txn, anchorWalletId);
        final saleCurrency =
            (saleWallet['currency'] ?? 'PKR').toString().toUpperCase();
        if (saleCurrency != actualWalletCurrency) {
          throw Exception(
            'Receiving wallet currency changed. Please reopen the sale form.',
          );
        }
        if (!actualWalletAmount.isFinite || actualWalletAmount < 0) {
          throw Exception('Please enter a valid wallet amount received.');
        }
        if (!appliedExchangeRate.isFinite || appliedExchangeRate <= 0) {
          throw Exception('Invalid asset sale exchange rate.');
        }
        if (salePrice > 0 &&
            (actualWalletAmount / salePrice - appliedExchangeRate).abs() >
                0.000001) {
          throw Exception(
            'Sale conversion details are inconsistent. Please retry.',
          );
        }
        await _changeBalance(
          txn,
          walletId: anchorWalletId,
          amount: actualWalletAmount,
        );
      }

      final saleSnapshot = await _baseSnapshot(txn, isLoan ? asset.currency : actualWalletCurrency, isLoan ? salePrice : actualWalletAmount);
      final updated = await txn.update(
        'assets',
        {
          'is_sold': 1,
          'sale_date': saleDate.toIso8601String(),
          'sale_price': salePrice,
          'sale_wallet_id': anchorWalletId,
          'sale_wallet_amount': isLoan ? null : actualWalletAmount,
          'sale_wallet_currency': actualWalletCurrency,
          'sale_exchange_rate': appliedExchangeRate,
          'sale_is_manual_rate': isManualRate ? 1 : 0,
          'sale_rate_source': isLoan ? 'Same Currency' : (actualWalletCurrency == asset.currency ? 'Same Currency' : (isManualRate ? 'Manual' : 'Automatic')),
          'sale_base_currency_at_time': saleSnapshot['currency'],
          'sale_base_exchange_rate': saleSnapshot['rate'],
          'sale_base_converted_amount': saleSnapshot['amount'],
          'sale_base_rate_source': saleSnapshot['source'],
          'sale_payment_type': paymentType,
          'sale_party_id': isLoan ? partyId : null,
          'sale_linked_loan_id': linkedLoanId,
        },
        where: 'id = ? AND is_sold = 0',
        whereArgs: [assetId],
      );
      if (updated != 1) {
        throw Exception('This asset has already been sold or could not be updated.');
      }
    });

    AppRefreshController.notifyChanged();
  }

  Future<void> updateAsset(AssetsModel updatedAsset) async {
    if (updatedAsset.id == null) {
      throw Exception('Asset ID is required for updating.');
    }
    _validateAsset(updatedAsset);
    if (updatedAsset.isSold) {
      throw Exception('Use the Sell Asset option to record a sale.');
    }

    final db = await _database;
    await _ensureTables(db);

    await db.transaction((txn) async {
      // Current record transaction ke andar dobara read karte hain taake darmiyan mein
      // sale ya deletion hone par update purane data par apply na ho.
      final rows = await txn.query(
        'assets',
        where: 'id = ?',
        whereArgs: [updatedAsset.id],
        limit: 1,
      );
      if (rows.isEmpty) throw Exception('Asset was not found.');

      final oldAsset = AssetsModel.fromMap(rows.first);
      if (oldAsset.isSold) throw Exception('Sold assets cannot be edited.');

      final oldIsLoan = oldAsset.paymentType.toLowerCase() == 'loan';
      final newIsLoan = updatedAsset.paymentType.toLowerCase() == 'loan';
      if (oldIsLoan != newIsLoan) {
        throw Exception(
          'Payment Type cannot be changed after saving. Delete and recreate the asset to change it.',
        );
      }

      if (oldIsLoan) {
        if (updatedAsset.partyId == null || oldAsset.linkedLoanId == null) {
          throw Exception('Linked loan or party is missing.');
        }

        final loanTermsChanged =
            updatedAsset.purchasePrice != oldAsset.purchasePrice ||
            updatedAsset.partyId != oldAsset.partyId ||
            !updatedAsset.purchaseDate.isAtSameMomentAs(oldAsset.purchaseDate) ||
            updatedAsset.name != oldAsset.name;

        final party = await PartyService.getPartyById(
          txn,
          updatedAsset.partyId!,
          columns: ['id', 'currency'],
        );
        if (party == null) throw Exception('Selected party was not found.');
        final currency =
            (party['currency']?.toString() ?? 'PKR').toUpperCase();
        if (currency != oldAsset.currency.toUpperCase()) {
          throw Exception(
            'Party currency must remain ${oldAsset.currency} for this asset.',
          );
        }

        final linkedLoan = await LoansService.getAssetLinkedLoan(
          txn,
          oldAsset.linkedLoanId!,
        );
        if (linkedLoan == null) {
          throw Exception('Linked asset loan was not found.');
        }
        final linkedAmount = (linkedLoan['amount'] as num?)?.toDouble();
        final linkedRemaining =
            (linkedLoan['remaining_amount'] as num?)?.toDouble();
        if (linkedLoan['source_type'] != 'asset_purchase' ||
            (linkedLoan['source_id'] as num?)?.toInt() != updatedAsset.id ||
            linkedLoan['loan_type']?.toString().toLowerCase() != 'taken' ||
            (linkedLoan['party_id'] as num?)?.toInt() != oldAsset.partyId ||
            (linkedLoan['wallet_id'] as num?)?.toInt() != 0 ||
            linkedAmount == null ||
            !linkedAmount.isFinite ||
            (linkedAmount - oldAsset.purchasePrice).abs() > 0.000001 ||
            linkedRemaining == null ||
            !linkedRemaining.isFinite ||
            linkedRemaining < 0 ||
            linkedRemaining > linkedAmount + 0.000001 ||
            (linkedLoan['currency']?.toString() ?? 'PKR').toUpperCase() !=
                oldAsset.currency.toUpperCase()) {
          throw Exception('Linked asset loan does not match the saved Asset details.');
        }

        final linkedRepayments =
            await LoansService.getAssetLinkedRepayments(
          txn,
          oldAsset.linkedLoanId!,
          columns: ['amount'],
        );
        var repaidTotal = 0.0;
        for (final repayment in linkedRepayments) {
          final repaymentAmount =
              (repayment['amount'] as num?)?.toDouble();
          if (repaymentAmount == null ||
              !repaymentAmount.isFinite ||
              repaymentAmount <= 0) {
            throw Exception(
              'Linked asset loan repayment history contains invalid amounts.',
            );
          }
          repaidTotal += repaymentAmount;
        }
        if (!repaidTotal.isFinite ||
            (repaidTotal - (linkedAmount - linkedRemaining)).abs() >
                0.000001) {
          throw Exception(
            'Linked asset loan balance does not reconcile with its repayment history.',
          );
        }

        if (loanTermsChanged) {
          final hasRepayments =
              (await LoansService.getAssetLinkedRepayments(
            txn,
            oldAsset.linkedLoanId!,
            columns: ['id'],
            limit: 1,
          )).isNotEmpty;
          if (hasRepayments) {
            throw Exception(
              'This asset already has loan repayments. Its linked loan details cannot be changed.',
            );
          }

          final loanUpdated = await LoansService.updateAssetLinkedLoan(
            txn,
            loanId: oldAsset.linkedLoanId!,
            assetId: updatedAsset.id!,
            values: {
              'party_id': updatedAsset.partyId,
              'loan_type': 'taken',
              'amount': updatedAsset.purchasePrice,
              'remaining_amount': updatedAsset.purchasePrice,
              'wallet_id': 0,
              'currency': currency,
              'lending_date':
                  updatedAsset.purchaseDate.toIso8601String().split('T').first,
              'notes': 'Asset purchase: ${updatedAsset.name}',
              'status': 'active',
            },
          );
          if (loanUpdated != 1) {
            throw Exception('Linked asset loan could not be updated.');
          }
        }

        final assetUpdated = await txn.update(
          'assets',
          updatedAsset.copyWith(
            walletId: oldAsset.walletId,
            currency: oldAsset.currency,
            linkedLoanId: oldAsset.linkedLoanId,
            createdAt: oldAsset.createdAt,
          ).toMap()..remove('id'),
          where: 'id = ? AND is_sold = 0',
          whereArgs: [updatedAsset.id],
        );
        if (assetUpdated != 1) {
          throw Exception('Asset not found or already sold.');
        }
        return;
      }

      final oldWallet = await _getWallet(txn, oldAsset.walletId);
      final updatedWallet = await _getWallet(txn, updatedAsset.walletId);
      final oldCurrency =
          (oldWallet['currency'] ?? 'PKR').toString().toUpperCase();
      final updatedCurrency =
          (updatedWallet['currency'] ?? 'PKR').toString().toUpperCase();
      if (oldCurrency != updatedCurrency) {
        throw Exception(
          'Asset must remain linked to a wallet with the same currency.',
        );
      }

      // Pehle purani purchase ka wallet effect reverse karein, phir selected wallet debit karein.
      await _changeBalance(
        txn,
        walletId: oldAsset.walletId,
        amount: oldAsset.purchasePrice,
      );
      if (await _getBalance(txn, updatedAsset.walletId) <
          updatedAsset.purchasePrice) {
        throw Exception('Insufficient wallet balance.');
      }
      await _changeBalance(
        txn,
        walletId: updatedAsset.walletId,
        amount: -updatedAsset.purchasePrice,
      );

      final assetUpdated = await txn.update(
        'assets',
        updatedAsset.copyWith(
          currency: updatedCurrency,
          createdAt: oldAsset.createdAt,
        ).toMap()..remove('id'),
        where: 'id = ? AND is_sold = 0',
        whereArgs: [updatedAsset.id],
      );
      if (assetUpdated != 1) {
        throw Exception('Asset not found or already sold.');
      }
    });

    AppRefreshController.notifyChanged();
  }

  Future<void> deleteAsset(int assetId) async {
    final db = await _database;
    await _ensureTables(db);
    await RecycleBinArchiveService.ensureTable();

    await db.transaction((txn) async {
      final assetRows = await txn.query(
        'assets',
        where: 'id = ?',
        whereArgs: [assetId],
        limit: 1,
      );
      if (assetRows.isEmpty) return;
      final assetRecord = assetRows.first;
      final asset = AssetsModel.fromMap(assetRecord);

      if ((asset.paymentType.toLowerCase() == 'loan') !=
          (asset.linkedLoanId != null)) {
        throw Exception('Asset purchase loan link is missing or inconsistent.');
      }
      if (asset.isSold &&
          (asset.salePaymentType.toLowerCase() == 'loan') !=
              (asset.saleLinkedLoanId != null)) {
        throw Exception('Asset sale loan link is missing or inconsistent.');
      }
      if (!asset.isSold && asset.saleLinkedLoanId != null) {
        throw Exception('An unsold Asset cannot have a linked sale loan.');
      }
      if (asset.linkedLoanId != null &&
          asset.linkedLoanId == asset.saleLinkedLoanId) {
        throw Exception('Purchase and sale cannot reference the same linked loan.');
      }

      // Pehle tamam wallet effects ka net result calculate karein. Is se purchase ya
      // sale loan process hone ki order ki wajah se temporary balance change nahi hota.
      final walletDeltas = <int, double>{};
      Future<void> validateWalletCurrency(int walletId, String expectedCurrency) async {
        final walletRows = await txn.query(
          'wallets',
          columns: ['currency'],
          where: 'id = ?',
          whereArgs: [walletId],
          limit: 1,
        );
        if (walletRows.isEmpty) {
          throw Exception('A linked Asset wallet no longer exists. Restore the wallet first.');
        }
        final currentCurrency =
            (walletRows.first['currency']?.toString() ?? 'PKR').trim().toUpperCase();
        if (currentCurrency != expectedCurrency.trim().toUpperCase()) {
          throw Exception(
            'An Asset wallet currency has changed. Correct the wallet currency before deleting this Asset.',
          );
        }
      }
      void addWalletDelta(int walletId, double delta) {
        if (walletId <= 0 || !delta.isFinite) {
          throw Exception('The Asset contains invalid wallet accounting details.');
        }
        final next = (walletDeltas[walletId] ?? 0) + delta;
        if (!next.isFinite) {
          throw Exception('The Asset wallet balance change is invalid.');
        }
        walletDeltas[walletId] = next;
      }

      final linkedLoanIds = <int>[
        if (asset.saleLinkedLoanId != null) asset.saleLinkedLoanId!,
        if (asset.linkedLoanId != null) asset.linkedLoanId!,
      ];
      final linkedLoanSnapshots = <Map<String, dynamic>>[];

      for (final loanId in linkedLoanIds) {
        final isPurchaseLoan = loanId == asset.linkedLoanId;
        final expectedSource = isPurchaseLoan ? 'asset_purchase' : 'asset_sale';
        final expectedLoanType = isPurchaseLoan ? 'taken' : 'given';
        final expectedAmount = isPurchaseLoan ? asset.purchasePrice : asset.salePrice;
        final expectedPartyId = isPurchaseLoan ? asset.partyId : asset.salePartyId;

        final loanRecord =
            await LoansService.getAssetLinkedLoan(txn, loanId);
        if (loanRecord == null) {
          throw Exception('A linked asset loan is missing. Asset deletion was cancelled.');
        }
        final loanAmount = (loanRecord['amount'] as num?)?.toDouble();
        if (loanRecord['source_type'] != expectedSource ||
            (loanRecord['source_id'] as num?)?.toInt() != assetId ||
            loanRecord['loan_type']?.toString().toLowerCase() != expectedLoanType ||
            (loanRecord['wallet_id'] as num?)?.toInt() != 0 ||
            expectedPartyId == null ||
            expectedPartyId <= 0 ||
            (loanRecord['party_id'] as num?)?.toInt() != expectedPartyId ||
            loanAmount == null ||
            !loanAmount.isFinite ||
            expectedAmount == null ||
            (loanAmount - expectedAmount).abs() > 0.000001 ||
            (loanRecord['currency']?.toString() ?? 'PKR').toUpperCase() !=
                asset.currency.toUpperCase()) {
          throw Exception('The linked asset loan does not match this asset. Asset deletion was cancelled.');
        }

        final repaymentRows =
            await LoansService.getAssetLinkedRepayments(txn, loanId);
        final loanRemaining =
            (loanRecord['remaining_amount'] as num?)?.toDouble();
        final repaidTotal = repaymentRows.fold<double>(
          0,
          (sum, row) => sum + ((row['amount'] as num?)?.toDouble() ?? double.nan),
        );
        if (loanRemaining == null ||
            !loanRemaining.isFinite ||
            loanRemaining < 0 ||
            loanRemaining > loanAmount + 0.000001 ||
            !repaidTotal.isFinite ||
            (repaidTotal - (loanAmount - loanRemaining)).abs() > 0.000001) {
          throw Exception(
            'The linked asset loan balance does not reconcile with its repayment history. Asset deletion was cancelled.',
          );
        }
        linkedLoanSnapshots.add({
          'loan': loanRecord,
          'repayments': repaymentRows,
        });

        for (final repayment in repaymentRows) {
          final repaymentAmount = (repayment['amount'] as num).toDouble();
          final repaymentWalletId = (repayment['wallet_id'] as num).toInt();
          final repaymentWalletAmount =
              (repayment['wallet_amount'] as num?)?.toDouble() ??
                  repaymentAmount;
          if ((repayment['loan_id'] as num?)?.toInt() != loanId ||
              !repaymentAmount.isFinite ||
              repaymentAmount <= 0 ||
              !repaymentWalletAmount.isFinite ||
              repaymentWalletAmount <= 0 ||
              repaymentWalletId <= 0) {
            throw Exception('A linked loan repayment contains invalid data. Asset deletion was cancelled.');
          }
          final repaymentWalletRows = await txn.query(
            'wallets',
            columns: ['currency'],
            where: 'id = ?',
            whereArgs: [repaymentWalletId],
            limit: 1,
          );
          if (repaymentWalletRows.isEmpty) {
            throw Exception('A repayment wallet no longer exists. Restore the wallet first.');
          }
          final savedWalletCurrency =
              repayment['wallet_currency']?.toString().trim().toUpperCase() ?? '';
          final currentWalletCurrency =
              (repaymentWalletRows.first['currency']?.toString() ?? 'PKR')
                  .trim()
                  .toUpperCase();
          if (savedWalletCurrency.isNotEmpty &&
              savedWalletCurrency != currentWalletCurrency) {
            throw Exception(
              'A linked loan repayment wallet currency has changed. Correct the wallet currency before deleting this Asset.',
            );
          }
          addWalletDelta(
            repaymentWalletId,
            expectedLoanType == 'given'
                ? -repaymentWalletAmount
                : repaymentWalletAmount,
          );
        }
      }

      if (asset.isSold && asset.salePaymentType.toLowerCase() != 'loan') {
        if (asset.salePrice == null ||
            !asset.salePrice!.isFinite ||
            asset.salePrice! < 0) {
          throw Exception('The Asset sale details are invalid. Asset deletion was cancelled.');
        }
        final receivingWalletId = asset.saleWalletId ?? asset.walletId;
        final receivedAmount = asset.saleWalletAmount ?? asset.salePrice!;
        if (!receivedAmount.isFinite || receivedAmount < 0) {
          throw Exception('The Asset sale wallet amount is invalid. Asset deletion was cancelled.');
        }
        await validateWalletCurrency(receivingWalletId, asset.saleWalletCurrency);
        addWalletDelta(receivingWalletId, -receivedAmount);
      }

      if (asset.paymentType.toLowerCase() != 'loan') {
        if (!asset.purchasePrice.isFinite || asset.purchasePrice <= 0) {
          throw Exception('The Asset purchase amount is invalid. Asset deletion was cancelled.');
        }
        await validateWalletCurrency(asset.walletId, asset.currency);
        addWalletDelta(asset.walletId, asset.purchasePrice);
      }

      final now = DateTime.now();
      await txn.insert('recycle_bin', {
        'entity_type': 'Asset',
        'entity_title': asset.name,
        'source_table': 'assets',
        'source_id': assetId.toString(),
        'payload': jsonEncode(assetRecord),
        'related_payload': linkedLoanSnapshots.isEmpty
            ? null
            : jsonEncode(linkedLoanSnapshots),
        'deleted_at': now.toIso8601String(),
        'expires_at': now
            .add(const Duration(days: RecycleBinArchiveService.retentionDays))
            .toIso8601String(),
      });

      // Sale ya repayment reverse karte waqt wallet zero se neeche nahi jana chahiye
      // agar uski received raqam pehle hi spend ho chuki ho. Apply karne se pehle
      // har wallet ka net effect validate karein.
      for (final entry in walletDeltas.entries) {
        final walletRows = await txn.query(
          'wallets',
          columns: ['balance'],
          where: 'id = ?',
          whereArgs: [entry.key],
          limit: 1,
        );
        if (walletRows.isEmpty) {
          throw Exception('The linked wallet no longer exists. Restore the wallet first.');
        }
        final balance = (walletRows.first['balance'] as num).toDouble();
        if (!balance.isFinite || balance + entry.value < -0.000001) {
          throw Exception(
            'Insufficient wallet balance to delete this Asset and reverse its sale or loan repayments.',
          );
        }
      }
      for (final entry in walletDeltas.entries) {
        if (entry.value == 0) continue;
        await _changeBalance(
          txn,
          walletId: entry.key,
          amount: entry.value,
        );
      }

      for (final loanId in linkedLoanIds) {
        await LoansService.deleteAssetLinkedLoan(txn, loanId);
      }

      final deleted = await txn.delete(
        'assets',
        where: 'id = ?',
        whereArgs: [assetId],
      );
      if (deleted != 1) {
        throw Exception('Asset could not be deleted. The transaction was cancelled.');
      }
    });

    AppRefreshController.notifyChanged();
  }

  Future<Map<String, double>> getTotalCurrentValueByCurrency() async {
    final db = await _database;
    await _ensureTables(db);
    final rows = await db.rawQuery('''
      SELECT s.currency AS currency,
             COALESCE(SUM(s.current_value), 0) AS total
      FROM assets s
      WHERE s.is_sold = 0
      GROUP BY s.currency
    ''');
    return {
      for (final row in rows)
        (row['currency'] ?? 'PKR').toString():
            (row['total'] as num).toDouble(),
    };
  }
  Future<Map<String, double>> getConsolidatedIncludedCurrentValueByCurrency() async {
    final db = await _database;
    await _ensureTables(db);
    final rows = await db.rawQuery('''
      SELECT currency AS currency,
             COALESCE(SUM(current_value), 0) AS total
      FROM assets
      WHERE is_sold = 0 AND include_in_consolidated_balance = 1
      GROUP BY currency
    ''');
    return {
      for (final row in rows)
        (row['currency'] ?? 'PKR').toString().toUpperCase():
            (row['total'] as num).toDouble(),
    };
  }
  Future<Map<String, double>> getTotalPurchaseValueByCurrency() async {
    final db = await _database;
    await _ensureTables(db);
    final rows = await db.rawQuery('''
      SELECT s.currency AS currency,
             COALESCE(SUM(s.purchase_price), 0) AS total
      FROM assets s
      WHERE s.is_sold = 0
      GROUP BY s.currency
    ''');
    return {
      for (final row in rows)
        (row['currency'] ?? 'PKR').toString():
            (row['total'] as num).toDouble(),
    };
  }
  Future<double> getTotalCurrentValue() async {
    final values = await getTotalCurrentValueByCurrency();
    return values.values.fold<double>(
      0.0,
      (double total, double value) => total + value,
    );
  }
  Future<double> getTotalPurchaseValue() async {
    final values = await getTotalPurchaseValueByCurrency();
    return values.values.fold<double>(
      0.0,
      (double total, double value) => total + value,
    );
  }
  /// Asset aur uske linked loans/repayments ko aik hi transaction mein restore karta hai.
  static Future<void> restoreArchivedAsset(
    Transaction txn, {
    required Map<String, dynamic> record,
    String? relatedPayload,
  }) async {
        await txn.execute('''CREATE TABLE IF NOT EXISTS assets (
          id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
          category TEXT NOT NULL DEFAULT 'Other', purchase_price REAL NOT NULL,
          current_value REAL NOT NULL, purchase_date TEXT NOT NULL, wallet_id INTEGER NOT NULL,
          notes TEXT NOT NULL DEFAULT '', is_sold INTEGER NOT NULL DEFAULT 0,
          sale_date TEXT, sale_price REAL, sale_wallet_id INTEGER, created_at TEXT NOT NULL)''');
        final isLoanPurchase =
            (record['payment_type']?.toString().toLowerCase() ?? 'wallet') == 'loan';
        final isLoanSale = (record['is_sold'] as num?)?.toInt() == 1 &&
            (record['sale_payment_type']?.toString().toLowerCase() ?? 'wallet') == 'loan';
        final assetId = (record['id'] as num).toInt();
        final purchaseLoanId = (record['linked_loan_id'] as num?)?.toInt();
        final saleLoanId = (record['sale_linked_loan_id'] as num?)?.toInt();
        if (isLoanPurchase != (purchaseLoanId != null) ||
            isLoanSale != (saleLoanId != null)) {
          throw Exception('The archived Asset has missing or inconsistent linked loan references.');
        }
        final walletId = (record['wallet_id'] as num?)?.toInt() ?? 0;
        final walletDeltas = <int, double>{};
        Future<void> validateWalletCurrency(int id, String expectedCurrency) async {
          final walletRows = await txn.query(
            'wallets',
            columns: ['currency'],
            where: 'id = ?',
            whereArgs: [id],
            limit: 1,
          );
          if (walletRows.isEmpty) {
            throw Exception('A linked Asset wallet no longer exists. Restore the wallet first.');
          }
          final currentCurrency =
              (walletRows.first['currency']?.toString() ?? 'PKR').trim().toUpperCase();
          if (currentCurrency != expectedCurrency.trim().toUpperCase()) {
            throw Exception(
              'An Asset wallet currency has changed. Correct the wallet currency before restoring this Asset.',
            );
          }
        }
        void addWalletDelta(int id, double delta) {
          if (id <= 0 || !delta.isFinite) {
            throw Exception('The archived Asset contains invalid wallet accounting details.');
          }
          final next = (walletDeltas[id] ?? 0) + delta;
          if (!next.isFinite) {
            throw Exception('The archived Asset wallet balance change is invalid.');
          }
          walletDeltas[id] = next;
        }
        if (!isLoanPurchase) {
          final purchase = (record['purchase_price'] as num).toDouble();
          if (!purchase.isFinite || purchase <= 0 || walletId <= 0) {
            throw Exception('The archived Asset purchase amount or wallet is invalid.');
          }
          await validateWalletCurrency(
            walletId,
            (record['currency']?.toString() ?? 'PKR'),
          );
          addWalletDelta(walletId, -purchase);
        }
        if ((record['is_sold'] as num?)?.toInt() == 1 &&
            record['sale_price'] != null &&
            (record['sale_payment_type']?.toString().toLowerCase() ?? 'wallet') != 'loan') {
          final saleWalletId = (record['sale_wallet_id'] as num?)?.toInt() ?? walletId;
          final saleWalletAmount =
              (record['sale_wallet_amount'] as num?)?.toDouble() ??
                  (record['sale_price'] as num).toDouble();
          if (saleWalletId <= 0 ||
              !saleWalletAmount.isFinite ||
              saleWalletAmount < 0) {
            throw Exception('The archived Asset sale wallet details are invalid.');
          }
          await validateWalletCurrency(
            saleWalletId,
            (record['sale_wallet_currency']?.toString() ??
                record['currency']?.toString() ?? 'PKR'),
          );
          addWalletDelta(saleWalletId, saleWalletAmount);
        }
        // Asset ke grouped snapshot se linked purchase/sale loans aur repayment history
        // restore karein. Inka base wallet effect dobara apply nahi hota kyun ke
        // asset-linked loan create hone par wallet balance move nahi karta.
        final linkedRaw = relatedPayload;
        final linkedSnapshots = linkedRaw == null || linkedRaw.isEmpty
            ? <Map<String, dynamic>>[]
            : (jsonDecode(linkedRaw) as List)
                .whereType<Map>()
                .map((entry) => Map<String, dynamic>.from(entry))
                .toList();
        final restoredLoanIds = <int>{};
        for (final snapshot in linkedSnapshots) {
            final loan = Map<String, dynamic>.from(snapshot['loan'] as Map);
            final repayments = (snapshot['repayments'] as List? ?? const [])
                .whereType<Map>()
                .map((entry) => Map<String, dynamic>.from(entry))
                .toList();
            final loanId = (loan['id'] as num).toInt();
            final sourceType = loan['source_type']?.toString();
            final isPurchaseLoan = loanId == purchaseLoanId;
            final expectedSource = isPurchaseLoan ? 'asset_purchase' : 'asset_sale';
            final expectedType = isPurchaseLoan ? 'taken' : 'given';
            final expectedAmount = isPurchaseLoan
                ? (record['purchase_price'] as num).toDouble()
                : (record['sale_price'] as num?)?.toDouble();
            final expectedPartyId = (record[
                isPurchaseLoan ? 'party_id' : 'sale_party_id'] as num?)?.toInt();
            if (expectedPartyId == null || expectedPartyId <= 0) {
              throw Exception('The archived Asset is missing its linked party. Restore was cancelled.');
            }
            final party = await PartyService.getPartyById(
              txn,
              expectedPartyId,
              columns: ['id', 'currency'],
            );
            if (party == null) {
              throw Exception('Restore the linked party before restoring this Asset.');
            }
            final partyCurrency =
                (party['currency']?.toString() ?? 'PKR').toUpperCase();
            final loanAmount = (loan['amount'] as num).toDouble();
            final loanRemaining = (loan['remaining_amount'] as num).toDouble();
            final repaidTotal = repayments.fold<double>(
              0,
              (sum, row) => sum + ((row['amount'] as num?)?.toDouble() ?? double.nan),
            );
            if (!repaidTotal.isFinite ||
                (repaidTotal - (loanAmount - loanRemaining)).abs() > 0.000001) {
              throw Exception(
                'The archived linked loan balance does not reconcile with its repayment history.',
              );
            }
            if (!restoredLoanIds.add(loanId) ||
                (loanId != purchaseLoanId && loanId != saleLoanId) ||
                sourceType != expectedSource ||
                (loan['source_id'] as num?)?.toInt() != assetId ||
                loan['loan_type']?.toString().toLowerCase() != expectedType ||
                (loan['wallet_id'] as num?)?.toInt() != 0 ||
                (loan['party_id'] as num?)?.toInt() != expectedPartyId ||
                partyCurrency !=
                    (record['currency']?.toString() ?? 'PKR').toUpperCase() ||
                expectedAmount == null ||
                (loanAmount - expectedAmount).abs() > 0.000001 ||
                (loan['currency']?.toString() ?? 'PKR').toUpperCase() !=
                    (record['currency']?.toString() ?? 'PKR').toUpperCase() ||
                !loanAmount.isFinite ||
                loanAmount <= 0 ||
                !loanRemaining.isFinite ||
                loanRemaining < 0 ||
                loanRemaining > loanAmount + 0.000001) {
              throw Exception('The archived linked loan does not match this Asset.');
            }
            final alreadyExists =
                await LoansService.hasAssetLinkedLoan(txn, loanId);
            if (alreadyExists) {
              throw Exception('A linked asset loan already exists. Resolve it before restoring this asset.');
            }
            final loanType = (loan['loan_type']?.toString() ?? 'given').toLowerCase();
            for (final repayment in repayments) {
              final repaymentWalletId = (repayment['wallet_id'] as num).toInt();
              final repaymentAmount = (repayment['amount'] as num).toDouble();
              final walletAmount = (repayment['wallet_amount'] as num?)?.toDouble()
                  ?? repaymentAmount;
              if ((repayment['loan_id'] as num?)?.toInt() != loanId ||
                  !repaymentAmount.isFinite ||
                  repaymentAmount <= 0 ||
                  !walletAmount.isFinite ||
                  walletAmount <= 0 ||
                  repaymentWalletId <= 0) {
                throw Exception('An archived linked loan repayment contains invalid details.');
              }
              final repaymentWalletRows = await txn.query(
                'wallets',
                columns: ['currency'],
                where: 'id = ?',
                whereArgs: [repaymentWalletId],
                limit: 1,
              );
              if (repaymentWalletRows.isEmpty) {
                throw Exception('A linked repayment wallet no longer exists. Restore the wallet first.');
              }
              final savedWalletCurrency =
                  repayment['wallet_currency']?.toString().trim().toUpperCase() ?? '';
              final currentWalletCurrency =
                  (repaymentWalletRows.first['currency']?.toString() ?? 'PKR')
                      .trim()
                      .toUpperCase();
              if (savedWalletCurrency.isNotEmpty &&
                  savedWalletCurrency != currentWalletCurrency) {
                throw Exception(
                  'A linked repayment wallet currency has changed. Correct the wallet currency before restoring this Asset.',
                );
              }
              final delta = loanType == 'given' ? walletAmount : -walletAmount;
              addWalletDelta(repaymentWalletId, delta);
            }
            await LoansService.restoreAssetLinkedLoan(
              txn,
              loan: loan,
              repayments: repayments,
            );
        }
        final expectedLoanIds = <int>{
          if (purchaseLoanId != null) purchaseLoanId,
          if (saleLoanId != null) saleLoanId,
        };
        if (restoredLoanIds.length != expectedLoanIds.length ||
            !restoredLoanIds.containsAll(expectedLoanIds)) {
          throw Exception('The Asset archive is missing one or more linked loan records.');
        }
        // Puri restore ka net wallet movement har wallet par aik martaba apply karein.
        // Sale receipt ya repayment purchase reversal ko cover kar sakti hai; is liye
        // har effect ko alag validate karne se valid restore ghalti se reject ho sakti hai.
        for (final entry in walletDeltas.entries) {
          final wallets = await txn.query(
            'wallets',
            columns: ['balance'],
            where: 'id = ?',
            whereArgs: [entry.key],
            limit: 1,
          );
          if (wallets.isEmpty) {
            throw Exception('A linked Asset wallet no longer exists. Restore the wallet first.');
          }
          final balance = (wallets.first['balance'] as num).toDouble();
          if (!balance.isFinite || balance + entry.value < -0.000001) {
            throw Exception('Insufficient wallet balance to restore this Asset and its linked loan repayments.');
          }
        }
        for (final entry in walletDeltas.entries) {
          if (entry.value == 0) continue;
          await _applyWalletDelta(
            txn,
            walletId: entry.key,
            amount: entry.value,
          );
        }
        await txn.insert('assets', record);
        return;
  }

  static Future<void> _applyWalletDelta(
    Transaction txn, {
    required int walletId,
    required double amount,
  }) async {
    if (!amount.isFinite) {
      throw Exception('Wallet balance change must be a valid number.');
    }
    final changed = await txn.rawUpdate(
      'UPDATE wallets SET balance = balance + ? WHERE id = ?',
      [amount, walletId],
    );
    if (changed != 1) {
      throw Exception('The linked wallet no longer exists. Restore the wallet first.');
    }
  }

}
