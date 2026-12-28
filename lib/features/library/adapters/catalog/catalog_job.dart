import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../../../audio/audio_file.dart';
import '../../../../audio/dart_audio_metadata_reader.dart';
import '../../../../audio/inspected_audio.dart';
import '../../../../audio/local_file_access.dart';
import '../../application/library_failure.dart';
import '../../domain/library_snapshot.dart';
import '../scanning/library_artwork_cache.dart';
import 'library_schema.dart';
import 'source_catalog.dart';
import '../scanning/source_scan.dart';
import '../scanning/source_watches.dart';
import '../scanning/track_inspector.dart';

/// One exclusive operation. Cancellation waits for the last publication and
/// both decoder clients to retire, independently of the caller's result.
class CatalogJob {
  CatalogJob(
    this.catalog,
    this.cache,
    this.publish,
    this.progress, {
    this.backgroundSource,
  }) : _initialArtworkChanges = cache.referenceChanges;

  final SourceCatalog catalog;
  final LibraryArtworkCache cache;
  final int _initialArtworkChanges;
  final void Function({required bool tracksChanged}) publish;
  final void Function() progress;
  final int? backgroundSource;
  TrackInspector? _inspector;
  TrackInspector get inspector => _inspector ??= TrackInspector(
    catalog,
    cache,
    const DartAudioMetadataReader(),
    stopped,
  );
  final _done = Completer<void>();
  bool _stopping = false;
  bool _closing = false;
  bool stopped() => _stopping;
  Database get _db => catalog.db;
  SourceScan? _scan;
  int? get checkedOnResume => _scan?.checkedOnResume;
  // Eviction may clear artwork before the first file is published, even
  // when the user cancels during cache initialization.
  bool get _scanChanged =>
      (_scan?.changed ?? false) ||
      cache.referenceChanges != _initialArtworkChanges;
  SourceScan _pass() =>
      _scan ??= SourceScan(catalog, inspector, stopped, progress);

  Future<void> cancel({bool closing = false}) {
    _stopping = true;
    _closing |= closing;
    return _done.future;
  }

  void finish() {
    try {
      _inspector?.close();
    } finally {
      _done.complete();
    }
  }

  Future<void> _initialize() async {
    await Future<void>.delayed(Duration.zero);
    if (!_stopping && backgroundSource == null) await cache.initialize(stopped);
  }

  Future<void> scan(
    CatalogSource source, {
    Set<String>? paths,
    SourceWatches? watches,
  }) async {
    final background = backgroundSource != null;
    final pass = _pass();
    var state = SourceScanState.complete;
    try {
      await _initialize();
      if (!_stopping) {
        await pass.run(
          source.id,
          source.root,
          background: background,
          paths: paths,
          watches: watches,
        );
      }
    } catch (_) {
      state = catalog.available(source.id, source.root)
          ? SourceScanState.failed
          : SourceScanState.unavailable;
    }
    if (_stopping && !background) {
      state = _closing ? SourceScanState.interrupted : SourceScanState.stopped;
    }
    final stateChanged =
        (!_stopping || !background) && catalog.setState(source.id, state);
    // An offline source can change the availability of every track without
    // writing any of their rows.
    final changed = _scanChanged;
    if (changed || stateChanged || !background) {
      final reusable =
          source.wasComplete &&
          !changed &&
          (state == SourceScanState.complete ||
              state == SourceScanState.stopped);
      publish(tracksChanged: !reusable);
    }
  }

  Future<int> retryIssues(SourceSummary source, String? path) async {
    final pass = _pass();
    try {
      await _initialize();
      if (_stopping) throw LibraryFailure.stopped;
      return await pass.retryIssues(source.id, source.path, path);
    } finally {
      if (_scanChanged) publish(tracksChanged: true);
    }
  }

  Future<int?> review(int? trackId) async {
    if (trackId == null &&
        _db.select('SELECT 1 FROM issue_review LIMIT 1').isEmpty) {
      return null;
    }
    await _initialize();
    try {
      var cursor = 0, added = 0, published = 0;
      final clock = Stopwatch()..start();
      while (!_stopping) {
        final rows = _reviewBatch(trackId, cursor);
        if (rows.isEmpty) break;
        for (final row in rows) {
          await Future<void>.delayed(Duration.zero);
          if (_stopping) return null;
          cursor = row['cursor'] as int;
          final path = row['path'] as String;
          final commit = await _inspect(
            row['source_id'] as int?,
            row['root'] as String?,
            path,
          );
          if (_stopping) return null;
          catalogTransaction(_db, () {
            commit?.call();
            if (trackId != null) return;
            _db.execute('DELETE FROM issue_review WHERE rowid=?', [cursor]);
            if (row['present'] == 0 &&
                _db.select('SELECT 1 FROM tracks WHERE path_key=?', [
                  catalog.key(path),
                ]).isNotEmpty) {
              added++;
            }
          });
          if (trackId == null && clock.elapsedMilliseconds >= 1000) {
            publish(tracksChanged: published != added);
            published = added;
            clock.reset();
          }
        }
        if (trackId != null) break;
      }
      return _stopping ? null : added;
    } finally {
      publish(tracksChanged: true);
    }
  }

  ResultSet _reviewBatch(int? trackId, int cursor) => trackId == null
      ? _db.select(
          '''
          SELECT r.rowid AS cursor, r.source_id,i.path,s.path AS root,
            EXISTS(SELECT 1 FROM tracks t WHERE t.path_key=r.path_key) AS present
          FROM issue_review r JOIN issues i USING(source_id,path_key)
          JOIN sources s ON s.id=r.source_id
          WHERE r.rowid>? ORDER BY r.rowid LIMIT 16
        ''',
          [cursor],
        )
      : _db.select(
          '''
          SELECT 0 AS cursor,t.source_id,t.path,s.path AS root,1 AS present
          FROM tracks t LEFT JOIN sources s ON s.id=t.source_id WHERE t.id=?
        ''',
          [trackId],
        );

  Future<void Function()?> _inspect(
    int? source,
    String? root,
    String path,
  ) async {
    try {
      if (isAudioPath(path) &&
          (source == null ||
              (root != null &&
                  p.isWithin(root, path) &&
                  catalog.available(source, root))) &&
          isLocalReadablePath(path) &&
          await File(path).exists() &&
          !_stopping) {
        return await inspector.prepare(source, path, force: true);
      }
    } on FileSystemException {
      // Preserve the issue for the next manual attempt.
    } on AudioInspectionException {
      // An unavailable file cannot be marked unplayable.
    } on LibraryFailure {
      // A changed file or an inconclusive probe leaves the previous row intact.
    }
    return null;
  }
}
