import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../domain/playback_state.dart';
import '../../domain/wave_calibration.dart';
import '../playback_controller.dart';
import '../ports/wave_output.dart';

abstract interface class CalibrationAudio {
  Stream<Duration> get positions;
  Future<void> start(double volume);
  void cancelStart();
  Future<void> close();
}

enum CalibrationIssue { muted, unavailable, inconsistent }

class WaveCalibrationSession extends ChangeNotifier {
  WaveCalibrationSession(
    this._playback,
    this._create,
    this.device,
    this._delayMs,
  ) {
    _playback.addListener(_checkPlayback);
  }

  final PlaybackController _playback;
  final CalibrationAudio Function() _create;
  final WaveOutput device;
  final position = ValueNotifier(Duration.zero);
  final _sinceReport = Stopwatch();
  final _samples = BeatSamples();
  int get taps => _samples.count;
  int _delayMs;
  int get delayMs => _delayMs;
  bool _tapping = false;
  bool get tapping => _tapping;
  CalibrationIssue? _issue;
  CalibrationIssue? get issue => _issue;
  CalibrationAudio? _audio;
  StreamSubscription<Duration>? _positions;
  PlaybackTrack? _paused;
  Future<void>? _work;
  Future<void>? _closing;
  bool _failed = false;
  bool get closed => _closing != null;
  bool get busy => _work != null;
  bool get playing => _audio != null && !_failed;

  void adjust(int value) {
    if (closed) return;
    _delayMs = value.clamp(0, maxWaveDelayMs);
    notifyListeners();
  }

  void _checkPlayback() {
    final state = _playback.snapshot;
    if (_paused != null &&
        (!identical(state.track, _paused) ||
            state.playWhenReady ||
            state.phase == PlaybackPhase.failed ||
            state.phase == PlaybackPhase.completed)) {
      _paused = null;
    }
    if (!closed && _audio != null && state.playWhenReady) {
      unawaited(finish(resume: false));
    }
  }

  bool _previewOnly = false;
  bool _followAfterMute = false;
  void previewWhenMuted() {
    if (closed || busy || _issue != CalibrationIssue.muted) return;
    _previewOnly = true;
    _tapping = _followAfterMute;
    _run(_start);
  }

  void togglePreview() {
    if (busy || closed) return;
    _run(playing ? _stop : _start);
  }

  void followBeat() {
    if (busy || closed) return;
    _samples.reset();
    _tapping = true;
    _issue = null;
    if (!playing) {
      _run(_start);
    } else {
      notifyListeners();
    }
  }

  void back() {
    if (closed) return;
    _tapping = false;
    _issue = null;
    notifyListeners();
  }

  Duration? get samplePosition =>
      _sinceReport.isRunning && _sinceReport.elapsedMilliseconds <= 200
      ? position.value + _sinceReport.elapsed
      : null;

  void tap([Duration? pressed]) {
    if (!_tapping || !playing || closed || busy) return;
    final time = pressed ?? samplePosition;
    if (time == null) return;
    _samples.add(time);
    if (_samples.complete) {
      final suggested = _samples.suggestedMs;
      if (suggested == null) {
        _samples.reset();
        _issue = CalibrationIssue.inconsistent;
      } else {
        _delayMs = suggested;
        _tapping = false;
      }
    } else {
      _issue = null;
    }
    notifyListeners();
  }

  void _run(Future<void> Function() operation) {
    _work = operation().whenComplete(() {
      _work = null;
      if (!closed) notifyListeners();
    });
    notifyListeners();
  }

  Future<void> _start() async {
    _issue = null;
    final state = _playback.snapshot;
    if ((state.volume == 0 && !_previewOnly) ||
        state.phase == PlaybackPhase.loading) {
      _followAfterMute = _tapping;
      _issue = state.volume == 0 && !_previewOnly
          ? CalibrationIssue.muted
          : CalibrationIssue.unavailable;
      _tapping = false;
      return;
    }
    if (state.playWhenReady && state.canControl) {
      _paused = state.track;
      await _playback.togglePlaying();
    }
    if (closed) return;
    if (_playback.snapshot.playWhenReady) {
      _tapping = false;
      _issue = CalibrationIssue.unavailable;
      return;
    }
    try {
      final audio = _audio = _create();
      _failed = false;
      _positions = audio.positions.listen(
        (time) {
          if (closed || time == position.value) return;
          _sinceReport
            ..reset()
            ..start();
          position.value = time;
        },
        onError: (Object _) {
          if (closed || _audio != audio) return;
          _failed = true;
          if (!busy) _run(_fail);
        },
      );
      await audio
          .start(state.volume == 0 ? _playback.previewVolume : state.volume)
          .timeout(const Duration(seconds: 8));
      if (_failed) await _fail();
    } catch (_) {
      await _fail();
    }
  }

  Future<void> _fail() async {
    _issue = CalibrationIssue.unavailable;
    _tapping = false;
    await _stop();
  }

  Future<void> _stop() async {
    final audio = _audio;
    _audio = null;
    _sinceReport.stop();
    await _positions?.cancel();
    _positions = null;
    try {
      await audio?.close();
    } catch (_) {
      _issue = CalibrationIssue.unavailable;
    }
    position.value = Duration.zero;
  }

  Future<void> finish({bool resume = true}) {
    // Shutdown can join an ordinary dismissal while audio is still closing.
    if (!resume) _paused = null;
    if (_closing case final closing?) return closing;
    final completion = Completer<void>();
    _closing = completion.future;
    completion.complete(_finish());
    notifyListeners();
    return completion.future;
  }

  Future<void> _finish() async {
    try {
      _audio?.cancelStart();
      await _work;
      await _stop();
    } finally {
      _playback.removeListener(_checkPlayback);
    }
    final state = _playback.snapshot;
    if (!_playback.isRetiring &&
        _paused != null &&
        identical(state.track, _paused) &&
        !state.playWhenReady &&
        state.canControl &&
        state.phase != PlaybackPhase.completed) {
      await _playback.togglePlaying();
    }
  }

  @override
  void dispose() {
    position.dispose();
    super.dispose();
  }
}
