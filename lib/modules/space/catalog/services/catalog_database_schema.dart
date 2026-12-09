import 'package:sqflite/sqflite.dart';

/// Catalog-owned tables stored inside My Space's independent space.db.
class CatalogDatabaseSchema {
  CatalogDatabaseSchema._();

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
        legal_name TEXT, photo_path TEXT, phone TEXT, email TEXT, address TEXT,
        city TEXT, country TEXT, spotify_profile TEXT, youtube_channel TEXT,
        apple_music_profile TEXT, social_media_links TEXT, notes TEXT,
        created_at TEXT NOT NULL, updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS companies (
        id TEXT PRIMARY KEY, name TEXT NOT NULL COLLATE NOCASE UNIQUE,
        contact_person TEXT, email TEXT, phone TEXT, website TEXT, address TEXT, country TEXT,
        notes TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS labels (
        id TEXT PRIMARY KEY, name TEXT NOT NULL COLLATE NOCASE UNIQUE,
        company_id TEXT NOT NULL, website TEXT, contact_person TEXT, email TEXT, phone TEXT,
        notes TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL,
        FOREIGN KEY (company_id) REFERENCES companies(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS distributors (
        id TEXT PRIMARY KEY, name TEXT NOT NULL COLLATE NOCASE UNIQUE,
        website TEXT, portal_url TEXT, contact_person TEXT, email TEXT, phone TEXT,
        address TEXT, country TEXT, contact TEXT, notes TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS publishers (
        id TEXT PRIMARY KEY, name TEXT NOT NULL COLLATE NOCASE UNIQUE,
        website TEXT, contact_person TEXT, email TEXT, phone TEXT, address TEXT, country TEXT,
        contact TEXT, notes TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL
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
      CREATE TABLE IF NOT EXISTS composition_publishers (
        composition_id TEXT PRIMARY KEY, publisher_id TEXT,
        FOREIGN KEY (composition_id) REFERENCES compositions(id) ON DELETE CASCADE,
        FOREIGN KEY (publisher_id) REFERENCES publishers(id) ON DELETE SET NULL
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
    await db.execute('''
      CREATE TABLE IF NOT EXISTS royalty_received (
        id TEXT PRIMARY KEY,
        distributor TEXT,
        publisher TEXT,
        type TEXT NOT NULL CHECK (type IN ('distributor', 'publisher')),
        label_name TEXT,
        period_start TEXT NOT NULL,
        period_end TEXT NOT NULL,
        received_date TEXT NOT NULL,
        gross_amount REAL NOT NULL CHECK (gross_amount > 0),
        deductions REAL NOT NULL DEFAULT 0 CHECK (deductions >= 0),
        net_amount REAL NOT NULL CHECK (net_amount >= 0),
        currency_code TEXT NOT NULL,
        wallet_id INTEGER NOT NULL,
        statement_path TEXT,
        transaction_id INTEGER,
        reference TEXT,
        notes TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS royalty_payable (
        id TEXT PRIMARY KEY,
        received_id TEXT,
        rights_holder_id TEXT,
        rights_holder_name TEXT NOT NULL,
        asset_type TEXT NOT NULL,
        asset_id TEXT NOT NULL,
        asset_name TEXT NOT NULL,
        share_percent REAL NOT NULL CHECK (share_percent > 0 AND share_percent <= 100),
        payable_amount REAL NOT NULL CHECK (payable_amount > 0),
        paid_amount REAL NOT NULL DEFAULT 0 CHECK (paid_amount >= 0),
        remaining_amount REAL NOT NULL CHECK (remaining_amount >= 0),
        currency_code TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'partial', 'paid')),
        notes TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS royalty_payments (
        id TEXT PRIMARY KEY,
        payable_id TEXT NOT NULL,
        amount REAL NOT NULL CHECK (amount > 0),
        payment_date TEXT NOT NULL,
        wallet_id INTEGER NOT NULL,
        transaction_id INTEGER NOT NULL,
        reference TEXT,
        notes TEXT,
        created_at TEXT NOT NULL,
        FOREIGN KEY (payable_id) REFERENCES royalty_payable(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS rights_holders (
        id TEXT PRIMARY KEY, name TEXT NOT NULL, holder_type TEXT NOT NULL,
        contact TEXT, notes TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS ownership_records (
        id TEXT PRIMARY KEY, holder_id TEXT NOT NULL, asset_type TEXT NOT NULL,
        asset_id TEXT NOT NULL, share_percent REAL NOT NULL CHECK (share_percent > 0 AND share_percent <= 100),
        territory TEXT NOT NULL DEFAULT 'Worldwide', start_date TEXT, end_date TEXT,
        notes TEXT, created_at TEXT NOT NULL,
        FOREIGN KEY(holder_id) REFERENCES rights_holders(id) ON DELETE RESTRICT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS licenses (
        id TEXT PRIMARY KEY, asset_type TEXT NOT NULL, asset_id TEXT NOT NULL,
        licensor TEXT NOT NULL, licensee TEXT NOT NULL, usage_type TEXT NOT NULL,
        territory TEXT NOT NULL DEFAULT 'Worldwide', start_date TEXT, end_date TEXT,
        exclusive INTEGER NOT NULL DEFAULT 0 CHECK(exclusive IN (0,1)),
        status TEXT NOT NULL DEFAULT 'active' CHECK(status IN ('active','expired','terminated')),
        document_path TEXT, notes TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS rights_claims (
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
      CREATE TABLE IF NOT EXISTS claim_evidence (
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
      CREATE TABLE IF NOT EXISTS claim_events (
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

    await db.execute('CREATE INDEX IF NOT EXISTS idx_claims_status_date ON rights_claims(status, updated_at DESC)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_claims_asset ON rights_claims(asset_type, asset_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_claim_evidence_claim ON claim_evidence(claim_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_claim_events_claim ON claim_events(claim_id, created_at DESC)');

    await db.execute('CREATE INDEX IF NOT EXISTS idx_ownership_asset ON ownership_records(asset_type, asset_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_licenses_asset ON licenses(asset_type, asset_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_claims_status_date ON rights_claims(status, updated_at DESC)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_claims_asset ON rights_claims(asset_type, asset_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_claim_evidence_claim ON claim_evidence(claim_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_claim_events_claim ON claim_events(claim_id, created_at DESC)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_royalty_received_date ON royalty_received(received_date DESC)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_royalty_payable_received ON royalty_payable(received_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_royalty_payable_holder ON royalty_payable(rights_holder_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_royalty_payments_payable ON royalty_payments(payable_id, payment_date DESC)');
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
