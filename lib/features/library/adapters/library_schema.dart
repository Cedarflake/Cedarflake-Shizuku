/// Alpha catalogs are converted offline. Only this schema is writable.
const librarySchemaVersion = 5;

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
CREATE INDEX tracks_title ON tracks(title COLLATE NOCASE,id);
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
