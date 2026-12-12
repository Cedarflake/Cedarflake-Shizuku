import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:mpv_audio_kit/library_probe.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../../audio/ima_wave.dart';
import '../domain/inspected_audio.dart';
import '../application/library_gateway.dart';
import '../domain/library_snapshot.dart';
import 'dart_audio_metadata_reader.dart';
import 'library_artwork_cache.dart';
import 'library_artwork_preview.dart';
import 'legacy_id3.dart';
import 'local_file_access.dart';

part 'track_inspector.dart';

class SqliteLibraryGateway implements LibraryGateway {
  SqliteLibraryGateway._(this._lease);
  final RandomAccessFile _lease;
  final _responses = ReceivePort();
  final _errors = ReceivePort();
  final _exits = ReceivePort();
  final _changes = StreamController<void>.broadcast();
  final _pending = <int, Completer<Object?>>{};
  final _ready = Completer<void>();
  final _exited = Completer<void>();
  late SendPort _commands;
  var _nextId = 0;
  int _trackRevision = -1;
  List<TrackSummary> _tracks = const [];
  bool _closing = false;
  bool _dead = false;
  bool _closed = false;
  Future<void>? _closeFuture;

  static Future<SqliteLibraryGateway> open(String dataDirectory) async {
    await Directory(dataDirectory).create(recursive: true);
    final lease = await File(p.join(dataDirectory, 'library.lock'))
        .open(mode: FileMode.append);
    try {
      await lease.lock(FileLock.exclusive);
    } on FileSystemException catch (error) {
      await lease.close();
      if (Platform.isWindows &&
          (error.osError?.errorCode == 32 || error.osError?.errorCode == 33)) {
        throw const LibraryFailure('inUse');
      }
      rethrow;
    }
    final gateway = SqliteLibraryGateway._(lease);
    gateway._responses.listen(gateway._receive);
    gateway._errors.listen((_) => gateway._fail());
    gateway._exits.listen((_) {
      gateway._fail();
      if (!gateway._exited.isCompleted) gateway._exited.complete();
    });
    var spawned = false;
    try {
      await Isolate.spawn(
        _libraryWorker,
        (gateway._responses.sendPort, dataDirectory),
        onError: gateway._errors.sendPort,
        onExit: gateway._exits.sendPort,
      );
      spawned = true;
      await gateway._ready.future;
    } catch (_) {
      if (!spawned) {
        gateway._dead = true;
        gateway._exited.complete();
      }
      await gateway.close();
      rethrow;
    }
    return gateway;
  }

  void _receive(Object? message) {
    if (message is SendPort) {
      _commands = message;
      _ready.complete();
      return;
    }
    final map = message as Map;
    if (map['startupError'] case final String code) {
      _fail(code);
      return;
    }
    if (map['event'] == true) {
      if (!_closing) _changes.add(null);
      return;
    }
    final completer = _pending.remove(map['id']);
    if (completer == null) return;
    if (map['error'] case final String code) {
      completer.completeError(LibraryFailure(code));
    } else {
      completer.complete(map['value']);
    }
  }

  void _fail([String code = 'storage']) {
    _dead = true;
    if (!_ready.isCompleted) {
      _ready.completeError(LibraryFailure(code));
    }
    for (final pending in _pending.values) {
      if (_closing) {
        pending.complete();
      } else {
        pending.completeError(const LibraryFailure('storage'));
      }
    }
    _pending.clear();
    if (!_closing) _changes.add(null);
  }

  Future<Object?> _call(String action, [Object? argument]) {
    if (_dead) return Future.error(const LibraryFailure('storage'));
    final id = _nextId++;
    final completer = Completer<Object?>();
    _pending[id] = completer;
    _commands.send({'id': id, 'action': action, 'argument': argument});
    return completer.future;
  }

  @override
  Stream<void> get changes => _changes.stream;
  @override
  Future<LibrarySnapshot> snapshot() async {
    final result = await _call('snapshot', _trackRevision) as _CatalogUpdate;
    if (result.tracks case final tracks?) {
      _tracks = tracks;
      _trackRevision = result.revision;
    }
    return LibrarySnapshot(
      sources: result.sources,
      tracks: _tracks,
      pendingReviews: result.pendingReviews,
    );
  }

  @override
  Future<List<ScanIssue>> scanIssues(int sourceId) async => List.unmodifiable(
    ((await _call('scanIssues', sourceId)) as List).map(
      (row) => ScanIssue.fromMap(Map<Object?, Object?>.from(row as Map)),
    ),
  );
  @override
  Future<int?> reviewIssues() async => await _call('review') as int?;
  @override
  Future<void> retryTrack(int id) async {
    await _call('retryTrack', id);
  }

  @override
  Future<void> importFolder(String path) async {
    await _call('import', path);
  }

  @override
  Future<void> removeSource(int sourceId) async {
    await _call('removeSource', sourceId);
  }

  @override
  Future<void> stop() async {
    await _call('stop');
  }

  @override
  Future<void> close() =>
      _closed ? Future<void>.value() : _closeFuture ??= _close();

  Future<void> _close() async {
    _closing = true;
    try {
      if (!_dead) await _call('close');
    } finally {
      await _exited.future;
      _responses.close();
      _errors.close();
      _exits.close();
      try {
        await _changes.close();
      } finally {
        await _lease.close();
        _closed = true;
      }
    }
  }
}

typedef _CatalogUpdate = ({
  int revision,
  int pendingReviews,
  List<SourceSummary> sources,
  List<TrackSummary>? tracks,
});

List<TrackSummary> _readTracks(Database db) {
  final statement = db.prepare(
    'SELECT id,source_id,path,title,artist,album,genre,duration_ms,duration_measured,artwork, '
    "EXISTS(SELECT 1 FROM issues i WHERE i.source_id=tracks.source_id AND i.path_key=tracks.path_key AND i.code='unplayable') AS unplayable "
    'FROM tracks ORDER BY title COLLATE NOCASE,id',
  );
  try {
    final rows = statement.selectCursor();
    return List<TrackSummary>.unmodifiable([
      for (; rows.moveNext();) TrackSummary.fromMap(rows.current),
    ]);
  } finally {
    statement.close();
  }
}

void _libraryWorker((SendPort, String) arguments) {
  final (reply, directory) = arguments;
  String key(String path) =>
      Platform.isWindows ? p.normalize(path).toLowerCase() : p.normalize(path);
  Directory(directory).createSync(recursive: true);
  final cache = Directory(p.join(directory, 'artwork'))
    ..createSync(recursive: true);
  final db = sqlite3.open(p.join(directory, 'library.sqlite'));
  final schemaVersion =
      db.select('PRAGMA user_version').first['user_version'] as int;
  if (schemaVersion > 4) {
    db.close();
    reply.send({'startupError': 'schema'});
    return;
  }
  try {
    db.execute(
      'PRAGMA journal_mode=WAL; PRAGMA foreign_keys=ON; PRAGMA busy_timeout=3000;',
    );
    db.execute('BEGIN IMMEDIATE');
    try {
      db.execute('''
    CREATE TABLE IF NOT EXISTS sources(id INTEGER PRIMARY KEY, path TEXT NOT NULL, path_key TEXT NOT NULL UNIQUE, state TEXT NOT NULL DEFAULT 'interrupted', visited INTEGER NOT NULL DEFAULT 0);
    CREATE TABLE IF NOT EXISTS tracks(id INTEGER PRIMARY KEY, source_id INTEGER NOT NULL REFERENCES sources(id), path TEXT NOT NULL, path_key TEXT NOT NULL UNIQUE, title TEXT NOT NULL, artist TEXT, album TEXT, genre TEXT, duration_ms INTEGER, artwork TEXT, size INTEGER NOT NULL, modified INTEGER NOT NULL);
    CREATE TABLE IF NOT EXISTS work(source_id INTEGER NOT NULL REFERENCES sources(id), path TEXT NOT NULL, kind TEXT NOT NULL, PRIMARY KEY(source_id,path));
    CREATE INDEX IF NOT EXISTS tracks_title ON tracks(title COLLATE NOCASE,id);
    CREATE INDEX IF NOT EXISTS tracks_artwork ON tracks(artwork);
  ''');
      _migrateIssues(db, schemaVersion, key);
      if (schemaVersion < 3) {
        db.execute(
          'ALTER TABLE tracks ADD COLUMN artwork_revision INTEGER NOT NULL DEFAULT 0',
        );
      }
      if (schemaVersion < 4) {
        db.execute('''
          CREATE TABLE issue_review(
            source_id INTEGER NOT NULL, path_key TEXT NOT NULL,
            PRIMARY KEY(source_id,path_key),
            FOREIGN KEY(source_id,path_key) REFERENCES issues(source_id,path_key) ON DELETE CASCADE
          );
          INSERT INTO issue_review
            SELECT source_id,path_key FROM issues WHERE code='inspection'
            ORDER BY CASE WHEN substr(path_key,-4) IN ('.mp3','.wav') THEN 0 ELSE 1 END, rowid;
          ALTER TABLE tracks ADD COLUMN duration_measured INTEGER;
        ''');
      }
      db.execute('''
        PRAGMA user_version=4;
        UPDATE sources SET state='interrupted' WHERE state='scanning';
        COMMIT;
      ''');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  } catch (_) {
    db.close();
    reply.send({'startupError': 'storage'});
    return;
  }
  final commands = ReceivePort();

  final artworkCache = LibraryArtworkCache(db, cache);
  // Progress events update the sources only. Publish a new sorted list when
  // the scan settles, including any rows committed before a stop or failure.
  var trackRevision = 0;
  Future<void>? active;
  var stopping = false;
  var retiring = false;
  final progressClock = Stopwatch()..start();
  void changed({bool force = false}) {
    if (force || progressClock.elapsedMilliseconds >= 200) {
      reply.send({'event': true});
      progressClock.reset();
    }
  }

  void issue(int source, String path, String code) => db.execute(
    '''INSERT INTO issues(source_id,path,path_key,code) VALUES(?,?,?,?)
       ON CONFLICT(source_id,path_key) DO UPDATE SET path=excluded.path,code=excluded.code''',
    [source, path, key(path), code],
  );
  const extensions = {'.mp3', '.flac', '.wav', '.aac', '.m4a', '.opus', '.ogg'};

  final inspector = _TrackInspector(
    db,
    artworkCache,
    key,
    issue,
    () => stopping,
  );

  Future<void> scan(int source, String root) async {
    try {
      if (!await Directory(root).exists()) {
        throw const LibraryFailure('unavailable');
      }
      await artworkCache.initialize(() => stopping);
      while (!stopping) {
        final queue = db.select(
          'SELECT path,kind FROM work WHERE source_id=? LIMIT 1',
          [source],
        );
        if (queue.isEmpty) break;
        final path = queue.first['path'] as String;
        final kind = queue.first['kind'];
        void Function()? publish;
        try {
          if (!isLocalReadableEntry(path)) {
            issue(source, path, 'skipped');
          } else if (kind == 'directory') {
            await for (final entry in Directory(
              path,
            ).list(followLinks: false)) {
              if (stopping) break;
              if (entry is Directory ||
                  (entry is File &&
                      extensions.contains(
                        p.extension(entry.path).toLowerCase(),
                      ))) {
                db.execute('INSERT OR IGNORE INTO work VALUES(?,?,?)', [
                  source,
                  entry.path,
                  entry is Directory ? 'directory' : 'file',
                ]);
              }
              changed();
            }
            if (stopping) break;
            publish = () => db.execute(
              'DELETE FROM issues WHERE source_id=? AND path_key=?',
              [source, key(path)],
            );
          } else {
            publish = await inspector.prepare(source, path);
            if (stopping) break;
          }
        } on SqliteException {
          rethrow;
        } catch (_) {
          if ((path == root && kind == 'directory') ||
              !await Directory(root).exists()) {
            rethrow;
          }
          issue(source, path, 'inspection');
        }
        db.execute('BEGIN');
        try {
          publish?.call();
          db.execute('DELETE FROM work WHERE source_id=? AND path=?', [
            source,
            path,
          ]);
          db.execute('UPDATE sources SET visited=visited+1 WHERE id=?', [
            source,
          ]);
          db.execute('COMMIT');
        } catch (_) {
          db.execute('ROLLBACK');
          rethrow;
        }
        changed();
        await Future<void>.delayed(Duration.zero);
      }
      if (!await Directory(root).exists()) {
        throw const LibraryFailure('unavailable');
      }
      db.execute('UPDATE sources SET state=? WHERE id=?', [
        stopping ? 'stopped' : 'complete',
        source,
      ]);
    } catch (_) {
      final available = await Directory(root).exists();
      db.execute('UPDATE sources SET state=? WHERE id=?', [
        available ? 'failed' : 'unavailable',
        source,
      ]);
    } finally {
      inspector.close();
      active = null;
      trackRevision++;
      changed(force: true);
    }
  }

  Future<void> review(int? trackId, void Function(int count) report) async {
    try {
      await Future<void>.delayed(Duration.zero);
      await artworkCache.initialize(() => stopping);
      var cursor = 0, added = 0, published = 0;
      final progress = Stopwatch()..start();
      while (!stopping) {
        final rows = trackId == null
            ? db.select(
                '''
          SELECT r.rowid AS cursor, r.source_id,i.path,s.path AS root,
            EXISTS(SELECT 1 FROM tracks t WHERE t.path_key=r.path_key) AS present
          FROM issue_review r JOIN issues i USING(source_id,path_key)
          JOIN sources s ON s.id=r.source_id
          WHERE r.rowid>? ORDER BY r.rowid LIMIT 16
        ''',
                [cursor],
              )
            : db.select(
                '''
          SELECT 0 AS cursor,t.source_id,t.path,s.path AS root,1 AS present
          FROM tracks t JOIN sources s ON s.id=t.source_id WHERE t.id=?
        ''',
                [trackId],
              );
        if (rows.isEmpty) break;
        for (final row in rows) {
          if (stopping) break;
          cursor = row['cursor'] as int;
          final source = row['source_id'] as int;
          final path = row['path'] as String;
          final root = row['root'] as String;
          await Future<void>.delayed(Duration.zero);
          if (stopping) break;
          void Function()? publish;
          try {
            if (extensions.contains(p.extension(path).toLowerCase()) &&
                p.isWithin(root, path) &&
                isLocalReadablePath(path) &&
                await File(path).exists()) {
              publish = await inspector.prepare(source, path, force: true);
            }
          } on SqliteException {
            rethrow;
          } on FileSystemException {
            // Keep the issue available for a manual rescan.
          } on LibraryFailure {
            // An inconclusive probe must not mark a track as unplayable.
          }
          if (stopping) break;
          db.execute('BEGIN');
          try {
            publish?.call();
            if (trackId == null) {
              db.execute('DELETE FROM issue_review WHERE rowid=?', [cursor]);
              if (row['present'] == 0 &&
                  db.select('SELECT 1 FROM tracks WHERE path_key=?', [
                    key(path),
                  ]).isNotEmpty) {
                added++;
              }
            }
            db.execute('COMMIT');
          } catch (_) {
            db.execute('ROLLBACK');
            rethrow;
          }
          if (trackId == null && progress.elapsedMilliseconds >= 1000) {
            // Let newly recovered songs play while slower files are still
            // being checked. Count-only updates reuse the sorted track list.
            if (published != added) {
              trackRevision++;
              published = added;
            }
            changed(force: true);
            progress.reset();
          }
        }
        if (trackId != null) break;
      }
      if (!stopping) report(added);
    } finally {
      inspector.close();
      active = null;
      trackRevision++;
    }
  }

  commands.listen((message) async {
    final request = message as Map;
    final id = request['id'];
    try {
      Object? value;
      switch (request['action']) {
        case 'snapshot':
          final sources = db.select('''
            SELECT sources.*, EXISTS(
              SELECT 1 FROM issues WHERE source_id = sources.id
            ) AS has_issues
            FROM sources ORDER BY id
          ''');
          value = (
            revision: trackRevision,
            pendingReviews:
                db.select('SELECT count(*) AS n FROM issue_review').single['n']
                    as int,
            sources: List<SourceSummary>.unmodifiable(
              sources.map(SourceSummary.fromMap),
            ),
            tracks: request['argument'] == trackRevision
                ? null
                : _readTracks(db),
          );
        case 'scanIssues':
          value = db
              .select(
                'SELECT source_id,path,code FROM issues '
                'WHERE source_id=? ORDER BY path_key LIMIT ?',
                [request['argument'] as int, ScanIssue.displayLimit],
              )
              .map((row) => Map<String, Object?>.from(row))
              .toList();
        case 'review':
        case 'retryTrack':
          if (active != null || retiring) throw const LibraryFailure('busy');
          final id = request['argument'] as int?;
          if (id == null &&
              db.select('SELECT 1 FROM issue_review LIMIT 1').isEmpty) {
            break;
          }
          stopping = false;
          active = review(id, (added) => value = added);
          await active;
        case 'import':
          if (active != null || retiring) throw const LibraryFailure('busy');
          final root = p.normalize(p.absolute(request['argument'] as String));
          final rootKey = key(root);
          final sources = db.select('SELECT * FROM sources');
          for (final source in sources) {
            final existing = source['path_key'] as String;
            if (existing != rootKey &&
                (p.isWithin(existing, rootKey) ||
                    p.isWithin(rootKey, existing))) {
              throw const LibraryFailure('overlap');
            }
          }
          if (sources.length >= 128 &&
              !sources.any((s) => s['path_key'] == rootKey)) {
            throw const LibraryFailure('sourceLimit');
          }
          db.execute(
            'INSERT OR IGNORE INTO sources(path,path_key) VALUES(?,?)',
            [root, rootKey],
          );
          final source =
              db.select('SELECT id FROM sources WHERE path_key=?', [
                    rootKey,
                  ]).first['id']
                  as int;
          if (db.select('SELECT 1 FROM work WHERE source_id=? LIMIT 1', [
            source,
          ]).isEmpty) {
            db.execute('INSERT INTO work VALUES(?,?,?)', [
              source,
              root,
              'directory',
            ]);
            db.execute('UPDATE sources SET visited=0 WHERE id=?', [source]);
          }
          db.execute("UPDATE sources SET state='scanning' WHERE id=?", [
            source,
          ]);
          stopping = false;
          active = scan(source, root);
          changed(force: true);
        case 'removeSource':
          if (active != null || retiring) throw const LibraryFailure('busy');
          final sourceId = request['argument'] as int;
          db.execute('BEGIN IMMEDIATE');
          try {
            db.execute('DELETE FROM work WHERE source_id=?', [sourceId]);
            db.execute('DELETE FROM issues WHERE source_id=?', [sourceId]);
            db.execute('DELETE FROM tracks WHERE source_id=?', [sourceId]);
            db.execute('DELETE FROM sources WHERE id=?', [sourceId]);
            db.execute('COMMIT');
          } catch (_) {
            db.execute('ROLLBACK');
            rethrow;
          }
          trackRevision++;
          changed(force: true);
        case 'stop':
          stopping = true;
          await active;
        case 'close':
          retiring = true;
          stopping = true;
          try {
            await active;
          } finally {
            try {
              db.close();
            } finally {
              commands.close();
            }
          }
        default:
          throw const LibraryFailure('operation');
      }
      reply.send({'id': id, 'value': value});
    } catch (error) {
      reply.send({
        'id': id,
        'error': error is LibraryFailure ? error.code : 'storage',
      });
    }
  });
  reply.send(commands.sendPort);
}

void _migrateIssues(
  Database db,
  int schemaVersion,
  String Function(String) key,
) {
  if (schemaVersion >= 2) return;
  db.execute('''
    CREATE TABLE issues_v2(
      source_id INTEGER NOT NULL REFERENCES sources(id),
      path TEXT NOT NULL,
      path_key TEXT NOT NULL,
      code TEXT NOT NULL,
      PRIMARY KEY(source_id,path_key)
    );
  ''');
  if (schemaVersion == 1) {
    int? cursor;
    while (true) {
      final rows = db.select(
        cursor == null
            ? 'SELECT rowid AS legacy_id,source_id,path,code FROM issues ORDER BY rowid LIMIT 100'
            : 'SELECT rowid AS legacy_id,source_id,path,code FROM issues WHERE rowid>? ORDER BY rowid LIMIT 100',
        cursor == null ? [] : [cursor],
      );
      if (rows.isEmpty) break;
      for (final row in rows) {
        final path = row['path'] as String;
        // Legacy issues have no timestamp; retain the greatest rowid per identity.
        db.execute(
          '''INSERT INTO issues_v2(source_id,path,path_key,code) VALUES(?,?,?,?)
             ON CONFLICT(source_id,path_key) DO UPDATE SET path=excluded.path,code=excluded.code''',
          [row['source_id'], path, key(path), row['code']],
        );
      }
      cursor = rows.last['legacy_id'] as int;
    }
    db.execute('DROP TABLE issues');
  }
  db.execute('ALTER TABLE issues_v2 RENAME TO issues');
}
