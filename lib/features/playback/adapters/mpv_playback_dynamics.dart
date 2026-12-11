import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:mpv_audio_kit/mpv_audio_kit.dart' as mpv;

import '../domain/playback_dynamics.dart';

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
    if (previous != null) {
      final elapsed = frame.timestamp - previous;
      if (elapsed == Duration.zero) return;
      if (elapsed.isNegative || elapsed > _continuityLimit) _generation++;
    }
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
    _active = pending;
    worker.send(pending);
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
const _spectrumSettings = mpv.SpectrumSettings(
  fftSize: 1024,
  overlapFactor: 2,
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
  mpv.BandProcessor _processor = mpv.BandProcessor(_spectrumSettings);
  Float32List? _previousBands;
  Duration? _previousPosition;
  Duration? _lastFramePosition;
  int _generation = -1;

  PlaybackDynamics? process(_AnalysisRequest request) {
    final frame = request.frame;
    final lastFrame = _lastFramePosition;
    final elapsed = lastFrame == null ? null : frame.timestamp - lastFrame;
    if (_generation != request.generation ||
        (elapsed != null &&
            (elapsed.isNegative || elapsed > _continuityLimit))) {
      _processor = mpv.BandProcessor(_spectrumSettings);
      _previousBands = null;
      _previousPosition = null;
      _generation = request.generation;
    }
    _lastFramePosition = frame.timestamp;
    final spectrum = _processor.process(frame);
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

    var squared = 0.0;
    for (final sample in frame.samples) {
      if (sample.isFinite) squared += sample * sample;
    }
    final meanSquare = squared / frame.samples.length;
    final levelDb = 10 * math.log(math.max(meanSquare, 1e-12)) / math.ln10;
    return PlaybackDynamics(
      levelDb: levelDb,
      activity: activity,
      position: frame.timestamp,
    );
  }
}
