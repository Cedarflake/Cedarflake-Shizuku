import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../domain/listening_progress.dart';
import '../domain/playback_checkpoint.dart';
import '../domain/playback_queue.dart';
import '../domain/playback_schedule.dart';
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
       _queue = PlaybackSchedule(random ?? Random()) {
    playback.addListener(_observePlayback);
    catalogChanges?.addListener(_prepareSuccessor);
  }

  final PlaybackController playback;
  final PlaybackSchedule _queue;
  final ListeningMeter _meter;
  final ValueChanged<ListeningEvent>? onListened;
  final Listenable? catalogChanges;
  final PlaybackTrack Function(PlaybackTrack track)? resolveTrack;
  bool _temporary = false;
  String? _origin;
  String? get origin => _origin;
  QueueSource? _source;
  QueueSource? get source => _source;

  bool get changingTrack =>
      !_loading &&
      _queue.lastVisited != null &&
      !_resuming &&
      playback.snapshot.phase == PlaybackPhase.loading;
  bool _resuming = false;
  bool _pausedBeforeFailure = false;
  QueueSnapshot _snapshot = const QueueSnapshot();
  ({QueueEntry entry, PreviousCursor? previous})? _manualNext;
  ({bool temporary, String? origin})? _previousOrder;
  int? _retryId;
  int? _previousFrom;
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
  final _skipped = <int>{};
  PlaybackTrack? _lastSkipped;
  bool _hasQueueState = false;
  bool _loading = false;
  QueueFailure? _failure;
  bool _exhausted = false;
  bool _playbackFailed = false;
  bool _terminalHandled = false;
  bool _retiring = false;
  bool _disposed = false;
  Future<void>? _retirement;

  QueueSnapshot get snapshot => _snapshot;
  bool get isRetiring => _retiring || _disposed || playback.isRetiring;
  bool get canNext => !isRetiring && _queue.next() != null;
  bool get canPrevious => !isRetiring && _queue.previous() != null;
  int? get currentIndex => _queue.currentIndex;

  PlaybackCheckpoint? checkpoint() {
    // After a cancelled handoff the outgoing song can be saved detached.
    // Retain its original source for a later Clear, and never save auditions.
    final previous = _previousOrder;
    if (_temporary ||
        isRetiring ||
        !_hasQueueState ||
        previous != null && (_manualNext != null || previous.temporary)) {
      return null;
    }
    final state = playback.snapshot;
    if (!identical(_queue.active?.track, state.track)) return null;
    return (
      order: _queue.order,
      cursor: PlaybackCursor(
        active: _queue.active,
        position: state.pendingSeek ?? state.position,
        duration: state.duration,
        detachedNext: _queue.upcomingStart,
        shuffle: _queue.shuffle,
        repeat: _queue.repeat,
        history: _queue.history,
        lastVisited: _queue.lastVisited,
        priority: _queue.priority,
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
    _queue.restore(saved);
    final cursor = saved.cursor;
    _origin = cursor.origin;
    _source = _queue.entries.isEmpty ? null : cursor.source;
    if (_queue.active case final entry?) {
      _resuming = true;
      _meter.start(cursor.listening);
      playback.restorePaused(entry.track, cursor.position, cursor.duration);
    }
    _publish();
    return true;
  }

  Future<void> toggleOrRetry() {
    if (isRetiring || snapshot.loading) return Future<void>.value();
    final state = playback.snapshot;
    if (state.phase == PlaybackPhase.loading) {
      return playback.setPlayOnOpen(!state.playWhenReady);
    }
    return state.failure == null ? togglePlaying() : retry();
  }

  Future<void> togglePlaying() {
    if (isRetiring) return Future<void>.value();
    if (_resuming &&
        _queue.active != null &&
        !playback.snapshot.playWhenReady &&
        playback.snapshot.phase == PlaybackPhase.paused) {
      return _select(_queue.active!, resume: true);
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
    if (source != _source || _queue.active == null || _queue.entries.isEmpty) {
      return start;
    }
    final state = playback.snapshot;
    switch (state.phase) {
      case PlaybackPhase.loading:
        return CollectionAction.opening;
      case PlaybackPhase.completed:
        if (state.pendingSeek == null &&
            !canNext &&
            (_queue.repeat != PlaybackRepeatMode.one || currentIndex == null)) {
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
    if (isRetiring || _queue.entries.isEmpty || _loading) return Future.value();
    _cancelLoad();
    _queue.resetVisits();
    return _select(_queue.entries.first);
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
      _replace(tracks, origin: origin, source: source, shuffle: shuffle);
      await _select(
        _queue.entries[shuffle == true ? 0 : index],
        rearrange: shuffle != true,
      );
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
    return _select(_queue.entries.single);
  }

  Future<void> playEntry(int id) {
    final entry = _queue.entryById(id);
    if (isRetiring || entry == null) return Future<void>.value();
    _cancelLoad();
    return _select(entry, resume: _resuming && id == _queue.active?.id);
  }

  Future<void> next() => _navigate();

  Future<void> previous() => _navigate(backwards: true);

  // Resolve availability only when traversing. Offline entries stay in the
  // queue and a returning drive is eligible on the very next request.
  Future<void> _navigate({bool backwards = false, PlaybackPhase? terminal}) {
    if (isRetiring) return Future.value();
    final failed = terminal == PlaybackPhase.failed;
    final automatic = terminal != null;
    final skipped = <int>{};
    PlaybackTrack? last;
    bool available(QueueEntry entry) {
      final track = resolveTrack?.call(entry.track) ?? entry.track;
      if (!track.unavailable) return true;
      if (skipped.add(entry.id) &&
          (!automatic || !_skipped.contains(entry.id))) {
        last = track;
      }
      return false;
    }

    QueueEntry? entry;
    PreviousCursor? previous;
    if (backwards) {
      final target = _queue.previous(
        fromId: failed ? _previousFrom : null,
        accept: available,
      );
      entry = target?.entry;
      previous = target?.cursor;
    } else if (terminal == PlaybackPhase.completed) {
      entry = _queue.successorOf(_queue.active!, accept: available);
    } else {
      final pending = automatic ? null : _manualNext?.entry;
      entry = _queue.next(
        after: pending == null ? null : _queue.indexOf(pending.id),
        accept: available,
      );
    }
    // If all candidates are offline, probe one to preserve the usual stopped
    // state and its explicit retry. A failed probe must not open the rest.
    if (entry == null && !failed && skipped.isNotEmpty) {
      entry = _queue.entryById(skipped.first);
      if (backwards) previous = _queue.previous()?.cursor;
      skipped.clear();
    }
    if (!automatic) {
      if (entry == null) return Future.value();
      _cancelLoad();
      _clearSkipNotice(entry.id);
    }
    if (skipped.isNotEmpty) {
      _skipped.addAll(skipped);
      if (last != null) _lastSkipped = last;
    }
    if (entry == null) {
      if (failed) {
        _exhausted = _queue.entries.isNotEmpty;
        _publish();
      }
      return Future.value();
    }
    if (automatic && !failed) _retryId = entry.id;
    return _select(
      entry,
      automatic: automatic,
      previous: previous,
      navigating: true,
    );
  }

  Future<void> retryCollection() {
    final collection = _retryCollection;
    if (isRetiring ||
        _loading ||
        _failure != QueueFailure.load ||
        collection == null) {
      return Future<void>.value();
    }
    return playCollection(
      collection.load,
      selected: collection.selected,
      shuffle: collection.shuffle,
      origin: collection.origin,
      source: collection.source,
    );
  }

  Future<void> retry() {
    if (isRetiring || _loading || playback.snapshot.failure == null) {
      return Future<void>.value();
    }
    _cancelLoad();
    final entry = _exhausted
        ? _queue.entryById(_retryId) ?? _queue.active
        : _queue.active;
    if (entry == null) return Future<void>.value();
    _queue.clearFailures();
    final keepPosition =
        _resuming ||
        _pausedBeforeFailure ||
        playback.snapshot.failure == PlaybackFailure.output;
    return _select(
      entry,
      resume: keepPosition && entry.id == _queue.active?.id,
    );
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

    final previous = _queue.active;
    if (!_queue.refreshMetadata(updated)) return;
    final active = _queue.active;
    if (previous != null && active != null && !identical(active, previous)) {
      playback.updateMetadata(previous.track, active.track);
    }
    _publish();
  }

  void playNext(PlaybackTrack track) => enqueue([track], next: true);
  void append(PlaybackTrack track) => enqueue([track], next: false);

  /// Admit a multi-selection as a unit. Inserting songs one by one would
  /// reverse Play Next and rebuild the entire queue for each song.
  void enqueue(List<PlaybackTrack> tracks, {required bool next}) {
    if (isRetiring || tracks.isEmpty) return;
    if (_queue.entries.length + tracks.length > QueueSnapshot.maxEntries) {
      _failure = QueueFailure.limit;
      _publish();
      return;
    }
    _edit();
    _hasQueueState = true;
    _queue.enqueue(tracks, next: next);
    _changedOrder();
  }

  void remove(int id) {
    if (isRetiring || !_queue.remove(id)) return;
    _edit();
    _changedOrder();
  }

  void reorder(int oldIndex, int newFinalIndex) {
    if (isRetiring || !_queue.reorder(oldIndex, newFinalIndex)) return;
    _edit();
    _changedOrder();
  }

  void clear() {
    if (isRetiring) return;
    _edit();
    _hasQueueState = true;
    _queue.clear();
    _retryId = null;
    _changedOrder();
  }

  void toggleShuffle() {
    if (isRetiring) return;
    _edit();
    _queue.toggleShuffle();
    _changedOrder();
  }

  void cycleRepeat() {
    if (isRetiring) return;
    _edit();
    _queue.cycleRepeat();
    _publish();
    _observePlayback();
  }

  void dismissNotice() {
    if (isRetiring) return;
    if (!_loading && _failure != null) {
      _failure = null;
      _retryCollection = null;
    }
    _skipped.clear();
    _lastSkipped = null;
    _publish();
  }

  void _replace(
    List<PlaybackTrack> tracks, {
    bool temporary = false,
    String? origin,
    QueueSource? source,
    bool? shuffle,
  }) {
    _hasQueueState = true;
    _queue.replace(
      tracks,
      keepActive: playback.canTransition,
      shuffle: shuffle,
    );
    // A second replacement before handoff still has the same audible source.
    if (_queue.active == null) {
      _previousOrder = null;
    } else {
      _previousOrder ??= (temporary: _temporary, origin: _origin);
    }
    _temporary = temporary;
    _origin = origin;
    _source = source;
    _manualNext = null;
    _loading = false;
  }

  void _activate(QueueEntry entry, {int? historyLimit, bool resume = false}) {
    _queue.activate(entry, historyLimit: historyLimit);
    _previousOrder = null;
    _resuming = resume;
    _terminalHandled = false;
    _exhausted = false;
  }

  void _clearSkipNotice(int entryId) {
    _failure = null;
    _skipped.clear();
    _lastSkipped = null;
    _queue.unmarkFailed(entryId);
  }

  Future<void> _select(
    QueueEntry entry, {
    bool navigating = false,
    bool automatic = false,
    bool rearrange = false,
    bool resume = false,
    bool allowMix = true,
    PreviousCursor? previous,
  }) {
    final revision = ++_selectionRevision;
    // Resolve a relocated file only at selection time. The playing source and
    // the order of the user's queue stay independent of catalog refreshes.
    final updated = resolveTrack?.call(entry.track);
    if (updated != null && !identical(updated, entry.track)) {
      if (resume &&
          updated.path == entry.track.path &&
          entry.track.identity?.replacedBy(updated.identity?.fileKey) == true) {
        resume = false;
      }
      entry = QueueEntry(id: entry.id, track: updated);
      _queue.updateEntry(entry);
    }
    _manualNext = null;
    if (!automatic && !navigating) _clearSkipNotice(entry.id);
    if (allowMix &&
        !automatic &&
        !resume &&
        !entry.track.unavailable &&
        _queue.active != null &&
        _queue.active!.id != entry.id &&
        playback.canTransition) {
      _manualNext = (entry: entry, previous: previous);
      _resuming = false;
      if (rearrange) _queue.shuffleAfter(index: _queue.indexOf(entry.id));
      _publish();
      return Future.value();
    }
    _previousFrom = previous?.fromId;
    _activate(entry, historyLimit: previous?.keep, resume: resume);
    if (!automatic) _retryId = entry.id;
    if (rearrange) _queue.shuffleAfter();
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
    if (isRetiring || _queue.active == null) return;
    final state = playback.snapshot;
    if (!identical(state.track, _queue.active!.track)) return;
    // A new playback failure supersedes an older collection notice. A later
    // collection request can still fail while that same song awaits retry.
    if (!_playbackFailed &&
        state.failure != null &&
        !_loading &&
        _failure != null) {
      _failure = null;
      _retryCollection = null;
    }
    _playbackFailed = state.failure != null;
    // A failure clears playWhenReady. Keep the last intent even if a pause
    // came during a device change or before the backend acknowledged it.
    if (!_playbackFailed) _pausedBeforeFailure = !state.playWhenReady;
    if (_manualNext != null && state.pendingSeek != null) {
      _manualNext = null;
      _prepareSuccessor();
    }
    if (_meter.observe(state) case final event?) onListened?.call(event);
    if (state.phase == PlaybackPhase.playing && _queue.markPlaying()) {
      _previousFrom = null;
      _resuming = false;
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
    final active = _queue.active;
    if (active == null || !identical(state.track, active.track)) return;
    final failed = phase == PlaybackPhase.failed;
    if (failed) {
      if (_resuming || _pausedBeforeFailure) {
        _publish();
        return;
      }
      if (state.failure != PlaybackFailure.missingFile &&
          state.failure != PlaybackFailure.invalidMedia) {
        _publish();
        return;
      }
      _queue.markFailed(active.id);
      _skipped.add(active.id);
      _lastSkipped = active.track;
    }
    unawaited(
      _navigate(backwards: failed && _previousFrom != null, terminal: phase),
    );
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

  void _changedOrder() {
    if (_queue.entries.isEmpty) {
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
    _publish();
    _observePlayback();
  }

  bool _inAlbum(int index, PlaybackTrack track) =>
      (index > 0 && track.continuesAlbum(_queue.entries[index - 1].track)) ||
      (index + 1 < _queue.entries.length &&
          _queue.entries[index + 1].track.continuesAlbum(track));

  PlaybackSuccessor? _candidate(
    QueueEntry active,
    QueueEntry? next, {
    bool manual = false,
  }) {
    if (isRetiring || _loading || next == null) return null;
    final track = resolveTrack?.call(next.track) ?? next.track;
    if (track.unavailable && !manual) return null;
    final index = _queue.indexOf(next.id);
    return (
      entryId: next.id,
      track: track,
      continuous: next.id == active.id || track.continuesAlbum(active.track),
      manual: manual,
      album: !_queue.shuffle && index != null && _inAlbum(index, track),
    );
  }

  PlaybackSuccessor? _following(PlaybackSuccessor after) {
    if (_queue.indexOf(after.entryId) == null) return null;
    final active = QueueEntry(id: after.entryId, track: after.track);
    return _candidate(active, _queue.successorOf(active));
  }

  void _prepareSuccessor() {
    if (isRetiring || _queue.active == null) return;
    final index = currentIndex;
    final active = _queue.active!;
    if (_manualNext != null && _queue.indexOf(_manualNext!.entry.id) == null) {
      _manualNext = null;
    }
    final manual = _manualNext?.entry;
    final next = manual ?? _queue.successorOf(active);
    final album =
        !_queue.shuffle && index != null && _inAlbum(index, active.track);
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
                  previous: _manualNext?.previous,
                  navigating: true,
                ),
              );
            },
    );
  }

  void _acceptSuccessor(PlaybackSuccessor next, PlaybackSnapshot previous) {
    if (isRetiring) return;
    if (_queue.indexOf(next.entryId) == null) return;
    final historyLimit = _manualNext?.previous?.keep;
    _manualNext = null;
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
    _queue.updateEntry(entry);
    _activate(entry, historyLimit: historyLimit);
    _retryId = next.entryId;
    _publish();
  }

  void _publish() {
    if (_disposed) return;
    _snapshot = QueueSnapshot(
      entries: _queue.entries,
      currentId: currentIndex == null ? null : _queue.active?.id,
      shuffle: _queue.shuffle,
      repeat: _queue.repeat,
      loading: _loading,
      failure: _failure,
      failedIds: _queue.failedIds,
      skippedCount: _skipped.length,
      lastSkipped: _lastSkipped,
      exhausted: _exhausted,
    );
    _prepareSuccessor();
    notifyListeners();
  }

  void _detach() {
    if (_retiring) return;
    _retiring = true;
    _selectionRevision++;
    _cancelLoad();
    playback.removeListener(_observePlayback);
    catalogChanges?.removeListener(_prepareSuccessor);
  }

  Future<void> retire() {
    if (_retirement case final retirement?) return retirement;
    final completion = Completer<void>();
    _retirement = completion.future;
    _detach();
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
    _detach();
    super.dispose();
  }
}
