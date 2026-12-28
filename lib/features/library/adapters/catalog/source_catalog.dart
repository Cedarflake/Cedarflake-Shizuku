import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../../../audio/local_file_access.dart';
import '../../../../audio/local_file_key.dart';
import '../../../../audio/song_identity.dart';
import '../../application/library_failure.dart';
import '../../domain/library_snapshot.dart';
import 'catalog_file.dart';
import 'library_schema.dart';
import 'relocated_songs.dart';

typedef CatalogSource = ({int id, String root, bool wasComplete});
typedef FileMatch = ({Row? moved, Row? reused});

class SourceCatalog {
  const SourceCatalog(this.db);
  final Database db;

  String key(String path) => SongIdentity.pathKey(path);

  void issue(
    int source,
    String path,
    ScanIssueKind kind, {
    CatalogFile? file,
  }) => db.execute(
    '''INSERT INTO issues(source_id,path,path_key,code,size,modified,file_key,birth_ns,modified_ns)
       VALUES(?,?,?,?,?,?,?,?,?)
       ON CONFLICT(source_id,path_key) DO UPDATE SET path=excluded.path,code=excluded.code,
         size=excluded.size,modified=excluded.modified,file_key=excluded.file_key,
         birth_ns=excluded.birth_ns,modified_ns=excluded.modified_ns''',
    [
      source,
      path,
      key(path),
      kind.name,
      file?.size,
      file?.modified,
      file?.key,
      file?.birthNs,
      file?.modifiedNs,
    ],
  );

  ({CatalogSource source, Map<String, String> playbackLinks}) beginScan(
    String path, {
    int? replacing,
  }) {
    final root = _validateRoot(path, replacing: replacing);
    final relocate = replacing == null
        ? null
        : _prepareRelocation(replacing, root);
    late final int id;
    var wasComplete = false;
    Map<String, String> links = const {};
    catalogTransaction(db, () {
      if (replacing == null) {
        final rootKey = key(root);
        db.execute('INSERT OR IGNORE INTO sources(path,path_key) VALUES(?,?)', [
          root,
          rootKey,
        ]);
        final row = db.select('SELECT id,state FROM sources WHERE path_key=?', [
          rootKey,
        ]).single;
        id = row['id'] as int;
        wasComplete = row['state'] == SourceScanState.complete.name;
      } else {
        links = relocate!();
        id = replacing;
      }
      if (db.select('SELECT 1 FROM work WHERE source_id=? LIMIT 1', [
        id,
      ]).isEmpty) {
        db.execute("INSERT INTO work VALUES(?,?,'directory')", [id, root]);
        db.execute('UPDATE sources SET visited=0 WHERE id=?', [id]);
      }
      setState(id, SourceScanState.scanning);
    });
    return (
      source: (id: id, root: root, wasComplete: wasComplete),
      playbackLinks: links,
    );
  }

  CatalogSource? synchronizationTarget(int id) {
    final source = db.select('SELECT path,state FROM sources WHERE id=?', [
      id,
    ]).firstOrNull;
    if (source == null || source['state'] == 'stopped') return null;
    return (
      id: id,
      root: source['path'] as String,
      wasComplete: source['state'] == SourceScanState.complete.name,
    );
  }

  bool setState(int id, SourceScanState state) {
    db.execute('UPDATE sources SET state=? WHERE id=? AND state<>?', [
      state.name,
      id,
      state.name,
    ]);
    return db.updatedRows > 0;
  }

  void remove(int id) {
    catalogTransaction(db, () {
      detachRetained(id, '1');
      db.execute('DELETE FROM work WHERE source_id=?', [id]);
      db.execute('DELETE FROM issues WHERE source_id=?', [id]);
      db.execute('DELETE FROM tracks WHERE source_id=?', [id]);
      db.execute('DELETE FROM sources WHERE id=?', [id]);
    });
  }

  void detachRetained(int source, String filter) {
    db.execute(
      """
      UPDATE tracks SET
        missing=missing OR EXISTS(SELECT 1 FROM sources WHERE id=tracks.source_id AND state='unavailable'),
        detached_unplayable=EXISTS(SELECT 1 FROM issues WHERE source_id=tracks.source_id
          AND path_key=tracks.path_key AND code='unplayable'),
        source_id=NULL
      WHERE source_id=? AND ($filter) AND $retainedTrack
      """,
      [source],
    );
  }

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
      return expected == null || localFileKey(root) == expected;
    } on FileSystemException {
      return false;
    }
  }

  String _validateRoot(String path, {int? replacing}) {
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
        throw LibraryFailure.overlap;
      }
    }
    if (replacing == null && sources.length >= 128) {
      throw LibraryFailure.sourceLimit;
    }
    return root;
  }

  // Inspect files before taking a write lock. Commit the new paths and the
  // first work item together so a failed checkpoint cannot rebind a source.
  Map<String, String> Function() _prepareRelocation(int id, String root) {
    final rows = db.select('SELECT * FROM sources WHERE id=?', [id]);
    if (rows.isEmpty) throw LibraryFailure.unavailable;
    final source = rows.single;
    final old = source['path'] as String;
    if (!Directory(root).existsSync() || !isLocalReadablePath(root)) {
      throw LibraryFailure.unavailable;
    }
    final identity = localFileKey(root);
    final sameRoot = identity != null && identity == source['root_key'];
    if (!sameRoot && !_hasMatchingTrack(id, old, root)) {
      throw LibraryFailure.mismatch;
    }
    String prefix(String value) =>
        value.endsWith(p.separator) ? value : '$value${p.separator}';
    return () {
      final links = joinRelocatedSongs(
        db,
        id,
        prefix(key(old)),
        prefix(key(root)),
      );
      db.execute('DELETE FROM work WHERE source_id=?', [id]);
      if (!sameRoot) {
        // A cross-volume copy cannot keep file IDs from the old volume.
        db.execute(
          'UPDATE tracks SET file_key=NULL,birth_ns=NULL,modified_ns=NULL WHERE source_id=?',
          [id],
        );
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
      return links;
    };
  }

  bool _hasMatchingTrack(int id, String old, String root) {
    var cursor = 0;
    while (true) {
      final tracks = db.select(
        'SELECT id,path,size,modified FROM tracks WHERE source_id=? AND missing=0 AND id>? ORDER BY id LIMIT 64',
        [id, cursor],
      );
      if (tracks.isEmpty) return false;
      for (final row in tracks) {
        cursor = row['id'] as int;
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
    }
  }

  /// Reuse an identity only when there is one old location and it is gone.
  /// A hard link or a still readable copy remains an independent song.
  FileMatch matchFile(CatalogFile file, {int? excluding}) {
    const none = (moved: null, reused: null);
    if (file.key == null) return none;
    final candidates = db.select(
      """
      SELECT t.id,t.source_id,t.path,t.path_key,t.file_key,t.size,t.modified,t.birth_ns,t.modified_ns,
             i.code AS matched_issue,
             (t.detached_unplayable OR i.code IS 'unplayable') AS absent
      FROM tracks t LEFT JOIN issues i
        ON i.source_id=t.source_id AND i.path_key=t.path_key
        AND i.file_key=t.file_key AND i.size=t.size AND i.modified=t.modified
        AND i.birth_ns IS t.birth_ns AND i.modified_ns IS t.modified_ns
      WHERE t.file_key=? AND t.id<>? LIMIT 2
      """,
      [file.key, excluding ?? -1],
    );
    if (candidates.length != 1) return none;
    final old = candidates.single;
    if (!confirmedAbsent(old['path'] as String)) return none;
    return file.confirmsMove(old)
        ? (moved: old, reused: null)
        : (moved: null, reused: old);
  }

  void retireFileKey(Row old) {
    // Keep the token and all references, but allow both songs in one playlist.
    db.execute(
      'UPDATE tracks SET missing=1,file_key=NULL,birth_ns=NULL,modified_ns=NULL WHERE id=? AND path_key=? AND file_key=?',
      [old['id'], old['path_key'], old['file_key']],
    );
    if (db.updatedRows != 1) throw LibraryFailure.changed;
  }

  // The caller publishes the move in the same transaction as its scan
  // checkpoint or playlist. A move out of watched folders loses that source.
  void adoptMove(int? source, String path, Row old) {
    final oldPath = old['path'] as String;
    db.execute(
      '''
      UPDATE tracks SET source_id=?,origin_path=COALESCE(origin_path,path),
        path=?,path_key=?,missing=0,detached_unplayable=?,
        title=CASE WHEN title=? THEN ? ELSE title END
      WHERE id=? AND path_key=? AND file_key=?
    ''',
      [
        source,
        path,
        key(path),
        old['absent'],
        p.basename(oldPath),
        p.basename(path),
        old['id'],
        old['path_key'],
        old['file_key'],
      ],
    );
    if (db.updatedRows != 1) throw LibraryFailure.changed;
    if (source != null) {
      db.execute('DELETE FROM issues WHERE source_id=? AND path_key=?', [
        source,
        key(path),
      ]);
    }
    // The last object at the old path may have been a broken replacement.
    // Only its own file evidence may carry a warning to the new location.
    if (source == null || old['matched_issue'] == null) {
      db.execute('DELETE FROM issues WHERE source_id=? AND path_key=?', [
        old['source_id'],
        old['path_key'],
      ]);
      return;
    }
    db.execute(
      '''
      UPDATE issues SET source_id=?,path=?,path_key=?
        WHERE source_id=? AND path_key=?
    ''',
      [source, path, key(path), old['source_id'], old['path_key']],
    );
  }
}
