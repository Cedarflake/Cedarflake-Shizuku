import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../../../playback/application/listening/listening_history.dart';
import '../../../playback/application/listening/playback_recovery.dart';
import '../../../playback/domain/listening_progress.dart';
import '../../../playback/domain/playback_checkpoint.dart';
import '../../../tags/application/tag_editor.dart';
import '../../../tags/application/tag_store.dart';
import '../../../tags/domain/song_tags.dart';
import '../../../tags/domain/tag_update.dart';
import '../../application/ports/collection_store.dart';
import '../../application/library_failure.dart';
import '../../application/ports/library_gateway.dart';
import '../../domain/personal_library.dart';
import '../../domain/library_snapshot.dart';
import 'catalog_command.dart';
import 'library_worker.dart';

/// Owned by one player session across retries of its catalog connection.
final class PlaybackRebindings {
  PlaybackRebindings(this._referencedTokens);

  final Iterable<String> Function() _referencedTokens;
  Map<String, String> _links = {};
  bool _awaitingTracks = false;

  void _record(Map<String, String> merged) {
    _links.updateAll((_, current) => merged[current] ?? current);
    _links.addAll(merged);
    _awaitingTracks = true;
  }

  // The old list can still start playback while its replacement is being
  // prepared. Keep only live pairs once the fresh list arrives or on retry.
  Map<String, String> _retain({bool reconnecting = false}) {
    if (_awaitingTracks || (reconnecting && _links.isNotEmpty)) {
      _links = {for (final key in _referencedTokens()) key: ?_links[key]};
      _awaitingTracks = false;
    }
    return _links;
  }
}

class SqliteLibraryGateway
    implements
        SynchronizedLibraryGateway,
        PlaybackResumeStore,
        ListeningStore,
        CollectionStore,
        TagStore {
  SqliteLibraryGateway._(this._lease, this._editor, this._rebindings);
  final TagEditor? _editor;
  final PlaybackRebindings? _rebindings;
  bool _writing = false;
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
  List<TrackSummary> _tracks = const [];
  Map<int, ListeningStats> _history = const {};
  PersonalLibrary _personal = const PersonalLibrary();
  bool _closing = false;
  bool _dead = false;
  bool _closed = false;
  Future<void>? _closeFuture;

  static Future<SqliteLibraryGateway> open(
    String dataDirectory, {
    TagEditor? editor,
    PlaybackRebindings? rebindings,
  }) async {
    await Directory(dataDirectory).create(recursive: true);
    final lease = await File(p.join(dataDirectory, 'library.lock'))
        .open(mode: FileMode.append);
    try {
      await lease.lock(FileLock.exclusive);
    } on FileSystemException catch (error) {
      await lease.close();
      final code = error.osError?.errorCode;
      if (Platform.isWindows
          ? code == 32 || code == 33
          : code == 13 || code == (Platform.isMacOS ? 35 : 11)) {
        throw LibraryFailure.inUse;
      }
      rethrow;
    }
    final gateway = SqliteLibraryGateway._(lease, editor, rebindings);
    gateway._responses.listen(gateway._receive);
    gateway._errors.listen((_) => gateway._fail());
    gateway._exits.listen((_) {
      gateway._fail();
      if (!gateway._exited.isCompleted) gateway._exited.complete();
    });
    var spawned = false;
    try {
      await Isolate.spawn(
        runLibraryWorker,
        (
          gateway._responses.sendPort,
          dataDirectory,
          rebindings?._retain(reconnecting: true) ?? const <String, String>{},
        ),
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
    switch (message) {
      case SendPort commands:
        _commands = commands;
        _ready.complete();
      case LibraryFailure failure:
        _fail(failure);
      case CatalogEvent.changed:
        if (!_closing) _changes.add(null);
      case (playbackLinks: final Map<String, String> links):
        _rebindings?._record(links);
      case (id: final int id, result: final Object? result):
        final completer = _pending.remove(id);
        if (result is LibraryFailure) {
          completer?.completeError(result);
        } else {
          completer?.complete(result);
        }
    }
  }

  void _fail([LibraryFailure failure = LibraryFailure.storage]) {
    if (_dead) return;
    _dead = true;
    if (!_ready.isCompleted) _ready.completeError(failure);
    for (final pending in _pending.values) {
      pending.completeError(_closing ? LibraryFailure.stopped : failure);
    }
    _pending.clear();
    if (!_closing) _changes.add(null);
  }

  Future<T> _call<T>(CatalogCommand<T> command) async {
    if (_dead) throw LibraryFailure.storage;
    if (_closing && !identical(command, CatalogControl.close)) {
      throw LibraryFailure.stopped;
    }
    final id = _nextId++;
    final completer = Completer<Object?>();
    _pending[id] = completer;
    _commands.send((id: id, command: command));
    return (await completer.future) as T;
  }

  @override
  Future<PlaybackCheckpoint?> readPlayback() => _call(const ReadPlayback());

  @override
  Future<void> savePlayback(PlaybackCursor cursor, {PlaybackOrder? order}) =>
      _call(SavePlayback(cursor, order));

  @override
  Future<void> recordListening(ListeningEvent event) =>
      _call(RecordListening(event));

  @override
  Future<TagDocument> readTags(
    String path, {
    required bool includeArtwork,
  }) async {
    final editor = _editor;
    if (editor == null) throw TagFailure.unsupported;
    if (_closing || _dead) throw TagFailure.unavailable;
    return editor.read(path, includeArtwork: includeArtwork);
  }

  @override
  Future<TagResult> writeTags(
    List<TagUpdate> edits, {
    required void Function(int) progress,
  }) async {
    final editor = _editor;
    if (editor == null) throw TagFailure.unsupported;
    if (_writing) throw TagFailure.busy;
    if (edits.isEmpty) return const TagResult();
    _writing = true;
    final channel = ReceivePort();
    final subscription = channel.cast<int>().listen(progress);
    try {
      return await _call(WriteTags(editor, edits, channel.sendPort));
    } on LibraryFailure catch (error) {
      throw error == LibraryFailure.busy ? TagFailure.busy : TagFailure.write;
    } finally {
      _writing = false;
      channel.close();
      await subscription.cancel();
    }
  }

  @override
  Future<void> stopTagWrite() async {
    if (_writing && !_closing && !_dead) await _call(CatalogControl.stopTags);
  }

  @override
  Future<int> changeCollection(CollectionChange change) =>
      _call(ChangeCollection(change));

  @override
  Future<Uint8List?> playlistCover(int id, int revision) =>
      _call(ReadPlaylistCover(id, revision));

  @override
  Future<String?> playlistFileKey(String path) =>
      _call(ReadPlaylistFileKey(path));

  @override
  Future<PlaylistImport> importPlaylist(String path) =>
      _call(ImportPlaylist(path));

  @override
  Future<void> stopPlaylistImport() => _call(CatalogControl.stopPlaylistImport);

  @override
  Stream<void> get changes => _changes.stream;
  @override
  Future<LibrarySnapshot> snapshot() async {
    final result = await _call(const ReadCatalog());
    if (result.tracks case final tracks?) {
      _tracks = tracks;
      _rebindings?._retain();
    }
    _history = result.history ?? _history;
    _personal = result.personal ?? _personal;
    return LibrarySnapshot(
      history: _history,
      personal: _personal,
      sources: result.sources,
      tracks: _tracks,
      pendingReviews: result.pendingReviews,
    );
  }

  @override
  Future<ScanIssuePage> scanIssues(int sourceId, {int page = 0}) =>
      _call(ReadIssues(sourceId, page));

  @override
  Future<int> retryScanIssues(SourceSummary source, {String? path}) =>
      _call(RetryIssues(source, path));

  @override
  Future<int?> reviewIssues() => _call(const ReviewTracks());

  @override
  Future<void> retryTrack(int id) async {
    await _call(ReviewTracks(trackId: id));
  }

  @override
  Future<void> importFolder(String path) => _call(ScanFolder(path));

  @override
  Future<void> startSynchronization() => _call(CatalogControl.watch);

  @override
  Future<void> relocateSource(int sourceId, String path) =>
      _call(ScanFolder(path, replacing: sourceId));

  @override
  Future<void> cleanMissing(int sourceId, {int? expectedCount}) =>
      _call(CleanMissing(sourceId, expectedCount));

  @override
  Future<int> cleanUnplayable(
    SourceSummary source, {
    required int expectedCount,
  }) => _call(CleanUnplayable(source, expectedCount));

  @override
  Future<void> removeSource(int sourceId) => _call(RemoveSource(sourceId));

  @override
  Future<void> stop() => _call(CatalogControl.stop);

  @override
  Future<void> close() =>
      _closed ? Future<void>.value() : _closeFuture ??= _close();

  Future<void> _close() async {
    _closing = true;
    try {
      if (!_dead) await _call(CatalogControl.close);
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
