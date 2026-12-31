import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:my_finance/core/database/database_manager.dart';
import 'package:my_finance/modules/finance/models/finance_category.dart';
import 'package:my_finance/core/services/recycle_bin_archive_service.dart';

/// Application ke shared DatabaseManager connection ke zariye categories save karta hai.
///
/// Categories app_settings mein store hoti hain aur category manager, transaction forms,
/// budgets aur recurring transactions mein shared hoti hain.
class CategoryService {
  CategoryService._();

  static const _incomeAdditionsVersionKey = 'income_category_additions_v2';
  static const _expenseAdditionsVersionKey = 'expense_category_additions_v1';

  static List<Map<String, dynamic>> _additionalIncomeCategories() => [
    {'name': 'ABC Digital', 'icon': Icons.music_note_outlined.codePoint},
    {'name': 'ASCAP', 'icon': Icons.music_note_outlined.codePoint},
    {'name': 'Believe Music', 'icon': Icons.music_note_outlined.codePoint},
    {'name': 'Broadcast Music Inc', 'icon': Icons.music_note_outlined.codePoint},
    {'name': 'Commission', 'icon': Icons.payments_outlined.codePoint},
    {'name': 'Consulting', 'icon': Icons.work_outline.codePoint},
    {'name': 'Distrokid', 'icon': Icons.music_note_outlined.codePoint},
    {'name': 'Euphoria Media', 'icon': Icons.music_note_outlined.codePoint},
    {'name': 'E-Commerce', 'icon': Icons.shopping_bag_outlined.codePoint},
    {'name': 'Crypto / Forex', 'icon': Icons.currency_exchange_outlined.codePoint},
    {'name': 'Freelance / Services', 'icon': Icons.work_outline.codePoint},
    {'name': 'Gallery Vision', 'icon': Icons.photo_library_outlined.codePoint},
    {'name': 'Google / YouTube', 'icon': Icons.smart_display_outlined.codePoint},
    {'name': 'Label Engine', 'icon': Icons.album_outlined.codePoint},
    {'name': 'Loan / Rent', 'icon': Icons.payments_outlined.codePoint},
    {'name': 'Onerpm', 'icon': Icons.music_note_outlined.codePoint},
    {'name': 'Move In', 'icon': Icons.move_to_inbox_outlined.codePoint},
    {'name': 'Route Note', 'icon': Icons.music_note_outlined.codePoint},
    {'name': 'Royalties', 'icon': Icons.payments_outlined.codePoint},
    {'name': 'Stocks', 'icon': Icons.trending_up_outlined.codePoint},
    {'name': 'The Orchard Music', 'icon': Icons.music_note_outlined.codePoint},
    {'name': 'Trading', 'icon': Icons.trending_up_outlined.codePoint},
  ];

  static List<Map<String, dynamic>> _additionalExpenseCategories() => [
    {'name': 'ATM / Bank Fee', 'icon': Icons.account_balance_outlined.codePoint},
    {'name': 'Accommodation', 'icon': Icons.hotel_outlined.codePoint},
    {'name': 'Electronics', 'icon': Icons.devices_outlined.codePoint},
    {'name': 'Friends', 'icon': Icons.people_outline.codePoint},
    {'name': 'Fuel / Maintenance', 'icon': Icons.local_gas_station_outlined.codePoint},
    {'name': 'Groceries', 'icon': Icons.local_grocery_store_outlined.codePoint},
    {'name': 'Household', 'icon': Icons.chair_outlined.codePoint},
    {'name': 'Installment', 'icon': Icons.payment_outlined.codePoint},
    {'name': 'Investment', 'icon': Icons.trending_up_outlined.codePoint},
    {'name': 'Loss', 'icon': Icons.trending_down_outlined.codePoint},
    {'name': 'Loan / Rent', 'icon': Icons.payments_outlined.codePoint},
    {'name': 'Misc', 'icon': Icons.more_horiz_rounded.codePoint},
    {'name': 'Move Out', 'icon': Icons.outbox_outlined.codePoint},
    {'name': 'Office', 'icon': Icons.business_outlined.codePoint},
    {'name': 'Tax', 'icon': Icons.request_quote_outlined.codePoint},
    {'name': 'LAW / Police', 'icon': Icons.gavel_outlined.codePoint},
  ];

  static List<Map<String, dynamic>> _defaultCategories(String type) {
    final income = [
      {'name': 'Salary', 'icon': Icons.account_balance_wallet_outlined.codePoint},
      {'name': 'Business', 'icon': Icons.business_center_outlined.codePoint},
      {'name': 'Investment', 'icon': Icons.trending_up_outlined.codePoint},
      {'name': 'Gift', 'icon': Icons.card_giftcard_outlined.codePoint},
      {'name': 'Rental Income', 'icon': Icons.home_work_outlined.codePoint},
      {'name': 'Freelance', 'icon': Icons.laptop_mac_outlined.codePoint},
      {'name': 'Interest / Profit', 'icon': Icons.savings_outlined.codePoint},
      {'name': 'Other Income', 'icon': Icons.more_horiz_rounded.codePoint},
      ..._additionalIncomeCategories(),
    ];
    final expense = [
      {'name': 'Food & Dining', 'icon': Icons.restaurant_outlined.codePoint},
      {'name': 'Transport', 'icon': Icons.directions_car_outlined.codePoint},
      {'name': 'Shopping', 'icon': Icons.shopping_bag_outlined.codePoint},
      {'name': 'Rent / Home', 'icon': Icons.home_outlined.codePoint},
      {'name': 'Bills & Utilities', 'icon': Icons.receipt_long_outlined.codePoint},
      {'name': 'Health', 'icon': Icons.health_and_safety_outlined.codePoint},
      {'name': 'Education', 'icon': Icons.school_outlined.codePoint},
      {'name': 'Clothing', 'icon': Icons.checkroom_outlined.codePoint},
      {'name': 'Mobile & Internet', 'icon': Icons.phone_android_outlined.codePoint},
      {'name': 'Family', 'icon': Icons.people_outline.codePoint},
      {'name': 'Travel', 'icon': Icons.flight_outlined.codePoint},
      {'name': 'Entertainment', 'icon': Icons.movie_outlined.codePoint},
      {'name': 'Charity', 'icon': Icons.volunteer_activism_outlined.codePoint},
      {'name': 'Other Expense', 'icon': Icons.more_horiz_rounded.codePoint},
      ..._additionalExpenseCategories(),
    ];
    final categories = (type == 'Income' ? income : expense)
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    categories.sort((a, b) => (a['name'] ?? '').toString().toLowerCase()
        .compareTo((b['name'] ?? '').toString().toLowerCase()));
    return categories;
  }

  static Future<void> _saveMaps(
    String key,
    List<Map<String, dynamic>> values,
  ) async {
    await DatabaseManager.instance.database.insert(
      'app_settings',
      {'setting_key': key, 'setting_value': jsonEncode(values)},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    AppRefreshController.notifyChanged();
  }

  static String _normalizedType(String type) {
    final normalized = type.trim().toLowerCase();
    if (normalized == 'income') return 'Income';
    if (normalized == 'expense') return 'Expense';
    throw ArgumentError.value(type, 'type', 'Expected income or expense.');
  }

  static Future<List<Map<String, dynamic>>> getCategoryMaps(
    String type,
  ) async {
    final normalizedType = _normalizedType(type);
    final key = normalizedType == 'Income'
        ? 'income_categories'
        : 'expense_categories';
    final db = DatabaseManager.instance.database;
    final rows = await db.query(
      'app_settings',
      columns: ['setting_value'],
      where: 'setting_key = ?',
      whereArgs: [key],
      limit: 1,
    );

    final raw = rows.isEmpty ? null : rows.first['setting_value']?.toString();
    if (raw == null || raw.isEmpty) {
      final defaults = _defaultCategories(normalizedType);
      await _saveMaps(key, defaults);
      if (normalizedType == 'Income') {
        await db.insert(
          'app_settings',
          {'setting_key': _incomeAdditionsVersionKey, 'setting_value': '4'},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      return defaults;
    }

    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        final categories = decoded
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();

        final additionsVersionKey = normalizedType == 'Income'
            ? _incomeAdditionsVersionKey
            : _expenseAdditionsVersionKey;
        final additionsVersion = normalizedType == 'Income' ? '3' : '1';
        final versionRows = await db.query(
          'app_settings',
          columns: ['setting_value'],
          where: 'setting_key = ?',
          whereArgs: [additionsVersionKey],
          limit: 1,
        );
        if (versionRows.isEmpty ||
            versionRows.first['setting_value']?.toString() != additionsVersion) {
          final existingNames = categories
              .map((item) => (item['name'] ?? '').toString().toLowerCase())
              .toSet();
          final additions = normalizedType == 'Income'
              ? _additionalIncomeCategories()
              : _additionalExpenseCategories();
          for (final addition in additions) {
            final name = addition['name'].toString();
            if (existingNames.add(name.toLowerCase())) {
              categories.add(Map<String, dynamic>.from(addition));
            }
          }
          await _saveMaps(key, categories);
          await db.insert(
            'app_settings',
            {'setting_key': additionsVersionKey, 'setting_value': additionsVersion},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
        categories.sort((a, b) => (a['name'] ?? '').toString().toLowerCase()
            .compareTo((b['name'] ?? '').toString().toLowerCase()));
        await _saveMaps(key, categories);
        return categories;
      }
    } catch (_) {
      // Agar saved data valid na ho to original default categories dobara use hoti hain.
    }

    final defaults = _defaultCategories(normalizedType);
    await _saveMaps(key, defaults);
    if (normalizedType == 'Income') {
      await db.insert(
        'app_settings',
        {'setting_key': _incomeAdditionsVersionKey, 'setting_value': '4'},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    return defaults;
  }

  static Future<void> saveCategoryMaps(
    String type,
    List<Map<String, dynamic>> categories,
  ) async {
    final normalizedType = _normalizedType(type);
    final key = normalizedType == 'Income'
        ? 'income_categories'
        : 'expense_categories';
    final values = categories.map((item) => <String, dynamic>{
      'name': (item['name'] ?? '').toString().trim(),
      'icon': item['icon'] is num
          ? (item['icon'] as num).toInt()
          : int.tryParse(item['icon']?.toString() ?? '') ?? 0,
      'is_active': (item['is_active'] as int? ?? 1) == 1 ? 1 : 0,
    }).toList();
    await _saveMaps(key, values);
  }

  static Future<List<Map<String, dynamic>>> getActiveCategoryMaps(
    String type,
  ) async {
    final categories = await getCategoryMaps(type);
    return categories.where((item) => (item['is_active'] as int? ?? 1) == 1).toList();
  }

  static Future<List<FinanceCategory>> getCategories(
    String type, {
    int? parentId,
  }) async {
    if (parentId != null) return [];

    final normalizedType = _normalizedType(type);
    final stored = await getCategoryMaps(normalizedType);
    return stored.asMap().entries.where((entry) =>
      (entry.value['is_active'] as int? ?? 1) == 1).map((entry) {
      final value = entry.value;
      final rawIcon = value['icon'];
      final iconCode = rawIcon is num
          ? rawIcon.toInt()
          : int.tryParse(rawIcon?.toString() ?? '') ?? 0;

      return FinanceCategory(
        id: entry.key + 1,
        name: (value['name'] ?? '').toString(),
        type: normalizedType.toLowerCase(),
        icon: iconCode.toString(),
      );
    }).where((item) => item.name.isNotEmpty).toList();
  }

  static Future<void> _save(
    String type,
    List<FinanceCategory> categories,
  ) async {
    final normalizedType = _normalizedType(type);
    final values = categories.map((item) => <String, dynamic>{
      'name': item.name.trim(),
      'icon': int.tryParse(item.icon) ?? 0,
    }).toList();
    final key = normalizedType == 'Income'
        ? 'income_categories'
        : 'expense_categories';
    await _saveMaps(key, values);
  }

  static Future<int> addCategory(FinanceCategory category) async {
    final normalizedType = _normalizedType(category.type);
    final items = await getCategories(normalizedType);
    final name = category.name.trim();

    if (name.isEmpty) {
      throw ArgumentError.value(category.name, 'name', 'Category name is required.');
    }
    if (items.any((item) => item.name.toLowerCase() == name.toLowerCase())) {
      throw Exception('Category already exists.');
    }

    items.add(FinanceCategory(
      name: name,
      type: normalizedType.toLowerCase(),
      icon: category.icon,
    ));
    await _save(normalizedType, items);
    return items.length;
  }

  static Future<int> updateCategory(FinanceCategory category) async {
    final normalizedType = _normalizedType(category.type);
    final items = await getCategories(normalizedType);
    final index = category.id == null ? -1 : category.id! - 1;

    if (index < 0 || index >= items.length) {
      throw Exception('Category not found.');
    }

    final name = category.name.trim();
    if (name.isEmpty) {
      throw ArgumentError.value(category.name, 'name', 'Category name is required.');
    }
    if (items.asMap().entries.any((entry) =>
        entry.key != index &&
        entry.value.name.toLowerCase() == name.toLowerCase())) {
      throw Exception('Category already exists.');
    }

    items[index] = FinanceCategory(
      id: category.id,
      name: name,
      type: normalizedType.toLowerCase(),
      icon: category.icon,
    );
    await _save(normalizedType, items);
    return 1;
  }

  static Future<int> deleteCategory(
    int id, {
    String type = 'expense',
  }) async {
    final normalizedType = _normalizedType(type);
    final items = await getCategories(normalizedType);
    final index = id - 1;

    if (index < 0 || index >= items.length) return 0;

    final removed = items[index];
    await RecycleBinArchiveService.archive(type: 'Category', title: removed.name,
      table: normalizedType == 'Income' ? 'income_categories' : 'expense_categories',
      id: id, record: {'name': removed.name, 'icon': int.tryParse(removed.icon) ?? 0, '_index': index});
    items.removeAt(index);
    await _save(normalizedType, items);
    return 1;
  }
  /// Deleted category ko caller ki transaction mein uski original position par restore karta hai.
  /// Recycle Bin envelope uska coordinator remove karta hai.
  static Future<void> restoreArchivedCategory(
    Transaction txn, {
    required String settingKey,
    required Map<String, dynamic> record,
  }) async {
    if (settingKey != 'income_categories' &&
        settingKey != 'expense_categories') {
      throw ArgumentError.value(settingKey, 'settingKey');
    }
    final settings = await txn.query(
      'app_settings',
      columns: ['setting_value'],
      where: 'setting_key = ?',
      whereArgs: [settingKey],
      limit: 1,
    );
    final current = settings.isEmpty
        ? <Map<String, dynamic>>[]
        : (jsonDecode(settings.first['setting_value']?.toString() ?? '[]')
                as List)
            .whereType<Map>()
            .map((entry) => Map<String, dynamic>.from(entry))
            .toList();
    final name = (record['name'] ?? '').toString();
    if (current.any((entry) =>
        (entry['name'] ?? '').toString().toLowerCase() ==
        name.toLowerCase())) {
      throw Exception('A category with this name already exists.');
    }
    final index = (record.remove('_index') as num?)?.toInt() ??
        current.length;
    final position = index.clamp(0, current.length).toInt();
    current.insert(position, record);
    await txn.insert(
      'app_settings',
      {'setting_key': settingKey, 'setting_value': jsonEncode(current)},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

}
