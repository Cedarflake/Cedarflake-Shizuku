import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:mpv_audio_kit/mpv_audio_kit.dart' as mpv;

import '../../application/playback_audio.dart';
import '../../application/playback_backend.dart';
import '../../domain/playback_dynamics.dart';
import '../../domain/playback_state.dart';
import '../mpv_audio_processing.dart';
import 'mix_input.dart';
import 'mix_worker.dart';
import 'playback_mixer.dart';

final class _Boundary {
  _Boundary(this.entry, this.frame, MixBlock block)
    : token = block.token,
      origin = frame - block.cursor,
      length = block.length;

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
  Completer<void>? _room;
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
  int _origin = 0;
  int _clock = 0;
  int _fed = 0;
  int _primeThrough = 0;
  int _length = 0;

  bool get ready => !_closed && _opening == null && _source != null;
  bool get canTransition => ready && (!_finished || _pending.isNotEmpty);
  Duration get position => mixTime(math.max(0, _clock - _origin));

  MixOptions get _mixOptions => (
    rate: _options.rate,
    fade: _options.crossfade,
    gain: replayGainMode(_options.loudness),
  );

  void configure(PlaybackOptions options) {
    final previous = _mixOptions;
    final automatic = _options.automaticGain;
    final timingChanged =
        _options.rate != options.rate ||
        _options.preservePitch != options.preservePitch;
    final deviceChanged =
        _options.selectedId != options.selectedId ||
        _options.effectiveId != options.effectiveId;
    _options = options;
    if (timingChanged || deviceChanged) {
      // Replacing the output needs fresh samples. A rebuilt tempo filter can
      // also consume a full input window before the output clock advances.
      _primeThrough = _fed + (timingChanged ? _runningLimit : 0);
    }
    if (previous != _mixOptions) _worker?.configure(_mixOptions);
    if (timingChanged || deviceChanged || previous != _mixOptions) _wake();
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
    _clock = _fed = _primeThrough = 0;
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
    _pump = _feed(revision, worker, sink, first);
    if (_playing) await _player.play();
  }

  void _finishPlayback() {
    _finished = true;
    _playing = false;
    _emit(
      const PlaybackUpdate(completed: true, playing: false, buffering: false),
    );
  }

  Future<void> _feed(
    int revision,
    MixWorker worker,
    mpv.PcmSource sink,
    MixBlock first,
  ) async {
    try {
      MixBlock? block = first;
      while (revision == _epoch && !sink.isDone) {
        if (block == null) {
          _finished = true;
          await sink.close();
          await worker.close();
          return;
        }
        if (!_acceptBlock(block)) {
          // A block was in transit when the next occurrence changed.
          unawaited(_recover());
          return;
        }
        sink.add(Uint8List.sublistView(block.samples));
        _fed += block.samples.length ~/ 2;
        await sink.ready;
        if (revision != _epoch || sink.isDone) return;
        // One time update is not one block of credit, especially below 1x.
        // Recheck the actual queued duration on every wakeup.
        while (_fed - _clock > _bufferLimit) {
          await _waitForRoom(sink);
          if (revision != _epoch || sink.isDone) return;
        }
        block = await worker.read();
      }
    } catch (error) {
      if (revision == _epoch) _fail(error);
    }
  }

  bool _acceptBlock(MixBlock block) {
    if (block.blending != null && block.blending != _requestId) return false;
    _blending = block.blending;
    if (block.token != _rendered) {
      final entry = _next;
      if (block.token != _requestId || entry == null) return false;
      _pending.add(_Boundary(entry, _fed, block));
      _next = null;
      // The audible cursor may be behind the entire following clip. Ask
      // the session for one more occurrence before declaring the stream done.
      if (block.length - block.cursor <= mixRate && _pending.length < 32) {
        _next = _following?.call(entry);
        if (_next != null) {
          _requestId++;
          _prepare();
        }
      }
    } else if (block.length > 0) {
      if (_pending.isNotEmpty) {
        _pending.last.length = block.length;
      } else if (block.length != _length) {
        _length = block.length;
        _emit(PlaybackUpdate(duration: mixTime(_length)));
      }
    }
    return true;
  }

  int get _runningLimit => (mixRate * math.max(.1, _options.rate * .16)).ceil();

  int get _primeLimit => (mixRate * math.max(.4, _options.rate * .35)).ceil();

  int get _bufferLimit => _clock <= _primeThrough ? _primeLimit : _runningLimit;

  Future<void> _waitForRoom(mpv.PcmSource sink) async {
    final room = _room = Completer<void>();
    Timer? check;
    if (_playing && _fed - _clock < _primeLimit) {
      // The tempo filter can drain the input before the next position event.
      // Check native demand halfway through the normal lead. Grant at most
      // the startup buffer, without synthesizing a playback timestamp.
      final interval = mixTime(_runningLimit) * (.5 / _options.rate);
      check = Timer(interval, () {
        if (_playing && !sink.isDone && sink.buffered == Duration.zero) {
          _primeThrough = _clock;
        }
        _wake();
      });
    }
    try {
      await room.future;
    } finally {
      check?.cancel();
    }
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

  void _wake() {
    _room?.complete();
    _room = null;
  }

  void onPosition(Duration pts) {
    if (!ready) return;
    final next = mixFrames(pts).clamp(_clock, _fed);
    if (next > _clock) {
      _clock = next;
      _wake();
    }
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
    _wake();
    await _opening;
    if (_closed) return;
    if (value) {
      await _player.play();
    } else {
      await _player.pause();
    }
  }

  Future<void> _retireSource() async {
    _wake();
    final source = _source;
    _source = null;
    try {
      // An abort on a live entry schedules playlist-next. Complete stop
      // before installing a replacement so that cut cannot skip the new PCM.
      if (source != null && !_closed) await _player.stop();
    } finally {
      source?.abort();
      await _worker?.close();
      await _pump;
      _pump = null;
      _worker = null;
    }
  }

  Future<void> close() async {
    _closed = true;
    _delivery?.cancel();
    _epoch++;
    _wake();
    await _worker?.close();
    // Open errors belong to the command that triggered them. The native
    // player and subscriptions must still be released after a failed open.
    await _opening?.catchError((Object _) {});
    await _retireSource();
  }
}
