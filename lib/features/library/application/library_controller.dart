import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../audio/song_identity.dart';
import '../domain/library_snapshot.dart';
import '../domain/personal_library.dart';
import '../domain/personal_lists.dart';
import '../../tags/application/tag_edit_controller.dart';
import '../../tags/application/tag_store.dart';
import 'collections/library_collections.dart';
import 'collections/library_media.dart';
import 'ports/personal_files.dart';
import 'ports/collection_store.dart';
import 'library_activity.dart';
import 'library_failure.dart';
import 'ports/library_gateway.dart';
import 'library_read_model.dart';

typedef _PlaylistImport = ({
  Future<PlaylistImport> result,
  Future<void> Function() stop,
});

enum SourceCleanup { missing, unplayable }

class LibraryController extends ChangeNotifier implements LibraryReadModel {
  LibraryController(this._open, {this._files});

  final PersonalFiles? _files;
  late final collections = LibraryCollections(this, () => _collectionStore);
  late final LibraryMedia? media = _files == null
      ? null
      : LibraryMedia(this, _files);
  PersonalLists? _personal;
  @override
  PersonalLists get lists => _personal ??= PersonalLists(_snapshot);
  final Future<LibraryGateway> Function() _open;
  final _activity = LibraryActivity();
  LibraryGateway? _gateway;
  _PlaylistImport? _playlistImport;

  TagEditing? get tags {
    final gateway = _gateway;
    if (gateway is! TagStore || blocked || isRetiring) return null;
    return TagEditing(gateway as TagStore);
  }

  CollectionStore? get _collectionStore {
    final gateway = _gateway;
    if (gateway is! CollectionStore || blocked || isRetiring) {
      return null;
    }
    return gateway as CollectionStore;
  }

  bool get canImportPlaylist =>
      canMutate && _files != null && _collectionStore != null;

  StreamSubscription<void>? _subscription;
  LibrarySnapshot _snapshot = const LibrarySnapshot();
  @override
  LibrarySnapshot get snapshot => _snapshot;
  Map<int, TrackSummary>? _byId;
  Map<String, TrackSummary>? _byPath;
  @override
  TrackSummary? trackById(int id) =>
      (_byId ??= {for (final track in snapshot.tracks) track.id: track})[id];
  @override
  TrackSummary? trackByPath(String path) => (_byPath ??= {
    for (final track in snapshot.tracks)
      SongIdentity.pathKey(track.path): track,
  })[SongIdentity.pathKey(path)];

  bool _disposed = false;
  bool _retiring = false;
  bool _loading = true;
  int _revision = 0;
  Future<void>? _initializing;
  Future<void>? _retirement;

  LibraryFailure? get failure => _activity.failure;
  @override
  bool get blocked => switch (failure) {
    LibraryFailure.storage ||
    LibraryFailure.inUse ||
    LibraryFailure.schema => true,
    _ => false,
  };
  @override
  bool get loading => _loading;
  @override
  bool get isRetiring => _retiring;
  bool get stopping => _activity.stopping;
  bool get importing => _activity.work == LibraryWork.importing;
  bool get isReady =>
      !_disposed &&
      !_retiring &&
      !loading &&
      !blocked &&
      _gateway != null &&
      _activity.work == LibraryWork.idle;
  bool get canMutate => isReady && !snapshot.scanning && !stopping;
  LibraryProgress? get progress => _retiring ? null : _activity.progress;
  bool get dismissResult =>
      _retiring ||
      progress != null ||
      _activity.work == LibraryWork.editingSource;
  LibraryNotice? takeNotice() => _retiring ? null : _activity.takeNotice();

  Future<void> initialize() {
    if (_disposed || _retiring || _gateway != null) return Future<void>.value();
    return _initializing ??= _initialize();
  }

  Future<void> _initialize() async {
    _loading = true;
    _activity.failure = null;
    _notify();
    try {
      final gateway = await _open();
      if (_disposed || _retiring) {
        await gateway.close();
        return;
      }
      _gateway = gateway;
      _subscription = gateway.changes.listen((_) => unawaited(refresh()));
      await refresh();
      if (!_retiring &&
          !_disposed &&
          failure == null &&
          gateway is SynchronizedLibraryGateway) {
        await gateway.startSynchronization();
      }
      if (!_retiring && !_disposed && failure == null && snapshot.needsReview) {
        unawaited(_reviewIssues(gateway));
      }
    } catch (error) {
      _activity.fail(LibraryFailure.from(error));
    } finally {
      _loading = false;
      _initializing = null;
      _notify();
    }
  }

  Future<void> refresh() async {
    final gateway = _gateway;
    if (_disposed || _retiring || gateway == null) return;
    final revision = ++_revision;
    bool current() => !_disposed && !_retiring && revision == _revision;
    try {
      final value = await gateway.snapshot();
      if (!current()) return;
      if (!identical(_snapshot.tracks, value.tracks)) {
        _byId = null;
        _byPath = null;
      }
      if (!identical(_snapshot.tracks, value.tracks) ||
          !identical(_snapshot.history, value.history) ||
          !identical(_snapshot.personal, value.personal)) {
        _personal = null;
      }
      _snapshot = value;
      _activity.failure = null;
    } catch (error) {
      if (!current()) return;
      _activity.fail(LibraryFailure.from(error));
    }
    _notify();
  }

  Future<void> _reviewIssues(LibraryGateway gateway) async {
    _activity.begin(LibraryWork.reviewing);
    _notify();
    try {
      final recovered = await gateway.reviewIssues();
      if (!_retiring && !_disposed && gateway == _gateway) {
        await refresh();
        if (recovered != null && failure == null) {
          _activity.recovered(recovered);
        }
      }
    } catch (error) {
      if (!_retiring && !_disposed) _activity.fail(LibraryFailure.from(error));
    } finally {
      _finish();
    }
  }

  Future<TrackSummary?> retryTrack(int id) async {
    if (!canMutate) return null;
    await _write(
      LibraryWork.retryingTrack,
      (gateway) => gateway.retryTrack(id),
    );
    if (_disposed || _retiring || failure != null) return null;
    final track = trackById(id);
    return track != null && track.playable ? track : null;
  }

  bool _contains(SourceSummary source) =>
      snapshot.sources.any((s) => s.id == source.id && s.path == source.path);

  Future<ScanIssuePage> scanIssues(SourceSummary source, {int page = 0}) async {
    if (!isReady) throw LibraryFailure.storage;
    if (!_contains(source)) return const ScanIssuePage.empty();
    return _gateway!.scanIssues(source.id, page: page);
  }

  Future<int> retryScanIssues(SourceSummary source, {ScanIssue? issue}) async {
    if (!canMutate) throw LibraryFailure.busy;
    if ((issue != null && issue.sourceId != source.id) || !_contains(source)) {
      throw LibraryFailure.unavailable;
    }
    _activity.begin(LibraryWork.retryingIssues);
    _notify();
    try {
      final remaining = await _gateway!.retryScanIssues(
        source,
        path: issue?.path,
      );
      if (_disposed || _retiring) throw LibraryFailure.stopped;
      return remaining;
    } finally {
      await refresh();
      _finish();
    }
  }

  Future<void> stopIssueRetry() async {
    if (_activity.work == LibraryWork.retryingIssues &&
        !_disposed &&
        !_retiring) {
      await _gateway?.stop();
    }
  }

  Future<void> importPlaylist() async {
    final store = _collectionStore;
    final files = _files;
    if (!canMutate || files == null || store == null) return;
    _activity.begin(LibraryWork.choosingPlaylist);
    _notify();
    try {
      final path = await files.choosePlaylist();
      if (path == null || isRetiring || !identical(store, _collectionStore)) {
        return;
      }
      _activity.work = LibraryWork.importingPlaylist;
      final operation = store.importPlaylist(path);
      _playlistImport = (result: operation, stop: store.stopPlaylistImport);
      _notify();
      final result = await operation;
      if (!isRetiring) _activity.imported(result);
    } catch (error) {
      if (!isRetiring && error != LibraryFailure.stopped) {
        _activity.importFailed(LibraryFailure.from(error));
      }
    } finally {
      _playlistImport = null;
      _activity.stopping = false;
      _finish();
    }
  }

  Future<void> importFolder(String path) => _write(
    LibraryWork.importing,
    (gateway) => gateway.importFolder(path),
    path: path,
  );

  void selectionFailed() {
    _activity.fail(LibraryFailure.selection);
    _notify();
  }

  Future<void> relocateSource(int sourceId, String path) => _write(
    LibraryWork.importing,
    (gateway) async {
      try {
        await _sync(gateway).relocateSource(sourceId, path);
      } on LibraryFailure catch (error) {
        // Choosing a different import folder cannot retry a failed relocation.
        if (error == LibraryFailure.overlap) throw LibraryFailure.mismatch;
        rethrow;
      }
    },
    path: path,
    sourceId: sourceId,
  );

  Future<void> cleanMissing(int sourceId) => _write(
    LibraryWork.editingSource,
    (gateway) => _sync(gateway).cleanMissing(sourceId),
    sourceId: sourceId,
  );

  Future<void> cleanIssues(
    SourceSummary source,
    SourceCleanup kind,
    int count,
  ) => _write(LibraryWork.editingSource, (gateway) async {
    if (!_contains(source)) throw LibraryFailure.changed;
    final sync = _sync(gateway);
    if (kind == SourceCleanup.missing) {
      await sync.cleanMissing(source.id, expectedCount: count);
    } else {
      final cleaned = await sync.cleanUnplayable(source, expectedCount: count);
      if (cleaned != count) throw LibraryFailure.changed;
    }
  }, sourceId: source.id);

  Future<void> removeSource(int sourceId) => _write(
    LibraryWork.editingSource,
    (gateway) => gateway.removeSource(sourceId),
    sourceId: sourceId,
  );

  SynchronizedLibraryGateway _sync(LibraryGateway gateway) {
    if (gateway is SynchronizedLibraryGateway) return gateway;
    throw LibraryFailure.operation;
  }

  Future<void> _write(
    LibraryWork operation,
    Future<void> Function(LibraryGateway) perform, {
    String? path,
    int? sourceId,
  }) async {
    if (!canMutate) return;
    if (sourceId != null && !snapshot.sources.any((s) => s.id == sourceId)) {
      return;
    }
    final gateway = _gateway!;
    _activity.begin(
      operation,
      path: path,
      sourceId: operation == LibraryWork.importing ? sourceId : null,
    );
    _notify();
    try {
      await perform(gateway);
      await refresh();
    } catch (error) {
      final issue = LibraryFailure.from(error);
      if (operation == LibraryWork.editingSource &&
          (issue == LibraryFailure.unavailable ||
              issue == LibraryFailure.changed)) {
        await refresh();
      }
      _activity.fail(issue);
    } finally {
      _finish();
    }
  }

  void _finish() {
    _activity.work = LibraryWork.idle;
    _notify();
  }

  Future<void> retry() async {
    if (_disposed ||
        _retiring ||
        loading ||
        _activity.work != LibraryWork.idle) {
      return;
    }
    if (failure != LibraryFailure.storage) {
      await initialize();
      return;
    }
    _loading = true;
    ++_revision;
    _notify();
    try {
      await _subscription?.cancel();
      await _gateway?.close();
      _gateway = null;
      await initialize();
    } catch (_) {
      _activity.fail(LibraryFailure.storage);
      _loading = false;
      _notify();
    }
  }

  Future<void> stop() async {
    if (stopping || _disposed || _retiring || progress == null) return;
    _activity.stopping = true;
    _notify();
    if (_playlistImport case final current?) {
      // Only the import result settles the job. The stop acknowledgement
      // can arrive before or after it, even after a later command started.
      try {
        await current.stop();
      } catch (_) {
        if (identical(current.result, _playlistImport?.result)) {
          _activity.stopping = false;
          _notify();
        }
      }
      return;
    }
    try {
      await _gateway?.stop();
      await refresh();
    } catch (error) {
      _activity.fail(LibraryFailure.from(error));
    } finally {
      _activity.stopping = false;
      _notify();
    }
  }

  Future<void> retire() =>
      _retirement ??= _retire().catchError((Object error, StackTrace stack) {
        _retirement = null;
        _retiring = false;
        _notify();
        Error.throwWithStackTrace(error, stack);
      });
  Future<void> _retire() async {
    _retiring = true;
    _notify();
    await _initializing;
    await _subscription?.cancel();
    await _gateway?.close();
  }

  void _notify() {
    if (_disposed) return;
    _activity.update(snapshot);
    notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(retire());
    super.dispose();
  }
}
