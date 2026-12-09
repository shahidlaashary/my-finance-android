import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

/// Dedicated database for Composition Match model outputs and scan history.
class CompositionMatchDatabase {
  CompositionMatchDatabase._();
  static Database? _database;
  static Future<Database>? _opening;

  static Future<Database> get database async {
    final current = _database;
    if (current != null && current.isOpen) return current;
    final pending = _opening;
    if (pending != null) return pending;
    final future = _open();
    _opening = future;
    try {
      final db = await future;
      _database = db;
      return db;
    } finally {
      if (identical(_opening, future)) _opening = null;
    }
  }

  static Future<Database> _open() async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory(p.join(support.path, 'content_id'));
    await directory.create(recursive: true);
    return openDatabase(
      p.join(directory.path, 'composition_match.db'),
      version: 1,
      onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE composition_transcriptions (
            media_file_id TEXT NOT NULL,
            model_key TEXT NOT NULL,
            model_version TEXT NOT NULL,
            source_signature TEXT NOT NULL,
            duration_ms INTEGER NOT NULL CHECK (duration_ms >= 0),
            note_events_json TEXT NOT NULL,
            note_count INTEGER NOT NULL DEFAULT 0 CHECK (note_count >= 0),
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL,
            PRIMARY KEY (media_file_id, model_key, model_version)
          )
        ''');
        await db.execute('''
          CREATE TABLE composition_match_histories (
            id TEXT PRIMARY KEY,
            query_media_id TEXT NOT NULL,
            matches_count INTEGER NOT NULL DEFAULT 0,
            compared_count INTEGER NOT NULL DEFAULT 0,
            skipped_count INTEGER NOT NULL DEFAULT 0,
            results_json TEXT NOT NULL,
            created_at TEXT NOT NULL
          )
        ''');
        await db.execute('CREATE INDEX idx_composition_transcriptions_source ON composition_transcriptions(source_signature, model_key, model_version)');
        await db.execute('CREATE INDEX idx_composition_history_created ON composition_match_histories(created_at DESC)');
      },
    );
  }
}
