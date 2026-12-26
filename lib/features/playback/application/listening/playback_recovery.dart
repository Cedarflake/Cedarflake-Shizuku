import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../domain/playback_checkpoint.dart';
import '../../domain/playback_state.dart';
import '../playback_session.dart';

abstract interface class PlaybackResumeStore {
  Future<PlaybackCheckpoint?> readPlayback();
  Future<void> savePlayback(PlaybackCursor cursor, {PlaybackOrder? order});
}

/// Owns the only checkpoint writer. A slow write retains just the newest
/// pending snapshot, including the last regular one before an Explorer open.
class PlaybackRecovery {
  PlaybackRecovery(this.session) {
    session.addListener(capture);
    session.playback.addListener(_observeClock);
  }

  final PlaybackSession session;
  PlaybackResumeStore? _store;
  PlaybackOrder? _writtenOrder;
  PlaybackCheckpoint? _pending;
  Future<void>? _writing;
  Future<void>? _connecting;
  Future<bool>? _closing;
  Timer? _timer;
  bool _restoring = false;
  bool _closed = false;
  bool _playing = false;
  bool _seeking = false;
  Duration? _pausedPosition;

  Future<void> connect(PlaybackResumeStore store) =>
      _connecting = _connect(store);

  Future<void> _connect(PlaybackResumeStore store) async {
    if (_closed) return;
    _store = null;
    await _writing;
    _writtenOrder = null;
    try {
      final saved = await store.readPlayback();
      if (!_closed && saved != null) {
        _restoring = true;
        if (session.restore(saved)) _writtenOrder = saved.order;
      }
    } catch (error) {
      debugPrint('Playback restore unavailable: ${error.runtimeType}');
    } finally {
      _restoring = false;
    }
    if (_closed && _pending == null) return;
    _store = store;
    _scheduleWrite();
  }

  void _observeClock() {
    if (_closed || _restoring || session.isRetiring) return;
    final state = session.playback.snapshot;
    final playing = state.phase == PlaybackPhase.playing && state.playWhenReady;
    final seeking = state.pendingSeek != null;
    final paused = state.phase == PlaybackPhase.paused ? state.position : null;
    if (playing != _playing ||
        seeking != _seeking ||
        paused != _pausedPosition) {
      _pausedPosition = paused;
      _playing = playing;
      _seeking = seeking;
      capture();
    }
    if (playing) {
      _timer ??= Timer(const Duration(seconds: 5), capture);
    }
  }

  void capture() {
    if (_closed || _restoring) return;
    _timer?.cancel();
    _timer = null;
    final saved = session.checkpoint();
    if (saved == null) return;
    _pending = saved;
    _scheduleWrite();
  }

  void _scheduleWrite() {
    if (_writing != null || _store == null || _pending == null) return;
    _writing = Future<void>.microtask(_drain);
  }

  Future<void> _drain() async {
    try {
      while (_pending != null && _store != null) {
        final saved = _pending!;
        _pending = null;
        final changed = !identical(_writtenOrder, saved.order);
        try {
          await _store!.savePlayback(
            saved.cursor,
            order: changed ? saved.order : null,
          );
          _writtenOrder = saved.order;
        } catch (error) {
          // Keep the previous transaction intact and retry on the next event.
          debugPrint('Playback checkpoint unavailable: ${error.runtimeType}');
          if (_pending == null) {
            _pending = saved;
            break;
          }
        }
      }
    } finally {
      _writing = null;
    }
  }

  Future<bool> close() => _closing ??= _close();

  Future<bool> _close() async {
    capture();
    _closed = true;
    session.removeListener(capture);
    session.playback.removeListener(_observeClock);
    _timer?.cancel();
    if (_pending != null) await _connecting;
    await _writing;
    // One final attempt for a rejected transaction. A persistent storage
    // failure must not prevent the user from closing the window.
    if (_pending != null && _store != null) {
      _scheduleWrite();
      await _writing;
    }
    final saved = _pending == null;
    if (!saved) debugPrint('Could not save the last playback position.');
    _store = null;
    _pending = null;
    _writtenOrder = null;
    return saved;
  }
}
