part of 'sqlite_library_gateway.dart';

/// Only a completed enumeration of the same root can mark a track missing.
class _SourceCatalog {
  _SourceCatalog(this.db, this.key);

  final Database db;
  final String Function(String) key;

  bool available(int source, String root) {
    try {
      if (!isLocalReadablePath(root) || !Directory(root).existsSync()) {
        return false;
      }
      final rows = db.select('SELECT root_key FROM sources WHERE id=?', [
        source,
      ]);
      if (rows.isEmpty) return false;
      final expected = rows.single['root_key'];
      return expected == null || libraryFileKey(root) == expected;
    } on FileSystemException {
      return false;
    }
  }

  String validateRoot(String path, {int? replacing}) {
    final root = p.normalize(p.absolute(path));
    final rootKey = key(root);
    final sources = db.select('SELECT id,path_key FROM sources');
    for (final source in sources) {
      if (source['id'] == replacing) continue;
      final existing = source['path_key'] as String;
      if (existing == rootKey && replacing == null) return root;
      if (existing == rootKey ||
          p.isWithin(existing, rootKey) ||
          p.isWithin(rootKey, existing)) {
        throw const LibraryFailure('overlap');
      }
    }
    if (replacing == null && sources.length >= 128) {
      throw const LibraryFailure('sourceLimit');
    }
    return root;
  }

  void relocate(int id, String path) {
    final rows = db.select('SELECT * FROM sources WHERE id=?', [id]);
    if (rows.isEmpty) throw const LibraryFailure('unavailable');
    final source = rows.single;
    final old = source['path'] as String;
    final root = validateRoot(path, replacing: id);
    if (!Directory(root).existsSync() || !isLocalReadablePath(root)) {
      throw const LibraryFailure('unavailable');
    }
    final identity = libraryFileKey(root);
    final sameRoot = identity != null && identity == source['root_key'];
    if (!sameRoot && !_hasMatchingTrack(id, old, root)) {
      throw const LibraryFailure('mismatch');
    }
    String prefix(String value) =>
        value.endsWith(p.separator) ? value : '$value${p.separator}';
    _transaction(db, () {
      db.execute('DELETE FROM work WHERE source_id=?', [id]);
      if (!sameRoot) {
        // A cross-volume copy cannot keep file IDs from the old volume.
        db.execute('UPDATE tracks SET file_key=NULL WHERE source_id=?', [id]);
      }
      for (final table in ['tracks', 'issues']) {
        final extra = table == 'tracks'
            ? 'origin_path=COALESCE(origin_path,path),'
            : '';
        db.execute(
          '''
          UPDATE $table SET $extra
            path=? || substr(path,length(?)+1),
            path_key=? || substr(path_key,length(?)+1)
          WHERE source_id=?
        ''',
          [prefix(root), prefix(old), prefix(key(root)), prefix(key(old)), id],
        );
      }
      db.execute(
        "UPDATE sources SET path=?,path_key=?,root_key=?,state='interrupted' WHERE id=?",
        [root, key(root), identity, id],
      );
    });
  }

  bool _hasMatchingTrack(int id, String old, String root) {
    final statement = db.prepare(
      'SELECT path,size,modified FROM tracks WHERE source_id=? AND missing=0',
    );
    try {
      final tracks = statement.selectCursor([id]);
      while (tracks.moveNext()) {
        final row = tracks.current;
        final candidate = p.join(
          root,
          p.relative(row['path'] as String, from: old),
        );
        try {
          if (!p.isWithin(root, candidate) || !isLocalReadablePath(candidate)) {
            continue;
          }
          final stat = FileStat.statSync(candidate);
          if (stat.type == FileSystemEntityType.file &&
              stat.size == row['size'] &&
              stat.modified.millisecondsSinceEpoch == row['modified']) {
            return true;
          }
        } on FileSystemException {
          continue;
        }
      }
      return false;
    } finally {
      statement.close();
    }
  }

  void cleanMissing(int id) {
    final rows = db.select('SELECT path FROM sources WHERE id=?', [id]);
    if (rows.isEmpty) throw const LibraryFailure('unavailable');
    final root = rows.single['path'] as String;
    if (!available(id, root)) throw const LibraryFailure('unavailable');
    final confirmed = <int>[];
    for (final row in db.select(
      'SELECT id,path FROM tracks WHERE source_id=? AND missing=1',
      [id],
    )) {
      if (libraryPathAbsent(row['path'] as String)) {
        confirmed.add(row['id'] as int);
      }
    }
    if (!available(id, root)) throw const LibraryFailure('unavailable');
    _transaction(db, () {
      for (final track in confirmed) {
        db.execute(
          '''
          DELETE FROM issues WHERE source_id=? AND path_key=(
            SELECT path_key FROM tracks WHERE id=? AND missing=1)
        ''',
          [id, track],
        );
        db.execute(
          'DELETE FROM tracks WHERE id=? AND source_id=? AND missing=1',
          [track, id],
        );
      }
    });
  }

  /// Reuse an identity only when there is one old location and it is gone.
  /// A hard link or a still readable copy remains an independent song.
  bool adoptMove(int source, String path, String? identity) {
    if (identity == null) return false;
    final candidates = db.select(
      'SELECT id,source_id,path,path_key FROM tracks WHERE file_key=? LIMIT 2',
      [identity],
    );
    if (candidates.length != 1) return false;
    final old = candidates.single;
    final oldPath = old['path'] as String;
    if (!libraryPathAbsent(oldPath)) return false;
    _transaction(db, () {
      db.execute(
        '''
        UPDATE tracks SET source_id=?,origin_path=COALESCE(origin_path,path),
          path=?, path_key=?, missing=0,
          title=CASE WHEN title=? THEN ? ELSE title END
        WHERE id=?
      ''',
        [
          source,
          path,
          key(path),
          p.basename(oldPath),
          p.basename(path),
          old['id'],
        ],
      );
      db.execute('DELETE FROM issues WHERE source_id=? AND path_key=?', [
        source,
        key(path),
      ]);
      db.execute(
        '''
        UPDATE issues SET source_id=?,path=?,path_key=?
          WHERE source_id=? AND path_key=?
      ''',
        [source, path, key(path), old['source_id'], old['path_key']],
      );
    });
    return true;
  }
}

void _transaction(Database db, void Function() publish) {
  db.execute('BEGIN IMMEDIATE');
  try {
    publish();
    db.execute('COMMIT');
  } catch (_) {
    db.execute('ROLLBACK');
    rethrow;
  }
}
