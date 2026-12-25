import 'package:my_finance/core/services/app_refresh_service.dart';
import 'dart:math';

import 'package:sqflite/sqflite.dart';

import 'package:my_finance/modules/space/services/my_space_service.dart';

/// Independent composition registry for musical works.
class CompositionService {
  CompositionService({Future<Database> Function()? databaseProvider})
      : _databaseProvider = databaseProvider ?? (() async => MySpaceService.instance.database);

  final Future<Database> Function() _databaseProvider;
  Future<Database> get _db => _databaseProvider();

  String _id() => 'compositions${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(99999)}';
  String _now() => DateTime.now().toUtc().toIso8601String();

  Future<List<Map<String, Object?>>> compositions() async =>
      (await _db).rawQuery('''
        SELECT c.id, c.title, c.iswc, c.composition_type,
          c.original_work_title, c.original_composer, c.adaptation_details,
          c.arrangement_details, c.included_compositions_json,
          COALESCE(pc.name, c.publisher_name) AS publisher_name,
          c.notes, c.created_at, c.updated_at,
          composer.display_name AS composers,
          lyricist.display_name AS lyricists,
          c.composer_id, c.lyricist_id,
          cp.publisher_id AS publisher_id
        FROM compositions c
        LEFT JOIN creators composer ON composer.id = c.composer_id
        LEFT JOIN creators lyricist ON lyricist.id = c.lyricist_id
        LEFT JOIN composition_publishers cp ON cp.composition_id = c.id
        LEFT JOIN publishers pc ON pc.id = cp.publisher_id
        ORDER BY c.created_at DESC
      ''');

  Future<String> createComposition({
    required String title,
    String? iswc,
    String? publisherName,
    String? publisherId,
    String? notes,
    String compositionType = 'original',
    String? originalWorkTitle,
    String? originalComposer,
    String? adaptationDetails,
    String? arrangementDetails,
    String? includedCompositionsJson,
    String? composerId,
    String? lyricistId,
  }) async {
    final name = title.trim();
    final code = iswc?.trim().toUpperCase();
    if (name.isEmpty) throw ArgumentError('Composition title is required.');
    if (code != null && code.isNotEmpty &&
        !RegExp(r'^T-[0-9]{3}\.[0-9]{3}\.[0-9]{3}-[0-9X]$').hasMatch(code)) {
      throw ArgumentError('ISWC must use the standard T-XXX.XXX.XXX-X format.');
    }
    final db = await _db;
    final id = _id();
    await db.transaction((txn) async {
      final now = _now();
      await txn.insert('compositions', {
        'id': id, 'title': name,
        'iswc': code == null || code.isEmpty ? null : code,
        'publisher_name': publisherName?.trim().isEmpty == true ? null : publisherName?.trim(),
        'composer_id': composerId?.trim().isEmpty == true ? null : composerId?.trim(),
        'lyricist_id': lyricistId?.trim().isEmpty == true ? null : lyricistId?.trim(),
        'composition_type': compositionType,
        'original_work_title': originalWorkTitle?.trim().isEmpty == true ? null : originalWorkTitle?.trim(),
        'original_composer': originalComposer?.trim().isEmpty == true ? null : originalComposer?.trim(),
        'adaptation_details': adaptationDetails?.trim().isEmpty == true ? null : adaptationDetails?.trim(),
        'arrangement_details': arrangementDetails?.trim().isEmpty == true ? null : arrangementDetails?.trim(),
        'included_compositions_json': includedCompositionsJson?.trim().isNotEmpty == true ? includedCompositionsJson!.trim() : '[]',
        'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
        'created_at': now, 'updated_at': now,
      });
      if (publisherId != null && publisherId.trim().isNotEmpty) {
        await txn.insert('composition_publishers', {
          'composition_id': id, 'publisher_id': publisherId.trim(),
        });
      }
    });

    AppRefreshController.notifyChanged();
      return id;
  }

  Future<void> updateComposition({
    required String id,
    required String title,
    String? iswc,
    String? publisherName,
    String? publisherId,
    String? notes,
    String? compositionType,
    String? originalWorkTitle,
    String? originalComposer,
    String? adaptationDetails,
    String? arrangementDetails,
    String? includedCompositionsJson,
    String? composerId,
    String? lyricistId,
  }) async {
    final name = title.trim();
    final code = iswc?.trim().toUpperCase();
    if (id.trim().isEmpty || name.isEmpty) throw ArgumentError('Composition ID and title are required.');
    if (code != null && code.isNotEmpty &&
        !RegExp(r'^T-[0-9]{3}\.[0-9]{3}\.[0-9]{3}-[0-9X]$').hasMatch(code)) {
      throw ArgumentError('ISWC must use the standard T-XXX.XXX.XXX-X format.');
    }
    final db = await _db;
    await db.transaction((txn) async {
      final changed = await txn.update('compositions', {
        'title': name,
        'iswc': code == null || code.isEmpty ? null : code,
        'publisher_name': publisherName?.trim().isEmpty == true ? null : publisherName?.trim(),
        if (composerId != null) 'composer_id': composerId.trim().isEmpty ? null : composerId.trim(),
        if (lyricistId != null) 'lyricist_id': lyricistId.trim().isEmpty ? null : lyricistId.trim(),
        if (compositionType != null) 'composition_type': compositionType,
        if (originalWorkTitle != null) 'original_work_title': originalWorkTitle.trim().isEmpty ? null : originalWorkTitle.trim(),
        if (originalComposer != null) 'original_composer': originalComposer.trim().isEmpty ? null : originalComposer.trim(),
        if (adaptationDetails != null) 'adaptation_details': adaptationDetails.trim().isEmpty ? null : adaptationDetails.trim(),
        if (arrangementDetails != null) 'arrangement_details': arrangementDetails.trim().isEmpty ? null : arrangementDetails.trim(),
        if (includedCompositionsJson != null) 'included_compositions_json': includedCompositionsJson.trim().isEmpty ? '[]' : includedCompositionsJson.trim(),
        'notes': notes?.trim().isEmpty == true ? null : notes?.trim(),
        'updated_at': _now(),
      }, where: 'id = ?', whereArgs: [id]);
      if (changed == 0) throw ArgumentError('Composition was not found.');
      await txn.delete('composition_publishers', where: 'composition_id = ?', whereArgs: [id]);
      if (publisherId != null && publisherId.trim().isNotEmpty) {
        await txn.insert('composition_publishers', {
          'composition_id': id, 'publisher_id': publisherId.trim(),
        });
      }
    });
  
    AppRefreshController.notifyChanged();
  }

  Future<List<Map<String, Object?>>> creditsForComposition(String id) async =>
      (await _db).rawQuery('''
        SELECT c.composer_id AS contributor_id, con.display_name,
          'composer' AS credit_role, 0 AS position
        FROM compositions c
        JOIN creators con ON con.id = c.composer_id
        WHERE c.id = ?
        UNION ALL
        SELECT c.lyricist_id AS contributor_id, con.display_name,
          'lyricist' AS credit_role, 0 AS position
        FROM compositions c
        JOIN creators con ON con.id = c.lyricist_id
        WHERE c.id = ?
        ORDER BY credit_role
      ''', [id, id]);

  Future<void> deleteComposition(String id) async =>
      (await _db).delete('compositions', where: 'id = ?', whereArgs: [id]);

  Future<void> bulkUpdateNotes(List<String> ids, String notes) async {
    final values = ids.toSet().where((id) => id.trim().isNotEmpty).toList();
    if (values.isEmpty) return;
    final marks = List.filled(values.length, '?').join(',');
    await (await _db).update('compositions', {
      'notes': notes.trim().isEmpty ? null : notes.trim(),
      'updated_at': _now(),
    }, where: 'id IN ($marks)', whereArgs: values);
  
    AppRefreshController.notifyChanged();
  }

  Future<void> deleteCompositions(List<String> ids) async {
    final values = ids.toSet().where((id) => id.trim().isNotEmpty).toList();
    if (values.isEmpty) return;
    final marks = List.filled(values.length, '?').join(',');
    await (await _db).delete('compositions', where: 'id IN ($marks)', whereArgs: values);
  
    AppRefreshController.notifyChanged();
  }
}
