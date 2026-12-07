import 'package:sqflite/sqflite.dart';

/// Catalog-owned tables stored inside My Space's independent space.db.
class CatalogDatabaseSchema {
  CatalogDatabaseSchema._();

  static const int version = 1;

  /// Idempotently creates Catalog tables without touching Studio or other
  /// My Space tables. Media file IDs are external references to Studio's
  /// Media Library and intentionally have no cross-database foreign key.
  static Future<void> ensure(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS id_sequences (
        entity_type TEXT PRIMARY KEY,
        next_value INTEGER NOT NULL CHECK (next_value > 0),
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS artists (
        id TEXT PRIMARY KEY, display_name TEXT NOT NULL COLLATE NOCASE UNIQUE,
        legal_name TEXT, notes TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS labels (
        id TEXT PRIMARY KEY, name TEXT NOT NULL COLLATE NOCASE UNIQUE,
        notes TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS companies (
        id TEXT PRIMARY KEY, name TEXT NOT NULL COLLATE NOCASE UNIQUE,
        notes TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS distributors (
        id TEXT PRIMARY KEY, name TEXT NOT NULL COLLATE NOCASE UNIQUE,
        website TEXT, contact TEXT, notes TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS releases (
        id TEXT PRIMARY KEY, release_number INTEGER NOT NULL UNIQUE CHECK (release_number > 0),
        title TEXT NOT NULL, release_type TEXT NOT NULL, release_date TEXT,
        label_id TEXT, company_id TEXT, distributor_id TEXT, upc TEXT UNIQUE, upc_source TEXT,
        artwork_path TEXT, notes TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL,
        FOREIGN KEY (label_id) REFERENCES labels(id) ON DELETE SET NULL,
        FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE SET NULL,
        FOREIGN KEY (distributor_id) REFERENCES distributors(id) ON DELETE SET NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS release_tracks (
        id TEXT PRIMARY KEY, release_id TEXT NOT NULL,
        disc_number INTEGER NOT NULL DEFAULT 1 CHECK (disc_number > 0),
        track_number INTEGER NOT NULL CHECK (track_number > 0), title TEXT NOT NULL,
        isrc TEXT UNIQUE, isrc_source TEXT,
        duration_ms INTEGER CHECK (duration_ms IS NULL OR duration_ms >= 0),
        media_file_id TEXT, artwork_path TEXT, notes TEXT,
        created_at TEXT NOT NULL, updated_at TEXT NOT NULL,
        UNIQUE (release_id, disc_number, track_number),
        FOREIGN KEY (release_id) REFERENCES releases(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS release_artists (
        release_id TEXT NOT NULL, artist_id TEXT NOT NULL,
        credit_role TEXT NOT NULL DEFAULT 'primary', position INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (release_id, artist_id, credit_role),
        FOREIGN KEY (release_id) REFERENCES releases(id) ON DELETE CASCADE,
        FOREIGN KEY (artist_id) REFERENCES artists(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS release_track_artists (
        release_track_id TEXT NOT NULL, artist_id TEXT NOT NULL,
        credit_role TEXT NOT NULL, position INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (release_track_id, artist_id, credit_role),
        FOREIGN KEY (release_track_id) REFERENCES release_tracks(id) ON DELETE CASCADE,
        FOREIGN KEY (artist_id) REFERENCES artists(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS compositions (
        id TEXT PRIMARY KEY, composition_number INTEGER NOT NULL UNIQUE CHECK (composition_number > 0),
        title TEXT NOT NULL, iswc TEXT UNIQUE, publisher_name TEXT, notes TEXT,
        created_at TEXT NOT NULL, updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS composition_credits (
        composition_id TEXT NOT NULL, artist_id TEXT NOT NULL,
        credit_role TEXT NOT NULL CHECK (credit_role IN ('composer', 'lyricist')),
        position INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (composition_id, artist_id, credit_role),
        FOREIGN KEY (composition_id) REFERENCES compositions(id) ON DELETE CASCADE,
        FOREIGN KEY (artist_id) REFERENCES artists(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS release_identifiers (
        id INTEGER PRIMARY KEY AUTOINCREMENT, release_id TEXT NOT NULL,
        identifier_type TEXT NOT NULL, identifier_value TEXT NOT NULL, issuer TEXT,
        is_official INTEGER NOT NULL DEFAULT 0 CHECK (is_official IN (0, 1)),
        created_at TEXT NOT NULL, UNIQUE (identifier_type, identifier_value),
        FOREIGN KEY (release_id) REFERENCES releases(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS royalty_records (
        id TEXT PRIMARY KEY, asset_type TEXT NOT NULL, asset_id TEXT NOT NULL,
        payee_name TEXT NOT NULL, period_start TEXT, period_end TEXT,
        gross_amount REAL NOT NULL CHECK (gross_amount >= 0),
        deductions REAL NOT NULL DEFAULT 0 CHECK (deductions >= 0),
        net_amount REAL NOT NULL CHECK (net_amount >= 0), currency_code TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending'
          CHECK (status IN ('pending', 'approved', 'paid', 'disputed')),
        paid_at TEXT, reference TEXT, notes TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_releases_title ON releases(title COLLATE NOCASE)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_releases_number ON releases(release_number)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_release_tracks_release ON release_tracks(release_id, disc_number, track_number)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_release_track_artists_artist ON release_track_artists(artist_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_compositions_title ON compositions(title COLLATE NOCASE)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_composition_credits_artist ON composition_credits(artist_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_release_artists_artist ON release_artists(artist_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_royalties_asset ON royalty_records(asset_type, asset_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_royalties_status ON royalty_records(status, period_end DESC)');
  }
}
