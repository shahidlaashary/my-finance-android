import 'dart:convert';

import 'package:my_finance/core/database/database_manager.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';

/// Property, tenant, contract aur property-document records manage karta hai.
class PropertiesService {
  PropertiesService._();


  static Future<void> _archive(dynamic txn, {required String type, required String title, required String table, required Map<String, dynamic> record, List<Map<String, dynamic>> related = const []}) async {
    final now = DateTime.now();
    await txn.insert('recycle_bin', {'entity_type': type, 'entity_title': title, 'source_table': table, 'source_id': record['id'].toString(), 'payload': jsonEncode(record), 'related_payload': related.isEmpty ? null : jsonEncode(related), 'deleted_at': now.toIso8601String(), 'expires_at': now.add(const Duration(days: 30)).toIso8601String()});
  }

  static Future<void> deleteProperty(int id) async {
    final db = DatabaseManager.instance.database;
    await db.transaction((txn) async {
      final rows = await txn.query('properties', where: 'id = ?', whereArgs: [id], limit: 1);
      if (rows.isEmpty) throw StateError('Property not found.');
      final related = <Map<String, dynamic>>[];
      for (final table in ['properties_owner_links', 'properties_documents', 'properties_maintenance']) {
        for (final row in await txn.query(table, where: 'property_id = ?', whereArgs: [id])) { related.add({...row, '_related_table': table}); }
      }
      final contracts = await txn.query('properties_contracts', where: 'property_id = ?', whereArgs: [id]);
      for (final c in contracts) {
        related.add({...c, '_related_table': 'properties_contracts'});
        for (final row in await txn.query('properties_rent_schedules', where: 'contract_id = ?', whereArgs: [c['id']])) { related.add({...row, '_related_table': 'properties_rent_schedules'}); }
        for (final row in await txn.query('properties_rent_payments', where: 'contract_id = ?', whereArgs: [c['id']})) { related.add({...row, '_related_table': 'properties_rent_payments'}); }
      }
      await _archive(txn, type: 'Property', title: rows.first['name'].toString(), table: 'properties', record: rows.first, related: related);
      await txn.delete('properties_owner_links', where: 'property_id = ?', whereArgs: [id]);
      await txn.delete('properties_documents', where: 'property_id = ?', whereArgs: [id]);
      await txn.delete('properties_maintenance', where: 'property_id = ?', whereArgs: [id]);
      for (final c in contracts) {
        await txn.delete('properties_rent_payments', where: 'contract_id = ?', whereArgs: [c['id']]);
        await txn.delete('properties_rent_schedules', where: 'contract_id = ?', whereArgs: [c['id']]);
        await txn.delete('properties_contracts', where: 'id = ?', whereArgs: [c['id']]);
      }
      await txn.delete('properties', where: 'id = ?', whereArgs: [id]);
    });
    AppRefreshController.notifyChanged();
  }

  static Future<List<Map<String, dynamic>>> properties() async {
    return DatabaseManager.instance.database.query('properties', orderBy: 'name COLLATE NOCASE');
  }

  static Future<List<Map<String, dynamic>>> tenants() async {
    return DatabaseManager.instance.database.query('properties_tenants', orderBy: 'name COLLATE NOCASE');
  }

  static Future<List<Map<String, dynamic>>> contracts() async {
    return DatabaseManager.instance.database.rawQuery('''
      SELECT c.*, p.name AS property_name, t.name AS tenant_name
      FROM properties_contracts c
      LEFT JOIN properties p ON p.id = c.property_id
      LEFT JOIN properties_tenants t ON t.id = c.tenant_id
      ORDER BY c.start_date DESC, c.id DESC
    ''');
  }


  static Future<List<Map<String, dynamic>>> maintenance({int? propertyId, String? status}) async {
    final clauses=<String>[],args=<Object?>[];
    if(propertyId!=null){clauses.add('m.property_id = ?');args.add(propertyId);}
    if(status!=null){clauses.add('m.status = ?');args.add(status);}
    return DatabaseManager.instance.database.rawQuery('''
      SELECT m.*, p.name AS property_name
      FROM properties_maintenance m
      LEFT JOIN properties p ON p.id = m.property_id
      ${clauses.isEmpty?'':'WHERE ${clauses.join(' AND ')}'}
      ORDER BY CASE m.priority WHEN 'Urgent' THEN 0 WHEN 'High' THEN 1 WHEN 'Medium' THEN 2 ELSE 3 END,
        CASE WHEN m.due_date = '' THEN 1 ELSE 0 END, m.due_date ASC, m.id DESC
    ''',args);
  }

  static Future<int> saveMaintenance({
    int? id,
    required int propertyId,
    required String title,
    required String description,
    required String category,
    required String priority,
    required String assignedTo,
    required double estimatedCost,
    required double actualCost,
    required String status,
    required String dueDate,
    required String completedDate,
    required String photoPath,
  }) async {
    if(title.trim().isEmpty || !estimatedCost.isFinite || estimatedCost<0 ||
       !actualCost.isFinite || actualCost<0) {
      throw ArgumentError('Enter valid maintenance details.');
    }
    final db=DatabaseManager.instance.database;
    final values=<String,Object?>{
      'property_id':propertyId,'title':title.trim(),'description':description.trim(),
      'category':category,'priority':priority,'assigned_to':assignedTo.trim(),
      'estimated_cost':estimatedCost,'actual_cost':actualCost,'status':status,
      'due_date':dueDate,'completed_date':completedDate,'photo_path':photoPath,
    };
    final result=await db.transaction<int>((txn) async {
      final property=await txn.query(
        'properties',
        columns:['id'],
        where:'id = ?',
        whereArgs:[propertyId],
        limit:1,
      );
      if(property.isEmpty)throw StateError('Select a valid property.');

      if(id==null) {
        return txn.insert('properties_maintenance',{
          ...values,
          'created_at':DateTime.now().toIso8601String(),
        });
      }

      final updated=await txn.update(
        'properties_maintenance',
        values,
        where:'id = ?',
        whereArgs:[id],
      );
      if(updated==0)throw StateError('Maintenance record not found.');
      return id;
    });
    AppRefreshController.notifyChanged();
    return result;
  }

  static Future<void> deleteMaintenance(int id) async { final db=DatabaseManager.instance.database; await db.transaction((txn) async { final rows=await txn.query('properties_maintenance',where:'id = ?',whereArgs:[id],limit:1); if(rows.isEmpty) throw StateError('Maintenance record not found.'); await _archive(txn,type:'Property Maintenance',title:rows.first['title'].toString(),table:'properties_maintenance',record:rows.first); await txn.delete('properties_maintenance',where:'id = ?',whereArgs:[id]); }); AppRefreshController.notifyChanged(); }
  static Future<List<Map<String, dynamic>>> documents(int propertyId) async {
    return DatabaseManager.instance.database.query(
      'properties_documents',
      where: 'property_id = ?',
      whereArgs: [propertyId],
      orderBy: 'created_at DESC, id DESC',
    );
  }

  static Future<int> saveProperty({
    int? id,
    required String name,
    required String type,
    required String address,
    required String ownership,
    required String area,
    required double purchasePrice,
    required String purchaseDate,
    required double currentValue,
    required String status,
    required String notes,
  }) async {
    if (name.trim().isEmpty || !purchasePrice.isFinite || purchasePrice < 0 ||
        !currentValue.isFinite || currentValue < 0) {
      throw ArgumentError('Enter valid property details.');
    }
    final values = <String, Object?>{
      'name': name.trim(), 'type': type, 'address': address.trim(),
      'ownership': ownership, 'area': area.trim(),
      'purchase_price': purchasePrice, 'purchase_date': purchaseDate,
      'current_value': currentValue, 'status': status, 'notes': notes.trim(),
    };
    final db = DatabaseManager.instance.database;
    final result = id == null
        ? await db.insert('properties', {...values, 'created_at': DateTime.now().toIso8601String()})
        : await db.update('properties', values, where: 'id = ?', whereArgs: [id]);
    if (id != null && result == 0) throw StateError('Property not found.');
    AppRefreshController.notifyChanged();
    return id ?? result;
  }

  static Future<int> saveTenant({
    int? id,
    required String name,
    required String phone,
    required String email,
    required String identityNumber,
    required String notes,
  }) async {
    if (name.trim().isEmpty) throw ArgumentError('Tenant name is required.');
    final values = <String, Object?>{
      'name': name.trim(), 'phone': phone.trim(), 'email': email.trim(),
      'identity_number': identityNumber.trim(), 'notes': notes.trim(),
    };
    final db = DatabaseManager.instance.database;
    final result = id == null
        ? await db.insert('properties_tenants', {...values, 'created_at': DateTime.now().toIso8601String()})
        : await db.update('properties_tenants', values, where: 'id = ?', whereArgs: [id]);
    if (id != null && result == 0) throw StateError('Tenant not found.');
    AppRefreshController.notifyChanged();
    return id ?? result;
  }

  static Future<int> saveContract({
    int? id,
    required int propertyId,
    required int tenantId,
    required String contractType,
    required String startDate,
    required String endDate,
    required double rent,
    required String frequency,
    required double deposit,
    required String status,
    required String notes,
  }) async {
    if (!rent.isFinite || rent < 0 || !deposit.isFinite || deposit < 0) {
      throw ArgumentError('Enter valid contract amounts.');
    }
    const supportedFrequencies = {'Monthly', 'Weekly', 'Quarterly', 'Yearly', 'One-time'};
    const supportedTypes = {'Rental', 'Lease', 'Other'};
    const supportedStatuses = {'Draft', 'Active', 'Expired', 'Terminated'};
    if (!supportedFrequencies.contains(frequency) ||
        !supportedTypes.contains(contractType) ||
        !supportedStatuses.contains(status)) {
      throw ArgumentError('Select valid contract type, frequency, and status.');
    }
    final parsedStart = DateTime.tryParse(startDate);
    final parsedEnd = endDate.trim().isEmpty ? null : DateTime.tryParse(endDate);
    if (parsedStart == null || (endDate.trim().isNotEmpty && parsedEnd == null)) {
      throw ArgumentError('Enter valid contract dates.');
    }
    if (parsedEnd != null && DateTime(parsedEnd.year, parsedEnd.month, parsedEnd.day)
        .isBefore(DateTime(parsedStart.year, parsedStart.month, parsedStart.day))) {
      throw ArgumentError('Contract end date cannot be before its start date.');
    }
    final db = DatabaseManager.instance.database;
    final values = <String, Object?>{
      'property_id': propertyId, 'tenant_id': tenantId,
      'contract_type': contractType, 'start_date': startDate,
      'end_date': endDate, 'rent': rent, 'frequency': frequency,
      'deposit': deposit, 'status': status, 'notes': notes.trim(),
    };
    final result = await db.transaction<int>((txn) async {
      final property = await txn.query(
        'properties',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [propertyId],
        limit: 1,
      );
      final tenant = await txn.query(
        'properties_tenants',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [tenantId],
        limit: 1,
      );
      if (property.isEmpty || tenant.isEmpty) {
        throw StateError('Select a valid property and tenant.');
      }

      if (id == null) {
        return txn.insert('properties_contracts', {
          ...values,
          'created_at': DateTime.now().toIso8601String(),
        });
      }

      final updated = await txn.update(
        'properties_contracts',
        values,
        where: 'id = ?',
        whereArgs: [id],
      );
      if (updated == 0) throw StateError('Contract not found.');
      return id;
    });
    AppRefreshController.notifyChanged();
    return result;
  }

  static Future<int> addDocument({
    required int propertyId,
    required String title,
    required String fileName,
    required String filePath,
    required String mimeType,
  }) async {
    final id = await DatabaseManager.instance.database.insert('properties_documents', {
      'property_id': propertyId, 'title': title.trim(), 'file_name': fileName,
      'file_path': filePath, 'mime_type': mimeType,
      'created_at': DateTime.now().toIso8601String(),
    });
    AppRefreshController.notifyChanged();
    return id;
  }

  static Future<void> updateDocument(
    int id, {
    String? title,
    String? fileName,
    String? filePath,
    String? mimeType,
  }) async {
    final values = <String, Object?>{};
    if (title != null) values['title'] = title.trim();
    if (fileName != null) values['file_name'] = fileName;
    if (filePath != null) values['file_path'] = filePath;
    if (mimeType != null) values['mime_type'] = mimeType;
    if (values.isEmpty) return;
    final changed = await DatabaseManager.instance.database.update(
      'properties_documents', values, where: 'id = ?', whereArgs: [id],
    );
    if (changed == 0) throw StateError('Property document not found.');
    AppRefreshController.notifyChanged();
  }

  static Future<void> deleteDocument(int id) async { final db=DatabaseManager.instance.database; await db.transaction((txn) async { final rows=await txn.query('properties_documents',where:'id = ?',whereArgs:[id],limit:1); if(rows.isEmpty) throw StateError('Property document not found.'); await _archive(txn,type:'Property Document',title:rows.first['title'].toString(),table:'properties_documents',record:rows.first); await txn.delete('properties_documents',where:'id = ?',whereArgs:[id]); }); AppRefreshController.notifyChanged(); }
  static Future<void> deleteTenant(int id) async { final db=DatabaseManager.instance.database; await db.transaction((txn) async { final rows=await txn.query('properties_tenants',where:'id = ?',whereArgs:[id],limit:1); if(rows.isEmpty) throw StateError('Tenant not found.'); final linked=await txn.query('properties_contracts',columns:['id'],where:'tenant_id = ?',whereArgs:[id],limit:1); if(linked.isNotEmpty) throw StateError('Remove this tenant\'s contracts before deleting the tenant.'); await _archive(txn,type:'Property Tenant',title:rows.first['name'].toString(),table:'properties_tenants',record:rows.first); await txn.delete('properties_tenants',where:'id = ?',whereArgs:[id]); }); AppRefreshController.notifyChanged(); }
  static Future<void> deleteOwner(int id) async { final db=DatabaseManager.instance.database; await db.transaction((txn) async { final rows=await txn.query('properties_owners',where:'id = ?',whereArgs:[id],limit:1); if(rows.isEmpty) throw StateError('Owner not found.'); final linked=await txn.query('properties_owner_links',where:'owner_id = ?',whereArgs:[id]); if(linked.isNotEmpty) throw StateError('Unlink this owner from all properties before deleting the owner.'); await _archive(txn,type:'Property Owner',title:rows.first['name'].toString(),table:'properties_owners',record:rows.first); await txn.delete('properties_owners',where:'id = ?',whereArgs:[id]); }); AppRefreshController.notifyChanged(); }
  static Future<List<Map<String, dynamic>>> owners() async {
    return DatabaseManager.instance.database.query('properties_owners', orderBy: 'name COLLATE NOCASE');
  }

  static Future<List<Map<String, dynamic>>> ownersForProperty(int propertyId) async {
    return DatabaseManager.instance.database.rawQuery('''
      SELECT o.*, l.ownership_share, l.id AS link_id
      FROM properties_owner_links l
      JOIN properties_owners o ON o.id = l.owner_id
      WHERE l.property_id = ?
      ORDER BY o.name COLLATE NOCASE
    ''', [propertyId]);
  }

  static Future<int> saveOwner({
    int? id,
    required String name,
    required String phone,
    required String email,
    required String identityNumber,
    required String address,
    required String notes,
  }) async {
    if (name.trim().isEmpty) throw ArgumentError('Owner name is required.');
    final db = DatabaseManager.instance.database;
    final values = <String, Object?>{
      'name': name.trim(), 'phone': phone.trim(), 'email': email.trim(),
      'identity_number': identityNumber.trim(), 'address': address.trim(),
      'notes': notes.trim(),
    };
    final result = id == null
        ? await db.insert('properties_owners', {...values, 'created_at': DateTime.now().toIso8601String()})
        : await db.update('properties_owners', values, where: 'id = ?', whereArgs: [id]);
    if (id != null && result == 0) throw StateError('Owner not found.');
    AppRefreshController.notifyChanged();
    return id ?? result;
  }

  static Future<void> linkOwner({
    required int propertyId,
    required int ownerId,
    double ownershipShare = 100,
  }) async {
    if (!ownershipShare.isFinite || ownershipShare <= 0 || ownershipShare > 100) {
      throw ArgumentError('Ownership share must be between 0 and 100.');
    }
    final db = DatabaseManager.instance.database;
    await db.transaction((txn) async {
      final property = await txn.query('properties', columns: ['id'], where: 'id = ?', whereArgs: [propertyId], limit: 1);
      final owner = await txn.query('properties_owners', columns: ['id'], where: 'id = ?', whereArgs: [ownerId], limit: 1);
      if (property.isEmpty || owner.isEmpty) throw StateError('Select a valid property and owner.');
      final current = await txn.rawQuery(
        'SELECT COALESCE(SUM(ownership_share), 0) AS total FROM properties_owner_links WHERE property_id = ?',
        [propertyId],
      );
      final total = (current.first['total'] as num?)?.toDouble() ?? 0;
      if (total + ownershipShare > 100.000001) {
        throw StateError('Total ownership share for a property cannot exceed 100%.');
      }
      await txn.insert('properties_owner_links', {
        'property_id': propertyId, 'owner_id': ownerId,
        'ownership_share': ownershipShare, 'created_at': DateTime.now().toIso8601String(),
      });
    });
    AppRefreshController.notifyChanged();
  }

  static Future<void> unlinkOwner(int linkId) async { final db=DatabaseManager.instance.database; await db.transaction((txn) async { final rows=await txn.query('properties_owner_links',where:'id = ?',whereArgs:[linkId],limit:1); if(rows.isEmpty) return; await _archive(txn,type:'Property Owner Link',title:'Owner link',table:'properties_owner_links',record:rows.first); await txn.delete('properties_owner_links',where:'id = ?',whereArgs:[linkId]); }); AppRefreshController.notifyChanged(); }
  static Future<List<Map<String, dynamic>>> rentSchedules({int? contractId}) async {
    return DatabaseManager.instance.database.query(
      'properties_rent_schedules',
      where: contractId == null ? null : 'contract_id = ?',
      whereArgs: contractId == null ? null : [contractId],
      orderBy: 'next_due_date ASC, id DESC',
    );
  }

  static Future<int> saveRentSchedule({
    int? id,
    required int contractId,
    required double amount,
    required String frequency,
    required String startDate,
    required String endDate,
    required String nextDueDate,
    required String status,
    required String notes,
  }) async {
    if (!amount.isFinite || amount <= 0) throw ArgumentError('Rent amount must be greater than zero.');
    const supportedFrequencies = {'Weekly', 'Monthly', 'Quarterly', 'Yearly', 'One-time'};
    const supportedStatuses = {'Active', 'Paused', 'Completed'};
    if (!supportedFrequencies.contains(frequency) || !supportedStatuses.contains(status)) {
      throw ArgumentError('Select a valid rent frequency and schedule status.');
    }
    final parsedStart = DateTime.tryParse(startDate);
    final parsedNext = DateTime.tryParse(nextDueDate);
    final parsedEnd = endDate.trim().isEmpty ? null : DateTime.tryParse(endDate);
    if (parsedStart == null || parsedNext == null ||
        (endDate.trim().isNotEmpty && parsedEnd == null)) {
      throw ArgumentError('Enter valid rent schedule dates.');
    }
    DateTime dateOnly(DateTime value) => DateTime(value.year, value.month, value.day);
    final start = dateOnly(parsedStart);
    final next = dateOnly(parsedNext);
    final end = parsedEnd == null ? null : dateOnly(parsedEnd);
    if (end != null && end.isBefore(start)) {
      throw ArgumentError('Schedule end date cannot be before its start date.');
    }
    if (next.isBefore(start) || (end != null && next.isAfter(end))) {
      throw ArgumentError('Next due date must be within the schedule date range.');
    }
    final db = DatabaseManager.instance.database;
    final result = await db.transaction<int>((txn) async {
      final contract = await txn.query(
        'properties_contracts',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [contractId],
        limit: 1,
      );
      if (contract.isEmpty) throw StateError('Select a valid contract.');

      if (id != null) {
        final existing = await txn.query(
          'properties_rent_schedules',
          columns: ['id'],
          where: 'id = ? AND contract_id = ?',
          whereArgs: [id, contractId],
          limit: 1,
        );
        if (existing.isEmpty) {
          throw StateError('Rent schedule does not belong to this contract.');
        }
      }

      final values = <String, Object?>{
        'contract_id': contractId,
        'amount': amount,
        'frequency': frequency,
        'start_date': startDate,
        'end_date': endDate,
        'next_due_date': nextDueDate,
        'status': status,
        'notes': notes.trim(),
      };

      if (id == null) {
        return txn.insert('properties_rent_schedules', {
          ...values,
          'created_at': DateTime.now().toIso8601String(),
        });
      }

      final updated = await txn.update(
        'properties_rent_schedules',
        values,
        where: 'id = ? AND contract_id = ?',
        whereArgs: [id, contractId],
      );
      if (updated == 0) throw StateError('Rent schedule not found.');
      return id;
    });
    AppRefreshController.notifyChanged();
    return result;
  }


  static DateTime _nextRentDate(DateTime date, String frequency) {
    switch (frequency) {
      case 'Weekly': return date.add(const Duration(days: 7));
      case 'Quarterly': return _addMonthsClamped(date, 3);
      case 'Yearly': return _addMonthsClamped(date, 12);
      case 'Monthly': return _addMonthsClamped(date, 1);
      case 'One-time': return date;
      default: throw ArgumentError('Unsupported rent frequency: $frequency');
    }
  }

  static DateTime _addMonthsClamped(DateTime date, int months) {
    final monthIndex = date.year * 12 + date.month - 1 + months;
    final year = monthIndex ~/ 12;
    final month = monthIndex % 12 + 1;
    final lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, date.day > lastDay ? lastDay : date.day);
  }

  /// Idempotently creates payment entries for active schedules through the
  /// selected horizon, then advances each schedule's next due date.
  static Future<int> generateScheduledRentPayments({DateTime? throughDate}) async {
    final db = DatabaseManager.instance.database;
    final horizon = throughDate ?? DateTime.now().add(const Duration(days: 30));
    final horizonDate = DateTime(horizon.year, horizon.month, horizon.day);
    var created = 0;
    await db.transaction((txn) async {
      final schedules = await txn.query('properties_rent_schedules', where: "status = 'Active'");
      for (final schedule in schedules) {
        final contractId = schedule['contract_id'] as int;
        final scheduleId = schedule['id'] as int;
        final amount = (schedule['amount'] as num).toDouble();
        final frequency = schedule['frequency'] as String;
        final end = DateTime.tryParse(schedule['end_date']?.toString() ?? '');
        final endDate = end == null ? null : DateTime(end.year, end.month, end.day);
        final next = DateTime.tryParse(schedule['next_due_date']?.toString() ?? '');
        if (next == null) continue;
        var due = DateTime(next.year, next.month, next.day);
        while (!due.isAfter(horizonDate) && (endDate == null || !due.isAfter(endDate))) {
          final dueKey = '${due.year.toString().padLeft(4, '0')}-${due.month.toString().padLeft(2, '0')}-${due.day.toString().padLeft(2, '0')}';
          final existing = await txn.query(
            'properties_rent_payments',
            columns: ['id'],
            where: 'schedule_id = ? AND substr(due_date, 1, 10) = ?',
            whereArgs: [scheduleId, dueKey],
            limit: 1,
          );
          if (existing.isEmpty) {
            await txn.insert('properties_rent_payments', {
              'contract_id': contractId,
              'schedule_id': scheduleId,
              'due_date': dueKey,
              'amount_due': amount,
              'amount_paid': 0,
              'paid_date': '',
              'status': due.isBefore(DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day)) ? 'Overdue' : 'Pending',
              'payment_method': '',
              'reference': '',
              'notes': '',
              'created_at': DateTime.now().toIso8601String(),
            });
            created++;
          }
          if (frequency == 'One-time') {
            due = DateTime(9999);
            break;
          }
          final following = _nextRentDate(due, frequency);
          if (!following.isAfter(due)) throw StateError('Rent schedule frequency did not advance its due date.');
          due = following;
        }
        final scheduleUpdate = <String, Object?>{'next_due_date': due.toIso8601String()};
        if (frequency == 'One-time' && due.year == 9999) {
          scheduleUpdate['status'] = 'Completed';
        } else if (endDate != null && due.isAfter(endDate)) {
          scheduleUpdate['status'] = 'Completed';
        }
        await txn.update(
          'properties_rent_schedules',
          scheduleUpdate,
          where: 'id = ?',
          whereArgs: [scheduleId],
        );
      }
    });
    if (created > 0) AppRefreshController.notifyChanged();
    return created;
  }

  static Future<List<Map<String, dynamic>>> rentPayments({int? contractId, String? status}) async {
    final db = DatabaseManager.instance.database;
    final today = DateTime.now();
    final todayKey = '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    final changed = await db.transaction<int>((txn) async {
      var updated = await txn.rawUpdate('''
        UPDATE properties_rent_payments
        SET status = CASE
          WHEN amount_paid >= amount_due THEN 'Paid'
          WHEN amount_paid > 0 THEN 'Partial'
          ELSE 'Pending'
        END
        WHERE status = 'Overdue' AND substr(due_date, 1, 10) >= ?
      ''', [todayKey]);
      updated += await txn.rawUpdate('''
        UPDATE properties_rent_payments SET status = 'Overdue'
        WHERE status IN ('Pending', 'Partial')
          AND amount_paid < amount_due
          AND substr(due_date, 1, 10) < ?
      ''', [todayKey]);
      return updated;
    });
    if (changed > 0) AppRefreshController.notifyChanged();
    final clauses = <String>[];
    final args = <Object?>[];
    if (contractId != null) { clauses.add('rp.contract_id = ?'); args.add(contractId); }
    if (status != null) { clauses.add('rp.status = ?'); args.add(status); }
    return db.rawQuery('''
      SELECT rp.*, p.name AS property_name
      FROM properties_rent_payments rp
      LEFT JOIN properties_contracts c ON c.id = rp.contract_id
      LEFT JOIN properties p ON p.id = c.property_id
      ${clauses.isEmpty ? '' : 'WHERE ${clauses.join(' AND ')}'}
      ORDER BY rp.due_date ASC, rp.id DESC
    ''', args);
  }

  static Future<int> saveRentPayment({
    int? id,
    required int contractId,
    int? scheduleId,
    required String dueDate,
    required double amountDue,
    required double amountPaid,
    required String paidDate,
    required String paymentMethod,
    required String reference,
    required String notes,
  }) async {
    if (!amountDue.isFinite || amountDue <= 0 || !amountPaid.isFinite || amountPaid < 0 || amountPaid > amountDue) {
      throw ArgumentError('Enter a valid rent due and paid amount.');
    }
    final parsedDue = DateTime.tryParse(dueDate);
    if (parsedDue == null) throw ArgumentError('Enter a valid rent due date.');
    final parsedPaid = paidDate.trim().isEmpty ? null : DateTime.tryParse(paidDate);
    if (amountPaid > 0 && parsedPaid == null) {
      throw ArgumentError('Enter a valid payment date for the received amount.');
    }
    if (paidDate.trim().isNotEmpty && parsedPaid == null) {
      throw ArgumentError('Enter a valid payment date.');
    }
    final db = DatabaseManager.instance.database;
    final result = await db.transaction<int>((txn) async {
      final contract = await txn.query(
        'properties_contracts',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [contractId],
        limit: 1,
      );
      if (contract.isEmpty) throw StateError('Select a valid contract.');

      if (scheduleId != null) {
        final schedule = await txn.query(
          'properties_rent_schedules',
          columns: ['id'],
          where: 'id = ? AND contract_id = ?',
          whereArgs: [scheduleId, contractId],
          limit: 1,
        );
        if (schedule.isEmpty) {
          throw StateError('Rent schedule does not belong to this contract.');
        }
      }

      if (id != null) {
        final existing = await txn.query(
          'properties_rent_payments',
          columns: ['id'],
          where: 'id = ? AND contract_id = ?',
          whereArgs: [id, contractId],
          limit: 1,
        );
        if (existing.isEmpty) {
          throw StateError('Rent payment does not belong to this contract.');
        }
      }

      final today = DateTime.now();
      final isPastDue = DateTime(
        parsedDue.year,
        parsedDue.month,
        parsedDue.day,
      ).isBefore(DateTime(today.year, today.month, today.day));
      final status = amountPaid >= amountDue
          ? 'Paid'
          : isPastDue
              ? 'Overdue'
              : amountPaid > 0
                  ? 'Partial'
                  : 'Pending';
      final values = <String, Object?>{
        'contract_id': contractId,
        'schedule_id': scheduleId,
        'due_date': dueDate,
        'amount_due': amountDue,
        'amount_paid': amountPaid,
        'paid_date': paidDate,
        'status': status,
        'payment_method': paymentMethod.trim(),
        'reference': reference.trim(),
        'notes': notes.trim(),
      };

      if (id == null) {
        return txn.insert('properties_rent_payments', {
          ...values,
          'created_at': DateTime.now().toIso8601String(),
        });
      }

      final updated = await txn.update(
        'properties_rent_payments',
        values,
        where: 'id = ? AND contract_id = ?',
        whereArgs: [id, contractId],
      );
      if (updated == 0) throw StateError('Rent payment not found.');
      return id;
    });
    AppRefreshController.notifyChanged();
    return result;
  }

  static Future<void> deleteRentSchedule(int id) async { final db=DatabaseManager.instance.database; await db.transaction((txn) async { final rows=await txn.query('properties_rent_schedules',where:'id = ?',whereArgs:[id],limit:1); if(rows.isEmpty) throw StateError('Rent schedule not found.'); final payments=await txn.query('properties_rent_payments',where:'schedule_id = ?',whereArgs:[id]); await _archive(txn,type:'Property Rent Schedule',title:'Rent schedule',table:'properties_rent_schedules',record:rows.first,related:payments.map((r)=>{...r,'_related_table':'properties_rent_payments'}).toList()); await txn.delete('properties_rent_payments',where:'schedule_id = ?',whereArgs:[id]); await txn.delete('properties_rent_schedules',where:'id = ?',whereArgs:[id]); }); AppRefreshController.notifyChanged(); }
  static Future<void> deleteRentPayment(int id) async { final db=DatabaseManager.instance.database; await db.transaction((txn) async { final rows=await txn.query('properties_rent_payments',where:'id = ?',whereArgs:[id],limit:1); if(rows.isEmpty) throw StateError('Rent payment not found.'); await _archive(txn,type:'Property Rent Payment',title:'Rent payment',table:'properties_rent_payments',record:rows.first); await txn.delete('properties_rent_payments',where:'id = ?',whereArgs:[id]); }); AppRefreshController.notifyChanged(); }
  static Future<List<Map<String, dynamic>>> financialReport({
    String? fromDate,
    String? toDate,
  }) async {
    final db = DatabaseManager.instance.database;
    final paymentDate = "substr(CASE WHEN rp.paid_date = '' THEN rp.created_at ELSE rp.paid_date END, 1, 10)";
    final maintenanceDate = "substr(CASE WHEN m.completed_date = '' THEN m.created_at ELSE m.completed_date END, 1, 10)";
    final paymentFilter = <String>["rp.amount_paid > 0"];
    final maintenanceFilter = <String>["m.actual_cost > 0"];
    final paymentArgs = <Object?>[];
    final maintenanceArgs = <Object?>[];
    if (fromDate != null && fromDate.isNotEmpty) {
      paymentFilter.add("$paymentDate >= ?");
      maintenanceFilter.add("$maintenanceDate >= ?");
      paymentArgs.add(fromDate.substring(0, 10));
      maintenanceArgs.add(fromDate.substring(0, 10));
    }
    if (toDate != null && toDate.isNotEmpty) {
      paymentFilter.add("$paymentDate <= ?");
      maintenanceFilter.add("$maintenanceDate <= ?");
      paymentArgs.add(toDate.substring(0, 10));
      maintenanceArgs.add(toDate.substring(0, 10));
    }
    final today = DateTime.now();
    final todayKey = '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    return db.rawQuery('''
      SELECT p.*,
        (SELECT COALESCE(SUM(rp.amount_paid), 0)
         FROM properties_rent_payments rp
         JOIN properties_contracts c ON c.id = rp.contract_id
         WHERE c.property_id = p.id AND ${paymentFilter.join(' AND ')}) AS rent_received,
        (SELECT COALESCE(SUM(m.actual_cost), 0)
         FROM properties_maintenance m
         WHERE m.property_id = p.id AND ${maintenanceFilter.join(' AND ')}) AS maintenance_expense,
        (SELECT COUNT(*) FROM properties_contracts c
         WHERE c.property_id = p.id AND c.status = 'Active'
           AND substr(c.start_date, 1, 10) <= ?
           AND (c.end_date = '' OR substr(c.end_date, 1, 10) >= ?)) AS active_contract_count
      FROM properties p
      ORDER BY p.name COLLATE NOCASE
    ''', [...paymentArgs, ...maintenanceArgs, todayKey, todayKey]);
  }

  static Future<void> deleteContract(int id) async { final db=DatabaseManager.instance.database; await db.transaction((txn) async { final rows=await txn.query('properties_contracts',where:'id = ?',whereArgs:[id],limit:1); if(rows.isEmpty) throw StateError('Contract not found.'); final related=<Map<String,dynamic>>[]; for(final row in await txn.query('properties_rent_schedules',where:'contract_id = ?',whereArgs:[id])) { related.add({...row,'_related_table':'properties_rent_schedules'}); } for(final row in await txn.query('properties_rent_payments',where:'contract_id = ?',whereArgs:[id])) { related.add({...row,'_related_table':'properties_rent_payments'}); } await _archive(txn,type:'Property Contract',title:'Contract #$id',table:'properties_contracts',record:rows.first,related:related); await txn.delete('properties_rent_payments',where:'contract_id = ?',whereArgs:[id]); await txn.delete('properties_rent_schedules',where:'contract_id = ?',whereArgs:[id]); await txn.delete('properties_contracts',where:'id = ?',whereArgs:[id]); }); AppRefreshController.notifyChanged(); }
}
