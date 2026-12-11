import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:mpv_audio_kit/mpv_audio_kit.dart' as mpv;

import '../domain/playback_dynamics.dart';
import 'mpv_motion_features.dart';

class MpvPlaybackDynamics {
  MpvPlaybackDynamics(Stream<mpv.PcmFrame> frames) {
    _workerMessages = _messages.listen(_onWorkerMessage);
    _started = _start(frames);
  }

  final _output = StreamController<PlaybackDynamics>.broadcast();
  final _messages = ReceivePort();
  final _exited = Completer<void>();
  late final StreamSubscription<Object?> _workerMessages;
  late final Future<void> _started;
  StreamSubscription<mpv.PcmFrame>? _source;
  SendPort? _worker;
  _AnalysisRequest? _active;
  _AnalysisRequest? _pending;
  Duration? _lastPosition;
  Duration? _lastDispatchedPosition;
  int? _lastSampleRate, _lastChannels;
  int _generation = 0;
  int _sequence = 0;
  bool _closing = false;
  Future<void>? _closeFuture;

  Stream<PlaybackDynamics> get stream => _output.stream;

  void reset() {
    if (_closing) return;
    _generation++;
    _pending = null;
    _lastPosition = null;
    _lastDispatchedPosition = null;
    _lastSampleRate = _lastChannels = null;
  }

  Future<void> _start(Stream<mpv.PcmFrame> frames) async {
    var spawned = false;
    try {
      await Isolate.spawn(
        _analyzeFrames,
        _messages.sendPort,
        onExit: _messages.sendPort,
        onError: _messages.sendPort,
        errorsAreFatal: true,
        debugName: 'playback-dynamics',
      );
      spawned = true;
      if (_closing) return;
      _source = frames.listen(
        _onFrame,
        onError: (Object error, StackTrace stack) => unawaited(close()),
        onDone: () => unawaited(close()),
        cancelOnError: true,
      );
    } catch (_) {
      if (!spawned && !_exited.isCompleted) _exited.complete();
      unawaited(close());
    }
  }

  void _onFrame(mpv.PcmFrame frame) {
    if (_closing ||
        frame.sampleRate <= 0 ||
        frame.channels <= 0 ||
        frame.channels > 8 ||
        frame.samples.isEmpty ||
        frame.samples.length % frame.channels != 0 ||
        frame.samplesPerChannel > 4096) {
      return;
    }
    final previous = _lastPosition;
    final formatChanged =
        _lastSampleRate != null &&
        (_lastSampleRate != frame.sampleRate ||
            _lastChannels != frame.channels);
    if (previous != null) {
      final elapsed = frame.timestamp - previous;
      if (elapsed == Duration.zero && !formatChanged) return;
      if (formatChanged ||
          elapsed.isNegative ||
          elapsed > _frameGapLimit(frame)) {
        _generation++;
        _lastDispatchedPosition = null;
      }
    }
    _lastSampleRate = frame.sampleRate;
    _lastChannels = frame.channels;
    _lastPosition = frame.timestamp;
    _pending = _AnalysisRequest(_generation, ++_sequence, frame);
    _dispatch();
  }

  void _onWorkerMessage(Object? message) {
    switch (message) {
      case SendPort():
        _worker = message;
        if (_closing) {
          message.send(null);
        } else {
          _dispatch();
        }
      case _AnalysisReply():
        if (_active?.sequence != message.sequence) return;
        _active = null;
        final value = message.value;
        final newest = _lastPosition;
        if (!_closing &&
            message.generation == _generation &&
            value != null &&
            newest != null &&
            newest - value.position <= _continuityLimit) {
          _output.add(value);
        }
        _dispatch();
      case null:
        if (!_exited.isCompleted) _exited.complete();
        unawaited(close());
      default:
        // Fatal worker errors retire analysis without touching playback.
        unawaited(close());
    }
  }

  void _dispatch() {
    final worker = _worker;
    final pending = _pending;
    if (_closing || worker == null || _active != null || pending == null) {
      return;
    }
    _pending = null;
    var request = pending;
    final previous = _lastDispatchedPosition;
    if (previous != null &&
        pending.frame.timestamp - previous > _frameGapLimit(pending.frame)) {
      _generation++;
      request = _AnalysisRequest(_generation, pending.sequence, pending.frame);
    }
    _lastDispatchedPosition = pending.frame.timestamp;
    _active = request;
    worker.send(request);
  }

  Future<void> close() => _closeFuture ??= _close();

  Future<void> _close() async {
    _closing = true;
    _generation++;
    _pending = null;
    try {
      await _source?.cancel();
    } catch (_) {
      // Retire the worker even when the upstream tap cannot cancel cleanly.
    }
    await _started;
    _worker?.send(null);
    await _exited.future;
    await _workerMessages.cancel();
    _messages.close();
    _worker = null;
    _active = null;
    await _output.close();
  }
}

const _continuityLimit = Duration(milliseconds: 250);
Duration _frameGapLimit(mpv.PcmFrame frame) => Duration(
  microseconds:
      (frame.samplesPerChannel *
                  Duration.microsecondsPerSecond ~/
                  frame.sampleRate +
              2000)
          .clamp(100000, _continuityLimit.inMicroseconds),
);

mpv.SpectrumSettings _spectrumSettings(int sampleRate) => mpv.SpectrumSettings(
  fftSize: sampleRate >= 64000 ? 4096 : (sampleRate >= 32000 ? 2048 : 1024),
  overlapFactor: 4,
  bandCount: 32,
  minDb: -80,
  maxDb: 0,
);

class _AnalysisRequest {
  const _AnalysisRequest(this.generation, this.sequence, this.frame);

  final int generation;
  final int sequence;
  final mpv.PcmFrame frame;
}

class _AnalysisReply {
  const _AnalysisReply(this.generation, this.sequence, this.value);

  final int generation;
  final int sequence;
  final PlaybackDynamics? value;
}

void _analyzeFrames(SendPort output) {
  final input = ReceivePort();
  final analyzer = _DynamicsAnalyzer();
  output.send(input.sendPort);
  input.listen((Object? message) {
    if (message == null) {
      input.close();
      Isolate.exit();
    }
    if (message is _AnalysisRequest) {
      output.send(
        _AnalysisReply(
          message.generation,
          message.sequence,
          analyzer.process(message),
        ),
      );
    }
  });
}

class _DynamicsAnalyzer {
  mpv.BandProcessor? _processor;
  MpvMotionFeatures _motion = MpvMotionFeatures();
  Float32List? _previousBands;
  Duration? _previousPosition;
  Duration? _motionPosition;
  Duration? _lastFramePosition;
  int _generation = -1;

  PlaybackDynamics? process(_AnalysisRequest request) {
    final frame = request.frame;
    final lastFrame = _lastFramePosition;
    final elapsed = lastFrame == null ? null : frame.timestamp - lastFrame;
    if (_generation != request.generation ||
        (elapsed != null &&
            (elapsed.isNegative || elapsed > _frameGapLimit(frame)))) {
      _processor = mpv.BandProcessor(_spectrumSettings(frame.sampleRate));
      _motion = MpvMotionFeatures();
      _previousBands = null;
      _previousPosition = null;
      _motionPosition = null;
      _generation = request.generation;
    }
    _lastFramePosition = frame.timestamp;
    var squared = 0.0;
    for (final sample in frame.samples) {
      if (sample.isFinite) squared += sample * sample;
    }
    final meanSquare = squared / frame.samples.length;
    final levelDb = 10 * math.log(math.max(meanSquare, 1e-12)) / math.ln10;
    PlaybackMotionFeatures? features;
    PlaybackAccent? accent;
    final spectrum = _processor!.process(
      frame,
      onSpectrum: (spectrum) {
        final previous = _motionPosition;
        final motion = _motion.process(
          spectrum,
          levelDb,
          previous == null
              ? 1 / 30
              : (spectrum.timestamp - previous).inMicroseconds /
                    Duration.microsecondsPerSecond,
        );
        _motionPosition = spectrum.timestamp;
        features = motion.features;
        final next = motion.accent;
        if (next != null &&
            (accent == null ||
                next.strength * next.confidence >
                    accent!.strength * accent!.confidence)) {
          accent = next;
        }
      },
    );
    if (spectrum == null) return null;

    var activity = 0.0;
    final previousBands = _previousBands;
    final previousPosition = _previousPosition;
    if (previousBands != null && previousPosition != null) {
      final seconds =
          (frame.timestamp - previousPosition).inMicroseconds /
          Duration.microsecondsPerSecond;
      if (seconds > 0 && seconds <= 0.25) {
        for (var i = 0; i < spectrum.bands.length; i++) {
          activity += math.max(0.0, spectrum.bands[i] - previousBands[i]);
        }
        activity /= spectrum.bands.length * seconds;
      }
    }
    _previousBands = spectrum.bands;
    _previousPosition = frame.timestamp;

    return PlaybackDynamics(
      levelDb: levelDb,
      activity: activity,
      position: frame.timestamp,
      features: features,
      accent: accent,
      generation: request.generation,
    );
  }
}
