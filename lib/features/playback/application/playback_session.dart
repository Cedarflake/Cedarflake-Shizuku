import 'dart:async';
import 'dart:collection';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../domain/listening_progress.dart';
import '../domain/playback_checkpoint.dart';
import '../domain/playback_queue.dart';
import '../domain/playback_state.dart';
import 'playback_controller.dart';
import 'ports/playback_backend.dart';

class PlaybackSession extends ChangeNotifier {
  PlaybackSession(
    this.playback, {
    Random? random,
    this.resolveTrack,
    this.catalogChanges,
    this.onListened,
    Duration Function()? listeningClock,
  }) : _meter = ListeningMeter(now: listeningClock),
       _random = random ?? Random() {
    playback.addListener(_observePlayback);
    catalogChanges?.addListener(_prepareSuccessor);
  }

  final PlaybackController playback;
  final Random _random;
  final ListeningMeter _meter;
  final ValueChanged<ListeningEvent>? onListened;
  final Listenable? catalogChanges;
  final PlaybackTrack Function(PlaybackTrack track)? resolveTrack;
  final _entries = <QueueEntry>[];
  final _baseOrder = <int>[];
  final _indices = <int, int>{};
  final _failed = <int>{};
  final _priority = <int>{};
  final _history = ListQueue<int>();
  PlaybackOrder _order = const PlaybackOrder([], []);
  bool _temporary = false;
  String? _origin;
  String? get origin => _origin;
  QueueSource? _source;
  QueueSource? get source => _source;

  bool get changingTrack =>
      !_loading &&
      _lastVisitedId != null &&
      !_resuming &&
      playback.snapshot.phase == PlaybackPhase.loading;
  bool _resuming = false;
  Set<int> _failedView = const {};
  QueueSnapshot _snapshot = const QueueSnapshot();
  QueueEntry? _active;
  ({QueueEntry entry, int? historyLimit})? _manualNext;
  ({bool temporary, String? origin})? _previousOrder;
  int? _lastVisitedId;
  int? _retryId;
  int _detachedNextIndex = 0;
  int _nextId = 0;
  int _selectionRevision = 0;
  int _loadRevision = 0;
  ({
    Future<List<PlaybackTrack>> Function() load,
    PlaybackTrack selected,
    bool? shuffle,
    String? origin,
    QueueSource? source,
  })?
  _retryCollection;
  int _skippedCount = 0;
  PlaybackTrack? _lastSkipped;
  bool _hasQueueState = false;
  bool? _shuffleChoice;
  PlaybackRepeatMode? _repeatChoice;
  bool get _shuffle => _shuffleChoice ?? false;
  PlaybackRepeatMode get _repeat => _repeatChoice ?? PlaybackRepeatMode.off;
  bool _loading = false;
  QueueFailure? _failure;
  bool _exhausted = false;
  bool _visited = false;
  bool _terminalHandled = false;
  bool _retiring = false;
  bool _disposed = false;
  Future<void>? _retirement;

  QueueSnapshot get snapshot => _snapshot;
  bool get isRetiring => _retiring || _disposed || playback.isRetiring;
  bool get canNext => !isRetiring && _nextEntry() != null;
  bool get canPrevious => !isRetiring && _previous != null;
  int? get currentIndex => _indices[_active?.id];

  PlaybackCheckpoint? checkpoint() {
    // Mode changes or a pending collection read cannot replace an unread queue.
    if (_temporary || _previousOrder != null || isRetiring || !_hasQueueState) {
      return null;
    }
    final state = playback.snapshot;
    if (!identical(_active?.track, state.track)) return null;
    return (
      order: _order,
      cursor: PlaybackCursor(
        active: _active,
        position: state.pendingSeek ?? state.position,
        duration: state.duration,
        detachedNext: _upcomingStart,
        shuffle: _shuffle,
        repeat: _repeat,
        history: List.unmodifiable(_history),
        lastVisited: _lastVisitedId,
        priority: List.unmodifiable(_priority),
        listening: _meter.progress,
        origin: _origin,
        source: _source,
      ),
    );
  }

  /// New queue edits win. Mode changes made during startup apply to the
  /// restored queue without displacing the current occurrence or its history.
  bool restore(PlaybackCheckpoint saved) {
    if (isRetiring || _hasQueueState || playback.snapshot.track != null) {
      return false;
    }
    _hasQueueState = true;
    final (:order, :cursor) = saved;
    _entries.addAll(order.entries);
    _baseOrder.addAll(order.baseOrder);
    _order = order;
    _active = cursor.active;
    _origin = cursor.origin;
    _source = _entries.isEmpty ? null : cursor.source;
    _shuffleChoice ??= cursor.shuffle;
    _repeatChoice ??= cursor.repeat;
    _detachedNextIndex = cursor.detachedNext;
    _history.addAll(cursor.history);
    _lastVisitedId = cursor.lastVisited;
    _priority.addAll(cursor.priority);
    _nextId = (_active?.id ?? -1) + 1;
    for (var i = 0; i < _entries.length; i++) {
      final id = _entries[i].id;
      _indices[id] = i;
      _nextId = max(_nextId, id + 1);
    }
    if (_shuffle != cursor.shuffle) {
      _rearrangeUpcoming();
      _reindex();
    }
    if (_active case final entry?) {
      _resuming = true;
      _meter.start(cursor.listening);
      playback.restorePaused(entry.track, cursor.position, cursor.duration);
    }
    _publish();
    return true;
  }

  Future<void> toggleOrRetry() {
    if (isRetiring || snapshot.loading) return Future<void>.value();
    return playback.snapshot.failure == null ? togglePlaying() : retry();
  }

  Future<void> togglePlaying() {
    if (isRetiring) return Future<void>.value();
    if (_resuming &&
        _active != null &&
        !playback.snapshot.playWhenReady &&
        playback.snapshot.phase == PlaybackPhase.paused) {
      return _select(_active!, resume: true);
    }
    return playback.togglePlaying();
  }

  Future<void> playFrom(Duration position) {
    final state = playback.snapshot;
    if (isRetiring || !state.canSeek) return Future<void>.value();
    final seek = playback.seek(position);
    // Submit both intents before yielding. A later pause or track change wins.
    final current = playback.snapshot;
    if (!identical(current.track, state.track) ||
        !current.canControl ||
        current.playWhenReady) {
      return seek;
    }
    return togglePlaying();
  }

  int get _upcomingStart {
    final index = currentIndex;
    return index == null
        ? _detachedNextIndex.clamp(0, _entries.length)
        : index + 1;
  }

  QueueEntry? _entry(int? id) {
    final index = _indices[id];
    return index == null ? null : _entries[index];
  }

  /// Editing or shuffling the queue does not change the list that started it.
  CollectionAction collectionAction(
    QueueSource source, {
    required bool available,
  }) {
    if (isRetiring) return CollectionAction.unavailable;
    if (_loading && _retryCollection?.source == source) {
      return CollectionAction.opening;
    }
    final start = available
        ? CollectionAction.start
        : CollectionAction.unavailable;
    if (source != _source || _active == null || _entries.isEmpty) return start;
    final state = playback.snapshot;
    switch (state.phase) {
      case PlaybackPhase.loading:
        return CollectionAction.opening;
      case PlaybackPhase.completed:
        if (state.pendingSeek == null &&
            !canNext &&
            (_repeat != PlaybackRepeatMode.one || currentIndex == null)) {
          return CollectionAction.replay;
        }
        return CollectionAction.pause;
      case PlaybackPhase.playing:
      case PlaybackPhase.paused:
        return state.playWhenReady
            ? CollectionAction.pause
            : CollectionAction.resume;
      case PlaybackPhase.failed:
        return _exhausted ? start : CollectionAction.resume;
      case PlaybackPhase.idle:
      case PlaybackPhase.closing:
        return start;
    }
  }

  /// Start another listen in the order the user left on screen.
  Future<void> replayQueue() {
    if (isRetiring || _entries.isEmpty || _loading) return Future.value();
    _cancelLoad();
    _history.clear();
    _lastVisitedId = null;
    _failed.clear();
    _failedView = const {};
    return _select(_entries.first);
  }

  Future<void> playCollection(
    Future<List<PlaybackTrack>> Function() load, {
    required PlaybackTrack selected,
    bool? shuffle,
    String? origin,
    QueueSource? source,
  }) async {
    if (isRetiring) return;
    final revision = ++_loadRevision;
    _retryCollection = (
      load: load,
      selected: selected,
      shuffle: shuffle,
      origin: origin,
      source: source,
    );
    _selectionRevision++;
    _terminalHandled = false;
    _loading = true;
    _failure = null;
    _publish();
    if (isRetiring || revision != _loadRevision) return;
    try {
      final tracks = await load();
      if (isRetiring || revision != _loadRevision) return;
      if (tracks.length > QueueSnapshot.maxEntries) throw QueueFailure.limit;
      final index = tracks.indexWhere(
        (track) => selected.id != null
            ? track.id == selected.id
            : track.path == selected.path,
      );
      if (index < 0) throw QueueFailure.load;
      _retryCollection = null;
      if (shuffle != null) _shuffleChoice = shuffle;
      _replace(tracks, origin: origin, source: source);
      if (shuffle == true) {
        // Include every song in the draw, even entries before the starting track.
        _entries.shuffle(_random);
        _reindex();
        await _select(_entries.first);
      } else {
        await _select(_entries[index], rearrange: true);
      }
    } catch (error) {
      if (isRetiring || revision != _loadRevision) return;
      _loading = false;
      _failure = error == QueueFailure.limit
          ? QueueFailure.limit
          : QueueFailure.load;
      if (_failure == QueueFailure.limit) _retryCollection = null;
      _publish();
      _observePlayback();
    }
  }

  Future<void> playTrack(PlaybackTrack track, {bool temporary = false}) {
    if (isRetiring) return Future<void>.value();
    _cancelLoad();
    _replace([track], temporary: temporary);
    return _select(_entries.single);
  }

  Future<void> playEntry(int id) {
    final entry = _entry(id);
    if (isRetiring || entry == null) return Future<void>.value();
    _cancelLoad();
    return _select(entry, resume: _resuming && id == _active?.id);
  }

  Future<void> next() {
    if (isRetiring) return Future<void>.value();
    final pending = _manualNext?.entry;
    final entry = _nextEntry(
      after: pending == null ? null : _indices[pending.id],
    );
    if (entry == null) return Future<void>.value();
    _cancelLoad();
    return _select(entry);
  }

  Future<void> previous() {
    final target = _previous;
    if (isRetiring || target == null) return Future<void>.value();
    _cancelLoad();
    return _select(target.entry, historyLimit: target.keep);
  }

  void _commitPrevious(int? limit) {
    if (limit == null) return;
    while (_history.length > limit) {
      _history.removeLast();
    }
    _lastVisitedId = null;
  }

  Future<void> retry() {
    if (isRetiring || _loading || _failure == QueueFailure.limit) {
      return Future<void>.value();
    }
    final collection = _retryCollection;
    if (_failure == QueueFailure.load && collection != null) {
      return playCollection(
        collection.load,
        selected: collection.selected,
        shuffle: collection.shuffle,
        origin: collection.origin,
        source: collection.source,
      );
    }
    _cancelLoad();
    final entry = _exhausted ? _entry(_retryId) ?? _active : _active;
    if (entry == null) return Future<void>.value();
    _failed.clear();
    _failedView = const {};
    final keepPosition =
        _resuming || playback.snapshot.failure == PlaybackFailure.output;
    return _select(entry, resume: keepPosition && entry.id == _active?.id);
  }

  /// Update all occurrences, including a song removed from the queue that is
  /// still playing. Never redirect playback to a different file at this path.
  void refreshMetadata(
    Map<String, ({String previousKey, PlaybackTrack track})> changes,
  ) {
    if (isRetiring || changes.isEmpty) return;
    QueueEntry updated(QueueEntry entry) {
      final identity = entry.track.identity;
      final change = changes[identity?.key];
      if (change == null ||
          identity?.fileKey != change.previousKey ||
          change.track.path != entry.track.path) {
        return entry;
      }
      return QueueEntry(id: entry.id, track: change.track);
    }

    var changed = false;
    for (var i = 0; i < _entries.length; i++) {
      final entry = updated(_entries[i]);
      if (identical(entry, _entries[i])) continue;
      _entries[i] = entry;
      changed = true;
    }
    if (changed) {
      _order = PlaybackOrder(List.unmodifiable(_entries), _order.baseOrder);
    }
    if (_active case final active?) {
      final replacement = _entry(active.id) ?? updated(active);
      if (!identical(replacement, active)) {
        _active = replacement;
        playback.updateMetadata(active.track, replacement.track);
        changed = true;
      }
    }
    if (changed) _publish();
  }

  void playNext(PlaybackTrack track) => enqueue([track], next: true);
  void append(PlaybackTrack track) => enqueue([track], next: false);

  /// Admit a multi-selection as a unit. Inserting songs one by one would
  /// reverse Play Next and rebuild the entire queue for each song.
  void enqueue(List<PlaybackTrack> tracks, {required bool next}) {
    if (isRetiring || tracks.isEmpty) return;
    if (_entries.length + tracks.length > QueueSnapshot.maxEntries) {
      _failure = QueueFailure.limit;
      _publish();
      return;
    }
    _edit();
    _hasQueueState = true;
    final added = [
      for (final track in tracks) QueueEntry(id: _nextId++, track: track),
    ];
    final index = next ? _upcomingStart : _entries.length;
    final before = index < _entries.length ? _entries[index].id : null;
    final baseIndex = before == null ? -1 : _baseOrder.indexOf(before);
    final ids = added.map((entry) => entry.id);
    _baseOrder.insertAll(baseIndex < 0 ? _baseOrder.length : baseIndex, ids);
    _entries.insertAll(index, added);
    if (next) _priority.addAll(ids);
    _changedOrder();
  }

  void remove(int id) {
    final index = _indices[id];
    if (isRetiring || index == null) return;
    _edit();
    if (_active?.id == id) {
      _detachedNextIndex = index;
    } else if (currentIndex == null && index < _detachedNextIndex) {
      _detachedNextIndex--;
    }
    _entries.removeAt(index);
    _baseOrder.remove(id);
    _priority.remove(id);
    if (_failed.remove(id)) _failedView = Set.unmodifiable(_failed);
    _history.removeWhere((item) => item == id);
    if (_lastVisitedId == id) _lastVisitedId = null;
    _changedOrder();
  }

  void reorder(int oldIndex, int newFinalIndex) {
    if (isRetiring ||
        oldIndex < 0 ||
        oldIndex >= _entries.length ||
        newFinalIndex < 0 ||
        newFinalIndex >= _entries.length ||
        oldIndex == newFinalIndex) {
      return;
    }
    _edit();
    _entries.insert(newFinalIndex, _entries.removeAt(oldIndex));
    _baseOrder
      ..clear()
      ..addAll(_entries.map((entry) => entry.id));
    _priority.clear();
    _changedOrder();
  }

  void clear() {
    if (isRetiring) return;
    _edit();
    _hasQueueState = true;
    _entries.clear();
    _baseOrder.clear();
    _history.clear();
    _priority.clear();
    _failed.clear();
    _failedView = const {};
    _lastVisitedId = null;
    _retryId = null;
    _detachedNextIndex = 0;
    _changedOrder();
  }

  void toggleShuffle() {
    if (isRetiring) return;
    _edit();
    _shuffleChoice = !_shuffle;
    _rearrangeUpcoming();
    _changedOrder();
  }

  void cycleRepeat() {
    if (isRetiring) return;
    _edit();
    _repeatChoice = PlaybackRepeatMode
        .values[(_repeat.index + 1) % PlaybackRepeatMode.values.length];
    _publish();
    _observePlayback();
  }

  void dismissNotice() {
    if (isRetiring) return;
    _skippedCount = 0;
    _lastSkipped = null;
    _publish();
  }

  void _replace(
    List<PlaybackTrack> tracks, {
    bool temporary = false,
    String? origin,
    QueueSource? source,
  }) {
    _hasQueueState = true;
    if (!playback.canTransition) _active = null;
    // A second replacement before handoff still has the same audible source.
    if (_active == null) {
      _previousOrder = null;
    } else {
      _previousOrder ??= (temporary: _temporary, origin: _origin);
    }
    _temporary = temporary;
    _origin = origin;
    _source = source;
    _entries
      ..clear()
      ..addAll(tracks.map((track) => QueueEntry(id: _nextId++, track: track)));
    _baseOrder
      ..clear()
      ..addAll(_entries.map((entry) => entry.id));
    _manualNext = null;
    _history.clear();
    _priority.clear();
    _failed.clear();
    _failedView = const {};
    _lastVisitedId = null;
    _detachedNextIndex = 0;
    _loading = false;
    _reindex();
  }

  Future<void> _select(
    QueueEntry entry, {
    bool automatic = false,
    bool rearrange = false,
    bool resume = false,
    bool allowMix = true,
    int? historyLimit,
  }) {
    _resuming = resume;
    final revision = ++_selectionRevision;
    // Resolve a relocated file only at selection time. The playing source and
    // the order of the user's queue stay independent of catalog refreshes.
    final updated = resolveTrack?.call(entry.track);
    if (updated != null && !identical(updated, entry.track)) {
      if (resume &&
          updated.path == entry.track.path &&
          entry.track.identity?.replacedBy(updated.identity?.fileKey) == true) {
        resume = false;
        _resuming = false;
      }
      entry = QueueEntry(id: entry.id, track: updated);
      final index = _indices[entry.id];
      if (index != null) {
        _entries[index] = entry;
        _order = PlaybackOrder(List.unmodifiable(_entries), _order.baseOrder);
      }
    }
    _manualNext = null;
    if (allowMix &&
        !automatic &&
        !resume &&
        !entry.track.unavailable &&
        _active != null &&
        _active!.id != entry.id &&
        playback.canTransition) {
      _manualNext = (entry: entry, historyLimit: historyLimit);
      _failure = null;
      _skippedCount = 0;
      _lastSkipped = null;
      if (_failed.remove(entry.id)) _failedView = Set.unmodifiable(_failed);
      if (rearrange && _shuffle) {
        _rearrangeUpcoming(after: _indices[entry.id]);
        _reindex();
      }
      _publish();
      return Future.value();
    }
    _commitPrevious(historyLimit);
    _previousOrder = null;
    _active = entry;
    _visited = false;
    _terminalHandled = false;
    _exhausted = false;
    _priority.remove(entry.id);
    if (!automatic) {
      _failure = null;
      _retryId = entry.id;
      _skippedCount = 0;
      _lastSkipped = null;
      if (_failed.remove(entry.id)) _failedView = Set.unmodifiable(_failed);
    }
    if (rearrange && _shuffle) {
      _rearrangeUpcoming();
      _reindex();
    }
    // Submit before notifying queue listeners: a reentrant selection must win.
    final old = playback.snapshot;
    if (!resume ||
        old.duration > Duration.zero && old.position >= old.duration) {
      _meter.start();
    }
    final work = playback.playTrack(entry.track, resume: resume);
    if (revision == _selectionRevision) _publish();
    return work;
  }

  void _observePlayback() {
    if (isRetiring || _active == null) return;
    final state = playback.snapshot;
    if (!identical(state.track, _active!.track)) return;
    if (_manualNext != null && state.pendingSeek != null) {
      _manualNext = null;
      _prepareSuccessor();
    }
    if (_meter.observe(state) case final event?) onListened?.call(event);
    if (state.phase == PlaybackPhase.playing && !_visited) {
      _resuming = false;
      _visited = true;
      final previous = _lastVisitedId;
      if (previous != null &&
          previous != _active!.id &&
          _indices.containsKey(previous)) {
        if (_history.length == PlaybackCursor.historyLimit) {
          _history.removeFirst();
        }
        _history.addLast(previous);
      }
      _lastVisitedId = _active!.id;
      _publish();
    }
    final terminal =
        state.phase == PlaybackPhase.completed ||
        state.phase == PlaybackPhase.failed;
    if (!terminal || state.pendingSeek != null) {
      _terminalHandled = false;
      return;
    }
    if (_terminalHandled || _loading) return;
    _terminalHandled = true;
    final revision = _selectionRevision;
    scheduleMicrotask(() => _advance(revision, state.phase));
  }

  void _advance(int revision, PlaybackPhase phase) {
    if (isRetiring || revision != _selectionRevision || _loading) return;
    final state = playback.snapshot;
    if (state.phase != phase || state.pendingSeek != null) return;
    final active = _active;
    if (active == null || !identical(state.track, active.track)) return;
    final failed = phase == PlaybackPhase.failed;
    if (failed) {
      // A failed attempt to resume must leave the saved song and time intact.
      if (_resuming) {
        _publish();
        return;
      }
      if (state.failure != PlaybackFailure.missingFile &&
          state.failure != PlaybackFailure.invalidMedia) {
        _publish();
        return;
      }
      if (_indices.containsKey(active.id)) {
        _failed.add(active.id);
        _failedView = Set.unmodifiable(_failed);
      }
      _skippedCount++;
      _lastSkipped = active.track;
    }
    final entry =
        !failed && _repeat == PlaybackRepeatMode.one && currentIndex != null
        ? active
        : _nextEntry();
    if (entry == null) {
      if (failed) {
        _exhausted = _entries.isNotEmpty;
        _publish();
      }
      return;
    }
    if (!failed) _retryId = entry.id;
    unawaited(_select(entry, automatic: true));
  }

  QueueEntry? _nextEntry({int? after}) {
    final start = after == null ? _upcomingStart : after + 1;
    for (var i = start; i < _entries.length; i++) {
      if (!_failed.contains(_entries[i].id)) return _entries[i];
    }
    if (_repeat == PlaybackRepeatMode.all) {
      for (var i = 0; i < start; i++) {
        if (!_failed.contains(_entries[i].id)) return _entries[i];
      }
    }
    return null;
  }

  ({QueueEntry entry, int keep})? get _previous {
    // The last visit can precede the active selection while it is still opening.
    for (var i = _history.length; i >= 0; i--) {
      final id = i == _history.length ? _lastVisitedId : _history.elementAt(i);
      if (id == null || id == _active?.id || _failed.contains(id)) continue;
      final entry = _entry(id);
      if (entry != null) return (entry: entry, keep: i);
    }

    // A collection may start in the middle without any earlier visits.
    final start = currentIndex ?? _detachedNextIndex;
    for (var i = start - 1; i >= 0; i--) {
      final entry = _entries[i];
      if (!_failed.contains(entry.id)) return (entry: entry, keep: 0);
    }
    return null;
  }

  void _rearrangeUpcoming({int? after}) {
    final start = after == null ? _upcomingStart : after + 1;
    final upcoming = _entries.sublist(start);
    final pinned = upcoming
        .where((entry) => _priority.contains(entry.id))
        .toList();
    final rest = upcoming
        .where((entry) => !_priority.contains(entry.id))
        .toList();
    if (_shuffle) {
      rest.shuffle(_random);
    } else {
      final ranks = {
        for (var i = 0; i < _baseOrder.length; i++) _baseOrder[i]: i,
      };
      rest.sort((a, b) => ranks[a.id]!.compareTo(ranks[b.id]!));
    }
    _entries.replaceRange(start, _entries.length, [...pinned, ...rest]);
  }

  void _cancelLoad() {
    _loadRevision++;
    _retryCollection = null;
    _loading = false;
  }

  void _edit() {
    _cancelLoad();
    _failure = null;
  }

  void _reindex() {
    _indices.clear();
    for (var i = 0; i < _entries.length; i++) {
      _indices[_entries[i].id] = i;
    }
    _order = PlaybackOrder(
      List.unmodifiable(_entries),
      List.unmodifiable(_baseOrder),
    );
  }

  void _changedOrder() {
    if (_entries.isEmpty) {
      _source = null;
      _exhausted = false;
      // No successor can commit a cleared replacement. Keep the audible
      // song detached, without persisting either side of a temporary play.
      if (_previousOrder case final old?) {
        _origin = old.origin;
        _temporary = _temporary || old.temporary;
        _previousOrder = null;
      }
    }
    _reindex();
    _publish();
    _observePlayback();
  }

  bool _inAlbum(int index, PlaybackTrack track) =>
      (index > 0 && track.continuesAlbum(_entries[index - 1].track)) ||
      (index + 1 < _entries.length &&
          _entries[index + 1].track.continuesAlbum(track));

  PlaybackSuccessor? _candidate(
    QueueEntry active,
    QueueEntry? next, {
    bool manual = false,
  }) {
    if (isRetiring || _loading || next == null) return null;
    final track = resolveTrack?.call(next.track) ?? next.track;
    if (track.unavailable && !manual) return null;
    final index = _indices[next.id];
    return (
      entryId: next.id,
      track: track,
      continuous: next.id == active.id || track.continuesAlbum(active.track),
      manual: manual,
      album: !_shuffle && index != null && _inAlbum(index, track),
    );
  }

  PlaybackSuccessor? _following(PlaybackSuccessor after) {
    final index = _indices[after.entryId];
    if (index == null) return null;
    final active = QueueEntry(id: after.entryId, track: after.track);
    return _candidate(
      active,
      _repeat == PlaybackRepeatMode.one ? active : _nextEntry(after: index),
    );
  }

  void _prepareSuccessor() {
    if (isRetiring || _active == null) return;
    final index = currentIndex;
    final active = _active!;
    if (_manualNext != null && !_indices.containsKey(_manualNext!.entry.id)) {
      _manualNext = null;
    }
    final manual = _manualNext?.entry;
    final next =
        manual ??
        (_repeat == PlaybackRepeatMode.one && index != null
            ? active
            : _nextEntry());
    final album = !_shuffle && index != null && _inAlbum(index, active.track);
    playback.audio.setAlbumPlayback(album);
    final prepared = _candidate(active, next, manual: manual != null);
    playback.prepare(
      prepared,
      (previous) {
        if (prepared != null) _acceptSuccessor(prepared, previous);
      },
      following: _following,
      onDeclined: manual == null
          ? null
          : () {
              if (isRetiring || _manualNext?.entry != manual) return;
              unawaited(
                _select(
                  manual,
                  allowMix: false,
                  historyLimit: _manualNext?.historyLimit,
                ),
              );
            },
    );
  }

  void _acceptSuccessor(PlaybackSuccessor next, PlaybackSnapshot previous) {
    if (isRetiring) return;
    final index = _indices[next.entryId];
    if (index == null) return;
    _commitPrevious(_manualNext?.historyLimit);
    _manualNext = null;
    _previousOrder = null;
    final completed = PlaybackSnapshot(
      track: previous.track,
      duration: previous.duration,
      position: next.manual ? previous.position : previous.duration,
      phase: next.manual ? PlaybackPhase.paused : PlaybackPhase.completed,
    );
    if (_meter.observe(completed) case final event?) onListened?.call(event);
    _meter.start();
    _selectionRevision++;
    final entry = QueueEntry(id: next.entryId, track: next.track);
    if (!identical(_entries[index].track, next.track)) {
      _entries[index] = entry;
      _order = PlaybackOrder(List.unmodifiable(_entries), _order.baseOrder);
    }
    _active = entry;
    _visited = false;
    _terminalHandled = false;
    _resuming = false;
    _exhausted = false;
    _retryId = next.entryId;
    _priority.remove(next.entryId);
    _publish();
  }

  void _publish() {
    if (_disposed) return;
    _snapshot = QueueSnapshot(
      entries: _order.entries,
      currentId: currentIndex == null ? null : _active?.id,
      shuffle: _shuffle,
      repeat: _repeat,
      loading: _loading,
      failure: _failure,
      failedIds: _failedView,
      skippedCount: _skippedCount,
      lastSkipped: _lastSkipped,
      exhausted: _exhausted,
    );
    _prepareSuccessor();
    notifyListeners();
  }

  Future<void> retire() {
    if (_retirement case final retirement?) return retirement;
    final completion = Completer<void>();
    _retirement = completion.future;
    _retiring = true;
    _selectionRevision++;
    _cancelLoad();
    playback.removeListener(_observePlayback);
    catalogChanges?.removeListener(_prepareSuccessor);
    _publish();
    unawaited(_retire(completion));
    return completion.future;
  }

  Future<void> _retire(Completer<void> completion) async {
    try {
      await playback.retire();
      completion.complete();
    } catch (error, stack) {
      _retirement = null;
      completion.completeError(error, stack);
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _selectionRevision++;
    _cancelLoad();
    playback.removeListener(_observePlayback);
    super.dispose();
  }
}
