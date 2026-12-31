import 'dart:convert';

import 'package:sqflite/sqflite.dart';
import 'package:my_finance/modules/space/services/my_space_service.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:my_finance/features/recycle_bin/services/recycle_bin_service.dart';

/// Workspace document ka metadata, dates, reminder aur favorite status represent karta hai.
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

/// Document metadata is stored in the Workspace database (workspace.db).
/// The module shares MySpaceService's connection and backup/restore lifecycle.
/// Workspace documents ka metadata aur document-related operations manage karta hai.
class DocumentsService {
  DocumentsService._({Future<Database> Function()? databaseProvider})
      : _databaseProvider = databaseProvider;

  /// Creates a service bound to an isolated database in tests.
  DocumentsService.forTesting({
    required Future<Database> Function() databaseProvider,
  }) : this._(databaseProvider: databaseProvider);

  static final DocumentsService instance = DocumentsService._();

  final Future<Database> Function()? _databaseProvider;

  static const String _table = 'documents';

  Future<Database> get _db async {
    final provider = _databaseProvider;
    return provider == null
        ? MySpaceService.instance.database
        : provider();
  }

  Future<List<SpaceDocumentModel>> getDocuments({
    String category = 'All',
    String filter = 'All',
  }) async {
    final db = await _db;
    final conditions = <String>[];
    final arguments = <Object?>[];

    if (category != 'All') {
      conditions.add('d.category = ?');
      arguments.add(category);
    }
    if (filter == 'Favorites') {
      conditions.add('d.is_favorite = 1');
    } else if (filter == 'Expiring Soon' || filter == 'Expired') {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day)
          .toIso8601String().split('T').first;
      if (filter == 'Expiring Soon') {
        conditions.add(
          "date(d.expiry_date) BETWEEN date(?) AND "
          "date(?, '+' || d.reminder_days || ' days')",
        );
        arguments
          ..add(today)
          ..add(today);
      } else {
        conditions.add('date(d.expiry_date) < date(?)');
        arguments.add(today);
      }
    }

    // Fetch metadata and its optional category details in one indexed query.
    // The previous implementation loaded every detail row separately and
    // joined them in Dart, even when a category/filter showed only a few items.
    final whereClause = conditions.isEmpty
        ? ''
        : 'WHERE ${conditions.join(' AND ')}';
    final rows = await db.rawQuery('''
      SELECT d.*, dd.details_json AS category_details
      FROM documents d
      LEFT JOIN document_details dd ON dd.document_id = d.id
      $whereClause
      ORDER BY d.updated_at DESC
    ''', arguments);

    return rows
        .map((row) => SpaceDocumentModel.fromMap(
              Map<String, dynamic>.from(row),
            ))
        .toList();
  }

  Future<int> addDocument(
    SpaceDocumentModel document, {
    bool notify = true,
  }) async {
    final db = await _db;
    final id = document.id ?? DateTime.now().microsecondsSinceEpoch;
    await db.transaction((txn) async {
      await txn.insert(_table, document.copyWith(id: id).toMap());
      await _writeCategoryDetails(txn, id, document.categoryDetails);
    });
    if (notify) AppRefreshController.notifyChanged();
    return id;
  }

  Future<void> updateDocument(
    SpaceDocumentModel document, {
    bool notify = true,
  }) async {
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
    if (notify) AppRefreshController.notifyChanged();
  }

  Future<void> _writeCategoryDetails(
    Transaction txn,
    int documentId,
    Map<String, String> details,
  ) async {
    if (details.isEmpty) {
      await txn.delete(
        'document_details',
        where: 'document_id = ?',
        whereArgs: [documentId],
      );
      return;
    }
    await txn.insert(
      'document_details',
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
      'document_details',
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
      await txn.delete('document_details', where: 'document_id = ?', whereArgs: [id]);
      await txn.delete(_table, where: 'id = ?', whereArgs: [id]);
    });
    AppRefreshController.notifyChanged();
  }

  /// Restores a document payload from the app-wide Recycle Bin into workspace.db.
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
