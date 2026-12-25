import 'package:sqflite/sqflite.dart';
import 'package:my_finance/core/database/database_manager.dart';
import 'package:my_finance/modules/finance/services/transactions_service.dart';
import 'dart:convert';


import 'package:my_finance/core/settings/app_settings_service.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:my_finance/core/services/recycle_bin_archive_service.dart';

/// Vehicle ka data existing app_settings key-value table mein JSON ki surat mein save hota hai.
/// Is service ke liye database schema ya migration change ki zaroorat nahi.
/// Manages vehicle records, running costs and vehicle-linked finance transactions.
/// Expense and sale operations coordinate vehicle data with the shared Finance ledger.
class VehicleService {
  VehicleService._();
  static const String _storageKey = 'vehicle_manager_data_v1';

  /// Saved vehicle data read karke tamam expected lists ko validate karta hai.
  static Future<Map<String, dynamic>> _read() async {
    final saved = await AppSettingsService.get(_storageKey);
    if (saved == null) {
      return {'vehicles': [], 'fuel_logs': [], 'expenses': [], 'reminders': []};
    }
    final decoded = jsonDecode(saved);
    if (decoded is! Map) throw Exception('Vehicle data format is not valid.');
    final data = Map<String, dynamic>.from(decoded);
    for (final key in ['vehicles', 'fuel_logs', 'expenses', 'reminders']) {
      if (data[key] is! List) data[key] = <dynamic>[];
    }
    return data;
  }

  /// Vehicle data JSON mein save karke app refresh notify karta hai.
  static Future<void> _write(Map<String, dynamic> data) async {
    await AppSettingsService.set(_storageKey, jsonEncode(data));
    AppRefreshController.notifyChanged();
  }

  static int newId() => DateTime.now().microsecondsSinceEpoch;
  /// Tamam vehicles ko naam ke mutabiq sort karke return karta hai.
  static Future<List<Map<String, dynamic>>> getVehicles() async {
    final data = await _read();
    final rows = (data['vehicles'] as List).whereType<Map>()
      .map((e) => Map<String, dynamic>.from(e)).toList();
    rows.sort((a,b) => (a['name'] ?? '').toString().toLowerCase()
      .compareTo((b['name'] ?? '').toString().toLowerCase()));
    return rows;
  }

  /// Diye gaye record type ke rows optional vehicle filter ke saath load karta hai.
  static Future<List<Map<String, dynamic>>> _getRows(String key, int? vehicleId) async {
    final data = await _read();
    final rows = (data[key] as List).whereType<Map>()
      .map((e) => Map<String, dynamic>.from(e))
      .where((e) => vehicleId == null || e['vehicle_id'] == vehicleId).toList();
    final dateKey = key == 'reminders' ? 'due_date' : 'date';
    rows.sort((a,b) => (b[dateKey] ?? '').toString().compareTo((a[dateKey] ?? '').toString()));
    return rows;
  }
  static Future<List<Map<String, dynamic>>> getFuelLogs({int? vehicleId}) => _getRows('fuel_logs', vehicleId);
  static Future<List<Map<String, dynamic>>> getExpenses({int? vehicleId}) => _getRows('expenses', vehicleId);
  static Future<List<Map<String, dynamic>>> getReminders({int? vehicleId}) => _getRows('reminders', vehicleId);
  /// Vehicle expense ke liye central TransactionsService mein ledger entry banata hai.
  static Future<int> _createExpenseTransaction({
    required double amount,
    required int walletId,
    required String category,
    required String note,
    required DateTime date,
  }) async {
    if (!amount.isFinite || amount <= 0) throw Exception('Enter a valid expense amount.');
    final db = DatabaseManager.instance.database;
    final id = await db.transaction((txn) =>
      TransactionsService.createExpenseLedgerEntry(
        txn,
        amount: amount,
        walletId: walletId,
        category: category,
        note: note,
        date: date.toIso8601String(),
      ),
    );
    AppRefreshController.notifyChanged();
    return id;
  }

  /// Existing vehicle expense ki central ledger entry update karta hai.
  static Future<void> _updateExpenseTransaction({
    required int id,
    required double amount,
    required int walletId,
    required String category,
    required String note,
    required DateTime date,
  }) async {
    if (!amount.isFinite || amount <= 0) throw Exception('Enter a valid expense amount.');
    final db = DatabaseManager.instance.database;
    await db.transaction((txn) =>
      TransactionsService.updateExpenseLedgerEntry(
        txn,
        id: id,
        amount: amount,
        walletId: walletId,
        category: category,
        note: note,
        date: date.toIso8601String(),
      ),
    );
    AppRefreshController.notifyChanged();
  }

  /// Linked expense ko archive karke central ledger se delete karta hai.
  static Future<void> _deleteExpenseTransaction(int id) async {
    final db = DatabaseManager.instance.database;
    final rows = await db.query('transactions',
      where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return;
    final record = Map<String, dynamic>.from(rows.first);
    if (record['type']?.toString().toLowerCase() != 'expense') {
      throw Exception('Linked vehicle transaction is not an expense.');
    }
    final archiveId = await RecycleBinArchiveService.archive(
      type: 'Transaction',
      title: 'Expense • ${record['amount']}',
      table: 'transactions',
      id: id,
      record: record,
    );
    try {
      await db.transaction((txn) =>
        TransactionsService.deleteExpenseLedgerEntry(txn, id),
      );
      AppRefreshController.notifyChanged();
    } catch (_) {
      await RecycleBinArchiveService.discardArchive(archiveId);
      rethrow;
    }
  }

  /// Vehicle ko naya record ya existing record ki update ke taur par save karta hai.
  static Future<void> saveVehicle(Map<String, dynamic> vehicle) async {
    final data = await _read();
    final rows = (data['vehicles'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final id = vehicle['id'] as int?;
    if (id == null) {
      vehicle['id'] = newId();
      vehicle['created_at'] = DateTime.now().toIso8601String();
      rows.add(vehicle);
    } else {
      final index = rows.indexWhere((e) => e['id'] == id);
      if (index < 0) throw Exception('Vehicle not found.');
      rows[index] = vehicle;
    }
    data['vehicles'] = rows;
    await _write(data);
  }

  /// Linked records na hon to vehicle ko recycle bin mein archive karke delete karta hai.
  static Future<void> deleteVehicle(int id) async {
    final data = await _read();
    bool linked(String key) => (data[key] as List).any((e) => e is Map && e['vehicle_id'] == id);
    if (linked('fuel_logs') || linked('expenses') || linked('reminders')) {
      throw Exception('This vehicle has records. Manage its linked records first.');
    }
    final rows = (data['vehicles'] as List).whereType<Map>().where((e) => e['id'] == id).toList();
    if (rows.isEmpty) return;
    await RecycleBinArchiveService.archive(type: 'Vehicle', title: rows.first['name']?.toString() ?? 'Vehicle',
      table: 'vehicle_manager_data_v1:vehicles', id: id, record: Map<String, dynamic>.from(rows.first));
    data['vehicles'] = (data['vehicles'] as List).where((e) => e is Map && e['id'] != id).toList();
    await _write(data);
  }

  /// Odometer reading ko pehle se saved readings ke against validate karta hai.
  static Future<void> _validateOdometer(int vehicleId, double reading, {int? ignoreFuelId, int? ignoreExpenseId}) async {
    if (!reading.isFinite || reading < 0) throw Exception('Enter a valid odometer reading.');
    final data = await _read();
    final readings = <double>[];
    for (final key in ['fuel_logs', 'expenses']) {
      for (final row in data[key] as List) {
        if (row is Map && row['vehicle_id'] == vehicleId &&
            !(key == 'fuel_logs' && row['id'] == ignoreFuelId) &&
            !(key == 'expenses' && row['id'] == ignoreExpenseId) && row['odometer'] is num) {
          readings.add((row['odometer'] as num).toDouble());
        }
      }
    }
    if (readings.isNotEmpty && reading < readings.reduce((a,b) => a > b ? a : b)) {
      throw Exception('Odometer reading cannot be lower than a previous vehicle record.');
    }
  }

  /// Fuel log save karke uska expense ledger entry ke saath link banata hai.
  static Future<int> addFuel({
    required int vehicleId, required String vehicleName, required DateTime date,
    required double odometer, required double quantity, required double unitPrice,
    required bool fullTank, required int walletId, required String station,
    required String notes, required String unit,
  }) async {
    if (!quantity.isFinite || quantity <= 0 || !unitPrice.isFinite || unitPrice <= 0) {
      throw Exception('Enter valid quantity and unit price.');
    }
    await _validateOdometer(vehicleId, odometer);
    final total = quantity * unitPrice;
    final txId = await _createExpenseTransaction(
      amount: total, walletId: walletId, category: 'Vehicle Fuel',
      note: 'Fuel • $vehicleName • ${quantity.toStringAsFixed(2)} $unit • ${odometer.toStringAsFixed(0)} km${station.isEmpty ? '' : ' • $station'}',
      date: date);
    try {
      final data = await _read();
      final id = newId();
      (data['fuel_logs'] as List).add({
        'id': id, 'vehicle_id': vehicleId, 'date': date.toIso8601String(),
        'odometer': odometer, 'quantity': quantity, 'unit_price': unitPrice,
        'total': total, 'full_tank': fullTank, 'wallet_id': walletId,
        'station': station, 'notes': notes, 'unit': unit, 'transaction_id': txId,
      });
      await _write(data);
      return id;
    } catch (_) {
      await _deleteExpenseTransaction(txId);
      rethrow;
    }
  }

  /// Vehicle expense aur uski finance ledger entry ko link karke save karta hai.
  static Future<int> addExpense({
    required int vehicleId, required String vehicleName, required DateTime date,
    required double amount, required double odometer, required int walletId,
    required String category, required String vendor, required String notes,
  }) async {
    if (!amount.isFinite || amount <= 0) throw Exception('Enter a valid amount.');
    await _validateOdometer(vehicleId, odometer);
    final txId = await _createExpenseTransaction(
      amount: amount, walletId: walletId, category: 'Vehicle • $category',
      note: 'Vehicle • $vehicleName • $category${vendor.isEmpty ? '' : ' • $vendor'}${notes.isEmpty ? '' : ' • $notes'}',
      date: date);
    try {
      final data = await _read();
      final id = newId();
      (data['expenses'] as List).add({
        'id': id, 'vehicle_id': vehicleId, 'date': date.toIso8601String(),
        'amount': amount, 'odometer': odometer, 'wallet_id': walletId,
        'category': category, 'vendor': vendor, 'notes': notes, 'transaction_id': txId,
      });
      await _write(data);
      return id;
    } catch (_) {
      await _deleteExpenseTransaction(txId);
      rethrow;
    }
  }

  /// Fuel log update karta hai aur failure par purani ledger values restore karta hai.
  static Future<void> updateFuel({
    required int id, required int vehicleId, required String vehicleName,
    required DateTime date, required double odometer, required double quantity,
    required double unitPrice, required bool fullTank, required int walletId,
    required String station, required String notes, required String unit,
  }) async {
    if (!quantity.isFinite || quantity <= 0 || !unitPrice.isFinite || unitPrice <= 0) {
      throw Exception('Enter valid quantity and unit price.');
    }
    await _validateOdometer(vehicleId, odometer, ignoreFuelId: id);
    final data = await _read();
    final rows = (data['fuel_logs'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final index = rows.indexWhere((e) => e['id'] == id);
    if (index < 0) throw Exception('Fuel entry not found.');
    final old = rows[index];
    final txId = old['transaction_id'];
    if (txId is! int) throw Exception('Linked finance transaction was not found.');
    final oldVehicle = (data['vehicles'] as List).whereType<Map>().where((v) => v['id'] == old['vehicle_id']).toList();
    final oldVehicleName = oldVehicle.isEmpty ? 'Vehicle' : (oldVehicle.first['name'] ?? 'Vehicle').toString();
    final oldQuantity = (old['quantity'] as num).toDouble();
    final oldUnit = (old['unit'] ?? 'L').toString();
    final oldStation = (old['station'] ?? '').toString();
    final oldOdometer = (old['odometer'] as num).toDouble();
    final oldDate = (old['date'] ?? DateTime.now().toIso8601String()).toString();
    final oldTotal = (old['total'] as num).toDouble();
    final oldWallet = (old['wallet_id'] as num).toInt();
    final total = quantity * unitPrice;
    String note(String name, double qty, String measure, double km, String place) =>
      'Fuel • $name • ${qty.toStringAsFixed(2)} $measure • ${km.toStringAsFixed(0)} km${place.isEmpty ? '' : ' • $place'}';
    await _updateExpenseTransaction(id: txId, amount: total, walletId: walletId,
      category: 'Vehicle Fuel',
      note: note(vehicleName, quantity, unit, odometer, station), date: date);
    rows[index] = {
      'id': id, 'vehicle_id': vehicleId, 'date': date.toIso8601String(),
      'odometer': odometer, 'quantity': quantity, 'unit_price': unitPrice,
      'total': total, 'full_tank': fullTank, 'wallet_id': walletId,
      'station': station, 'notes': notes, 'unit': unit, 'transaction_id': txId,
    };
    data['fuel_logs'] = rows;
    try {
      await _write(data);
    } catch (_) {
      await _updateExpenseTransaction(id: txId, amount: oldTotal, walletId: oldWallet,
        category: 'Vehicle Fuel',
        note: note(oldVehicleName, oldQuantity, oldUnit, oldOdometer, oldStation),
        date: DateTime.parse(oldDate));
      rethrow;
    }
  }

  /// Vehicle expense update karta hai aur failure par purani ledger values restore karta hai.
  static Future<void> updateExpense({
    required int id, required int vehicleId, required String vehicleName,
    required DateTime date, required double amount, required double odometer,
    required int walletId, required String category, required String vendor,
    required String notes,
  }) async {
    if (!amount.isFinite || amount <= 0) throw Exception('Enter a valid amount.');
    await _validateOdometer(vehicleId, odometer, ignoreExpenseId: id);
    final data = await _read();
    final rows = (data['expenses'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final index = rows.indexWhere((e) => e['id'] == id);
    if (index < 0) throw Exception('Vehicle expense not found.');
    final old = rows[index];
    final txId = old['transaction_id'];
    if (txId is! int) throw Exception('Linked finance transaction was not found.');
    final oldVehicle = (data['vehicles'] as List).whereType<Map>().where((v) => v['id'] == old['vehicle_id']).toList();
    final oldVehicleName = oldVehicle.isEmpty ? 'Vehicle' : (oldVehicle.first['name'] ?? 'Vehicle').toString();
    final oldAmount = (old['amount'] as num).toDouble();
    final oldWallet = (old['wallet_id'] as num).toInt();
    final oldCategory = (old['category'] ?? 'Other').toString();
    final oldVendor = (old['vendor'] ?? '').toString();
    final oldNotes = (old['notes'] ?? '').toString();
    final oldDate = (old['date'] ?? DateTime.now().toIso8601String()).toString();
    String note(String name, String type, String shop, String memo) =>
      'Vehicle • $name • $type${shop.isEmpty ? '' : ' • $shop'}${memo.isEmpty ? '' : ' • $memo'}';
    await _updateExpenseTransaction(id: txId, amount: amount, walletId: walletId,
      category: 'Vehicle • $category',
      note: note(vehicleName, category, vendor, notes), date: date);
    rows[index] = {
      'id': id, 'vehicle_id': vehicleId, 'date': date.toIso8601String(),
      'amount': amount, 'odometer': odometer, 'wallet_id': walletId,
      'category': category, 'vendor': vendor, 'notes': notes, 'transaction_id': txId,
    };
    data['expenses'] = rows;
    try {
      await _write(data);
    } catch (_) {
      await _updateExpenseTransaction(id: txId, amount: oldAmount, walletId: oldWallet,
        category: 'Vehicle • $oldCategory',
        note: note(oldVehicleName, oldCategory, oldVendor, oldNotes),
        date: DateTime.parse(oldDate));
      rethrow;
    }
  }

  /// Fuel ya expense record ko archive karke linked finance entry safely remove karta hai.
  static Future<void> _deleteLinked(String key, int id) async {
    final data = await _read();
    final rows = (data[key] as List).whereType<Map>().toList();
    Map? record;
    for (final row in rows) { if (row['id'] == id) { record = row; break; } }
    if (record == null) return;
    final archiveId = await RecycleBinArchiveService.archive(type: key == 'fuel_logs' ? 'Vehicle Fuel Log' : 'Vehicle Expense',
      title: record['notes']?.toString().isNotEmpty == true ? record['notes'].toString() : (key == 'fuel_logs' ? 'Fuel Log' : 'Vehicle Expense'),
      table: 'vehicle_manager_data_v1:$key', id: id, record: Map<String, dynamic>.from(record));
    final previous = data[key];
    data[key] = rows.where((e) => e['id'] != id).toList();
    await _write(data);
    try {
      final txId = record['transaction_id'];
      if (txId is int) await _deleteExpenseTransaction(txId);
    } catch (_) {
      data[key] = previous;
      await _write(data);
      await RecycleBinArchiveService.discardArchive(archiveId);
      rethrow;
    }
  }
  static Future<void> deleteFuel(int id) => _deleteLinked('fuel_logs', id);
  static Future<void> deleteExpense(int id) => _deleteLinked('expenses', id);

  /// Vehicle reminder ko create ya update karke saved list mein rakhta hai.
  static Future<void> saveReminder(Map<String, dynamic> reminder) async {
    final data = await _read();
    final rows = (data['reminders'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final id = reminder['id'] as int?;
    if (id == null) {
      reminder['id'] = newId();
      reminder['created_at'] = DateTime.now().toIso8601String();
      rows.add(reminder);
    } else {
      final index = rows.indexWhere((e) => e['id'] == id);
      if (index < 0) throw Exception('Reminder not found.');
      rows[index] = reminder;
    }
    data['reminders'] = rows;
    await _write(data);
  }
  /// Vehicle reminder ko recycle bin ke liye archive karke remove karta hai.
  static Future<void> deleteReminder(int id) async {
    final data = await _read();
    final rows = (data['reminders'] as List).whereType<Map>().toList();
    final matches = rows.where((e) => e['id'] == id).toList();
    if (matches.isEmpty) return;
    await RecycleBinArchiveService.archive(type: 'Vehicle Reminder',
      title: matches.first['title']?.toString() ?? 'Vehicle Reminder',
      table: 'vehicle_manager_data_v1:reminders', id: id,
      record: Map<String, dynamic>.from(matches.first));
    data['reminders'] = rows.where((e) => e['id'] != id).toList();
    await _write(data);
  }
  /// Archived vehicle-related record ko validated collection mein restore karta hai.
  static Future<void> restoreArchivedRecord(
    Transaction txn, {
    required String table,
    required String sourceId,
    required Map<String, dynamic> record,
  }) async {
    const allowed = {'vehicles', 'fuel_logs', 'expenses', 'reminders'};
    const prefix = 'vehicle_manager_data_v1:';
    if (!table.startsWith(prefix)) {
      throw ArgumentError.value(table, 'table');
    }
    final arrayName = table.substring(prefix.length);
    if (!allowed.contains(arrayName)) {
      throw Exception('Unsupported vehicle record type.');
    }
    final settings = await txn.query('app_settings',
      columns: ['setting_value'], where: 'setting_key = ?',
      whereArgs: [_storageKey], limit: 1);
    final data = settings.isEmpty
        ? <String, dynamic>{
            'vehicles': [], 'fuel_logs': [], 'expenses': [], 'reminders': []
          }
        : Map<String, dynamic>.from(
            jsonDecode(settings.first['setting_value']?.toString() ?? '{}') as Map);
    final current = (data[arrayName] as List? ?? [])
        .whereType<Map>()
        .map((entry) => Map<String, dynamic>.from(entry))
        .toList();
    if (current.any((entry) => entry['id'].toString() == sourceId)) {
      throw Exception('A record with this ID already exists.');
    }
    current.add(record);
    data[arrayName] = current;
    await txn.insert('app_settings', {
      'setting_key': _storageKey,
      'setting_value': jsonEncode(data),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

}
