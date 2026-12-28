import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../../../audio/audio_file.dart';
import '../../../../audio/local_file_access.dart';
import '../../../../audio/local_file_key.dart';
import '../../application/library_failure.dart';
import '../../domain/library_snapshot.dart';
import '../catalog/catalog_file.dart';
import '../catalog/library_schema.dart';
import '../catalog/source_catalog.dart';
import 'source_watches.dart';
import 'track_inspector.dart';

enum _ScanMode { manual, reconcile, changes, retry }

/// Manual scans retain their durable work queue. Background checks share the
/// same inspection and publication path but never overwrite a user checkpoint.
class SourceScan {
  SourceScan(this.catalog, this.inspector, this.stopping, this.progress);

  final SourceCatalog catalog;
  final TrackInspector inspector;
  final bool Function() stopping;
  final void Function() progress;
  Database get db => catalog.db;
  String key(String path) => catalog.key(path);
  bool changed = false;
  int? _checkedOnResume;
  int? get checkedOnResume => _checkedOnResume;

  void _prepare(int source, String root) {
    if (!catalog.available(source, root)) {
      throw LibraryFailure.unavailable;
    }
    final originalKey = localFileKey(root);
    if (originalKey != null) {
      db.execute(
        'UPDATE sources SET root_key=? WHERE id=? AND root_key IS NULL',
        [originalKey, source],
      );
    }
    db.execute('''
      CREATE TEMP TABLE IF NOT EXISTS seen(path_key TEXT PRIMARY KEY);
      DELETE FROM seen;
      CREATE TEMP TABLE IF NOT EXISTS pending(
        source_id INTEGER,path TEXT PRIMARY KEY,kind TEXT);
      DELETE FROM pending;
    ''');
  }

  Future<void> run(
    int source,
    String root, {
    required bool background,
    Set<String>? paths,
    SourceWatches? watches,
  }) async {
    _prepare(source, root);
    var resumed = false;
    if (background) {
      if (paths == null) {
        db.execute("INSERT INTO pending VALUES(?,?,'directory')", [
          source,
          root,
        ]);
      } else {
        for (final path in paths) {
          if (p.isWithin(root, path) && isAudioPath(path)) {
            db.execute("INSERT OR IGNORE INTO pending VALUES(?,?,'file')", [
              source,
              path,
            ]);
          }
        }
      }
    } else {
      // The root sorts before all its descendants in the work index.
      final pending = db.select(
        'SELECT path FROM work WHERE source_id=? ORDER BY path LIMIT 2',
        [source],
      );
      resumed = pending.isEmpty || pending.first['path'] != root;
      if (!resumed && pending.length > 1) {
        await _resetRootListing(source, root);
      }
    }

    final mode = !background
        ? _ScanMode.manual
        : paths == null
        ? _ScanMode.reconcile
        : _ScanMode.changes;
    final directories = paths == null && !resumed ? watches?.begin(root) : null;
    await _drain(source, root, mode, directories: directories);
    if (stopping()) return;
    directories?.finish();
    if (resumed) {
      // Files added under a retired directory during a pause were not watched.
      // Reconcile the complete source before publishing scan completion.
      _checkedOnResume = 0;
      try {
        await run(source, root, background: true, watches: watches);
      } finally {
        _checkedOnResume = null;
      }
      return;
    }
    if (paths == null) {
      catalogTransaction(db, () {
        db.execute(
          '''
          UPDATE tracks SET missing=1 WHERE source_id=? AND missing=0
            AND NOT EXISTS(SELECT 1 FROM seen WHERE path_key=tracks.path_key)
        ''',
          [source],
        );
        if (db.updatedRows > 0) changed = true;
        db.execute(
          '''
          DELETE FROM issues WHERE source_id=?
            AND NOT EXISTS(SELECT 1 FROM seen WHERE path_key=issues.path_key)
            AND NOT EXISTS(SELECT 1 FROM tracks WHERE path_key=issues.path_key)
        ''',
          [source],
        );
        if (db.updatedRows > 0) changed = true;
        if (background) {
          db.execute('DELETE FROM work WHERE source_id=?', [source]);
        }
      });
    }
  }

  // Protect only the entry we could not inspect and its descendants. The
  // separator range uses SQLite's binary path indexes and treats %, _ and
  // bracket characters in real folder names literally.
  void _preserve(int source, String path, {bool link = false}) {
    final exact = key(path);
    final prefix = '$exact${p.separator}';
    final end = '$exact${String.fromCharCode(p.separator.codeUnitAt(0) + 1)}';
    for (final table in ['tracks', 'issues']) {
      db.execute(
        '''
        INSERT OR IGNORE INTO seen SELECT path_key FROM $table
        WHERE source_id=? AND (path_key=? OR (path_key>=? AND path_key<?))
        ''',
        [source, exact, prefix, end],
      );
      if (link && table == 'tracks' && db.updatedRows > 0) {
        db.execute(
          "INSERT OR IGNORE INTO issues(source_id,path,path_key,code) VALUES(?,?,?,'skipped')",
          [source, path, exact],
        );
        if (db.updatedRows > 0) changed = true;
      }
    }
  }

  Future<int> retryIssues(int source, String root, String? path) async {
    if (db.select(
      "SELECT 1 FROM sources WHERE id=? AND path=? AND state<>'unavailable'",
      [source, root],
    ).isEmpty) {
      throw LibraryFailure.unavailable;
    }
    _prepare(source, root);
    const visible = "source_id=? AND code<>'dismissed'";
    final scope = path == null ? visible : '$visible AND path_key=?';
    final args = <Object>[source, if (path != null) key(path)];
    // Snapshot the full selection before individual publications change issues.
    db.execute(
      "INSERT INTO pending SELECT source_id,path,'issue' FROM issues WHERE $scope ORDER BY path_key",
      args,
    );
    await _drain(source, root, _ScanMode.retry);
    if (stopping()) throw LibraryFailure.stopped;
    // A directory remains retryable if interrupted while processing its children.
    db.execute(
      'DELETE FROM issues WHERE source_id=? AND path_key IN (SELECT path_key FROM seen)',
      [source],
    );
    if (db.updatedRows > 0) changed = true;
    return db
            .select('SELECT count(*) AS n FROM issues WHERE $scope', args)
            .single['n']
        as int;
  }

  Future<void> _resetRootListing(int source, String root) async {
    // Until the root retires, its children are only a partial listing.
    // They may have disappeared or changed type while the scan was stopped.
    const batchSize = 512;
    while (!stopping()) {
      db.execute(
        '''
        DELETE FROM work WHERE rowid IN (
          SELECT rowid FROM work WHERE source_id=? AND path<>? LIMIT ?
        )
        ''',
        [source, root, batchSize],
      );
      if (db.updatedRows < batchSize) return;
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<void> _queueChildren(
    int source,
    String directory,
    String table, {
    required bool full,
    required bool background,
  }) async {
    // Keep the directory itself pending until all its children are queued.
    // An interrupted subtree is checked again after the manual pass.
    const batchSize = 64;
    final values = <Object>[];
    void flush() {
      if (values.isEmpty) return;
      final rows = List.filled(values.length ~/ 3, '(?,?,?)').join(',');
      db.execute('INSERT OR IGNORE INTO $table VALUES $rows', values);
      values.clear();
    }

    var entries = 0;
    try {
      await for (final entry in Directory(directory).list(followLinks: false)) {
        if (stopping()) return;
        if (entry is Directory || entry is File && isAudioPath(entry.path)) {
          values
            ..add(source)
            ..add(entry.path)
            ..add(entry is Directory ? 'directory' : 'file');
        } else if (entry is Link && full) {
          _preserve(source, entry.path, link: true);
        }
        if (++entries == batchSize) {
          flush();
          entries = 0;
          if (!background) progress();
          // A directory stream can deliver many entries before the next
          // event. Let stop and playback checkpoint requests run between batches.
          await Future<void>.delayed(Duration.zero);
        }
      }
    } on FileSystemException {
      flush();
      rethrow;
    }
    if (!stopping()) flush();
  }

  Future<void> _drain(
    int source,
    String root,
    _ScanMode mode, {
    DirectoryWatches? directories,
  }) async {
    final background = mode != _ScanMode.manual;
    final retry = mode == _ScanMode.retry;
    final full = !background || mode == _ScanMode.reconcile;
    final table = background ? 'pending' : 'work';
    final pulse = Stopwatch()..start();
    while (!stopping()) {
      final queue = db.select(
        'SELECT path,kind FROM $table WHERE source_id=? LIMIT 1',
        [source],
      );
      if (queue.isEmpty) break;
      final path = queue.first['path'] as String;
      final recorded =
          queue.first['kind'] == 'issue' ||
          (retry &&
              db.select(
                "SELECT 1 FROM issues WHERE source_id=? AND path_key=? AND code<>'dismissed'",
                [source, key(path)],
              ).isNotEmpty);
      var directory = queue.first['kind'] == 'directory';
      var incomplete = false;
      void Function()? publish;
      try {
        if (recorded && !p.isWithin(root, path)) {
          throw LibraryFailure.unavailable;
        }
        final readable = isLocalReadablePath(path);
        if (recorded && readable) {
          directory =
              await FileSystemEntity.type(path, followLinks: false) ==
              FileSystemEntityType.directory;
          if (stopping()) break;
        }
        if (!readable) {
          incomplete = directory;
          if (!recorded) {
            publish = () => catalog.issue(source, path, ScanIssueKind.skipped);
          }
        } else if (directory) {
          directories?.observe(path);
          await _queueChildren(
            source,
            path,
            table,
            full: full,
            background: background,
          );
          if (stopping()) break;
          if (retry) {
            if (recorded) {
              db.execute('INSERT OR IGNORE INTO seen VALUES(?)', [key(path)]);
            }
          } else {
            publish = () {
              db.execute(
                'DELETE FROM issues WHERE source_id=? AND path_key=?',
                [source, key(path)],
              );
              if (db.updatedRows > 0) changed = true;
            };
          }
        } else if (!recorded || isAudioPath(path)) {
          publish = await _file(source, path, mode);
        }
      } on SqliteException {
        rethrow;
      } catch (_) {
        if (!catalog.available(source, root)) {
          throw LibraryFailure.unavailable;
        }
        if (path == root && !retry) rethrow;
        incomplete = directory;
        if (!recorded) {
          publish = () => catalog.issue(source, path, ScanIssueKind.inspection);
        }
      }
      if (stopping()) break;
      if (retry && publish != null && !catalog.available(source, root)) {
        throw LibraryFailure.unavailable;
      }
      // A directory can replace a song at the same path. Its presence
      // does not make the former song playable.
      if (full && (!directory || incomplete)) {
        if (incomplete) _preserve(source, path);
        db.execute('INSERT OR IGNORE INTO seen VALUES(?)', [key(path)]);
      }
      void retire() {
        publish?.call();
        db.execute('DELETE FROM $table WHERE source_id=? AND path=?', [
          source,
          path,
        ]);
        if (!background) {
          db.execute('UPDATE sources SET visited=visited+1 WHERE id=?', [
            source,
          ]);
        }
      }

      if (publish == null && background) {
        retire();
      } else {
        catalogTransaction(db, retire);
        if (publish != null && (!directory || incomplete)) changed = true;
      }
      if (_checkedOnResume case final count?) {
        _checkedOnResume = count + 1;
        progress();
      } else if (!background) {
        progress();
      }
      if (!background || pulse.elapsedMilliseconds >= 8) {
        await Future<void>.delayed(Duration.zero);
        pulse.reset();
      }
    }

    if (stopping()) return;
    if (!catalog.available(source, root)) {
      throw LibraryFailure.unavailable;
    }
  }

  Future<void Function()?> _file(
    int source,
    String path,
    _ScanMode mode,
  ) async {
    final retry = mode == _ScanMode.retry;
    final pathKey = key(path);
    final stat = CatalogFile.read(path);
    if (stopping()) return null;
    final issue = db.select(
      'SELECT code,size,modified,file_key,birth_ns,modified_ns FROM issues WHERE source_id=? AND path_key=?',
      [source, pathKey],
    ).firstOrNull;
    final sameIssue = issue != null && stat.matches(issue);
    if (sameIssue && issue['code'] == 'dismissed') return null;
    final legacyDismissal =
        issue != null &&
        issue['code'] == 'dismissed' &&
        issue['file_key'] == null &&
        issue['size'] == stat.size &&
        issue['modified'] == stat.modified;
    const lookup =
        'SELECT path,missing,size,modified,file_key,birth_ns,modified_ns,source_id FROM tracks WHERE path_key=?';
    final track = db.select(lookup, [pathKey]).firstOrNull;
    Row? reused;
    if (!retry && track == null) {
      final match = catalog.matchFile(stat);
      if (match.moved case final old?) {
        return () => catalog.adoptMove(source, path, old);
      }
      reused = match.reused;
    }
    final adopting = track != null && track['source_id'] == null;
    if (!retry &&
        track != null &&
        !adopting &&
        (track['missing'] == 1 || track['path'] != path)) {
      db.execute(
        '''
        UPDATE tracks SET path=?,missing=0,source_id=?,
          title=CASE WHEN title=? THEN ? ELSE title END WHERE path_key=?
      ''',
        [
          path,
          source,
          p.basename(track['path'] as String),
          p.basename(path),
          pathKey,
        ],
      );
      changed = true;
    }
    final automatic = mode == _ScanMode.reconcile || mode == _ScanMode.changes;
    if (automatic && sameIssue) return null;
    if (automatic && !adopting) {
      if (issue == null &&
          track != null &&
          stat.matches(track) &&
          track['file_key'] != null) {
        return null;
      }
    }
    final publish = await inspector.prepare(
      source,
      path,
      snapshot: stat,
      force: adopting || track != null && track['file_key'] == null,
    );
    final previous = reused;
    if (publish == null || (previous == null && !legacyDismissal)) {
      return publish;
    }
    return () {
      if (previous != null) catalog.retireFileKey(previous);
      publish();
      if (legacyDismissal) {
        // The old catalog could not distinguish an equal-size replacement.
        // Preserve the dismissal only if the new probe also rejected it.
        db.execute(
          "UPDATE issues SET code='dismissed' WHERE source_id=? AND path_key=? AND code='unplayable'",
          [source, pathKey],
        );
      }
    };
  }
}
