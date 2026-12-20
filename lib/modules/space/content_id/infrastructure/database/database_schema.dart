import 'package:sqflite/sqflite.dart';

/// Content ID's V1 tables, hosted inside Workspace's shared workspace.db database.
class DatabaseSchema {
  DatabaseSchema._();

  static const int version = 1;

  static Future<void> create(Database db, int version) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS metadata (
        metadata_key TEXT PRIMARY KEY,
        metadata_value TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS activity_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        event_type TEXT NOT NULL,
        entity_type TEXT,
        entity_id TEXT,
        description TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS media_files (
        id TEXT PRIMARY KEY,
        media_type TEXT NOT NULL CHECK (media_type IN ('audio', 'video', 'image')),
        original_name TEXT NOT NULL,
        storage_path TEXT NOT NULL UNIQUE,
        mime_type TEXT,
        file_extension TEXT,
        file_size_bytes INTEGER NOT NULL DEFAULT 0
          CHECK (file_size_bytes >= 0),
        duration_ms INTEGER CHECK (duration_ms IS NULL OR duration_ms >= 0),
        checksum_sha256 TEXT,
        is_shared_source INTEGER NOT NULL DEFAULT 0 CHECK (is_shared_source IN (0, 1)),
        import_status TEXT NOT NULL DEFAULT 'imported',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS media_metadata (
        media_file_id TEXT PRIMARY KEY,
        title TEXT,
        artist TEXT,
        album TEXT,
        track TEXT,
        year TEXT,
        genre TEXT,
        metadata_source TEXT NOT NULL DEFAULT 'unknown',
        updated_at TEXT NOT NULL,
        FOREIGN KEY (media_file_id) REFERENCES media_files(id)
          ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS processing_jobs (
        id TEXT PRIMARY KEY,
        job_type TEXT NOT NULL,
        target_type TEXT,
        target_id TEXT,
        status TEXT NOT NULL DEFAULT 'pending'
          CHECK (status IN (
            'pending', 'queued', 'running',
            'completed', 'failed', 'cancelled'
          )),
        progress REAL NOT NULL DEFAULT 0
          CHECK (progress >= 0 AND progress <= 100),
        attempts INTEGER NOT NULL DEFAULT 0 CHECK (attempts >= 0),
        error_message TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        started_at TEXT,
        completed_at TEXT
      )
    ''');

    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_media_type_import_created '
      'ON media_files(media_type, import_status, created_at DESC, id ASC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_media_import_created '
      'ON media_files(import_status, created_at DESC, id ASC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_jobs_status_created '
      'ON processing_jobs(status, created_at)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_activity_created '
      'ON activity_logs(created_at)',
    );
    await db.execute('''
      CREATE TABLE IF NOT EXISTS fingerprints (
        id TEXT PRIMARY KEY,
        media_file_id TEXT NOT NULL,
        media_type TEXT NOT NULL CHECK (media_type IN ('audio', 'video')),
        algorithm_key TEXT NOT NULL,
        algorithm_version TEXT NOT NULL,
        fingerprint_format TEXT NOT NULL,
        data_file_path TEXT NOT NULL UNIQUE,
        checksum_sha256 TEXT,
        source_checksum_sha256 TEXT,
        sample_rate INTEGER CHECK (sample_rate IS NULL OR sample_rate > 0),
        channels INTEGER CHECK (channels IS NULL OR channels > 0),
        duration_ms INTEGER CHECK (duration_ms IS NULL OR duration_ms >= 0),
        frame_count INTEGER NOT NULL DEFAULT 0 CHECK (frame_count >= 0),
        status TEXT NOT NULL DEFAULT 'generated'
          CHECK (status IN ('pending', 'generated', 'indexed', 'failed', 'stale')),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        UNIQUE (media_file_id, algorithm_key, algorithm_version),
        FOREIGN KEY (media_file_id) REFERENCES media_files(id)
          ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS fingerprint_segments (
        fingerprint_id TEXT NOT NULL,
        segment_index INTEGER NOT NULL CHECK (segment_index >= 0),
        start_ms INTEGER NOT NULL CHECK (start_ms >= 0),
        end_ms INTEGER NOT NULL CHECK (end_ms > start_ms),
        data_offset_bytes INTEGER NOT NULL CHECK (data_offset_bytes >= 0),
        data_length_bytes INTEGER NOT NULL CHECK (data_length_bytes > 0),
        signature_hash TEXT,
        PRIMARY KEY (fingerprint_id, segment_index),
        FOREIGN KEY (fingerprint_id) REFERENCES fingerprints(id)
          ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS fingerprint_indexes (
        fingerprint_id TEXT NOT NULL,
        algorithm_key TEXT NOT NULL,
        algorithm_version TEXT NOT NULL,
        frequency_bin INTEGER NOT NULL CHECK (frequency_bin >= 0 AND frequency_bin <= 65535),
        PRIMARY KEY (fingerprint_id, frequency_bin),
        FOREIGN KEY (fingerprint_id) REFERENCES fingerprints(id)
          ON DELETE CASCADE
      )
    ''');

    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_fingerprint_indexes_lookup '
      'ON fingerprint_indexes(algorithm_key, algorithm_version, frequency_bin, fingerprint_id)',
    );

    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_fingerprints_media '
      'ON fingerprints(media_file_id, algorithm_key, algorithm_version)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_fingerprints_status '
      'ON fingerprints(status, media_type)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_fingerprint_segments_time '
      'ON fingerprint_segments(fingerprint_id, start_ms, end_ms)',
    );


    await db.execute('''
      CREATE TABLE IF NOT EXISTS comparison_histories (
        id TEXT PRIMARY KEY, left_media_id TEXT NOT NULL, right_media_id TEXT NOT NULL,
        algorithm_key TEXT, algorithm_version TEXT, match_score REAL NOT NULL,
        matched_landmarks INTEGER NOT NULL DEFAULT 0, offset_ms INTEGER,
        result_json TEXT, created_at TEXT NOT NULL,
        FOREIGN KEY(left_media_id) REFERENCES media_files(id) ON DELETE CASCADE,
        FOREIGN KEY(right_media_id) REFERENCES media_files(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_compare_date ON comparison_histories(created_at DESC)');

    // Composition Match uses the existing Workspace database. The polyphonic
    // note events are stored in the original Composition Match feature table.
    await db.execute('''
      CREATE TABLE IF NOT EXISTS composition_fingerprints (
        media_file_id TEXT NOT NULL,
        algorithm_key TEXT NOT NULL,
        algorithm_version TEXT NOT NULL,
        source_checksum_sha256 TEXT,
        duration_ms INTEGER,
        features_json TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        PRIMARY KEY (media_file_id, algorithm_key, algorithm_version),
        FOREIGN KEY (media_file_id) REFERENCES media_files(id)
          ON DELETE CASCADE
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_composition_fingerprints_algorithm '
      'ON composition_fingerprints(algorithm_key, algorithm_version, media_file_id)',
    );
    await db.execute('''
      CREATE TABLE IF NOT EXISTS composition_match_histories (
        id TEXT PRIMARY KEY,
        query_media_id TEXT NOT NULL,
        matches_count INTEGER NOT NULL DEFAULT 0,
        compared_count INTEGER NOT NULL DEFAULT 0,
        skipped_count INTEGER NOT NULL DEFAULT 0,
        results_json TEXT NOT NULL,
        created_at TEXT NOT NULL,
        FOREIGN KEY (query_media_id) REFERENCES media_files(id)
          ON DELETE CASCADE
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_composition_history_created '
      'ON composition_match_histories(created_at DESC)',
    );



    final now = DateTime.now().toUtc().toIso8601String();
    await db.insert('metadata', {
      'metadata_key': 'schema_version',
      'metadata_value': version.toString(),
      'updated_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    await db.insert('metadata', {
      'metadata_key': 'installation_status',
      'metadata_value': 'initialized',
      'updated_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }
}
