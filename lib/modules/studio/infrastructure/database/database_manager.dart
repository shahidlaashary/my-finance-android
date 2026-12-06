import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'database_schema.dart';

/// Owns the independent studio.db SQLite connection.
class DatabaseManager {
  DatabaseManager._();

  static final DatabaseManager instance = DatabaseManager._();

  static const String databaseName = 'studio.db';

  Database? _database;
  Future<Database>? _opening;

  Future<Database> initialize() async {
    final current = _database;
    if (current != null && current.isOpen) return current;

    final pending = _opening;
    if (pending != null) return pending;

    final opening = _openDatabase();
    _opening = opening;
    try {
      final database = await opening;
      _database = database;
      return database;
    } finally {
      if (identical(_opening, opening)) _opening = null;
    }
  }

  Future<Database> _openDatabase() async {
    final databaseDirectory = await getDatabasesPath();
    final databasePath = p.join(databaseDirectory, databaseName);

    return openDatabase(
      databasePath,
      version: DatabaseSchema.version,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: DatabaseSchema.create,
      onOpen: _removeLegacyArtTracks,
    );
  }

  static Future<void> _removeLegacyArtTracks(Database db) async {
    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'art_tracks'",
    );
    if (tables.isEmpty) return;

    final artTracks = await db.query('art_tracks', columns: ['media_file_id']);
    for (final row in artTracks) {
      final mediaId = row['media_file_id']?.toString();
      if (mediaId == null || mediaId.isEmpty) continue;
      final mediaRows = await db.query(
        'media_files',
        columns: ['storage_path'],
        where: 'id = ?',
        whereArgs: [mediaId],
        limit: 1,
      );
      if (mediaRows.isNotEmpty) {
        final path = mediaRows.first['storage_path']?.toString();
        if (path != null && path.isNotEmpty) {
          try {
            final file = File(path);
            if (await file.exists()) await file.delete();
          } catch (_) {
            // Database cleanup must still complete if a stale file is inaccessible.
          }
        }
        await db.delete('media_files', where: 'id = ?', whereArgs: [mediaId]);
      }
    }
    await db.execute('DROP TABLE IF EXISTS art_tracks');
  }

  Database get database {
    final current = _database;
    if (current == null || !current.isOpen) {
      throw StateError(
        'Studio database is not initialized. '
        'Call DatabaseManager.instance.initialize() first.',
      );
    }
    return current;
  }

  Future<void> close() async {
    final pending = _opening;
    if (pending != null) {
      try {
        await pending;
      } catch (_) {
        // A failed open has no live connection to close.
      }
    }

    final current = _database;
    _database = null;
    if (current != null && current.isOpen) {
      await current.close();
    }
  }
}
