part of 'sqlite_library_gateway.dart';

const _audioExtensions = {
  '.mp3',
  '.flac',
  '.wav',
  '.aac',
  '.m4a',
  '.opus',
  '.ogg',
};

bool _audioPath(String path) =>
    _audioExtensions.contains(p.extension(path).toLowerCase());

Stream<String?> _watchSource(String root, String dataDirectory) =>
    Directory(root)
        .watch(recursive: true)
        .where((event) {
          // A source may include the app's own catalog and cache.
          if (p.equals(dataDirectory, event.path) ||
              p.isWithin(dataDirectory, event.path)) {
            return false;
          }
          return event is! FileSystemModifyEvent || _audioPath(event.path);
        })
        .map((event) {
          if (event is FileSystemDeleteEvent ||
              event is FileSystemMoveEvent ||
              event.isDirectory ||
              !_audioPath(event.path)) {
            return null;
          }
          return event.path;
        });

/// Manual scans retain their durable work queue. Background checks share the
/// same inspection and publication path but never overwrite a user checkpoint.
class _SourceScan {
  _SourceScan(this.catalog, this.inspector, this.stopping, this.progress);

  final _SourceCatalog catalog;
  final _TrackInspector inspector;
  final bool Function() stopping;
  final void Function() progress;
  Database get db => catalog.db;
  String key(String path) => catalog.key(path);
  bool changed = false;
  bool _complete = true;

  Future<void> run(
    int source,
    String root, {
    required bool background,
    Set<String>? paths,
  }) async {
    final table = background ? 'pending' : 'work';
    if (!catalog.available(source, root)) {
      throw const LibraryFailure('unavailable');
    }
    final originalKey = libraryFileKey(root);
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
    var resumed = false;
    if (background) {
      if (paths == null) {
        db.execute("INSERT INTO pending VALUES(?,?,'directory')", [
          source,
          root,
        ]);
      } else {
        for (final path in paths) {
          if (p.isWithin(root, path) && _audioPath(path)) {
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

    final pulse = Stopwatch()..start();
    while (!stopping()) {
      final queue = db.select(
        'SELECT path,kind FROM $table WHERE source_id=? LIMIT 1',
        [source],
      );
      if (queue.isEmpty) break;
      final path = queue.first['path'] as String;
      final directory = queue.first['kind'] == 'directory';
      void Function()? publish;
      try {
        if (!isLocalReadablePath(path)) {
          if (directory) _complete = false;
          publish = () => inspector.issue(source, path, 'skipped');
        } else if (directory) {
          await for (final entry in Directory(path).list(followLinks: false)) {
            if (stopping()) break;
            if (entry is Directory ||
                (entry is File && _audioPath(entry.path))) {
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
          publish = () {
            db.execute('DELETE FROM issues WHERE source_id=? AND path_key=?', [
              source,
              key(path),
            ]);
            if (db.updatedRows > 0) changed = true;
          };
        } else {
          publish = await _file(source, path, background);
          if (stopping()) break;
        }
      } on SqliteException {
        rethrow;
      } catch (_) {
        if (path == root || !catalog.available(source, root)) rethrow;
        if (directory) _complete = false;
        publish = () => inspector.issue(source, path, 'inspection');
      }
      if (paths == null) {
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
        _transaction(db, retire);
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
      throw const LibraryFailure('unavailable');
    }
    if (resumed) {
      // Files added under a retired directory during a pause were not watched.
      // Reconcile the complete source before publishing scan completion.
      _complete = true;
      await run(source, root, background: true);
      return;
    }
    if (_complete && paths == null) {
      _transaction(db, () {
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

  Future<void Function()?> _file(
    int source,
    String path,
    bool background,
  ) async {
    final pathKey = key(path);
    final stat = await File(path).stat();
    if (stat.type != FileSystemEntityType.file) {
      throw const LibraryFailure('changed');
    }
    if (stopping()) return null;
    const lookup =
        'SELECT path,missing,size,modified,file_key FROM tracks WHERE path_key=?';
    var track = db.select(lookup, [pathKey]).firstOrNull;
    if (track == null &&
        catalog.adoptMove(source, path, libraryFileKey(path))) {
      changed = true;
      track = db.select(lookup, [pathKey]).single;
    }
    if (track != null && (track['missing'] == 1 || track['path'] != path)) {
      db.execute(
        '''
        UPDATE tracks SET path=?,missing=0,
          title=CASE WHEN title=? THEN ? ELSE title END WHERE path_key=?
      ''',
        [path, p.basename(track['path'] as String), p.basename(path), pathKey],
      );
      changed = true;
    }
    final modified = stat.modified.millisecondsSinceEpoch;
    if (background) {
      final issue = db.select(
        'SELECT code,size,modified FROM issues WHERE source_id=? AND path_key=?',
        [source, pathKey],
      ).firstOrNull;
      if (issue != null &&
          issue['size'] == stat.size &&
          issue['modified'] == modified) {
        return null;
      }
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
      force: track != null && track['file_key'] == null && Platform.isWindows,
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
