import 'package:my_finance/modules/vehicles/services/vehicle_service.dart';
import 'package:my_finance/modules/properties/services/properties_service.dart';
import 'package:my_finance/modules/staff/services/staff_service.dart';
import 'package:my_finance/modules/stock/services/stock_service.dart';
import 'package:my_finance/modules/finance/services/recurring_transaction_service.dart';
import 'package:my_finance/modules/finance/services/budgets_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'package:my_finance/modules/finance/services/assets_service.dart';
import 'package:my_finance/modules/installments/services/installment_service.dart';
import 'package:my_finance/modules/partners/services/my_partners_service.dart';
import 'package:my_finance/modules/committee/services/committee_service.dart';
import 'package:my_finance/modules/finance/services/transactions_service.dart';
import 'package:my_finance/core/database/database_manager.dart';
import 'package:my_finance/core/services/recycle_bin_archive_service.dart';
import 'dart:convert';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:my_finance/core/files/attachment_service.dart';
import 'package:my_finance/features/notifications/services/reminder_service.dart';
import 'package:my_finance/modules/space/documents/services/documents_service.dart';
import 'package:my_finance/modules/parties/services/party_service.dart';
import 'package:my_finance/modules/finance/services/loans_service.dart';
import 'package:my_finance/modules/finance/services/goals_service.dart';
import 'package:my_finance/modules/finance/services/category_service.dart';

/// Coordinates soft-delete, restore and permanent deletion across app modules.
///
/// Module-specific records are archived with their related payloads so a restore
/// can rebuild linked data instead of returning only the primary row.
class RecycleBinService {
  static Future<void> ensureTable() =>
      RecycleBinArchiveService.ensureTable();

  static const int retentionDays = RecycleBinArchiveService.retentionDays;

  static Future<int> archive({
    required String type, required String title, required String table,
    required Object id, required Map<String, dynamic> record,
    List<Map<String, dynamic>> related = const [],
  }) {
    return RecycleBinArchiveService.archive(
      type: type,
      title: title,
      table: table,
      id: id,
      record: record,
      related: related,
    );
  }

  static Future<List<Map<String, dynamic>>> getItems() async {
    await ensureTable();
    final db = DatabaseManager.instance.database;
    final expired = await db.query('recycle_bin', where: 'expires_at IS NOT NULL AND expires_at <= ?', whereArgs: [DateTime.now().toIso8601String()], columns: ['id']);
    for (final row in expired) {
      await permanentlyDelete((row['id'] as num).toInt());
    }
    return db.query('recycle_bin', orderBy: 'deleted_at DESC, id DESC');
  }

  static Future<void> restore(int recycleId) async {
    await ensureTable();
    final db = DatabaseManager.instance.database;

    // Space Documents workspace.db mein rehte hain; sirf app-wide archive envelope
    // central Recycle Bin database mein store hota hai.
    final archivedRows = await db.query(
      'recycle_bin',
      where: 'id = ?',
      whereArgs: [recycleId],
      limit: 1,
    );
    if (archivedRows.isEmpty) throw Exception('Recycle Bin item not found.');
    if (archivedRows.first['source_table']?.toString() == 'managed_fonts') {
      final record = Map<String, dynamic>.from(
        jsonDecode(archivedRows.first['payload'].toString()) as Map,
      );
      final fontJson = record['font_json']?.toString();
      final fontPath = record['font_path']?.toString();
      if (fontJson == null || fontPath == null || !await File(fontPath).exists()) {
        throw Exception('The imported font file is no longer available on this device.');
      }
      final preferences = await SharedPreferences.getInstance();
      final entries = preferences.getStringList('font_manager_entries') ?? [];
      if (!entries.contains(fontJson)) {
        entries.add(fontJson);
        await preferences.setStringList('font_manager_entries', entries);
      }
      await db.delete('recycle_bin', where: 'id = ?', whereArgs: [recycleId]);
      AppRefreshController.notifyChanged();
      return;
    }
    if (archivedRows.first['source_table']?.toString() == 'space_documents_records') {
      final record = Map<String, dynamic>.from(
        jsonDecode(archivedRows.first['payload'].toString()) as Map,
      );
      await DocumentsService.instance.restoreArchivedRecord(record);
      await db.delete('recycle_bin', where: 'id = ?', whereArgs: [recycleId]);
      AppRefreshController.notifyChanged();
      return;
    }

    await db.transaction((txn) async {
      final rows = await txn.query('recycle_bin', where: 'id = ?', whereArgs: [recycleId], limit: 1);
      if (rows.isEmpty) throw Exception('Recycle Bin item not found.');
      final item = rows.first;
      final table = item['source_table'].toString();
      final record = Map<String, dynamic>.from(
        jsonDecode(item['payload'].toString()) as Map,
      );
      if (table.startsWith('properties_')) {
        final relatedRaw = item['related_payload']?.toString() ?? '[]';
        final related = (jsonDecode(relatedRaw) as List)
            .whereType<Map>()
            .map((entry) => Map<String, dynamic>.from(entry))
            .toList();
        final duplicate = await txn.query(table, columns: ['id'],
          where: 'id = ?', whereArgs: [record['id']], limit: 1);
        if (duplicate.isNotEmpty) throw Exception('This Properties record already exists.');
        await txn.insert(table, record);
        for (final snapshot in related) {
          final child = Map<String, dynamic>.from(snapshot);
          final childTable = child.remove('_related_table')?.toString();
          if (childTable == null || !{
            'properties_owner_links', 'properties_documents', 'properties_maintenance',
            'properties_contracts', 'properties_rent_schedules', 'properties_rent_payments',
          }.contains(childTable)) {
            throw Exception('Unsupported Properties related record.');
          }
          await txn.insert(childTable, child);
        }
        await txn.delete('recycle_bin', where: 'id = ?', whereArgs: [recycleId]);
        return;
      }
      if (table == 'loan_parties') {
        await PartyService.restoreArchivedParty(txn, record);
        await txn.delete('recycle_bin', where: 'id = ?', whereArgs: [recycleId]);
        return;
      }
      if (table == 'loan_repayments') {
        await LoansService.restoreArchivedRepayment(txn, record);
        await txn.delete('recycle_bin', where: 'id = ?', whereArgs: [recycleId]);
        return;
      }
      if (table == 'loan_adjustments') {
        await LoansService.restoreArchivedLoanAdjustment(txn, record);
        await txn.delete('recycle_bin', where: 'id = ?', whereArgs: [recycleId]);
        return;
      }
      if (table == 'loans') {
        await LoansService.restoreArchivedLoan(
          txn,
          record: record,
          relatedPayload: item['related_payload']?.toString(),
        );
        await txn.delete('recycle_bin', where: 'id = ?', whereArgs: [recycleId]);
        return;
      }
      if (table == 'goals') {
        final relatedRaw = item['related_payload']?.toString() ?? '[]';
        final history = (jsonDecode(relatedRaw) as List)
            .whereType<Map>()
            .map((entry) => Map<String, dynamic>.from(entry))
            .toList();
        await GoalsService.restoreArchivedGoal(
          txn,
          record: record,
          history: history,
        );
        await txn.delete('recycle_bin', where: 'id = ?', whereArgs: [recycleId]);
        return;
      }
    if (table == 'assets') {
        await AssetsService.restoreArchivedAsset(
          txn,
          record: record,
          relatedPayload: item['related_payload']?.toString(),
        );
        final linkedRaw = item['related_payload']?.toString();
        if (linkedRaw != null && linkedRaw.isNotEmpty) {
          final snapshots = (jsonDecode(linkedRaw) as List).whereType<Map>();
          for (final snapshot in snapshots) {
            final loan = snapshot['loan'];
            if (loan is! Map) continue;
            final loanId = (loan['id'] as num?)?.toInt();
            if (loanId == null) continue;
            await txn.delete(
              'recycle_bin',
              where: "source_table = 'loans' AND source_id = ?",
              whereArgs: [loanId.toString()],
            );
          }
        }
        await txn.delete('recycle_bin', where: 'id = ?', whereArgs: [recycleId]);
        return;
      }
      if (table == 'transactions') {
        await TransactionsService.restoreArchivedTransaction(
          txn,
          record: record,
          relatedPayload: item['related_payload']?.toString(),
        );
        await txn.delete('recycle_bin', where: 'id = ?', whereArgs: [recycleId]);
        return;
      }
      if (table == 'income_categories' || table == 'expense_categories') {
        await CategoryService.restoreArchivedCategory(
          txn,
          settingKey: table,
          record: record,
        );
        await txn.delete('recycle_bin', where: 'id = ?', whereArgs: [recycleId]);
        return;
      }
      if (table.startsWith('vehicle_manager_data_v1:')) {
        await VehicleService.restoreArchivedRecord(
          txn,
          table: table,
          sourceId: item['source_id'].toString(),
          record: record,
        );
        await txn.delete('recycle_bin', where: 'id = ?', whereArgs: [recycleId]);
        return;
      }

      if (table == 'committees') {
        await CommitteeService.restoreArchivedCommittee(
          txn,
          record: record,
          relatedPayload: item['related_payload']?.toString(),
        );
        await txn.delete('recycle_bin', where: 'id = ?', whereArgs: [recycleId]);
        return;
      }
      if (table == 'partners') {
        await MyPartnersService.restoreArchivedPartner(
          txn,
          record: record,
          relatedPayload: item['related_payload']?.toString(),
        );
        await txn.delete('recycle_bin', where: 'id = ?', whereArgs: [recycleId]);
        return;
      }
      if (table == 'installment_contracts') {
        await InstallmentService.restoreArchivedContract(
          txn,
          record: record,
          relatedPayload: item['related_payload']?.toString(),
        );
        await txn.delete('recycle_bin', where: 'id = ?', whereArgs: [recycleId]);
        return;
      }
      if (table == 'finance_reminders_v1') {
        await ReminderService.instance.restoreReminder(record);
        await txn.delete('recycle_bin', where: 'id = ?', whereArgs: [recycleId]);
        return;
      }
      if (table == 'wallets') {
        await WalletService.restoreArchivedWallet(txn, record);
      } else if (table == 'budgets') {
        await BudgetsService.restoreArchivedBudget(txn, record);
      } else if (table == 'recurring_transactions') {
        await RecurringTransactionService.restoreArchivedTransaction(txn, record);
      } else if (table == 'stock_items') {
        final raw = item['related_payload']?.toString() ?? '[]';
        final movements = (jsonDecode(raw) as List)
            .whereType<Map>()
            .map((entry) => Map<String, dynamic>.from(entry))
            .toList();
        await StockService.restoreArchivedItem(
          txn,
          record: record,
          movements: movements,
        );
      } else if (table == 'staff') {
        final raw = item['related_payload']?.toString() ?? '[]';
        final history = (jsonDecode(raw) as List)
            .whereType<Map>()
            .map((entry) => Map<String, dynamic>.from(entry))
            .toList();
        await StaffService.restoreArchivedStaff(
          txn,
          record: record,
          history: history,
        );
      } else {
        throw Exception('Restore for this record type is not available yet.');
      }

      await txn.delete('recycle_bin', where: 'id = ?', whereArgs: [recycleId]);
    });
    AppRefreshController.notifyChanged();
  }

  static Future<void> discardArchive(int id) async {
    await RecycleBinArchiveService.discardArchive(id);
  }

  static Future<void> permanentlyDelete(int id) async {
    await ensureTable();
    final db = DatabaseManager.instance.database;
    final rows = await db.query('recycle_bin', where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return;
    final item = rows.first;
    final table = item['source_table']?.toString() ?? '';
    if (table.startsWith('properties_')) {
      final snapshots = <Map<String, dynamic>>[];
      snapshots.add(Map<String, dynamic>.from(
        jsonDecode(item['payload'].toString()) as Map,
      ));
      final raw = item['related_payload']?.toString();
      if (raw != null && raw.isNotEmpty) {
        snapshots.addAll((jsonDecode(raw) as List)
            .whereType<Map>()
            .map((entry) => Map<String, dynamic>.from(entry)));
      }
      for (final snapshot in snapshots) {
        final relatedTable = snapshot['_related_table']?.toString() ?? table;
        final filePath = relatedTable == 'properties_documents'
            ? snapshot['file_path']?.toString()
            : relatedTable == 'properties_maintenance'
                ? snapshot['photo_path']?.toString()
                : null;
        if (filePath != null && filePath.isNotEmpty) {
          final file = File(filePath);
          if (await file.exists()) await file.delete();
        }
      }
    }
    if (table == 'managed_fonts') {
      final record = Map<String, dynamic>.from(
        jsonDecode(item['payload'].toString()) as Map,
      );
      final fontPath = record['font_path']?.toString();
      if (fontPath != null) {
        final file = File(fontPath);
        if (await file.exists()) await file.delete();
      }
    }
    if (table == 'assets') {
      final raw = item['related_payload']?.toString();
      if (raw != null && raw.isNotEmpty) {
        final snapshots = (jsonDecode(raw) as List).whereType<Map>();
        for (final snapshot in snapshots) {
          final loan = snapshot['loan'];
          if (loan is! Map) continue;
          final loanId = (loan['id'] as num?)?.toInt();
          if (loanId == null) continue;
          await AttachmentService.deleteOwnerAttachments(
            ownerType: 'loan',
            ownerId: loanId,
          );
          final repayments = (snapshot['repayments'] as List? ?? const [])
              .whereType<Map>();
          for (final repayment in repayments) {
            final repaymentId = (repayment['id'] as num?)?.toInt();
            if (repaymentId != null) {
              await AttachmentService.deleteOwnerAttachments(
                ownerType: 'repayment',
                ownerId: repaymentId,
              );
            }
          }
          // Ye child loan archive records grouped asset deletion ke under manage hote hain.
          await db.delete(
            'recycle_bin',
            where: "source_table = 'loans' AND source_id = ?",
            whereArgs: [loanId.toString()],
          );
        }
      }
    }
    if (table == 'loans' || table == 'goals') {
      final raw = item['related_payload']?.toString();
      if (raw != null && raw.isNotEmpty) {
        final related = (jsonDecode(raw) as List).whereType<Map>();
        final childOwner = table == 'loans' ? 'repayment' : null;
        if (childOwner != null) {
          for (final child in related) {
            final childId = (child['id'] as num?)?.toInt();
            if (childId != null) await AttachmentService.deleteOwnerAttachments(ownerType: childOwner, ownerId: childId);
          }
        }
      }
    }
    if (['partners','committees','installment_contracts'].contains(table)) {
      final raw = item['related_payload']?.toString();
      if (raw != null && raw.isNotEmpty) {
        final related = (jsonDecode(raw) as List).whereType<Map>();
        for (final row in related) {
          if (row['_related_table'] == 'transactions') {
            final transactionId = (row['id'] as num?)?.toInt();
            if (transactionId != null) {
              await AttachmentService.deleteOwnerAttachments(
                ownerType: 'transaction', ownerId: transactionId,
              );
            }
          }
        }
      }
    }
    await db.delete('recycle_bin', where: 'id = ?', whereArgs: [id]);
    AppRefreshController.notifyChanged();
  }
}
