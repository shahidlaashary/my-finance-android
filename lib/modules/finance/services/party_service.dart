import 'dart:convert';
import 'package:my_finance/modules/finance/models/loans_model.dart';
import 'package:sqflite/sqflite.dart';

import 'package:my_finance/core/database/database_manager.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:my_finance/core/services/recycle_bin_archive_service.dart';
import 'package:my_finance/modules/finance/services/currency_service.dart';
import 'package:my_finance/modules/finance/services/loans_service.dart';

/// Finance ke shared party records aur un se related operations manage karta hai.
/// Party table ka schema FinanceDB own karta hai.
class PartyService {
  /// Caller ki transaction ke andar owning service ke zariye party record read karta hai.
  static Future<Map<String, Object?>?> getPartyById(
    Transaction txn,
    int partyId, {
    List<String>? columns,
  }) async {
    final rows = await txn.query(
      'parties',
      columns: columns,
      where: 'id = ?',
      whereArgs: [partyId],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  /// Base currency ki settings CurrencyService own karti hai.
  static Future<String> getBaseCurrency() => CurrencyService.getBaseCurrency();

  static Future<List<Map<String, dynamic>>> getParties({bool includeArchived = false}) async {

    final db = DatabaseManager.instance.database;
    return db.query(
      'parties',
      where: includeArchived ? null : 'COALESCE(is_archived, 0) = 0',
      orderBy: 'name COLLATE NOCASE ASC',
    );
  }

  static Future<void> setPartyArchived(int partyId, {required bool archived}) async {

    final db = DatabaseManager.instance.database;
    final changed = await db.update(
      'parties',
      {'is_archived': archived ? 1 : 0},
      where: 'id = ?',
      whereArgs: [partyId],
    );
    if (changed != 1) throw Exception('Party was not found or could not be updated.');
    AppRefreshController.notifyChanged();
  }

  static Future<int> addParty({
    required String name,
    String? phone,
    String notes = '',
    String currency = 'PKR',
    String email = '',
    String partyType = 'Individual',
    String country = '',
    String city = '',
    String postalCode = '',
    double openingBalance = 0,
    String cnic = '',
    String businessName = '',
    String taxNumber = '',
    String profileImagePath = '',
  }) async {

    final db = DatabaseManager.instance.database;
    final normalizedName = name.trim();
    if (normalizedName.isEmpty) throw Exception('Party name is required.');
    final normalizedPhone = phone?.trim() ?? '';
    final normalizedCurrency = currency.trim().toUpperCase();
    if (normalizedCurrency.isEmpty) throw Exception('Party currency is required.');

    final id = await db.transaction((txn) async {
      final existing = await txn.query(
        'parties',
        columns: ['id'],
        where: 'LOWER(TRIM(name)) = LOWER(?) AND LOWER(TRIM(party_type)) = LOWER(?)',
        whereArgs: [normalizedName, partyType.trim()],
        limit: 1,
      );
      if (existing.isNotEmpty) {
        throw Exception(
          'A party with this name already exists under $partyType type.',
        );
      }

      return txn.insert('parties', {
        'name': normalizedName,
        'phone': normalizedPhone.isEmpty ? null : normalizedPhone,
        'currency': normalizedCurrency,
        'notes': notes.trim(),
        'email': email.trim(),
        'party_type': partyType,
        'country': country.trim(),
        'city': city.trim(),
        'postal_code': postalCode.trim(),
        'opening_balance': openingBalance,
        'cnic': cnic.trim(),
        'business_name': businessName.trim(),
        'tax_number': taxNumber.trim(),
        'profile_image_path': profileImagePath,
        'created_at': DateTime.now().toIso8601String(),
      });
    });
    AppRefreshController.notifyChanged();
    return id;
  }

  static Future<void> updateParty({
    required int id,
    required String name,
    String? phone,
    String currency = 'PKR',
    String notes = '',
    String email = '',
    String partyType = 'Individual',
    String country = '',
    String city = '',
    String postalCode = '',
    double openingBalance = 0,
    String cnic = '',
    String businessName = '',
    String taxNumber = '',
    String profileImagePath = '',
  }) async {
    final db = DatabaseManager.instance.database;
    final normalizedName = name.trim();
    if (normalizedName.isEmpty) throw Exception('Party name is required.');
    final normalizedPhone = phone?.trim() ?? '';
    final normalizedCurrency = currency.trim().toUpperCase();
    if (normalizedCurrency.isEmpty) throw Exception('Party currency is required.');

    await db.transaction((txn) async {
      final currentRows = await txn.query(
        'parties',
        columns: ['id', 'currency'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (currentRows.isEmpty) throw Exception('Party was not found.');

      final currentCurrency =
          (currentRows.first['currency']?.toString() ?? 'PKR').toUpperCase();
      if (currentCurrency != normalizedCurrency) {
        final hasLinkedLoans = await LoansService.hasLoansForParty(txn, id);
        if (hasLinkedLoans) {
          throw Exception(
            'Party currency cannot be changed while loan history is linked to this party.',
          );
        }
      }

      final duplicate = await txn.query(
        'parties',
        columns: ['id'],
        where: 'id != ? AND LOWER(TRIM(name)) = LOWER(?) AND LOWER(TRIM(party_type)) = LOWER(?)',
        whereArgs: [id, normalizedName, partyType.trim()],
        limit: 1,
      );
      if (duplicate.isNotEmpty) {
        throw Exception(
          'A party with this name already exists under $partyType type.',
        );
      }

      final changed = await txn.update(
        'parties',
        {
          'name': normalizedName,
          'phone': normalizedPhone.isEmpty ? null : normalizedPhone,
          'currency': normalizedCurrency,
          'notes': notes.trim(),
          'email': email.trim(),
          'party_type': partyType,
          'country': country.trim(),
          'city': city.trim(),
          'postal_code': postalCode.trim(),
          'opening_balance': openingBalance,
          'cnic': cnic.trim(),
          'business_name': businessName.trim(),
          'tax_number': taxNumber.trim(),
          'profile_image_path': profileImagePath,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      if (changed != 1) throw Exception('Party could not be updated.');
    });
    AppRefreshController.notifyChanged();
  }

  /// Party sirf tab delete hoti hai jab us ke sath koi loan linked na ho.
  static Future<void> deleteParty(int partyId) async {

    final db = DatabaseManager.instance.database;
    await RecycleBinArchiveService.ensureTable();

    await db.transaction((txn) async {
      final hasLinkedLoans = await LoansService.hasLoansForParty(txn, partyId);
      if (hasLinkedLoans) {
        throw Exception(
          'This party has loan history. Delete is blocked to protect linked loans and ledger records.',
        );
      }

      final rows = await txn.query(
        'parties',
        where: 'id = ?',
        whereArgs: [partyId],
        limit: 1,
      );
      if (rows.isEmpty) return;

      final now = DateTime.now();
      await txn.insert('recycle_bin', {
        'entity_type': 'Party',
        'entity_title': rows.first['name']?.toString() ?? 'Party',
        'source_table': 'parties',
        'source_id': partyId.toString(),
        'payload': jsonEncode(rows.first),
        'deleted_at': now.toIso8601String(),
        'expires_at': now
            .add(const Duration(days: RecycleBinArchiveService.retentionDays))
            .toIso8601String(),
      });
      final deleted = await txn.delete(
        'parties',
        where: 'id = ?',
        whereArgs: [partyId],
      );
      if (deleted != 1) throw Exception('Party could not be deleted.');
    });
    AppRefreshController.notifyChanged();
  }

  /// Deleted loan party ko caller ki active database transaction mein restore karta hai.
  /// Recycle Bin ka envelope caller isi transaction mein remove karta hai.
  static Future<void> restoreArchivedParty(
    Transaction txn,
    Map<String, dynamic> record,
  ) async {
    final partyId = (record['id'] as num?)?.toInt();
    if (partyId == null || partyId <= 0) {
      throw Exception('The archived Party has an invalid ID.');
    }
    final existing = await txn.query(
      'parties',
      columns: ['id'],
      where: 'id = ?',
      whereArgs: [partyId],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      throw Exception('This Party already exists.');
    }
    final archivedName = (record['name']?.toString() ?? '').trim();
    final archivedType =
        (record['party_type']?.toString() ?? 'Individual').trim();
    if (archivedName.isEmpty || archivedType.isEmpty) {
      throw Exception('The archived Party has an invalid name or type.');
    }
    final duplicate = await txn.query(
      'parties',
      columns: ['id'],
      where: 'LOWER(TRIM(name)) = LOWER(?) AND LOWER(TRIM(party_type)) = LOWER(?)',
      whereArgs: [archivedName, archivedType],
      limit: 1,
    );
    if (duplicate.isNotEmpty) {
      throw Exception(
        'A party with this name already exists under $archivedType type.',
      );
    }
    await txn.insert('parties', record);
  }

  static Future<List<LoansModel>> getLoansForParty(int partyId) =>
      LoansService.getLoansForParty(partyId);

  static Future<Map<String, dynamic>> getPartySummary(int partyId) =>
      LoansService.getPartySummary(partyId);

  static Future<Map<int, Map<String, dynamic>>> getPartySummaries() =>
      LoansService.getPartySummaries();

 }
