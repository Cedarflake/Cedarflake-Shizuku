import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart' as mpv;

import '../../application/ports/playback_backend.dart';
import '../../domain/playback_state.dart';
import '../files/local_audio_resources.dart';
import '../files/local_playback_file.dart';

/// Mirrors only the next occurrence selected by PlaybackSession. The native
/// playlist never owns shuffle, repeat, history or recovery policy.
class MpvPreparedQueue {
  MpvPreparedQueue(this._player, this._handoff, this._fail);

  final mpv.Player _player;
  final void Function(PlaybackSuccessor?) _handoff;
  final void Function(PlaybackFailure) _fail;
  PlaybackSuccessor? _requested;
  bool _deferred = false;
  int _revision = 0;
  int? _queued;
  bool _prefetch = false;
  bool _prune = false;
  bool _dirty = false;
  bool _seeking = false;
  bool _closed = false;
  Future<void>? _work;
  Future<void>? _stopping;
  Timer? _boundary;

  // END_FILE precedes the incoming file's position, duration and first
  // restart. Do not attribute samples from that interval to the old track.
  bool get crossing => _boundary != null || _stopping != null;
  bool get transitioning => crossing || _started;

  Future<void> prepare(PlaybackSuccessor? next, {bool defer = false}) {
    if (_closed || _stopping != null) {
      return _work ?? Future.value();
    }
    if (next == _requested) {
      // A preference change cannot cancel an occurrence mpv already started.
      if (defer == _deferred || transitioning) {
        return _work ?? Future.value();
      }
    } else {
      _requested = next;
      _revision++;
      if (_boundary != null) return _fallback();
    }
    _deferred = defer;
    return _schedule();
  }

  bool get _started =>
      _queued != null &&
      _player.state.playback.playlist.current?.extras?['shizuku'] == _queued;

  Future<void> _schedule() {
    _dirty = true;
    return _work ??= Future.microtask(_drain);
  }

  Future<void> _drain() async {
    try {
      while (_dirty && !_closed && !crossing) {
        _dirty = false;
        try {
          await _sync(_revision, _requested);
        } catch (error) {
          debugPrint(
            'Unable to prepare native successor: ${error.runtimeType}',
          );
          if (_queued == _revision && transitioning) return;
          // Preparation is optional. Leave the current song playing. If
          // mpv accepted a failed append, prune it before another attempt.
          _queued = null;
          if (_prune && !_closed) {
            try {
              await _clear();
            } catch (_) {
              // A late advance to a stale token is rejected at END_FILE.
            }
          }
        }
      }
    } finally {
      _work = null;
    }
  }

  Future<void> _clear() async {
    await _player.clearPlaylist(keepCurrent: true);
    // END_FILE may race playlist-clear. The current entry survives that
    // command, so retain its token until restart confirms the handoff.
    if (_queued == _revision && transitioning) return;
    _queued = null;
    _prune = false;
  }

  Future<void> _sync(int revision, PlaybackSuccessor? next) async {
    bool stale() =>
        _closed || revision != _revision || crossing || _seeking || _deferred;
    if (_queued == revision && (!_deferred || _started)) return;
    if (_prune) await _clear();
    if (next == null ||
        stale() ||
        next.track.unavailable ||
        !canPrepareAudio()) {
      return;
    }
    final uri = await localPlaybackUri(
      next.track.path,
      expectedKey: next.track.identity?.fileKey,
    );
    if (stale()) return;
    if (!_prefetch) {
      if (_player.state.settings.gapless != mpv.Gapless.weak) {
        await _player.setGapless(mpv.Gapless.weak);
      }
      if (stale()) return;
      await _player.setPrefetchPlaylist(true);
      _prefetch = true;
    }
    if (stale()) return;
    final state = _player.state.playback;
    if (state.eofReached || state.completed || !canPrepareAudio()) return;
    // Repeating the same queue occurrence still needs a new token. mpv
    // retains extras by native entry ID even for identical file URIs.
    _queued = revision;
    _prune = true;
    await _player.add(mpv.Media(uri, extras: {'shizuku': revision}));
  }

  void ended() {
    if (_closed || _stopping != null || !_prefetch) return;
    if (_deferred && _queued == null) return;
    if (_queued != _revision || _seeking || _boundary != null) {
      unawaited(_fallback());
      return;
    }
    _boundary = Timer(const Duration(seconds: 10), _fallback);
  }

  void restarted() {
    if (_closed || _boundary == null) return;
    final next = _requested;
    final current = _player.state.playback.playlist.current;
    if (next == null || current?.extras?['shizuku'] != _revision) {
      unawaited(_fallback());
      return;
    }
    _boundary!.cancel();
    _boundary = null;
    _requested = null;
    _deferred = false;
    _queued = null;
    _revision++;
    unawaited(_schedule());
    _handoff(next);
  }

  // A failed or cancelled load may have replaced the original native entry.
  // Stop it and let the session select its current successor from scratch.
  Future<void> _fallback() {
    _boundary?.cancel();
    _boundary = null;
    _queued = null;
    _requested = null;
    _deferred = false;
    _revision++;
    return _stopping ??= _stop();
  }

  Future<void> _stop() async {
    try {
      await _player.stop();
    } catch (_) {
      if (!_closed) _fail(PlaybackFailure.operation);
      return;
    }
    if (!_closed && !_seeking) _handoff(null);
  }

  Future<bool> beginSeek() async {
    _seeking = true;
    _revision++;
    if (_boundary != null) await _fallback();
    if (_prune && _stopping == null) await _schedule();
    if (_stopping == null) return false;
    await _stopping;
    _stopping = null;
    _prune = false;
    return true;
  }

  void finishSeek() {
    _seeking = false;
    if (_requested != null && !_closed) unawaited(_schedule());
  }

  Future<void> close() async {
    _closed = true;
    _boundary?.cancel();
    await _work;
    await _stopping;
  }
}
