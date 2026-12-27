import 'package:sqflite/sqflite.dart';

/// Independent, fresh V1 schema owned by Studio.
class AiMusicDatabaseSchema {
  AiMusicDatabaseSchema._();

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
      CREATE TABLE ai_music_projects (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        prompt TEXT NOT NULL DEFAULT '',
        lyrics TEXT NOT NULL DEFAULT '',
        genre TEXT NOT NULL,
        language TEXT NOT NULL,
        mood TEXT NOT NULL,
        model_key TEXT NOT NULL DEFAULT 'acestep-v15-turbo',
        target_duration_seconds INTEGER NOT NULL DEFAULT 180,
        instrumental INTEGER NOT NULL DEFAULT 0 CHECK (instrumental IN (0, 1)),
        vocal_gender TEXT NOT NULL DEFAULT 'any',
        weirdness REAL NOT NULL DEFAULT 0.35 CHECK (weirdness >= 0 AND weirdness <= 1),
        style_influence REAL NOT NULL DEFAULT 0.65 CHECK (style_influence >= 0 AND style_influence <= 1),
        excluded_styles TEXT NOT NULL DEFAULT '',
        voice_profile_id TEXT,
        structure_json TEXT NOT NULL DEFAULT '[]',
        status TEXT NOT NULL DEFAULT 'draft'
          CHECK (status IN ('draft', 'queued', 'generating', 'completed', 'failed')),
        audio_path TEXT,
        content_id_media_file_id TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (voice_profile_id) REFERENCES ai_voice_profiles(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE ai_music_tracks (
        id TEXT PRIMARY KEY,
        project_id TEXT NOT NULL,
        display_name TEXT NOT NULL,
        file_path TEXT NOT NULL,
        gain REAL NOT NULL DEFAULT 1.0 CHECK (gain >= 0 AND gain <= 2),
        pan REAL NOT NULL DEFAULT 0.0 CHECK (pan >= -1 AND pan <= 1),
        offset_ms INTEGER NOT NULL DEFAULT 0 CHECK (offset_ms >= 0),
        trim_start_ms INTEGER NOT NULL DEFAULT 0 CHECK (trim_start_ms >= 0),
        trim_end_ms INTEGER NOT NULL DEFAULT 0 CHECK (trim_end_ms >= 0),
        muted INTEGER NOT NULL DEFAULT 0 CHECK (muted IN (0, 1)),
        solo INTEGER NOT NULL DEFAULT 0 CHECK (solo IN (0, 1)),
        effects_json TEXT NOT NULL DEFAULT '{}',
        sort_order INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        FOREIGN KEY (project_id) REFERENCES ai_music_projects(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('CREATE INDEX idx_ai_music_tracks_project ON ai_music_tracks(project_id, sort_order)');

    await db.execute('''
      CREATE TABLE ai_music_midi_notes (
        id TEXT PRIMARY KEY,
        project_id TEXT NOT NULL,
        pitch INTEGER NOT NULL CHECK (pitch BETWEEN 0 AND 127),
        start_beat INTEGER NOT NULL CHECK (start_beat >= 0),
        length_beats INTEGER NOT NULL CHECK (length_beats BETWEEN 1 AND 64),
        velocity INTEGER NOT NULL CHECK (velocity BETWEEN 1 AND 127),
        position INTEGER NOT NULL,
        FOREIGN KEY (project_id) REFERENCES ai_music_projects(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('CREATE INDEX idx_ai_music_midi_project ON ai_music_midi_notes(project_id, position)');

    await db.execute('''
      CREATE TABLE ai_voice_profiles (
        id TEXT PRIMARY KEY,
        display_name TEXT NOT NULL,
        profile_type TEXT NOT NULL CHECK (profile_type IN ('built_in', 'custom', 'licensed')),
        category TEXT NOT NULL,
        voice_description TEXT NOT NULL DEFAULT '',
        language_tags TEXT NOT NULL DEFAULT '',
        style_tags TEXT NOT NULL DEFAULT '',
        owner_name TEXT,
        sample_path TEXT,
        consent_granted INTEGER NOT NULL DEFAULT 0 CHECK (consent_granted IN (0, 1)),
        consent_scope TEXT NOT NULL DEFAULT '',
        consent_recorded_at TEXT,
        is_enabled INTEGER NOT NULL DEFAULT 1 CHECK (is_enabled IN (0, 1)),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE generation_jobs (
        id TEXT PRIMARY KEY,
        project_id TEXT NOT NULL,
        provider_key TEXT NOT NULL DEFAULT 'unconfigured',
        model_key TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'blocked'
          CHECK (status IN ('queued', 'running', 'completed', 'failed', 'cancelled', 'blocked')),
        request_json TEXT NOT NULL,
        provider_job_id TEXT,
        error_message TEXT,
        progress REAL NOT NULL DEFAULT 0 CHECK (progress >= 0 AND progress <= 100),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (project_id) REFERENCES ai_music_projects(id) ON DELETE CASCADE
      )
    ''');


    await db.execute('''
      CREATE TABLE originality_checks (
        id TEXT PRIMARY KEY,
        project_id TEXT NOT NULL,
        audio_checksum TEXT,
        lyrics_similarity REAL,
        melody_similarity REAL,
        rhythm_similarity REAL,
        arrangement_similarity REAL,
        overall_risk TEXT NOT NULL DEFAULT 'not_checked',
        report_json TEXT NOT NULL DEFAULT '{}',
        checked_at TEXT NOT NULL,
        FOREIGN KEY (project_id) REFERENCES ai_music_projects(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE ai_voice_consent_events (
        id TEXT PRIMARY KEY,
        voice_profile_id TEXT NOT NULL,
        event_type TEXT NOT NULL CHECK (event_type IN ('granted', 'revoked')),
        owner_name TEXT NOT NULL,
        consent_scope TEXT NOT NULL,
        created_at TEXT NOT NULL,
        FOREIGN KEY (voice_profile_id) REFERENCES ai_voice_profiles(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE recordings (
        id TEXT PRIMARY KEY,
        original_name TEXT NOT NULL,
        storage_path TEXT NOT NULL UNIQUE,
        file_size_bytes INTEGER NOT NULL CHECK (file_size_bytes >= 0),
        duration_ms INTEGER CHECK (duration_ms IS NULL OR duration_ms >= 0),
        checksum_sha256 TEXT,
        content_id_media_file_id TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX idx_recordings_created ON recordings(created_at DESC)');

    await db.execute('CREATE INDEX idx_ai_music_projects_updated ON ai_music_projects(updated_at DESC)');
    await db.execute('CREATE INDEX idx_ai_music_projects_status ON ai_music_projects(status, updated_at DESC)');
    await db.execute('CREATE INDEX idx_ai_voice_profiles_type ON ai_voice_profiles(profile_type, is_enabled, category)');
    await db.execute('CREATE INDEX idx_ai_generation_jobs_status ON generation_jobs(status, created_at DESC)');
    await db.execute('CREATE INDEX idx_ai_originality_project ON originality_checks(project_id, checked_at DESC)');

    final now = DateTime.now().toUtc().toIso8601String();
    await db.insert('metadata', {
      'metadata_key': 'schema_version',
      'metadata_value': version.toString(),
      'updated_at': now,
    });
    await db.insert('metadata', {
      'metadata_key': 'database_owner',
      'metadata_value': 'studio',
      'updated_at': now,
    });

    final builtIns = <Map<String, Object?>>[
      {'id':'builtin-saraiki-folk-male','display_name':'Saraiki Folk — Expressive Male','category':'Saraiki Folk','voice_description':'Original, independently designed folk tenor with warm chest resonance, regional phrasing and expressive ornamentation. Not a clone of a named singer.','language_tags':'Saraiki','style_tags':'folk, expressive, regional'},
      {'id':'builtin-saraiki-sufi','display_name':'Saraiki Sufi — Soulful','category':'Saraiki Sufi','voice_description':'Original Sufi-inspired vocal profile with sustained notes, controlled vibrato and devotional dynamics.','language_tags':'Saraiki, Urdu','style_tags':'sufi, kafi, soulful'},
      {'id':'builtin-saraiki-folk-female','display_name':'Saraiki Folk — Bright Female','category':'Saraiki Folk','voice_description':'Original bright folk mezzo profile with clear diction and agile melodic phrasing.','language_tags':'Saraiki','style_tags':'folk, bright, melodic'},
      {'id':'builtin-pak-ghazal-male','display_name':'Pakistani Ghazal — Intimate','category':'Pakistani Ghazal','voice_description':'Original intimate ghazal baritone with restrained ornamentation and nuanced emotional delivery.','language_tags':'Urdu','style_tags':'ghazal, classical, intimate'},
      {'id':'builtin-pak-classical','display_name':'Pakistani Classical — Ornamented','category':'Pakistani Classical','voice_description':'Original classical-inspired voice profile with melismatic phrasing and controlled pitch movement.','language_tags':'Urdu, Punjabi','style_tags':'classical, semi-classical, ornamented'},
      {'id':'builtin-pak-pop-male','display_name':'Pakistani Pop — Contemporary Male','category':'Pakistani Pop','voice_description':'Original contemporary pop tenor with clean articulation and dynamic chorus delivery.','language_tags':'Urdu, Punjabi, English','style_tags':'pop, contemporary, radio'},
      {'id':'builtin-pak-pop-female','display_name':'Pakistani Pop — Contemporary Female','category':'Pakistani Pop','voice_description':'Original contemporary pop mezzo with clear tone, expressive dynamics and modern phrasing.','language_tags':'Urdu, Punjabi, English','style_tags':'pop, contemporary, melodic'},
      {'id':'builtin-punjabi-folk','display_name':'Punjabi Folk — Powerful','category':'Punjabi Folk','voice_description':'Original powerful folk vocal profile with rhythmic phrasing and robust projection.','language_tags':'Punjabi','style_tags':'folk, energetic, rustic'},
      {'id':'builtin-qawwali-lead','display_name':'Qawwali — Lead Vocal','category':'Qawwali','voice_description':'Original qawwali lead profile with emphatic phrasing, sustained projection and call-response awareness.','language_tags':'Urdu, Punjabi','style_tags':'qawwali, devotional, powerful'},
    ];
    final batch = db.batch();
    for (final voice in builtIns) {
      batch.insert('ai_voice_profiles', {
        ...voice,
        'profile_type': 'built_in',
        'consent_granted': 0,
        'consent_scope': 'Original synthetic style profile; not a real singer voice clone',
        'is_enabled': 1,
        'created_at': now,
        'updated_at': now,
      });
    }
    await batch.commit(noResult: true);
  }

  /// Restores Punjabi built-in voice availability in already-created AI Music
  /// databases without changing the database schema or user-owned profiles.
  static Future<void> ensurePunjabiVoiceProfiles(Database db) async {
    for (final entry in const <String, String>{
      'builtin-pak-classical': 'Urdu, Punjabi',
      'builtin-pak-pop-male': 'Urdu, Punjabi, English',
      'builtin-pak-pop-female': 'Urdu, Punjabi, English',
      'builtin-qawwali-lead': 'Urdu, Punjabi',
    }.entries) {
      await db.update(
        'ai_voice_profiles',
        {'language_tags': entry.value},
        where: "id = ? AND profile_type = 'built_in'",
        whereArgs: [entry.key],
      );
    }

    final now = DateTime.now().toUtc().toIso8601String();
    await db.insert(
      'ai_voice_profiles',
      {
        'id': 'builtin-punjabi-folk',
        'display_name': 'Punjabi Folk — Powerful',
        'profile_type': 'built_in',
        'category': 'Punjabi Folk',
        'voice_description':
            'Original powerful folk vocal profile with rhythmic phrasing and robust projection.',
        'language_tags': 'Punjabi',
        'style_tags': 'folk, energetic, rustic',
        'consent_granted': 0,
        'consent_scope':
            'Original synthetic style profile; not a real singer voice clone',
        'is_enabled': 1,
        'created_at': now,
        'updated_at': now,
      },
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }
}
