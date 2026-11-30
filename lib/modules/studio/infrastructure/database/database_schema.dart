import 'package:sqflite/sqflite.dart';

/// Fresh V1 schema for Studio. Studio owns this schema independently
/// from the application's finance and My Space databases.
class DatabaseSchema {
  DatabaseSchema._();

  static const int version = 1;

  static Future<void> create(Database db, int version) async {
    await db.execute('''
      CREATE TABLE metadata (
        metadata_key TEXT PRIMARY KEY,
        metadata_value TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE id_sequences (
        entity_type TEXT PRIMARY KEY,
        next_value INTEGER NOT NULL CHECK (next_value > 0),
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE activity_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        event_type TEXT NOT NULL,
        entity_type TEXT,
        entity_id TEXT,
        description TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE media_files (
        id TEXT PRIMARY KEY,
        media_type TEXT NOT NULL CHECK (media_type IN ('audio', 'video')),
        original_name TEXT NOT NULL,
        storage_path TEXT NOT NULL UNIQUE,
        mime_type TEXT,
        file_extension TEXT,
        file_size_bytes INTEGER NOT NULL DEFAULT 0
          CHECK (file_size_bytes >= 0),
        duration_ms INTEGER CHECK (duration_ms IS NULL OR duration_ms >= 0),
        checksum_sha256 TEXT,
        import_status TEXT NOT NULL DEFAULT 'imported',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE media_metadata (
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
      CREATE TABLE artists (
        id TEXT PRIMARY KEY,
        display_name TEXT NOT NULL COLLATE NOCASE UNIQUE,
        legal_name TEXT,
        notes TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE labels (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL COLLATE NOCASE UNIQUE,
        notes TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE companies (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL COLLATE NOCASE UNIQUE,
        notes TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE distributors (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL COLLATE NOCASE UNIQUE,
        website TEXT,
        contact TEXT,
        notes TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE releases (
        id TEXT PRIMARY KEY,
        release_number INTEGER NOT NULL UNIQUE CHECK (release_number > 0),
        title TEXT NOT NULL,
        release_type TEXT NOT NULL,
        release_date TEXT,
        label_id TEXT,
        company_id TEXT,
        distributor_id TEXT,
        upc TEXT UNIQUE,
        upc_source TEXT,
        artwork_path TEXT,
        notes TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (label_id) REFERENCES labels(id) ON DELETE SET NULL,
        FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE SET NULL,
        FOREIGN KEY (distributor_id) REFERENCES distributors(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE art_tracks (
        id TEXT PRIMARY KEY,
        target_type TEXT NOT NULL CHECK (target_type IN ('release_track', 'release')),
        target_id TEXT NOT NULL,
        media_file_id TEXT NOT NULL UNIQUE,
        palette_json TEXT NOT NULL,
        animation_seed TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        UNIQUE (target_type, target_id),
        FOREIGN KEY (media_file_id) REFERENCES media_files(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_art_tracks_target ON art_tracks(target_type, target_id)
    ''');

    await db.execute('''
      CREATE TABLE release_tracks (
        id TEXT PRIMARY KEY,
        release_id TEXT NOT NULL,
        disc_number INTEGER NOT NULL DEFAULT 1 CHECK (disc_number > 0),
        track_number INTEGER NOT NULL CHECK (track_number > 0),
        title TEXT NOT NULL,
        isrc TEXT UNIQUE,
        isrc_source TEXT,
        duration_ms INTEGER CHECK (duration_ms IS NULL OR duration_ms >= 0),
        media_file_id TEXT,
        artwork_path TEXT,
        notes TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        UNIQUE (release_id, disc_number, track_number),
        FOREIGN KEY (release_id) REFERENCES releases(id) ON DELETE CASCADE,
        FOREIGN KEY (media_file_id) REFERENCES media_files(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE release_artists (
        release_id TEXT NOT NULL,
        artist_id TEXT NOT NULL,
        credit_role TEXT NOT NULL DEFAULT 'primary',
        position INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (release_id, artist_id, credit_role),
        FOREIGN KEY (release_id) REFERENCES releases(id)
          ON DELETE CASCADE,
        FOREIGN KEY (artist_id) REFERENCES artists(id)
          ON DELETE RESTRICT
      )
    ''');

    await db.execute('''
      CREATE TABLE release_track_artists (
        release_track_id TEXT NOT NULL,
        artist_id TEXT NOT NULL,
        credit_role TEXT NOT NULL,
        position INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (release_track_id, artist_id, credit_role),
        FOREIGN KEY (release_track_id) REFERENCES release_tracks(id) ON DELETE CASCADE,
        FOREIGN KEY (artist_id) REFERENCES artists(id) ON DELETE RESTRICT
      )
    ''');

    await db.execute('''
      CREATE TABLE compositions (
        id TEXT PRIMARY KEY,
        composition_number INTEGER NOT NULL UNIQUE CHECK (composition_number > 0),
        title TEXT NOT NULL,
        iswc TEXT UNIQUE,
        publisher_name TEXT,
        notes TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE composition_credits (
        composition_id TEXT NOT NULL,
        artist_id TEXT NOT NULL,
        credit_role TEXT NOT NULL CHECK (credit_role IN ('composer', 'lyricist')),
        position INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (composition_id, artist_id, credit_role),
        FOREIGN KEY (composition_id) REFERENCES compositions(id) ON DELETE CASCADE,
        FOREIGN KEY (artist_id) REFERENCES artists(id) ON DELETE RESTRICT
      )
    ''');

    await db.execute('''
      CREATE TABLE release_identifiers (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        release_id TEXT NOT NULL,
        identifier_type TEXT NOT NULL,
        identifier_value TEXT NOT NULL,
        issuer TEXT,
        is_official INTEGER NOT NULL DEFAULT 0
          CHECK (is_official IN (0, 1)),
        created_at TEXT NOT NULL,
        UNIQUE (identifier_type, identifier_value),
        FOREIGN KEY (release_id) REFERENCES releases(id)
          ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE processing_jobs (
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
      'CREATE INDEX idx_media_type_created '
      'ON media_files(media_type, created_at)',
    );
    await db.execute(
      'CREATE INDEX idx_jobs_status_created '
      'ON processing_jobs(status, created_at)',
    );
    await db.execute(
      'CREATE INDEX idx_activity_created '
      'ON activity_logs(created_at)',
    );
    await db.execute(
      'CREATE INDEX idx_releases_title '
      'ON releases(title COLLATE NOCASE)',
    );
    await db.execute(
      'CREATE INDEX idx_releases_number '
      'ON releases(release_number)',
    );
    await db.execute(
      'CREATE INDEX idx_release_tracks_release '
      'ON release_tracks(release_id, disc_number, track_number)',
    );
    await db.execute(
      'CREATE INDEX idx_release_track_artists_artist '
      'ON release_track_artists(artist_id)',
    );
    await db.execute(
      'CREATE INDEX idx_compositions_title '
      'ON compositions(title COLLATE NOCASE)',
    );
    await db.execute(
      'CREATE INDEX idx_composition_credits_artist '
      'ON composition_credits(artist_id)',
    );
    await db.execute(
      'CREATE INDEX idx_release_artists_artist '
      'ON release_artists(artist_id)',
    );


    await db.execute('''
      CREATE TABLE fingerprints (
        id TEXT PRIMARY KEY,
        media_file_id TEXT NOT NULL,
        media_type TEXT NOT NULL CHECK (media_type IN ('audio', 'video')),
        algorithm_key TEXT NOT NULL,
        algorithm_version TEXT NOT NULL,
        fingerprint_format TEXT NOT NULL,
        data_file_path TEXT NOT NULL UNIQUE,
        checksum_sha256 TEXT,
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
      CREATE TABLE fingerprint_segments (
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
      CREATE TABLE fingerprint_landmark_bins (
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
      'CREATE INDEX idx_fingerprint_landmark_lookup '
      'ON fingerprint_landmark_bins(algorithm_key, algorithm_version, frequency_bin, fingerprint_id)',
    );

    await db.execute('''
      CREATE TABLE fingerprint_indexes (
        id TEXT PRIMARY KEY,
        algorithm_key TEXT NOT NULL,
        algorithm_version TEXT NOT NULL,
        index_file_path TEXT NOT NULL UNIQUE,
        checksum_sha256 TEXT,
        item_count INTEGER NOT NULL DEFAULT 0 CHECK (item_count >= 0),
        status TEXT NOT NULL DEFAULT 'pending'
          CHECK (status IN ('pending', 'ready', 'failed', 'stale')),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute(
      'CREATE INDEX idx_fingerprints_media '
      'ON fingerprints(media_file_id, algorithm_key, algorithm_version)',
    );
    await db.execute(
      'CREATE INDEX idx_fingerprints_status '
      'ON fingerprints(status, media_type)',
    );
    await db.execute(
      'CREATE INDEX idx_fingerprint_segments_time '
      'ON fingerprint_segments(fingerprint_id, start_ms, end_ms)',
    );
    await db.execute(
      'CREATE INDEX idx_fingerprint_indexes_status '
      'ON fingerprint_indexes(status, algorithm_key)',
    );

    await db.execute('''
      CREATE TABLE rights_holders (
        id TEXT PRIMARY KEY, name TEXT NOT NULL, holder_type TEXT NOT NULL,
        contact TEXT, notes TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE ownership_records (
        id TEXT PRIMARY KEY, holder_id TEXT NOT NULL, asset_type TEXT NOT NULL,
        asset_id TEXT NOT NULL, share_percent REAL NOT NULL CHECK (share_percent > 0 AND share_percent <= 100),
        territory TEXT NOT NULL DEFAULT 'Worldwide', start_date TEXT, end_date TEXT,
        notes TEXT, created_at TEXT NOT NULL,
        FOREIGN KEY(holder_id) REFERENCES rights_holders(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      CREATE TABLE licenses (
        id TEXT PRIMARY KEY, asset_type TEXT NOT NULL, asset_id TEXT NOT NULL,
        licensor TEXT NOT NULL, licensee TEXT NOT NULL, usage_type TEXT NOT NULL,
        territory TEXT NOT NULL DEFAULT 'Worldwide', start_date TEXT, end_date TEXT,
        exclusive INTEGER NOT NULL DEFAULT 0 CHECK(exclusive IN (0,1)),
        status TEXT NOT NULL DEFAULT 'active' CHECK(status IN ('active','expired','terminated')),
        document_path TEXT, notes TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE royalty_records (
        id TEXT PRIMARY KEY,
        asset_type TEXT NOT NULL,
        asset_id TEXT NOT NULL,
        payee_name TEXT NOT NULL,
        period_start TEXT,
        period_end TEXT,
        gross_amount REAL NOT NULL CHECK(gross_amount >= 0),
        deductions REAL NOT NULL DEFAULT 0 CHECK(deductions >= 0),
        net_amount REAL NOT NULL CHECK(net_amount >= 0),
        currency_code TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending'
          CHECK(status IN ('pending','approved','paid','disputed')),
        paid_at TEXT,
        reference TEXT,
        notes TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX idx_royalties_asset ON royalty_records(asset_type, asset_id)');
    await db.execute('CREATE INDEX idx_royalties_status ON royalty_records(status, period_end DESC)');

    await db.execute('''
      CREATE TABLE comparison_histories (
        id TEXT PRIMARY KEY, left_media_id TEXT NOT NULL, right_media_id TEXT NOT NULL,
        algorithm_key TEXT, algorithm_version TEXT, match_score REAL NOT NULL,
        matched_landmarks INTEGER NOT NULL DEFAULT 0, offset_ms INTEGER,
        result_json TEXT, created_at TEXT NOT NULL,
        FOREIGN KEY(left_media_id) REFERENCES media_files(id) ON DELETE CASCADE,
        FOREIGN KEY(right_media_id) REFERENCES media_files(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('CREATE INDEX idx_ownership_asset ON ownership_records(asset_type, asset_id)');
    await db.execute('CREATE INDEX idx_licenses_asset ON licenses(asset_type, asset_id)');
    await db.execute('CREATE INDEX idx_compare_date ON comparison_histories(created_at DESC)');
    await db.execute('''
      CREATE TABLE rights_claims (
        id TEXT PRIMARY KEY,
        claim_type TEXT NOT NULL CHECK (claim_type IN ('ownership','copyright','licenses','content_match','other')),
        asset_type TEXT NOT NULL,
        asset_id TEXT NOT NULL,
        claimant_name TEXT NOT NULL,
        respondent_name TEXT,
        title TEXT NOT NULL,
        description TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'draft'
          CHECK (status IN ('draft','submitted','under_review','resolved','rejected','withdrawn')),
        priority TEXT NOT NULL DEFAULT 'normal'
          CHECK (priority IN ('low','normal','high','urgent')),
        parent_claim_id TEXT,
        submitted_at TEXT,
        due_at TEXT,
        resolution TEXT,
        resolved_at TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (parent_claim_id) REFERENCES rights_claims(id)
          ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE claim_evidence (
        id TEXT PRIMARY KEY,
        claim_id TEXT NOT NULL,
        evidence_type TEXT NOT NULL,
        title TEXT NOT NULL,
        description TEXT,
        file_path TEXT,
        checksum_sha256 TEXT,
        created_at TEXT NOT NULL,
        FOREIGN KEY (claim_id) REFERENCES rights_claims(id)
          ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE claim_events (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        claim_id TEXT NOT NULL,
        event_type TEXT NOT NULL,
        from_status TEXT,
        to_status TEXT,
        note TEXT,
        created_at TEXT NOT NULL,
        FOREIGN KEY (claim_id) REFERENCES rights_claims(id)
          ON DELETE CASCADE
      )
    ''');

    await db.execute('CREATE INDEX idx_claims_status_date ON rights_claims(status, updated_at DESC)');
    await db.execute('CREATE INDEX idx_claims_asset ON rights_claims(asset_type, asset_id)');
    await db.execute('CREATE INDEX idx_claim_evidence_claim ON claim_evidence(claim_id)');
    await db.execute('CREATE INDEX idx_claim_events_claim ON claim_events(claim_id, created_at DESC)');

    await db.execute('''
      CREATE TABLE ai_voice_profiles (
        id TEXT PRIMARY KEY,
        display_name TEXT NOT NULL,
        owner_name TEXT NOT NULL,
        sample_path TEXT NOT NULL,
        consent_granted INTEGER NOT NULL DEFAULT 0
          CHECK (consent_granted IN (0, 1)),
        consent_scope TEXT NOT NULL,
        consent_recorded_at TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE ai_music_projects (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        prompt TEXT NOT NULL DEFAULT '',
        lyrics TEXT NOT NULL DEFAULT '',
        genre TEXT NOT NULL,
        language TEXT NOT NULL,
        mood TEXT NOT NULL,
        voice_profile_id TEXT,
        status TEXT NOT NULL DEFAULT 'draft'
          CHECK (status IN ('draft', 'queued', 'generating', 'completed', 'failed')),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (voice_profile_id) REFERENCES ai_voice_profiles(id)
          ON DELETE SET NULL
      )
    ''');

    await db.execute(
      'CREATE INDEX idx_ai_projects_updated '
      'ON ai_music_projects(updated_at DESC)',
    );
    await db.execute(
      'CREATE INDEX idx_ai_voice_consent '
      'ON ai_voice_profiles(consent_granted, created_at DESC)',
    );

    final now = DateTime.now().toUtc().toIso8601String();
    await db.insert('metadata', {
      'metadata_key': 'schema_version',
      'metadata_value': version.toString(),
      'updated_at': now,
    });
    await db.insert('metadata', {
      'metadata_key': 'installation_status',
      'metadata_value': 'initialized',
      'updated_at': now,
    });
  }
}
