import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'ai_music_database_schema.dart';

/// Owns the AI Music SQLite database.
class AiMusicDatabaseManager {
  AiMusicDatabaseManager._();

  static final AiMusicDatabaseManager instance = AiMusicDatabaseManager._();
  static const String databaseName = 'ai_music.db';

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
    final directory = await getDatabasesPath();
    return openDatabase(
      p.join(directory, databaseName),
      version: AiMusicDatabaseSchema.version,
      onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: AiMusicDatabaseSchema.create,
      onOpen: AiMusicDatabaseSchema.ensurePunjabiVoiceProfiles,
    );
  }

  Future<void> close() async {
    final pending = _opening;
    if (pending != null) {
      try { await pending; } catch (_) {}
    }
    final current = _database;
    _database = null;
    if (current != null && current.isOpen) await current.close();
  }
}
