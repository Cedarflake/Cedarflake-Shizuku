import 'dart:collection';
import 'dart:math';

import 'playback_checkpoint.dart';
import 'playback_queue.dart';
import 'playback_state.dart';

/// Trim the visit history on activation. If that file fails to open, resume
/// the backwards search at the same cursor for a visit, or before the failed
/// occurrence for a step through the displayed order.
typedef PreviousCursor = ({int keep, int fromId});

/// The displayed order and the cursor share occurrence IDs, even when two
/// entries use the very same file. Preparing a successor does not visit it.
final class PlaybackSchedule {
  PlaybackSchedule(this._random);

  final Random _random;
  final _entries = <QueueEntry>[];
  final _baseOrder = <int>[];
  final _indices = <int, int>{};
  final _failed = <int>{};
  final _priority = <int>{};
  final _history = ListQueue<int>();
  PlaybackOrder _order = const PlaybackOrder([], []);
  QueueEntry? _active;
  int _nextId = 0;
  int _detachedNextIndex = 0;
  int? _lastVisitedId;
  bool _visited = false;
  bool? _shuffleChoice;
  PlaybackRepeatMode? _repeatChoice;
  Set<int> _failedView = const {};

  PlaybackOrder get order => _order;
  List<QueueEntry> get entries => _order.entries;
  QueueEntry? get active => _active;
  int? get currentIndex => _indices[_active?.id];
  int? indexOf(int id) => _indices[id];
  bool get shuffle => _shuffleChoice ?? false;
  PlaybackRepeatMode get repeat => _repeatChoice ?? PlaybackRepeatMode.off;
  int? get lastVisited => _lastVisitedId;
  List<int> get history => List.unmodifiable(_history);
  List<int> get priority => List.unmodifiable(_priority);
  Set<int> get failedIds => _failedView;

  int get upcomingStart {
    final index = currentIndex;
    return index == null
        ? _detachedNextIndex.clamp(0, _entries.length)
        : index + 1;
  }

  QueueEntry? entryById(int? id) {
    final index = _indices[id];
    return index == null ? null : _entries[index];
  }

  void restore(PlaybackCheckpoint saved) {
    final (:order, :cursor) = saved;
    _entries.addAll(order.entries);
    _baseOrder.addAll(order.baseOrder);
    _order = order;
    _active = cursor.active;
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
    if (shuffle != cursor.shuffle) {
      _rearrangeUpcoming();
      _reindex();
    }
  }

  void replace(
    List<PlaybackTrack> tracks, {
    required bool keepActive,
    bool? shuffle,
  }) {
    if (!keepActive) _active = null;
    if (shuffle != null) _shuffleChoice = shuffle;
    _entries
      ..clear()
      ..addAll(tracks.map((track) => QueueEntry(id: _nextId++, track: track)));
    _baseOrder
      ..clear()
      ..addAll(_entries.map((entry) => entry.id));
    _reset();
    if (shuffle == true) _entries.shuffle(_random);
    _reindex();
  }

  void _reset() {
    _priority.clear();
    _detachedNextIndex = 0;
    resetVisits();
  }

  void resetVisits() {
    _history.clear();
    _lastVisitedId = null;
    clearFailures();
  }

  void clearFailures() {
    _failed.clear();
    _failedView = const {};
  }

  void markFailed(int id) {
    if (_indices.containsKey(id) && _failed.add(id)) {
      _failedView = Set.unmodifiable(_failed);
    }
  }

  void unmarkFailed(int id) {
    if (_failed.remove(id)) _failedView = Set.unmodifiable(_failed);
  }

  void activate(QueueEntry entry, {int? historyLimit}) {
    if (historyLimit != null) {
      while (_history.length > historyLimit) {
        _history.removeLast();
      }
      _lastVisitedId = null;
    }
    _active = entry;
    _visited = false;
    _priority.remove(entry.id);
  }

  /// Add the preceding occurrence only when the new one actually starts.
  bool markPlaying() {
    final active = _active;
    if (_visited || active == null) return false;
    _visited = true;
    final previous = _lastVisitedId;
    if (previous != null &&
        previous != active.id &&
        _indices.containsKey(previous)) {
      if (_history.length == PlaybackCursor.historyLimit) {
        _history.removeFirst();
      }
      _history.addLast(previous);
    }
    _lastVisitedId = active.id;
    return true;
  }

  void updateEntry(QueueEntry entry) {
    final index = _indices[entry.id];
    if (index == null || identical(_entries[index].track, entry.track)) return;
    _entries[index] = entry;
    _order = PlaybackOrder(List.unmodifiable(_entries), _order.baseOrder);
  }

  bool refreshMetadata(QueueEntry Function(QueueEntry) updated) {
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
      final replacement = entryById(active.id) ?? updated(active);
      if (!identical(replacement, active)) {
        _active = replacement;
        changed = true;
      }
    }
    return changed;
  }

  void enqueue(List<PlaybackTrack> tracks, {required bool next}) {
    final added = [
      for (final track in tracks) QueueEntry(id: _nextId++, track: track),
    ];
    final index = next ? upcomingStart : _entries.length;
    final before = index < _entries.length ? _entries[index].id : null;
    final baseIndex = before == null ? -1 : _baseOrder.indexOf(before);
    final ids = added.map((entry) => entry.id);
    _baseOrder.insertAll(baseIndex < 0 ? _baseOrder.length : baseIndex, ids);
    _entries.insertAll(index, added);
    if (next) _priority.addAll(ids);
    _reindex();
  }

  bool remove(int id) {
    final index = _indices[id];
    if (index == null) return false;
    if (_active?.id == id) {
      _detachedNextIndex = index;
    } else if (currentIndex == null && index < _detachedNextIndex) {
      _detachedNextIndex--;
    }
    _entries.removeAt(index);
    _baseOrder.remove(id);
    _priority.remove(id);
    unmarkFailed(id);
    _history.removeWhere((item) => item == id);
    if (_lastVisitedId == id) _lastVisitedId = null;
    _reindex();
    return true;
  }

  bool reorder(int oldIndex, int newFinalIndex) {
    if (oldIndex < 0 ||
        oldIndex >= _entries.length ||
        newFinalIndex < 0 ||
        newFinalIndex >= _entries.length ||
        oldIndex == newFinalIndex) {
      return false;
    }
    _entries.insert(newFinalIndex, _entries.removeAt(oldIndex));
    _baseOrder
      ..clear()
      ..addAll(_entries.map((entry) => entry.id));
    _priority.clear();
    _reindex();
    return true;
  }

  void clear() {
    _entries.clear();
    _baseOrder.clear();
    _reset();
    _reindex();
  }

  void toggleShuffle() {
    _shuffleChoice = !shuffle;
    _rearrangeUpcoming();
    _reindex();
  }

  void shuffleAfter({int? index}) {
    if (!shuffle) return;
    _rearrangeUpcoming(after: index);
    _reindex();
  }

  void cycleRepeat() {
    _repeatChoice = PlaybackRepeatMode
        .values[(repeat.index + 1) % PlaybackRepeatMode.values.length];
  }

  /// Repeat one applies to completion and prefetch, never to an explicit Next
  /// or to skipping a failed item.
  QueueEntry? successorOf(
    QueueEntry entry, {
    bool Function(QueueEntry)? accept,
  }) {
    final index = indexOf(entry.id);
    if (repeat == PlaybackRepeatMode.one && index != null) return entry;
    return next(after: index, accept: accept);
  }

  QueueEntry? next({int? after, bool Function(QueueEntry)? accept}) {
    final start = after == null ? upcomingStart : after + 1;
    final end =
        _entries.length + (repeat == PlaybackRepeatMode.all ? start : 0);
    for (var i = start; i < end; i++) {
      final entry = _entries[i % _entries.length];
      if (!_failed.contains(entry.id) && (accept == null || accept(entry))) {
        return entry;
      }
    }
    return null;
  }

  ({QueueEntry entry, PreviousCursor cursor})? previous({
    int? fromId,
    bool Function(QueueEntry)? accept,
  }) {
    // The last visit can precede the active selection while it is still opening.
    for (var i = _history.length; i >= 0; i--) {
      final id = i == _history.length ? _lastVisitedId : _history.elementAt(i);
      if (id == null || id == _active?.id || _failed.contains(id)) continue;
      final entry = entryById(id);
      if (entry != null && (accept == null || accept(entry))) {
        return (
          entry: entry,
          cursor: (keep: i, fromId: fromId ?? _active?.id ?? id),
        );
      }
    }

    // A collection may start in the middle without any earlier visits.
    final start = _indices[fromId] ?? currentIndex ?? _detachedNextIndex;
    for (var i = start - 1; i >= 0; i--) {
      final entry = _entries[i];
      if (!_failed.contains(entry.id) && (accept == null || accept(entry))) {
        return (entry: entry, cursor: (keep: 0, fromId: entry.id));
      }
    }
    return null;
  }

  void _rearrangeUpcoming({int? after}) {
    final start = after == null ? upcomingStart : after + 1;
    final upcoming = _entries.sublist(start);
    final pinned = upcoming
        .where((entry) => _priority.contains(entry.id))
        .toList();
    final rest = upcoming
        .where((entry) => !_priority.contains(entry.id))
        .toList();
    if (shuffle) {
      rest.shuffle(_random);
    } else {
      final ranks = {
        for (var i = 0; i < _baseOrder.length; i++) _baseOrder[i]: i,
      };
      rest.sort((a, b) => ranks[a.id]!.compareTo(ranks[b.id]!));
    }
    _entries.replaceRange(start, _entries.length, [...pinned, ...rest]);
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
}
