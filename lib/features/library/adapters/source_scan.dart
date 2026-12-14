import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../../audio/audio_file.dart';
import '../../../audio/local_file_access.dart';
import '../../../audio/local_file_key.dart';
import '../application/library_gateway.dart';
import '../domain/library_snapshot.dart';
import 'library_schema.dart';
import 'source_catalog.dart';
import 'track_inspector.dart';

Stream<String?> watchSource(String root, String dataDirectory) =>
    Directory(root)
        .watch(recursive: true)
        .where((event) {
          // A source may include the app's own catalog and cache.
          if (p.equals(dataDirectory, event.path) ||
              p.isWithin(dataDirectory, event.path)) {
            return false;
          }
          return event is! FileSystemModifyEvent || isAudioPath(event.path);
        })
        .map((event) {
          if (event is FileSystemDeleteEvent ||
              event is FileSystemMoveEvent ||
              event.isDirectory ||
              !isAudioPath(event.path)) {
            return null;
          }
          return event.path;
        });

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
  bool _complete = true;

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
      // A resumed durable scan may have already retired whole directories.
      resumed = db.select(
        "SELECT 1 FROM work WHERE source_id=? AND path=? AND kind='directory'",
        [source, root],
      ).isEmpty;
    }

    final mode = !background
        ? _ScanMode.manual
        : paths == null
        ? _ScanMode.reconcile
        : _ScanMode.changes;
    await _drain(source, root, mode);
    if (stopping()) return;
    if (resumed) {
      // Files added under a retired directory during a pause were not watched.
      // Reconcile the complete source before publishing scan completion.
      _complete = true;
      await run(source, root, background: true);
      return;
    }
    if (_complete && paths == null) {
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

  Future<void> _drain(int source, String root, _ScanMode mode) async {
    final background = mode != _ScanMode.manual;
    final retry = mode == _ScanMode.retry;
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
          if (directory) _complete = false;
          if (!recorded) {
            publish = () => catalog.issue(source, path, ScanIssueKind.skipped);
          }
        } else if (directory) {
          await for (final entry in Directory(path).list(followLinks: false)) {
            if (stopping()) break;
            if (entry is Directory ||
                (entry is File && isAudioPath(entry.path))) {
              db.execute('INSERT OR IGNORE INTO $table VALUES(?,?,?)', [
                source,
                entry.path,
                entry is Directory ? 'directory' : 'file',
              ]);
            } else if (entry is Link) {
              _complete = false;
            }
            if (!background) progress();
          }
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
        if (directory) _complete = false;
        if (!recorded) {
          publish = () => catalog.issue(source, path, ScanIssueKind.inspection);
        }
      }
      if (stopping()) break;
      if (retry && publish != null && !catalog.available(source, root)) {
        throw LibraryFailure.unavailable;
      }
      if (!background || mode == _ScanMode.reconcile) {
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
        if (publish != null && (!directory || !_complete)) changed = true;
      }
      if (!background) progress();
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
    final stat = await File(path).stat();
    if (stat.type != FileSystemEntityType.file) {
      throw LibraryFailure.changed;
    }
    if (stopping()) return null;
    final modified = stat.modified.millisecondsSinceEpoch;
    final issue = db.select(
      'SELECT code,size,modified FROM issues WHERE source_id=? AND path_key=?',
      [source, pathKey],
    ).firstOrNull;
    final sameIssue =
        issue != null &&
        issue['size'] == stat.size &&
        issue['modified'] == modified;
    if (sameIssue && issue['code'] == 'dismissed') return null;
    const lookup =
        'SELECT path,missing,size,modified,file_key,source_id FROM tracks WHERE path_key=?';
    var track = db.select(lookup, [pathKey]).firstOrNull;
    if (!retry && track == null) {
      final old = catalog.movedSong(localFileKey(path));
      if (old != null) {
        catalogTransaction(db, () => catalog.adoptMove(source, path, old));
        changed = true;
        track = db.select(lookup, [pathKey]).single;
      }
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
          track['size'] == stat.size &&
          track['modified'] == modified &&
          track['file_key'] != null) {
        return null;
      }
    }
    final publish = await inspector.prepare(
      source,
      path,
      force:
          adopting ||
          track != null && track['file_key'] == null && Platform.isWindows,
    );
    if (publish == null) return null;
    return () {
      publish();
      db.execute(
        'UPDATE issues SET size=?,modified=? WHERE source_id=? AND path_key=?',
        [stat.size, modified, source, pathKey],
      );
    };
  }
}
