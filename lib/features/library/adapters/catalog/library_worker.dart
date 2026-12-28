import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../../tags/domain/tag_update.dart';
import '../../application/library_failure.dart';
import '../../application/synchronization/library_synchronization.dart';
import '../../domain/library_snapshot.dart';
import '../../domain/personal_library.dart';
import 'catalog_cleanup.dart';
import 'catalog_command.dart';
import 'catalog_job.dart';
import 'catalog_reader.dart';
import 'catalog_tags.dart';
import '../scanning/library_artwork_cache.dart';
import 'library_schema.dart';
import 'personal_catalog.dart';
import 'playback_catalog.dart';
import 'playlist_import.dart';
import 'relocated_songs.dart';
import 'source_catalog.dart';
import '../scanning/source_watches.dart';

void runLibraryWorker((SendPort, String, Map<String, String>) arguments) {
  final (reply, directory, rebindings) = arguments;
  Database? db;
  try {
    final artwork = Directory(p.join(directory, 'artwork'))
      ..createSync(recursive: true);
    db = openLibraryDatabase(p.join(directory, 'library.sqlite'));
    restorePlaybackRebindings(db, rebindings);
    final worker = _LibraryWorker(reply, directory, db, artwork);
    worker.listen();
  } catch (error) {
    db?.close();
    reply.send(LibraryFailure.from(error));
  }
}

/// Reads can interleave with inspection. Only one operation can mutate the
/// catalog, and closing joins its cleanup before releasing SQLite.
class _LibraryWorker {
  _LibraryWorker(this.reply, this.directory, Database db, Directory artwork)
    : catalog = SourceCatalog(db),
      reader = CatalogReader(db),
      cache = LibraryArtworkCache(db, artwork);

  final SendPort reply;
  final String directory;
  final SourceCatalog catalog;
  final CatalogReader reader;
  final LibraryArtworkCache cache;
  final _commands = ReceivePort();
  final _clock = Stopwatch()..start();
  LibrarySynchronization? _sync;
  late final _watches = SourceWatches(directory);
  Timer? _detachedTimer;
  int _detachedCursor = 0;
  CatalogJob? _active;
  bool _closing = false;
  CatalogMutation<Object?>? _foreground;
  // A checkpoint can arrive between two files in a batch, before the UI
  // has refreshed its queue. Only this worker's verified edits may rebind it.
  final _tagReplacements = <int, EditedFile>{};
  int _stopGeneration = 0;

  void listen() {
    _commands.cast<CatalogRequest>().listen((request) async {
      final Object? result;
      try {
        result = await _handle(request.command);
      } catch (error) {
        reply.send((id: request.id, result: LibraryFailure.from(error)));
        return;
      }
      reply.send((id: request.id, result: result));
    });
    reply.send(_commands.sendPort);
  }

  void _publish({required bool tracksChanged}) {
    if (tracksChanged) {
      PersonalCatalog(catalog.db).extendSavedAlbums();
      reader.invalidateTracks();
    }
    if (!_closing) reply.send(CatalogEvent.changed);
    _clock.reset();
  }

  void _progress() {
    if (_clock.elapsedMilliseconds >= 200) _publish(tracksChanged: false);
  }

  void _updateWatches({bool startup = false}) {
    if (!_closing) _sync?.update(reader.sources(), startup: startup);
  }

  Future<Object?> _handle(CatalogCommand<Object?> command) async {
    if (_closing) throw LibraryFailure.stopped;
    switch (command) {
      case CatalogControl.watch:
        if (_sync == null) {
          _sync = LibrarySynchronization(
            watch: _watches.watch,
            available: (source) => catalog.available(source.id, source.path),
            tryStart: _synchronize,
          );
          _updateWatches(startup: true);
          _detachedTimer = Timer.periodic(
            const Duration(seconds: 10),
            (_) => _checkDetached(),
          );
          _checkDetached();
        }
      case RecordListening():
        if (updateListening(catalog.db, command.event)) {
          reader.invalidateHistory();
          _publish(tracksChanged: false);
        }
      case ReadPlaylistFileKey():
        return playlistFileKey(command.path);
      case ReadPlaylistCover():
        return PersonalCatalog(catalog.db).cover(command.id, command.revision);
      case ReadPlayback():
        return readPlayback(catalog.db);
      case SavePlayback():
        final track = command.cursor.active?.track;
        final edit = _tagReplacements[track?.id];
        final rebind =
            edit != null &&
            edit.token == track?.identity?.key &&
            edit.before == track?.identity?.fileKey;
        savePlayback(
          catalog.db,
          command.cursor,
          command.order,
          replacementKey: rebind ? edit.after : null,
        );
      case ReadCatalog():
        return reader.snapshot(checkedOnResume: _active?.checkedOnResume);
      case ReadIssues():
        return reader.issues(command.source, command.page);
      case CatalogControl.stop:
        if (_foreground is! ImportPlaylist && _foreground is! WriteTags) {
          await _stopJob();
        }
      case CatalogControl.stopPlaylistImport:
        if (_foreground is ImportPlaylist) await _stopJob();
      case CatalogControl.stopTags:
        if (_foreground is WriteTags) await _stopJob();
      case CatalogControl.close:
        await _close();
      case CatalogMutation():
        if (_foreground != null) throw LibraryFailure.busy;
        _foreground = command;
        try {
          return await _mutate(command);
        } finally {
          _foreground = null;
        }
    }
    return null;
  }

  Future<void> _stopJob() async {
    _stopGeneration++;
    await _active?.cancel();
  }

  void _checkDetached() {
    if (_foreground != null || _active != null || _closing) return;
    unawaited(
      _run((job) => job.checkDetached(_detachedCursor), backgroundSource: -1)
          .then<void>((cursor) => _detachedCursor = cursor)
          .catchError((Object error) async {
            if (_closing) return;
            reply.send(LibraryFailure.from(error));
            await _close();
          }),
    );
  }

  Future<void> _close() async {
    _closing = true;
    _detachedTimer?.cancel();
    try {
      await Future.wait([
        if (_active case final task?) task.cancel(closing: true),
        if (_sync case final sync?) sync.close(),
      ]);
    } finally {
      try {
        catalog.db.close();
      } finally {
        _commands.close();
      }
    }
  }

  Future<Object?> _mutate(CatalogMutation<Object?> command) async {
    final previous = _active;
    if (previous != null) {
      final interrupted = previous.backgroundSource;
      if (interrupted == null) throw LibraryFailure.busy;
      final generation = _stopGeneration;
      _sync?.invalidate(interrupted);
      await previous.cancel();
      if (_closing || generation != _stopGeneration) {
        throw LibraryFailure.stopped;
      }
      if (_active != null) throw LibraryFailure.busy;
    }
    switch (command) {
      case WriteTags():
        return _run(
          (job) => job.writeTags(
            command.editor,
            command.edits,
            command.progress.send,
            _tagReplacements..clear(),
          ),
        );
      case ChangeCollection(change: final FavoriteFile file):
        return _run((job) => job.favoriteFile(file));
      case ChangeCollection(change: final SaveQueueToPlaylist queue):
        return _run((job) => job.saveQueueToPlaylist(queue));
      case ChangeCollection(change: final CatalogChange change):
        final updated = PersonalCatalog(catalog.db).apply(change);
        reader.invalidateCollections();
        _publish(tracksChanged: updated.removed);
        return updated.result;
      case ImportPlaylist():
        return _run((job) => job.importPlaylist(command.path));
      case ScanFolder():
        final scan = catalog.beginScan(
          command.path,
          replacing: command.replacing,
        );
        if (scan.playbackLinks.isNotEmpty) {
          // Watch or snapshot reads can still fail after the move commits.
          reply.send((playbackLinks: scan.playbackLinks));
        }
        _updateWatches();
        _startScan(scan.source);
        _publish(tracksChanged: command.replacing != null);
      case ReviewTracks():
        return _run((job) => job.review(command.trackId));
      case RetryIssues():
        return _run((job) => job.retryIssues(command.source, command.path));
      case CleanMissing():
        return _clean(command.id, (job) async {
          await catalog.cleanMissing(
            command.id,
            command.expectedCount,
            job.stopped,
          );
          return null;
        });
      case CleanUnplayable():
        final source = command.source;
        return _clean(
          source.id,
          (job) => catalog.cleanUnplayable(
            source.id,
            source.path,
            command.expectedCount,
            job.stopped,
          ),
        );
      case RemoveSource():
        catalog.remove(command.id);
        _updateWatches();
        _publish(tracksChanged: true);
    }
    return null;
  }

  Future<int?> _clean(int id, Future<int?> Function(CatalogJob) clean) async {
    try {
      final count = await _run(clean);
      _sync?.invalidate(id);
      _publish(tracksChanged: true);
      return count;
    } on LibraryFailure catch (failure) {
      if (failure == LibraryFailure.unavailable) {
        catalog.setState(id, SourceScanState.unavailable);
        _updateWatches();
        _publish(tracksChanged: true);
      }
      rethrow;
    }
  }

  bool _synchronize(int id, Set<String>? paths) {
    if (_foreground != null || _active != null || _closing) return false;
    final source = catalog.synchronizationTarget(id);
    if (source != null) {
      _startScan(
        source,
        background: true,
        paths: source.wasComplete ? paths : null,
      );
    }
    return true;
  }

  void _startScan(
    CatalogSource source, {
    bool background = false,
    Set<String>? paths,
  }) {
    // The import request acknowledges the durable checkpoint immediately.
    // The scan publishes its terminal state after detection and cancellation.
    unawaited(
      _run<void>(
        (job) => job.scan(source, paths: paths, watches: _watches),
        backgroundSource: background ? source.id : null,
      ).then<void>((_) => _updateWatches()).catchError((Object error) async {
        // An ordinary scan error is already recorded by the job. Failure to
        // publish its terminal state makes this connection unusable.
        if (_closing) return;
        reply.send(LibraryFailure.from(error));
        await _close();
      }),
    );
  }

  Future<T> _run<T>(
    Future<T> Function(CatalogJob) start, {
    int? backgroundSource,
  }) async {
    assert(_active == null && !_closing);
    final job = CatalogJob(
      catalog,
      cache,
      _publish,
      _progress,
      backgroundSource: backgroundSource,
    );
    _active = job;
    try {
      return await start(job);
    } finally {
      _active = null;
      job.finish();
    }
  }
}
