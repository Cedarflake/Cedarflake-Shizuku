import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../application/library_gateway.dart';
import '../domain/library_snapshot.dart';
import 'dart_audio_metadata_reader.dart';
import 'local_file_access.dart';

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
  Future<LibrarySnapshot> snapshot(int page) async => LibrarySnapshot.fromMap(
    (await _call('snapshot', page)) as Map<Object?, Object?>,
  );
  @override
  Future<void> importFolder(String path) async {
    await _call('import', path);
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

void _libraryWorker((SendPort, String) arguments) {
  final (reply, directory) = arguments;
  Directory(directory).createSync(recursive: true);
  final cache = Directory(p.join(directory, 'artwork'))
    ..createSync(recursive: true);
  final db = sqlite3.open(p.join(directory, 'library.sqlite'));
  if ((db.select('PRAGMA user_version').first['user_version'] as int) > 1) {
    db.close();
    reply.send({'startupError': 'schema'});
    return;
  }
  db.execute(
    'PRAGMA journal_mode=WAL; PRAGMA foreign_keys=ON; PRAGMA busy_timeout=3000;',
  );
  db.execute('''
    CREATE TABLE IF NOT EXISTS sources(id INTEGER PRIMARY KEY, path TEXT NOT NULL, path_key TEXT NOT NULL UNIQUE, state TEXT NOT NULL DEFAULT 'interrupted', visited INTEGER NOT NULL DEFAULT 0);
    CREATE TABLE IF NOT EXISTS tracks(id INTEGER PRIMARY KEY, source_id INTEGER NOT NULL REFERENCES sources(id), path TEXT NOT NULL, path_key TEXT NOT NULL UNIQUE, title TEXT NOT NULL, artist TEXT, album TEXT, genre TEXT, duration_ms INTEGER, artwork TEXT, size INTEGER NOT NULL, modified INTEGER NOT NULL);
    CREATE TABLE IF NOT EXISTS work(source_id INTEGER NOT NULL REFERENCES sources(id), path TEXT NOT NULL, kind TEXT NOT NULL, PRIMARY KEY(source_id,path));
    CREATE TABLE IF NOT EXISTS issues(source_id INTEGER NOT NULL REFERENCES sources(id), path TEXT NOT NULL, code TEXT NOT NULL, PRIMARY KEY(source_id,path));
    CREATE INDEX IF NOT EXISTS tracks_title ON tracks(title COLLATE NOCASE,id);
    PRAGMA user_version=1;
    UPDATE sources SET state='interrupted' WHERE state='scanning';
  ''');
  final commands = ReceivePort();
  final reader = const DartAudioMetadataReader();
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
    'INSERT OR REPLACE INTO issues VALUES(?,?,?)',
    [source, path, code],
  );
  String key(String path) =>
      Platform.isWindows ? p.normalize(path).toLowerCase() : p.normalize(path);
  const extensions = {'.mp3', '.flac', '.wav', '.aac', '.m4a', '.opus', '.ogg'};

  Future<void> scan(int source, String root) async {
    try {
      if (!await Directory(root).exists()) {
        throw const LibraryFailure('unavailable');
      }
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
          } else {
            final stat = await File(path).stat();
            if (stat.type != FileSystemEntityType.file) {
              throw const LibraryFailure('unavailable');
            }
            final previous = db.select(
              'SELECT id,size,modified FROM tracks WHERE path_key=?',
              [key(path)],
            );
            if (previous.isEmpty ||
                previous.first['size'] != stat.size ||
                previous.first['modified'] !=
                    stat.modified.millisecondsSinceEpoch) {
              final audio = reader.read(path);
              final after = await File(path).stat();
              if (after.size != stat.size || after.modified != stat.modified) {
                throw const LibraryFailure('changed');
              }
              final trackId = previous.isEmpty
                  ? db
                        .select(
                          'SELECT COALESCE(MAX(id),0)+1 AS id FROM tracks',
                        )
                        .first['id']
                  : previous.first['id'];
              String? art;
              if (audio.artworkData case final bytes?) {
                art = p.join(
                  cache.path,
                  '$trackId-${stat.modified.millisecondsSinceEpoch}-${stat.size}.cover',
                );
                final temporary = File('$art.tmp');
                await temporary.writeAsBytes(bytes, flush: true);
                await temporary.rename(art);
              }
              publish = () {
                db.execute(
                  '''INSERT INTO tracks(id,source_id,path,path_key,title,artist,album,genre,duration_ms,size,modified,artwork) VALUES(?,?,?,?,?,?,?,?,?,?,?,?)
                ON CONFLICT(path_key) DO UPDATE SET title=excluded.title,artist=excluded.artist,album=excluded.album,genre=excluded.genre,duration_ms=excluded.duration_ms,size=excluded.size,modified=excluded.modified,artwork=excluded.artwork''',
                  [
                    trackId,
                    source,
                    path,
                    key(path),
                    audio.title,
                    audio.artist,
                    audio.album,
                    audio.genre,
                    audio.durationMs,
                    stat.size,
                    stat.modified.millisecondsSinceEpoch,
                    art,
                  ],
                );
                if (audio.warnings.isNotEmpty) issue(source, path, 'metadata');
              };
            }
          }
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
      if (!stopping) await _trimArtwork(db, cache, () => stopping);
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
      active = null;
      changed(force: true);
    }
  }

  commands.listen((message) async {
    final request = message as Map;
    final id = request['id'];
    try {
      Object? value;
      switch (request['action']) {
        case 'snapshot':
          final total =
              db.select('SELECT COUNT(*) AS n FROM tracks').first['n'] as int;
          final page = (request['argument'] as int).clamp(
            0,
            total == 0 ? 0 : (total - 1) ~/ 100,
          );
          value = {
            'sources': db
                .select('SELECT * FROM sources ORDER BY id')
                .map((r) => Map<String, Object?>.from(r))
                .toList(),
            'tracks': db
                .select(
                  'SELECT * FROM tracks ORDER BY title COLLATE NOCASE,id LIMIT 100 OFFSET ?',
                  [page * 100],
                )
                .map((r) => Map<String, Object?>.from(r))
                .toList(),
            'issues': db
                .select('SELECT * FROM issues LIMIT 100')
                .map((r) => Map<String, Object?>.from(r))
                .toList(),
            'total': total,
            'page': page,
          };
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
            db.execute('DELETE FROM issues WHERE source_id=?', [source]);
            db.execute('UPDATE sources SET visited=0 WHERE id=?', [source]);
          }
          db.execute("UPDATE sources SET state='scanning' WHERE id=?", [
            source,
          ]);
          stopping = false;
          active = scan(source, root);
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

Future<void> _trimArtwork(
  Database db,
  Directory cache,
  bool Function() cancelled,
) async {
  const budget = 256 * 1024 * 1024;
  var bytes = 0;
  await for (final entry in cache.list(followLinks: false)) {
    if (cancelled()) return;
    if (entry is! File || !isLocalReadableEntry(entry.path)) continue;
    if (db.select('SELECT 1 FROM tracks WHERE artwork=? LIMIT 1', [
      entry.path,
    ]).isEmpty) {
      await entry.delete();
    } else {
      bytes += await entry.length();
    }
  }
  if (bytes <= budget) return;
  await for (final entry in cache.list(followLinks: false)) {
    if (cancelled()) return;
    if (bytes <= budget) break;
    if (entry is! File || !isLocalReadableEntry(entry.path)) continue;
    final length = await entry.length();
    await entry.delete();
    db.execute('UPDATE tracks SET artwork=NULL WHERE artwork=?', [entry.path]);
    bytes -= length;
  }
}
