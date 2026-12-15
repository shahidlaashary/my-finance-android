import 'dart:convert';

import 'package:sqflite/sqflite.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:my_finance/features/recycle_bin/services/recycle_bin_service.dart';

/// My Space document ka metadata, dates, reminder aur favorite status represent karta hai.
class SpaceDocumentModel {
  final int? id;
  final String title;
  final String category;
  final String documentNumber;
  final DateTime? issueDate;
  final DateTime? expiryDate;
  final int reminderDays;
  final String notes;
  final Map<String, String> categoryDetails;
  final bool isFavorite;
  final DateTime createdAt;
  final DateTime updatedAt;

  const SpaceDocumentModel({
    this.id,
    required this.title,
    required this.category,
    this.documentNumber = '',
    this.issueDate,
    this.expiryDate,
    this.reminderDays = 30,
    this.notes = '',
    this.categoryDetails = const {},
    this.isFavorite = false,
    required this.createdAt,
    required this.updatedAt,
  });

  factory SpaceDocumentModel.fromMap(Map<String, dynamic> map) {
    return SpaceDocumentModel(
      id: (map['id'] as num?)?.toInt(),
      title: map['title']?.toString() ?? '',
      category: map['category']?.toString() ?? 'Other',
      documentNumber: map['document_number']?.toString() ?? '',
      issueDate: DateTime.tryParse(map['issue_date']?.toString() ?? ''),
      expiryDate: DateTime.tryParse(map['expiry_date']?.toString() ?? ''),
      reminderDays: (map['reminder_days'] as num?)?.toInt() ?? 30,
      notes: map['notes']?.toString() ?? '',
      categoryDetails: _decodeCategoryDetails(map['category_details']),
      isFavorite: map['is_favorite'] == true || map['is_favorite'] == 1,
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(map['updated_at']?.toString() ?? '') ?? DateTime.now(),
    );
  }

  static Map<String, String> _decodeCategoryDetails(dynamic raw) {
    if (raw is Map) {
      return raw.map((key, value) => MapEntry(key.toString(), value.toString()));
    }
    if (raw is! String || raw.isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return decoded.map((key, value) => MapEntry(key.toString(), value.toString()));
      }
    } catch (_) {}
    return const {};
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'title': title,
    'category': category,
    'document_number': documentNumber,
    'issue_date': issueDate?.toIso8601String(),
    'expiry_date': expiryDate?.toIso8601String(),
    'reminder_days': reminderDays,
    'notes': notes,
    'is_favorite': isFavorite ? 1 : 0,
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
  };

  SpaceDocumentModel copyWith({int? id, bool? isFavorite, DateTime? updatedAt}) => SpaceDocumentModel(
    id: id ?? this.id,
    title: title,
    category: category,
    documentNumber: documentNumber,
    issueDate: issueDate,
    expiryDate: expiryDate,
    reminderDays: reminderDays,
    notes: notes,
    categoryDetails: categoryDetails,
    isFavorite: isFavorite ?? this.isFavorite,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
}

/// Document metadata is stored in the My Space database (space.db).
/// The module shares MySpaceService's connection and backup/restore lifecycle.
/// My Space documents ka metadata aur document-related operations manage karta hai.
class SpaceDocumentsService {
  SpaceDocumentsService._({Future<Database> Function()? databaseProvider})
      : _databaseProvider = databaseProvider;

  /// Creates a service bound to an isolated database in tests.
  SpaceDocumentsService.forTesting({
    required Future<Database> Function() databaseProvider,
  }) : this._(databaseProvider: databaseProvider);

  static final SpaceDocumentsService instance = SpaceDocumentsService._();

  final Future<Database> Function()? _databaseProvider;

  static const String _table = 'space_documents';

  Future<Database> get _db async {
    final provider = _databaseProvider;
    final db = provider == null
        ? await MySpaceService.instance.database
        : await provider();
    await db.execute('''
      CREATE TABLE IF NOT EXISTS space_document_details (
        document_id INTEGER PRIMARY KEY,
        details_json TEXT NOT NULL
      )
    ''');
    return db;
  }

  Future<List<SpaceDocumentModel>> getDocuments({
    String category = 'All',
    String filter = 'All',
  }) async {
    final db = await _db;
    final rows = await db.query(_table, orderBy: 'updated_at DESC');
    final detailRows = await db.query('space_document_details');
    final detailsById = <int, Map<String, String>>{};
    for (final detailRow in detailRows) {
      final id = (detailRow['document_id'] as num?)?.toInt();
      if (id == null) continue;
      detailsById[id] = SpaceDocumentModel._decodeCategoryDetails(
        detailRow['details_json'],
      );
    }
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return rows.map((row) {
      final data = Map<String, dynamic>.from(row);
      final id = (data['id'] as num?)?.toInt();
      data['category_details'] = id == null ? const <String, String>{} : detailsById[id] ?? const <String, String>{};
      return SpaceDocumentModel.fromMap(data);
    }).where((document) {
      if (category != 'All' && document.category != category) return false;
      if (filter == 'Favorites' && !document.isFavorite) return false;
      if (filter == 'Expiring Soon') {
        final expiry = document.expiryDate;
        if (expiry == null) return false;
        final days = DateTime(expiry.year, expiry.month, expiry.day)
            .difference(today).inDays;
        if (days < 0 || days > document.reminderDays) return false;
      }
      if (filter == 'Expired') {
        final expiry = document.expiryDate;
        if (expiry == null ||
            !DateTime(expiry.year, expiry.month, expiry.day).isBefore(today)) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  Future<int> addDocument(SpaceDocumentModel document) async {
    final db = await _db;
    final id = document.id ?? DateTime.now().microsecondsSinceEpoch;
    await db.transaction((txn) async {
      await txn.insert(_table, document.copyWith(id: id).toMap());
      await _writeCategoryDetails(txn, id, document.categoryDetails);
    });
    AppRefreshController.notifyChanged();
    return id;
  }

  Future<void> updateDocument(SpaceDocumentModel document) async {
    if (document.id == null) throw ArgumentError('Document ID is required.');
    final db = await _db;
    await db.transaction((txn) async {
      final changed = await txn.update(
        _table, document.toMap(),
        where: 'id = ?', whereArgs: [document.id],
      );
      if (changed == 0) throw StateError('Document not found.');
      await _writeCategoryDetails(txn, document.id!, document.categoryDetails);
    });
    AppRefreshController.notifyChanged();
  }

  Future<void> _writeCategoryDetails(
    Transaction txn,
    int documentId,
    Map<String, String> details,
  ) async {
    if (details.isEmpty) {
      await txn.delete(
        'space_document_details',
        where: 'document_id = ?',
        whereArgs: [documentId],
      );
      return;
    }
    await txn.insert(
      'space_document_details',
      {
        'document_id': documentId,
        'details_json': jsonEncode(details),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> toggleFavorite(SpaceDocumentModel document) async {
    if (document.id == null) return;
    final db = await _db;
    await db.update(_table, {
      'is_favorite': document.isFavorite ? 0 : 1,
      'updated_at': DateTime.now().toIso8601String(),
    }, where: 'id = ?', whereArgs: [document.id]);
    AppRefreshController.notifyChanged();
  }

  Future<void> deleteDocument(int id) async {
    final db = await _db;
    final rows = await db.query(_table, where: 'id = ?', whereArgs: [id], limit: 1);
    if (rows.isEmpty) return;
    final record = Map<String, dynamic>.from(rows.first);
    final detailRows = await db.query(
      'space_document_details',
      where: 'document_id = ?',
      whereArgs: [id],
      limit: 1,
    );
    record['category_details'] = detailRows.isEmpty
        ? <String, String>{}
        : SpaceDocumentModel._decodeCategoryDetails(detailRows.first['details_json']);
    await RecycleBinService.archive(
      type: 'Document',
      title: record['title']?.toString() ?? 'Document',
      table: 'space_documents_records',
      id: id,
      record: record,
    );
    await db.transaction((txn) async {
      await txn.delete('space_document_details', where: 'document_id = ?', whereArgs: [id]);
      await txn.delete(_table, where: 'id = ?', whereArgs: [id]);
    });
    AppRefreshController.notifyChanged();
  }

  /// Restores a document payload from the app-wide Recycle Bin into space.db.
  Future<void> restoreArchivedRecord(Map<String, dynamic> record) async {
    final db = await _db;
    final id = (record['id'] as num?)?.toInt();
    if (id == null) throw StateError('Archived document has an invalid ID.');
    final existing = await db.query(
      _table, columns: ['id'], where: 'id = ?', whereArgs: [id], limit: 1,
    );
    if (existing.isNotEmpty) {
      throw StateError('A document with this ID already exists.');
    }
    final restored = Map<String, dynamic>.from(record);
    final details = SpaceDocumentModel._decodeCategoryDetails(restored.remove('category_details'));
    await db.transaction((txn) async {
      await txn.insert(_table, restored);
      await _writeCategoryDetails(txn, id, details);
    });
    AppRefreshController.notifyChanged();
  }
}
