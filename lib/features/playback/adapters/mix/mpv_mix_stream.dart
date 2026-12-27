import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:mpv_audio_kit/mpv_audio_kit.dart' as mpv;

import '../../application/audio/playback_audio.dart';
import '../../application/ports/playback_backend.dart';
import '../../domain/playback_dynamics.dart';
import '../../domain/playback_state.dart';
import '../mpv/mpv_audio_processing.dart';
import 'mix_input.dart';
import 'mix_worker.dart';
import 'playback_mixer.dart' show MixOptions;

final class _Boundary {
  _Boundary(this.entry, MixMarker marker)
    : token = marker.token,
      frame = marker.frame,
      origin = marker.frame - marker.cursor,
      length = marker.length;

  PlaybackSuccessor entry;
  final int token;
  final int frame;
  final int origin;
  int length;
}

/// A single timed mpv output. The PCM producer can be several blocks ahead,
/// so only the output clock may move the public queue cursor.
final class MpvMixStream {
  MpvMixStream(this._player, this._options, this._emit, this._resetAnalysis);

  final mpv.Player _player;
  PlaybackOptions _options;
  final void Function(PlaybackUpdate) _emit;
  final void Function() _resetAnalysis;
  MixWorker? _worker;
  mpv.PcmSource? _source;
  Future<void>? _pump;
  Future<void>? _opening;
  bool _closed = false;
  bool _finished = false;
  bool _playing = false;
  int _epoch = 0;

  late PlaybackTrack _track;
  int _token = 0;
  int _requestId = 0;
  PlaybackSuccessor? _next;
  SuccessorLookup? _following;
  // A few short clips can fit inside one hardware buffer. Keep only their
  // timestamps and validated occurrences here, never their sample blocks.
  final _pending = ListQueue<_Boundary>();
  int get _rendered => _pending.isEmpty ? _token : _pending.last.token;
  Timer? _delivery;
  bool _ended = false;
  int? _blending;
  int? _overlapEnd = 0;
  int _origin = 0;
  int _clock = 0;
  int _fed = 0;
  int _length = 0;

  bool get ready => !_closed && _opening == null && _source != null;
  bool get canTransition => ready && (!_finished || _pending.isNotEmpty);
  bool get transitioning =>
      _pending.isNotEmpty || _overlapEnd == null || _clock < _overlapEnd!;
  Duration get position => mixTime(math.max(0, _clock - _origin));

  MixOptions get _mixOptions => (
    rate: _options.rate,
    fade: _options.crossfade,
    gain: replayGainMode(_options.loudness),
  );

  void configure(PlaybackOptions options) {
    final previous = _mixOptions;
    final automatic = _options.automaticGain;
    _options = options;
    if (previous != _mixOptions) _worker?.configure(_mixOptions);
    if (previous.gain != _mixOptions.gain ||
        automatic != options.automaticGain) {
      _prepare();
    }
  }

  static bool _matches(PlaybackSuccessor? a, PlaybackSuccessor? b) =>
      a != null &&
      b != null &&
      a.entryId == b.entryId &&
      a.track.path == b.track.path;

  Future<void> prepare(
    PlaybackSuccessor? next, {
    SuccessorLookup? following,
  }) async {
    if (_closed) return;
    _following = following;
    var candidate = next;
    for (final boundary in _pending) {
      if (!_matches(boundary.entry, candidate)) {
        // A removed or reordered occurrence has already reached the output.
        // Discard its samples and reopen only what is currently audible.
        _pending.clear();
        _next = next;
        _requestId++;
        await _recover();
        return;
      }
      boundary.entry = candidate!;
      candidate = following?.call(candidate);
    }
    if (candidate == _next) return;
    final same = _matches(candidate, _next);
    _next = candidate;
    if (!same) _requestId++;
    if (!same && _blending != null) {
      await _recover();
    } else if (_finished && candidate?.manual == true && _pending.isEmpty) {
      _emit(PlaybackUpdate(rejected: candidate));
    } else {
      _prepare();
    }
  }

  void _prepare() {
    final next = _next;
    _worker?.prepare(
      _rendered,
      next == null
          ? null
          : (
              token: _requestId,
              track: next.track,
              continuous: next.continuous,
              manual: next.manual,
              gain: _options.automaticGain
                  ? (next.album ? mpv.ReplayGain.album : mpv.ReplayGain.track)
                  : replayGainMode(_options.loudness),
            ),
    );
  }

  Future<void> open(PlaybackTrack track, {Duration start = Duration.zero}) {
    _track = track;
    return seek(start);
  }

  Future<void> seek(Duration offset) async {
    while (_opening != null) {
      await _opening;
    }
    if (_closed) return;
    final revision = ++_epoch;
    _delivery?.cancel();
    _delivery = null;
    if (_pending.isNotEmpty) {
      _next = _pending.first.entry;
      _requestId++;
      _pending.clear();
    }
    _blending = null;
    _overlapEnd = 0;
    try {
      await (_opening = _replace(revision, offset));
    } finally {
      _opening = null;
    }
  }

  Future<void> _replace(int revision, Duration offset) async {
    await _retireSource();
    if (_closed) return;
    _resetAnalysis();
    _ended = false;
    _finished = false;
    _token = 0;
    _clock = _fed = 0;
    _origin = -mixFrames(offset);
    if (_length > 0 && -_origin >= _length) {
      _finishPlayback();
      return;
    }
    final worker = _worker = await MixWorker.open(_track, offset, _mixOptions, (
      id,
    ) {
      if (revision != _epoch || id != _requestId) return;
      final rejected = _next;
      _next = null;
      if (rejected?.manual == true) _emit(PlaybackUpdate(rejected: rejected));
    });
    if (_closed) return;
    _prepare();
    final first = await worker.read();
    if (_closed) return;
    if (first == null) {
      await worker.close();
      if (_closed) return;
      if (offset > Duration.zero && _length > 0) {
        _finishPlayback();
        return;
      }
      throw const PlaybackBackendException(PlaybackFailure.invalidMedia);
    }
    _length = first.length;
    final sink = _source = await _player.openPcmStream(
      const mpv.PcmFormat(
        sampleRate: mixRate,
        channels: 2,
        encoding: mpv.PcmEncoding.f32le,
      ),
      maxBuffered: const Duration(seconds: 1),
      lowLatency: true,
      play: false,
    );
    if (_closed) return;
    _emit(
      PlaybackUpdate(
        duration: mixTime(_length),
        position: offset,
        sampleRate: mixRate,
        seekable: true,
        completed: false,
      ),
    );
    worker.setPlaying(_playing);
    _pump = _feed(revision, worker, sink);
    if (_playing) await _player.play();
  }

  void _finishPlayback() {
    _finished = true;
    _playing = false;
    _emit(
      const PlaybackUpdate(completed: true, playing: false, buffering: false),
    );
  }

  Future<void> _feed(int revision, MixWorker worker, mpv.PcmSource sink) async {
    try {
      await for (final marker in worker.feed(sink.takeWorkerWriter())) {
        if (revision != _epoch || sink.isDone) return;
        if (!_acceptMarker(marker)) {
          // The queue changed after the worker began rendering the transition.
          unawaited(_recover());
          return;
        }
        if (_pending.isNotEmpty && _clock >= _pending.first.frame) {
          _publishClock();
        }
      }
      if (revision != _epoch || sink.isDone) return;
      _fed = worker.writtenFrames;
      _finished = true;
      await sink.close();
      await worker.close();
    } catch (error) {
      if (revision == _epoch) _fail(error);
    }
  }

  bool _acceptMarker(MixMarker marker) {
    if (marker.blending != null && marker.blending != _requestId) return false;
    _blending = marker.blending;
    // At equal gain the displayed song changes, but the tail is still audible.
    // Keep a paused mix intact until the output clock passes the last block.
    if (marker.overlapping) {
      _overlapEnd = null;
    } else {
      _overlapEnd ??= marker.frame;
    }
    if (marker.token != _rendered) {
      final entry = _next;
      if (marker.token != _requestId || entry == null) return false;
      _pending.add(_Boundary(entry, marker));
      _next = null;
      // The audible cursor may be behind the entire following clip. Ask
      // the session for one more occurrence before declaring the stream done.
      if (marker.requestNext) {
        if (_pending.length < 32) _next = _following?.call(entry);
        if (_next != null) _requestId++;
        _prepare();
      }
    } else if (marker.length > 0) {
      if (_pending.isNotEmpty) {
        _pending.last.length = marker.length;
      } else if (marker.length != _length) {
        _length = marker.length;
        _emit(PlaybackUpdate(duration: mixTime(_length)));
      }
    }
    return true;
  }

  Future<void> _recover() async {
    try {
      await seek(position);
    } catch (error) {
      if (!_closed) _fail(error);
    }
  }

  void _fail(Object error) {
    _emit(
      PlaybackUpdate(
        failure: error is PlaybackBackendException
            ? error.failure
            : PlaybackFailure.operation,
      ),
    );
  }

  void onPosition(Duration pts) {
    if (!ready) return;
    final next = mixFrames(pts);
    _clock = math.max(_clock, _finished ? math.min(next, _fed) : next);
    _publishClock();
  }

  void _publishClock() {
    if (_delivery != null || !ready) return;
    if (_pending.isNotEmpty && _clock >= _pending.first.frame) {
      final handoff = _pending.removeFirst();
      _token = handoff.token;
      _origin = handoff.origin;
      _length = handoff.length;
      _track = handoff.entry.track;
      _emit(
        PlaybackUpdate(
          advanced: handoff.entry,
          position: mixTime(math.min(_length, _clock - _origin)),
          duration: mixTime(_length),
          sampleRate: mixRate,
          seekable: true,
          completed: false,
          playing: _playing,
          buffering: false,
        ),
      );
      // Deliver consecutive markers in order. The session must validate the
      // next occurrence before its own handoff can be published.
      if (_pending.isNotEmpty || _ended) {
        _delivery = Timer(Duration.zero, () {
          _delivery = null;
          _publishClock();
        });
      }
    } else if (_ended) {
      _finishPlayback();
    } else {
      _emit(PlaybackUpdate(position: position));
    }
  }

  // The analyzer sees a continuous mixed waveform, including the crossover.
  // Only its published position follows the current track's timeline.
  PlaybackDynamics remap(PlaybackDynamics signal) => PlaybackDynamics(
    levelDb: signal.levelDb,
    features: signal.features,
    accent: signal.accent,
    generation: signal.generation,
    position: signal.position - mixTime(_origin),
  );

  void completed() {
    if (!ready || !_finished || _ended) return;
    _ended = true;
    onPosition(mixTime(_fed));
  }

  Future<void> setPlaying(bool value) async {
    _playing = value;
    _worker?.setPlaying(value);
    await _opening;
    if (_closed) return;
    if (value) {
      await _player.play();
    } else {
      await _player.pause();
    }
  }

  Future<void> _retireSource() async {
    final source = _source;
    _source = null;
    // Stop the only native writer before releasing its borrowed buffer.
    await _worker?.close();
    try {
      // An abort on a live entry schedules playlist-next. Complete stop
      // before installing a replacement so that cut cannot skip the new PCM.
      if (source != null && !_closed) await _player.stop();
    } finally {
      source?.abort();
      await _pump;
      _pump = null;
      _worker = null;
    }
  }

  Future<void> close() async {
    _closed = true;
    _delivery?.cancel();
    _epoch++;
    await _worker?.close();
    // Open errors belong to the command that triggered them. The native
    // player and subscriptions must still be released after a failed open.
    await _opening?.catchError((Object _) {});
    await _retireSource();
  }
}
