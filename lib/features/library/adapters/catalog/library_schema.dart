import 'package:sqlite3/sqlite3.dart';

import '../../../../audio/song_identity.dart';
import '../../application/library_failure.dart';

const librarySchemaVersion = 6;

const librarySchema = '''
CREATE TABLE sources(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  path TEXT NOT NULL,
  path_key TEXT NOT NULL UNIQUE,
  state TEXT NOT NULL DEFAULT 'interrupted',
  visited INTEGER NOT NULL DEFAULT 0,
  root_key TEXT
);
CREATE TABLE tracks(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  source_id INTEGER NOT NULL REFERENCES sources(id),
  path TEXT NOT NULL,
  path_key TEXT NOT NULL UNIQUE,
  title TEXT NOT NULL,
  artist TEXT,
  album TEXT,
  genre TEXT,
  duration_ms INTEGER,
  artwork TEXT,
  size INTEGER NOT NULL,
  modified INTEGER NOT NULL,
  artwork_revision INTEGER NOT NULL DEFAULT 0,
  duration_measured INTEGER,
  album_artist TEXT,
  disc_number INTEGER,
  track_number INTEGER,
  origin_path TEXT,
  file_key TEXT,
  missing INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX tracks_artwork ON tracks(artwork);
CREATE INDEX tracks_source ON tracks(source_id);
CREATE INDEX tracks_identity ON tracks(file_key) WHERE file_key IS NOT NULL;
CREATE TABLE work(
  source_id INTEGER NOT NULL REFERENCES sources(id),
  path TEXT NOT NULL,
  kind TEXT NOT NULL,
  PRIMARY KEY(source_id,path)
);
CREATE TABLE issues(
  source_id INTEGER NOT NULL REFERENCES sources(id),
  path TEXT NOT NULL,
  path_key TEXT NOT NULL,
  code TEXT NOT NULL,
  size INTEGER,
  modified INTEGER,
  PRIMARY KEY(source_id,path_key)
);
CREATE TABLE issue_review(
  source_id INTEGER NOT NULL,
  path_key TEXT NOT NULL,
  PRIMARY KEY(source_id,path_key),
  FOREIGN KEY(source_id,path_key) REFERENCES issues(source_id,path_key)
    ON DELETE CASCADE ON UPDATE CASCADE
);
PRAGMA user_version=5;
''';

// Missing tracks have a separate cleanup action. A rejected first import
// has no track row, but its confirmed decode error can still be dismissed.
const unplayableCandidate = """
  i.code='unplayable' AND NOT EXISTS (
    SELECT 1 FROM tracks t WHERE t.path_key=i.path_key AND t.missing=1
  )
""";

/// Additive to v5. Install under the catalog's exclusive startup transaction,
/// before any scan can insert a song at a previously used path.
void ensureSongIdentities(Database db) {
  if (db
      .select(
        "SELECT 1 FROM sqlite_master WHERE type='table' AND name='song_identity'",
      )
      .isNotEmpty) {
    return;
  }
  db.execute('''
    CREATE INDEX IF NOT EXISTS tracks_missing ON tracks(source_id) WHERE missing=1;
    CREATE TABLE song_identity(
      track_id INTEGER PRIMARY KEY REFERENCES tracks(id) ON DELETE CASCADE,
      token TEXT NOT NULL UNIQUE DEFAULT (lower(hex(randomblob(16)))),
      legacy_key TEXT
    );
    CREATE TRIGGER identify_track AFTER INSERT ON tracks BEGIN
      INSERT INTO song_identity(track_id) VALUES (NEW.id);
    END;
  ''');

  // A path may have been reused before the upgrade. Its oldest surviving
  // owner alone may read the legacy setting, independent of playback order.
  final owners = <String>{};
  final tracks = db.prepare(
    'SELECT id,COALESCE(origin_path,path) AS original FROM tracks ORDER BY id',
  );
  final insert = db.prepare(
    'INSERT INTO song_identity(track_id,legacy_key) VALUES (?,?)',
  );
  try {
    final rows = tracks.selectCursor();
    while (rows.moveNext()) {
      final row = rows.current;
      final key = SongIdentity.pathKey(row['original'] as String);
      insert.execute([row['id'], owners.add(key) ? key : null]);
    }
  } finally {
    insert.close();
    tracks.close();
  }
}

void ensurePlaybackTables(Database db) {
  db.execute('''
    -- Only this process can still have queued events using a pre-rebind token.
    CREATE TEMP TABLE IF NOT EXISTS playback_aliases(
      previous TEXT PRIMARY KEY, track_id INTEGER NOT NULL
    );
    CREATE TABLE IF NOT EXISTS listening_stats(
      track_id INTEGER PRIMARY KEY REFERENCES tracks(id) ON DELETE CASCADE,
      last_played INTEGER,
      plays INTEGER NOT NULL DEFAULT 0,
      counted_pass INTEGER
    );
    CREATE TABLE IF NOT EXISTS listening_cursor(
      singleton INTEGER PRIMARY KEY CHECK(singleton=1),
      pass INTEGER NOT NULL,
      listened_us INTEGER NOT NULL,
      recent INTEGER NOT NULL,
      counted INTEGER NOT NULL,
      skipped INTEGER NOT NULL
    );
    CREATE TABLE IF NOT EXISTS playback_entries(
      slot INTEGER PRIMARY KEY,
      entry_id INTEGER NOT NULL UNIQUE,
      song_token TEXT NOT NULL,
      base_slot INTEGER NOT NULL
    );
    CREATE TABLE IF NOT EXISTS playback_cursor(
      singleton INTEGER PRIMARY KEY CHECK(singleton = 1),
      active_id INTEGER,
      active_path TEXT,
      active_file_key TEXT,
      elapsed_us INTEGER NOT NULL,
      duration_us INTEGER NOT NULL,
      next_slot INTEGER NOT NULL,
      shuffled INTEGER NOT NULL,
      repeat_mode TEXT NOT NULL,
      history TEXT NOT NULL,
      last_visited INTEGER,
      priority TEXT NOT NULL
    );
  ''');
  // Legacy cursors only know the displayed name, which can be ambiguous.
  if (!db
      .select('PRAGMA table_info(playback_cursor)')
      .any((column) => column['name'] == 'source_key')) {
    db.execute('ALTER TABLE playback_cursor ADD COLUMN source_key TEXT');
  }
}

// A song may outlive its registered folder. Existing track IDs and tokens
// stay in place, including playback references and lyric preferences.
void _installCollections(Database db) {
  db.execute('''
    ALTER TABLE playback_cursor ADD COLUMN origin TEXT;
    ALTER TABLE tracks ALTER COLUMN source_id DROP NOT NULL;
    ALTER TABLE tracks ADD COLUMN detached_unplayable INTEGER NOT NULL DEFAULT 0;
    ALTER TABLE tracks ADD COLUMN artwork_key TEXT;
    CREATE TABLE favorites(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      track_id INTEGER NOT NULL REFERENCES tracks(id) ON DELETE CASCADE,
      album INTEGER NOT NULL CHECK(album IN (0,1)),
      UNIQUE(track_id, album)
    );
    CREATE TABLE playlists(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      description TEXT NOT NULL,
      cover BLOB,
      revision INTEGER NOT NULL DEFAULT 1
    );
    CREATE TABLE playlist_songs(
      playlist_id INTEGER NOT NULL REFERENCES playlists(id) ON DELETE CASCADE,
      track_id INTEGER NOT NULL REFERENCES tracks(id) ON DELETE RESTRICT,
      ordinal INTEGER NOT NULL,
      PRIMARY KEY(playlist_id, track_id),
      UNIQUE(playlist_id, ordinal)
    );
    CREATE INDEX playlist_membership ON playlist_songs(track_id);
    CREATE INDEX tracks_detached ON tracks(id) WHERE source_id IS NULL;
    PRAGMA user_version=6;
  ''');
  if (db.select('PRAGMA foreign_key_check').isNotEmpty) {
    throw LibraryFailure.schema;
  }
}

const retainedTrack = '''
  (EXISTS(SELECT 1 FROM favorites f WHERE f.track_id=tracks.id)
   OR EXISTS(SELECT 1 FROM playlist_songs s WHERE s.track_id=tracks.id))
''';

bool pruneUnreferenced(Database db) {
  db.execute(
    'DELETE FROM tracks WHERE source_id IS NULL AND NOT $retainedTrack',
  );
  return db.updatedRows > 0;
}

// Older v6 readers name their columns explicitly. Leave new evidence nullable
// so reopening an existing catalog does not guess identities from current disk.
void _installFileEvidence(Database db) {
  for (final table in ['tracks', 'issues']) {
    final columns = db
        .select('PRAGMA table_info($table)')
        .map((r) => r['name'])
        .toSet();
    for (final column in [
      'birth_ns',
      'modified_ns',
      if (table == 'issues') 'file_key',
    ]) {
      if (!columns.contains(column)) {
        final type = column == 'file_key' ? 'TEXT' : 'INTEGER';
        db.execute('ALTER TABLE $table ADD COLUMN $column $type');
      }
    }
  }
}

Database openLibraryDatabase(String path) {
  final db = sqlite3.open(path);
  try {
    final version = db.userVersion;
    if (version != 0 && version != 5 && version != librarySchemaVersion) {
      throw LibraryFailure.schema;
    }
    db.execute(
      'PRAGMA journal_mode=WAL; PRAGMA foreign_keys=ON; PRAGMA busy_timeout=3000;',
    );
    catalogTransaction(db, () {
      if (version == 0) db.execute(librarySchema);
      ensureSongIdentities(db);
      ensurePlaybackTables(db);
      if (version < 6) _installCollections(db);
      _installFileEvidence(db);
      pruneUnreferenced(db);
      db.execute(
        "UPDATE sources SET state='interrupted' WHERE state='scanning'",
      );
    });
    return db;
  } catch (_) {
    db.close();
    rethrow;
  }
}

void catalogTransaction(Database db, void Function() publish) {
  db.execute('BEGIN IMMEDIATE');
  try {
    publish();
    db.execute('COMMIT');
  } catch (_) {
    db.execute('ROLLBACK');
    rethrow;
  }
}
