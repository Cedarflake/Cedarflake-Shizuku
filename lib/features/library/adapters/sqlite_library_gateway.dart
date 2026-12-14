import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:mpv_audio_kit/library_probe.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../../audio/ima_wave.dart';
import '../application/library_gateway.dart';
import '../application/library_synchronization.dart';
import '../domain/inspected_audio.dart';
import '../domain/library_snapshot.dart';
import 'dart_audio_metadata_reader.dart';
import 'library_artwork_cache.dart';
import 'library_artwork_preview.dart';
import 'legacy_id3.dart';
import 'library_file_key.dart';
import 'library_schema.dart';
import 'local_file_access.dart';

part 'source_catalog.dart';
part 'source_scan.dart';
part 'track_inspector.dart';

class SqliteLibraryGateway implements SynchronizedLibraryGateway {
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
  Future<ScanIssuePage> scanIssues(int sourceId, {int page = 0}) async =>
      await _call('scanIssues', (sourceId, page)) as ScanIssuePage;

  @override
  Future<int> retryScanIssues(SourceSummary source, {String? path}) async {
    if (_closing) throw const LibraryFailure('stopped');
    final remaining = await _call('retryScanIssues', (
      source.id,
      source.path,
      path,
    ));
    if (remaining == null) throw const LibraryFailure('stopped');
    return remaining as int;
  }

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
  Future<void> startSynchronization() async {
    await _call('watch');
  }

  @override
  Future<void> relocateSource(int sourceId, String path) async {
    await _call('relocate', (sourceId, path));
  }

  @override
  Future<void> cleanMissing(int sourceId, {int? expectedCount}) async {
    await _call('cleanMissing', (sourceId, expectedCount));
  }

  @override
  Future<int> cleanUnplayable(
    SourceSummary source, {
    required int expectedCount,
  }) async =>
      await _call('cleanUnplayable', (source.id, source.path, expectedCount))
          as int;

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

ScanIssuePage _readIssuePage(Database db, int source, int page) {
  const filter = "FROM issues WHERE source_id=? AND code<>'dismissed'";
  final total =
      db.select('SELECT count(*) AS n $filter', [source]).single['n'] as int;
  if (total == 0) return const ScanIssuePage.empty();

  // A retry can remove the last item on the page being viewed.
  final number = page.clamp(0, (total - 1) ~/ ScanIssuePage.size);
  final rows = db.select(
    'SELECT source_id,path,code $filter ORDER BY path_key LIMIT ? OFFSET ?',
    [source, ScanIssuePage.size, number * ScanIssuePage.size],
  );
  return ScanIssuePage(
    number: number,
    total: total,
    items: List.unmodifiable(rows.map(ScanIssue.fromMap)),
  );
}

List<TrackSummary> _readTracks(Database db) {
  final statement = db.prepare(
    'SELECT id,source_id,path,title,artist,album,genre,duration_ms,duration_measured,artwork, '
    'album_artist,disc_number,track_number,origin_path, '
    "(missing=1 OR source_id IN (SELECT id FROM sources WHERE state='unavailable')) AS missing, "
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
  final schemaVersion = db.userVersion;
  if (schemaVersion != 0 && schemaVersion != librarySchemaVersion) {
    db.close();
    reply.send({'startupError': 'schema'});
    return;
  }
  try {
    db.execute(
      'PRAGMA journal_mode=WAL; PRAGMA foreign_keys=ON; PRAGMA busy_timeout=3000;',
    );
    _transaction(db, () {
      if (schemaVersion == 0) db.execute(librarySchema);
      db.execute(
        "UPDATE sources SET state='interrupted' WHERE state='scanning'",
      );
    });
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
  var stopGeneration = 0;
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
       ON CONFLICT(source_id,path_key) DO UPDATE SET path=excluded.path,code=excluded.code,size=NULL,modified=NULL''',
    [source, path, key(path), code],
  );
  final catalog = _SourceCatalog(db, key);
  LibrarySynchronization? synchronization;
  int? backgroundSource;

  final inspector = _TrackInspector(
    db,
    artworkCache,
    key,
    issue,
    () => stopping,
  );

  List<SourceSummary> sources() => List.unmodifiable(
    db
        .select('''
      SELECT sources.*, EXISTS(
        SELECT 1 FROM issues WHERE source_id = sources.id AND code <> 'dismissed'
      ) AS has_issues,
      (SELECT count(*) FROM issues i WHERE i.source_id=sources.id AND $_unplayableCandidate)
          AS unplayable_count
      FROM sources ORDER BY id
    ''')
        .map(SourceSummary.fromMap),
  );

  void updateWatches({bool startup = false}) {
    if (!retiring) synchronization?.update(sources(), startup: startup);
  }

  Future<void> scan(
    int source,
    String root, {
    bool background = false,
    Set<String>? paths,
  }) async {
    final pass = _SourceScan(catalog, inspector, () => stopping, changed);
    var state = 'complete';
    try {
      await Future<void>.delayed(Duration.zero);
      if (!background) await artworkCache.initialize(() => stopping);
      if (!stopping) {
        await pass.run(source, root, background: background, paths: paths);
      }
    } catch (_) {
      state = catalog.available(source, root) ? 'failed' : 'unavailable';
    } finally {
      inspector.close();
      active = null;
      backgroundSource = null;
      if (stopping && !background) state = retiring ? 'interrupted' : 'stopped';
      var publish = pass.changed || !background;
      if (!stopping || !background) {
        db.execute('UPDATE sources SET state=? WHERE id=? AND state<>?', [
          state,
          source,
          state,
        ]);
        publish = publish || db.updatedRows > 0;
      }
      if (publish) {
        trackRevision++;
        changed(force: true);
      }
      updateWatches();
    }
  }

  bool synchronize(int id, Set<String>? paths) {
    if (active != null || retiring) return false;
    final source = db.select('SELECT path,state FROM sources WHERE id=?', [
      id,
    ]).firstOrNull;
    if (source == null || source['state'] == 'stopped') return true;
    stopping = false;
    backgroundSource = id;
    active = scan(
      id,
      source['path'] as String,
      background: true,
      paths: source['state'] == 'complete' ? paths : null,
    );
    return true;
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
            if (_audioPath(path) &&
                p.isWithin(root, path) &&
                catalog.available(source, root) &&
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
      final action = request['action'];
      final generation = stopGeneration;
      if (backgroundSource != null &&
          const {
            'review',
            'retryTrack',
            'retryScanIssues',
            'import',
            'relocate',
            'cleanMissing',
            'cleanUnplayable',
            'removeSource',
          }.contains(action)) {
        // A foreground mutation takes precedence. Recheck the interrupted root
        // after it settles, including any events already taken from the queue.
        synchronization?.invalidate(backgroundSource!);
        stopping = true;
        await active;
      }
      switch (action) {
        case 'watch':
          if (synchronization == null && !retiring) {
            synchronization = LibrarySynchronization(
              watch: (root) => _watchSource(root, directory),
              available: (s) => catalog.available(s.id, s.path),
              tryStart: synchronize,
            );
            updateWatches(startup: true);
          }
        case 'snapshot':
          value = (
            revision: trackRevision,
            pendingReviews:
                db.select('SELECT count(*) AS n FROM issue_review').single['n']
                    as int,
            sources: sources(),
            tracks: request['argument'] == trackRevision
                ? null
                : _readTracks(db),
          );
        case 'scanIssues':
          final (source, page) = request['argument'] as (int, int);
          value = _readIssuePage(db, source, page);
        case 'retryScanIssues':
          if (retiring || generation != stopGeneration) {
            throw const LibraryFailure('stopped');
          }
          if (active != null) throw const LibraryFailure('busy');
          final (source, root, path) =
              request['argument'] as (int, String, String?);
          final pass = _SourceScan(catalog, inspector, () => stopping, changed);
          // Stop and close join cleanup without inheriting the request's error.
          final done = Completer<void>();
          stopping = false;
          active = done.future;
          try {
            await Future<void>.delayed(Duration.zero);
            if (!stopping) await artworkCache.initialize(() => stopping);
            if (stopping) throw const LibraryFailure('stopped');
            value = await pass.retryIssues(source, root, path);
          } finally {
            try {
              inspector.close();
              if (pass.changed) {
                trackRevision++;
                changed(force: true);
              }
            } finally {
              active = null;
              done.complete();
            }
          }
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
        case 'relocate':
          if (active != null || retiring) throw const LibraryFailure('busy');
          final String root;
          final int source;
          if (action == 'relocate') {
            final (id, path) = request['argument'] as (int, String);
            root = p.normalize(p.absolute(path));
            source = id;
            catalog.relocate(id, root);
            trackRevision++;
          } else {
            root = catalog.validateRoot(request['argument'] as String);
            final rootKey = key(root);
            db.execute(
              'INSERT OR IGNORE INTO sources(path,path_key) VALUES(?,?)',
              [root, rootKey],
            );
            source =
                db.select('SELECT id FROM sources WHERE path_key=?', [
                      rootKey,
                    ]).single['id']
                    as int;
          }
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
          updateWatches();
          active = scan(source, root);
          changed(force: true);
        case 'cleanUnplayable':
        case 'cleanMissing':
          if (active != null || retiring) throw const LibraryFailure('busy');
          final (sourceId, root, expectedCount) = switch (request['argument']) {
            (int id, int? count) => (id, null, count),
            (int id, String root, int count) => (id, root, count),
            _ => throw const LibraryFailure('operation'),
          };
          final done = Completer<void>();
          active = done.future;
          stopping = false;
          try {
            if (root == null) {
              catalog.cleanMissing(sourceId, expectedCount: expectedCount);
            } else {
              value = await catalog.cleanUnplayable(
                sourceId,
                root,
                expectedCount!,
                () => stopping,
              );
            }
          } on LibraryFailure catch (failure) {
            if (failure.code == 'unavailable') {
              db.execute("UPDATE sources SET state='unavailable' WHERE id=?", [
                sourceId,
              ]);
              trackRevision++;
              updateWatches();
              changed(force: true);
            }
            rethrow;
          } finally {
            active = null;
            done.complete();
          }
          trackRevision++;
          synchronization?.invalidate(sourceId);
          changed(force: true);
        case 'removeSource':
          if (active != null || retiring) throw const LibraryFailure('busy');
          final sourceId = request['argument'] as int;
          _transaction(db, () {
            db.execute('DELETE FROM work WHERE source_id=?', [sourceId]);
            db.execute('DELETE FROM issues WHERE source_id=?', [sourceId]);
            db.execute('DELETE FROM tracks WHERE source_id=?', [sourceId]);
            db.execute('DELETE FROM sources WHERE id=?', [sourceId]);
          });
          trackRevision++;
          updateWatches();
          changed(force: true);
        case 'stop':
          stopGeneration++;
          stopping = true;
          await active;
        case 'close':
          retiring = true;
          stopping = true;
          try {
            await Future.wait([
              if (active != null) active!,
              if (synchronization != null) synchronization!.close(),
            ]);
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
