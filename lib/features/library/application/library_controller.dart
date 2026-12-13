import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/library_snapshot.dart';
import 'library_gateway.dart';

enum SourceCleanup { missing, unplayable }

class LibraryController extends ChangeNotifier {
  LibraryController(this._open);
  final Future<LibraryGateway> Function() _open;
  LibraryGateway? _gateway;
  StreamSubscription<void>? _subscription;
  LibrarySnapshot snapshot = const LibrarySnapshot();
  List<TrackSummary>? _indexedTracks;
  Map<int, TrackSummary> _byId = const {};
  TrackSummary? trackById(int id) {
    if (!identical(_indexedTracks, snapshot.tracks)) {
      _indexedTracks = snapshot.tracks;
      _byId = {for (final track in snapshot.tracks) track.id: track};
    }
    return _byId[id];
  }

  String? failure;
  bool loading = true;
  bool stopping = false;
  bool importing = false;
  bool removing = false;
  bool reviewing = false;
  bool _retryingIssues = false;
  int? retryingId;
  int? _recovered;

  int? takeRecoveredCount() {
    final n = _recovered;
    _recovered = null;
    return n;
  }

  bool _disposed = false;
  bool _retiring = false;
  bool get isRetiring => _retiring;
  bool get isReady =>
      _gateway != null &&
      !loading &&
      !removing &&
      !reviewing &&
      !_retryingIssues &&
      retryingId == null &&
      !_retiring &&
      failure != 'storage';
  String? _lastImport;
  String? get importPath => _lastImport;
  int _revision = 0;
  Future<void>? _initializing;
  Future<void>? _retirement;

  Future<void> initialize() {
    if (_disposed || _retiring || _gateway != null) return Future<void>.value();
    return _initializing ??= _initialize();
  }

  Future<void> _initialize() async {
    loading = true;
    failure = null;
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
      failure = error is LibraryFailure ? error.code : 'storage';
    } finally {
      loading = false;
      _initializing = null;
      _notify();
    }
  }

  Future<void> _reviewIssues(LibraryGateway gateway) async {
    reviewing = true;
    _notify();
    try {
      final recovered = await gateway.reviewIssues();
      if (!_retiring && !_disposed && gateway == _gateway) {
        if (recovered != null) _recovered = recovered;
        await refresh();
      }
    } catch (_) {
      if (!_retiring && !_disposed) failure = 'storage';
    } finally {
      reviewing = false;
      _notify();
    }
  }

  Future<TrackSummary?> retryTrack(int id) async {
    if (!isReady || importing || snapshot.scanning || _disposed) return null;
    retryingId = id;
    _notify();
    try {
      await _gateway!.retryTrack(id);
      await refresh();
      if (_disposed || _retiring || failure != null) return null;
      return snapshot.tracks.where((t) => t.id == id && t.playable).firstOrNull;
    } catch (error) {
      if (!_disposed && !_retiring) {
        failure = error is LibraryFailure ? error.code : 'storage';
      }
      return null;
    } finally {
      retryingId = null;
      _notify();
    }
  }

  Future<void> refresh() async {
    if (_disposed || _retiring) return;
    final revision = ++_revision;
    try {
      final value = await _gateway?.snapshot();
      if (!_disposed && !_retiring && revision == _revision && value != null) {
        snapshot = value;
        failure = null;
      }
    } catch (_) {
      if (!_disposed && !_retiring && revision == _revision) {
        failure = 'storage';
      }
    } finally {
      _notify();
    }
  }

  Future<List<ScanIssue>> scanIssues(SourceSummary source) async {
    if (_disposed || !isReady) throw const LibraryFailure('storage');
    if (!snapshot.sources.any(
      (s) => s.id == source.id && s.path == source.path,
    )) {
      return const [];
    }
    return _gateway!.scanIssues(source.id);
  }

  Future<({int remaining, List<ScanIssue> issues})> retryScanIssues(
    SourceSummary source, {
    ScanIssue? issue,
  }) async {
    if (!isReady || _disposed || importing || snapshot.scanning || stopping) {
      throw const LibraryFailure('busy');
    }
    if ((issue != null && issue.sourceId != source.id) ||
        !snapshot.sources.any(
          (s) => s.id == source.id && s.path == source.path,
        )) {
      throw const LibraryFailure('unavailable');
    }
    final gateway = _gateway!;
    _retryingIssues = true;
    _notify();
    try {
      final remaining = await gateway.retryScanIssues(
        source,
        path: issue?.path,
      );
      if (_disposed || _retiring) throw const LibraryFailure('stopped');
      return (
        remaining: remaining,
        issues: await gateway.scanIssues(source.id),
      );
    } finally {
      await refresh();
      _retryingIssues = false;
      _notify();
    }
  }

  Future<void> stopIssueRetry() async {
    if (_retryingIssues && !_disposed && !_retiring) await _gateway?.stop();
  }

  Future<void> importFolder(String path) async {
    if (_gateway == null ||
        importing ||
        removing ||
        reviewing ||
        _retryingIssues ||
        retryingId != null ||
        snapshot.scanning ||
        _retiring ||
        _disposed) {
      return;
    }
    importing = true;
    _lastImport = path;
    failure = null;
    _notify();
    try {
      await _gateway!.importFolder(path);
      await refresh();
    } catch (error) {
      failure = error is LibraryFailure ? error.code : 'storage';
    } finally {
      importing = false;
      _notify();
    }
  }

  void selectionFailed() {
    failure = 'selection';
    _notify();
  }

  Future<void> relocateSource(int sourceId, String path) =>
      _mutateSource(sourceId, replacement: path);

  Future<void> cleanMissing(int sourceId) =>
      _mutateSource(sourceId, cleanup: SourceCleanup.missing);

  Future<void> cleanIssues(
    SourceSummary source,
    SourceCleanup kind,
    int count,
  ) => _mutateSource(
    source.id,
    cleanup: kind,
    expectedCount: count,
    expectedPath: source.path,
  );

  Future<void> removeSource(int sourceId) => _mutateSource(sourceId);

  Future<void> _mutateSource(
    int sourceId, {
    String? replacement,
    SourceCleanup? cleanup,
    int? expectedCount,
    String? expectedPath,
  }) async {
    if (!isReady || importing || snapshot.scanning || _disposed) return;
    final source = snapshot.sources.where((source) => source.id == sourceId);
    if (source.isEmpty) return;
    final path = source.single.path;
    if (expectedPath != null && expectedPath != path) {
      failure = 'changed';
      _notify();
      return;
    }
    removing = true;
    failure = null;
    _notify();
    try {
      final gateway = _gateway!;
      if (replacement == null && cleanup == null) {
        await gateway.removeSource(sourceId);
        if (_lastImport == path) _lastImport = null;
      } else if (gateway is SynchronizedLibraryGateway) {
        if (replacement != null) {
          await gateway.relocateSource(sourceId, replacement);
          if (_lastImport == path) _lastImport = replacement;
        } else if (cleanup == SourceCleanup.unplayable) {
          final cleared = await gateway.cleanUnplayable(
            source.single,
            expectedCount: expectedCount!,
          );
          if (cleared != expectedCount) {
            await refresh();
            failure = 'changed';
            return;
          }
        } else {
          await gateway.cleanMissing(sourceId, expectedCount: expectedCount);
        }
      } else {
        throw const LibraryFailure('operation');
      }
      await refresh();
    } catch (error) {
      final code = error is LibraryFailure ? error.code : 'storage';
      if (cleanup != null && (code == 'unavailable' || code == 'changed')) {
        await refresh();
      }
      // The regular overlap action starts an import, which is never a retry
      // for a failed relocation.
      failure = replacement != null && code == 'overlap' ? 'mismatch' : code;
    } finally {
      removing = false;
      _notify();
    }
  }

  Future<void> retry() async {
    if (_disposed ||
        _retiring ||
        loading ||
        importing ||
        removing ||
        _retryingIssues) {
      return;
    }
    if (failure == 'storage') {
      loading = true;
      ++_revision;
      _notify();
      try {
        await _subscription?.cancel();
        await _gateway?.close();
        _gateway = null;
        await initialize();
      } catch (_) {
        failure = 'storage';
        loading = false;
        _notify();
      }
    } else if (_lastImport case final path?) {
      await importFolder(path);
    } else {
      await initialize();
    }
  }

  Future<void> stop() async {
    if (stopping || _disposed || _retiring) return;
    stopping = true;
    _notify();
    try {
      await _gateway?.stop();
      await refresh();
    } catch (_) {
      failure = 'storage';
    } finally {
      stopping = false;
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
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(retire());
    super.dispose();
  }
}
