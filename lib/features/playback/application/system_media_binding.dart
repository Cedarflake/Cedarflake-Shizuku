import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/playback_queue.dart';
import '../domain/playback_state.dart';
import 'listening/listening_controller.dart';
import 'playback_session.dart';

sealed class SystemMediaCommand {
  const SystemMediaCommand();
}

enum SystemMediaAction implements SystemMediaCommand {
  play,
  pause,
  toggle,
  previous,
  next,
}

final class SystemMediaSeek extends SystemMediaCommand {
  const SystemMediaSeek(this.position);

  final Duration position;
}

final class SystemMediaSeekBy extends SystemMediaCommand {
  const SystemMediaSeekBy(this.offset);
  final Duration offset;
}

final class SystemMediaRate extends SystemMediaCommand {
  const SystemMediaRate(this.rate);
  final double rate;
}

typedef SystemMediaState = ({
  String title,
  String? artist,
  String? album,
  Uint8List? artwork,
  String? artworkPath,
  Duration position,
  Duration duration,
  double rate,
  bool playing,
  bool actualPlaying,
  bool seek,
  bool buffering,
  bool seekable,
  bool hasPrevious,
  bool hasNext,
  bool shuffle,
  PlaybackRepeatMode repeat,
});

abstract interface class SystemMedia {
  Future<void> publish(
    SystemMediaState state, {
    required ValueChanged<SystemMediaCommand> onCommand,
    required bool Function() isCurrent,
  });

  Future<void> clear();
}

/// Retains a single system session across backend replacement and paused restore.
class SystemMediaBinding {
  SystemMediaBinding(this._session, this._listening, this._media) {
    _session.addListener(_changed);
    _session.playback.addListener(_changed);
    _listening.addListener(_changed);
    _changed();
  }

  final PlaybackSession _session;
  final ListeningController _listening;
  final SystemMedia _media;
  Record? _last;
  int _publishedSeeks = 0;
  Future<void>? _work;
  Future<void>? _retirement;
  Timer? _retry;
  bool _dirty = false;
  bool _closed = false;

  void _changed() {
    if (_closed) return;
    _dirty = true;
    // The track, queue and artwork listeners can fire in the same turn.
    _work ??= Future<void>.microtask(_drain).whenComplete(() {
      _work = null;
      if (_dirty && !_closed) _changed();
    });
  }

  Future<void> _drain() async {
    while (_dirty && !_closed) {
      _dirty = false;
      try {
        await _publish();
      } catch (error) {
        _last = null;
        debugPrint('System media update unavailable: $error');
        // A paused restore may never emit another tick. Retry on the same
        // cadence as the timeline, even when the shell is temporarily down.
        if (!_closed &&
            !_session.isRetiring &&
            _session.playback.snapshot.track != null) {
          _retry ??= Timer(const Duration(seconds: 5), () {
            _retry = null;
            _changed();
          });
        }
      }
    }
  }

  Future<void> _publish() async {
    final state = _session.playback.snapshot;
    final track = state.track;
    if (track == null || _session.isRetiring) {
      _retry?.cancel();
      _retry = null;
      _last = null;
      await _media.clear();
      return;
    }
    if (_retry != null) return;
    final details = _listening.details;
    final queue = _session.snapshot;
    final position = state.pendingSeek ?? state.position;
    // Windows extrapolates while playing. Refresh about every five seconds
    // and send precise anchors immediately on seeks, pauses and resumes.
    final key = (
      track,
      details,
      queue,
      state.phase,
      state.playWhenReady,
      state.buffering,
      state.canSeek,
      state.duration,
      state.rate,
      state.pendingSeek,
      state.completedSeeks,
      state.playWhenReady ? position.inSeconds ~/ 5 : position.inMicroseconds,
    );
    if (key == _last) return;
    _last = key;
    await _media.publish(
      (
        title: details.title ?? track.title,
        artist: details.artist ?? track.artist,
        album: details.album ?? track.album,
        artwork: details.artwork,
        artworkPath: track.artworkPath,
        position: position,
        rate: state.rate,
        duration: state.duration > Duration.zero
            ? state.duration
            : track.measuredDuration ?? Duration.zero,
        playing: state.playWhenReady,
        actualPlaying:
            state.phase == PlaybackPhase.playing &&
            !state.buffering &&
            state.pendingSeek == null,
        seek:
            state.completedSeeks != _publishedSeeks &&
            state.pendingSeek == null,
        buffering: state.phase == PlaybackPhase.loading || state.buffering,
        seekable: state.canSeek,
        hasPrevious: _session.canPrevious,
        hasNext: _session.canNext,
        shuffle: queue.shuffle,
        repeat: queue.repeat,
      ),
      onCommand: _dispatch,
      isCurrent: () =>
          !_closed &&
          !_session.isRetiring &&
          identical(_session.playback.snapshot.track, track),
    );
    if (state.pendingSeek == null) _publishedSeeks = state.completedSeeks;
  }

  void _dispatch(SystemMediaCommand command) {
    if (_closed || _session.isRetiring) return;
    final state = _session.playback.snapshot;
    if (state.track == null) return;
    switch (command) {
      case SystemMediaAction.next:
        unawaited(_session.next());
      case SystemMediaAction.previous:
        unawaited(_session.previous());
      case SystemMediaSeek(:final position):
        unawaited(_session.playback.seek(position));
      case SystemMediaSeekBy(:final offset):
        unawaited(_session.playback.seekBy(offset));
      case SystemMediaRate(:final rate):
        _session.playback.audio.setRate(rate);
      case SystemMediaAction.play:
      case SystemMediaAction.pause:
      case SystemMediaAction.toggle:
        if (command == SystemMediaAction.play && state.playWhenReady ||
            command == SystemMediaAction.pause && !state.playWhenReady) {
          return;
        }
        unawaited(_session.toggleOrRetry());
    }
  }

  Future<void> retire() => _retirement ??= _retire();

  Future<void> _retire() async {
    _closed = true;
    _retry?.cancel();
    _retry = null;
    _session.removeListener(_changed);
    _session.playback.removeListener(_changed);
    _listening.removeListener(_changed);
    await _work;
    _last = null;
    try {
      await _media.clear();
    } catch (error) {
      debugPrint('Unable to release system media controls: $error');
    }
  }
}
