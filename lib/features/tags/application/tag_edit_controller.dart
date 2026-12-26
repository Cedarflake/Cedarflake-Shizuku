import 'dart:async';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../../library/domain/library_snapshot.dart';
import '../domain/song_tags.dart';
import '../domain/tag_draft.dart';
import '../domain/tag_update.dart';
import 'tag_store.dart';

typedef TagsChanged = Future<void> Function(Map<int, EditedFile> edited);

class TagEditing {
  const TagEditing(this._store);
  final TagStore _store;

  Future<TagDocument> read(TrackSummary track, {bool batch = false}) async {
    if (!track.playable) throw TagFailure.unavailable;
    if (track.identity?.fileKey == null) throw TagFailure.unsupported;
    final doc = await _store.readTags(track.path, includeArtwork: !batch);
    if (doc.path != track.path || doc.fileKey != track.identity?.fileKey) {
      throw TagFailure.changed;
    }
    return batch ? doc.compact() : doc;
  }

  TagEditController start(List<TrackSummary> songs, TagsChanged onChanged) =>
      TagEditController._(this, songs, onChanged);
}

class TagEditController extends ChangeNotifier {
  TagEditController._(this._editing, List<TrackSummary> songs, this.onChanged)
    : tracks = List.unmodifiable(songs);

  final TagEditing _editing;
  final List<TrackSummary> tracks;
  final TagsChanged onChanged;
  final _unavailable = <int, TagFailure>{};
  final _failures = <int, TagFailure>{};
  final _stale = <int>{};
  TagDraft? _draft;
  bool _disposed = false;
  bool _loading = false;
  bool _saving = false;
  bool _stopping = false;
  int _current = 0;
  int _total = 0;
  int _saved = 0;
  int _coverRequest = 0;
  bool _hashing = false;

  TagDraft? get draft => _draft;
  bool get loading => _loading;
  bool get saving => _saving;
  bool get stopping => _stopping;
  bool get busy => _loading || _saving || _hashing;
  int get current => _current;
  int get total => _total;
  int get saved => _saved;
  int get skipped => _unavailable.length;
  int get failed => _failures.length;
  bool get refreshNeeded => _stale.isNotEmpty;
  bool get canSave =>
      !busy &&
      _draft != null &&
      _draft!.invalid == null &&
      _draft!.pending.isNotEmpty;
  TagFailure? failure(int index) => _unavailable[index] ?? _failures[index];
  bool needsRefresh(int index) => _stale.contains(index);

  Future<void> open({TagDocument? initial}) async {
    if (_disposed || busy || _draft != null) return;
    _loading = true;
    _total = tracks.length;
    final originals = List<TagDocument?>.filled(tracks.length, null);
    final clock = Stopwatch()..start();
    var textBudget = 16 * 1024 * 1024;
    for (final (i, track) in tracks.indexed) {
      if (_disposed || _stopping) return;
      _current = i + 1;
      if (i == 0 || clock.elapsedMilliseconds >= 80) {
        notifyListeners();
        clock.reset();
      }
      try {
        final doc = tracks.length == 1 && initial != null
            ? initial
            : await _editing.read(track, batch: tracks.length > 1);
        if (doc.fileKey != track.identity?.fileKey || doc.path != track.path) {
          throw TagFailure.changed;
        }
        final size = doc.values.values.fold<int>(
          0,
          (total, text) => total + text.length,
        );
        if (size > textBudget) throw TagFailure.tooLarge;
        textBudget -= size;
        originals[i] = doc;
      } on TagFailure catch (error) {
        _unavailable[i] = error;
      } catch (_) {
        _unavailable[i] = TagFailure.unavailable;
      }
    }
    if (_disposed) return;
    _draft = TagDraft(originals);
    _loading = false;
    notifyListeners();
  }

  Future<void> setArtwork(Uint8List data) async {
    if (_disposed || _loading || _saving) return;
    final request = ++_coverRequest;
    _hashing = true;
    notifyListeners();
    try {
      final key = await Isolate.run(() => sha256.convert(data).toString());
      if (!_disposed && request == _coverRequest) _draft?.cover(data, key);
    } finally {
      if (!_disposed && request == _coverRequest) {
        _hashing = false;
        notifyListeners();
      }
    }
  }

  Future<bool> save() async {
    if (_disposed || !canSave) return false;
    final draft = _draft!;
    final changes = draft.pending;
    final edits = [
      for (final MapEntry(key: i, value: patch) in changes.entries)
        TagUpdate(
          id: tracks[i].id,
          token: tracks[i].identity!.key,
          original: draft.originals[i]!,
          patch: patch,
        ),
    ];
    _saving = true;
    _stopping = false;
    _failures.clear();
    _current = 1;
    _total = edits.length;
    notifyListeners();
    try {
      final result = await _editing._store.writeTags(
        edits,
        progress: (n) {
          if (_disposed || !_saving) return;
          _current = n;
          notifyListeners();
        },
      );
      final done = <int>[];
      for (final index in changes.keys) {
        final id = tracks[index].id;
        if (result.edited.containsKey(id)) {
          done.add(index);
          if (result.needsRefresh.contains(id)) _stale.add(index);
        } else if (result.failures[id] case final error?) {
          _failures[index] = error;
        }
      }
      draft.finish(done);
      _saved += done.length;
      if (result.edited.isNotEmpty) {
        try {
          await onChanged(result.edited);
        } catch (_) {
          _stale.addAll(done);
        }
      }
      return draft.pending.isEmpty && !refreshNeeded;
    } catch (error) {
      for (final index in changes.keys) {
        _failures[index] = error is TagFailure ? error : TagFailure.write;
      }
      return false;
    } finally {
      _saving = false;
      _stopping = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> stop() async {
    if (!_saving || _stopping) return;
    _stopping = true;
    if (!_disposed) notifyListeners();
    try {
      await _editing._store.stopTagWrite();
    } catch (_) {
      // The active call owns terminal state, including a closing catalog.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _coverRequest++;
    if (_saving) unawaited(stop());
    super.dispose();
  }
}
