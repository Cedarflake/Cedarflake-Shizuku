import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:mpv_audio_kit/mpv_audio_kit.dart' as mpv;
import 'package:path/path.dart' as p;

import '../../application/timing/wave_calibration_session.dart';
import '../../domain/wave_calibration.dart';
import '../files/local_audio_resources.dart';
import 'mpv_audio_processing.dart';

/// A private, short-lived mpv stream keeps the listening queue and seek point intact.
class MpvCalibrationAudio implements CalibrationAudio {
  MpvCalibrationAudio({this.outputId});

  final String? outputId;
  final _positions = StreamController<Duration>.broadcast();
  final _listeners = <StreamSubscription<Object?>>[];
  mpv.Player? _player;
  Directory? _temp;
  bool _closing = false;
  final _started = Completer<void>();

  @override
  void cancelStart() {
    _closing = true;
    if (!_started.isCompleted) _started.complete();
  }

  @override
  Stream<Duration> get positions => _positions.stream;

  @override
  Future<void> start(double volume) async {
    if (!canOpenAudio()) throw StateError('Insufficient audio resources');
    mpv.MpvAudioKit.ensureInitialized();
    final player = _player = mpv.Player(
      configuration: const mpv.PlayerConfiguration(
        initialVolume: 0,
        resumePlayback: false,
      ),
    );
    await player.initialized;
    if (_closing) return;
    final temp = _temp = await Directory.systemTemp.createTemp('shizuku-beat-');
    final path = p.join(temp.path, 'beat.wav');
    final samples = await Isolate.run(_makeBeat);
    if (_closing) return;
    await File(path).writeAsBytes(samples);
    if (_closing) return;
    void failed() {
      if (!_closing) {
        _positions.addError(StateError('Calibration output unavailable'));
        if (!_started.isCompleted) _started.complete();
      }
    }

    _listeners.addAll([
      player.stream.position.listen((position) {
        if (position > Duration.zero && !_started.isCompleted) {
          _started.complete();
        }
        if (!_closing) _positions.add(position);
      }),
      player.stream.audioOutputState.listen((state) {
        if (state == mpv.AudioOutputState.failed) failed();
      }),
      player.stream.error.listen((error) {
        if (error is mpv.EndFileError) failed();
      }),
    ]);
    await player.setRawProperty('audio-fallback-to-null', 'no');
    await useLocalAudio(player);
    if (outputId != null) await player.setAudioDevice(playbackDevice(outputId));
    await player.setVolume(volume.clamp(0, 1) * 100);
    await player.open(mpv.Media(Uri.file(path).toString()), play: false);
    await player.setLoop(mpv.Loop.file);
    if (_closing) return;
    await player.play();
    await _started.future.timeout(const Duration(seconds: 5));
  }

  @override
  Future<void> close() async {
    _closing = true;
    for (final listener in _listeners) {
      await listener.cancel();
    }
    try {
      await _player?.dispose();
    } finally {
      await _positions.close();
      final dir = _temp;
      if (dir != null) {
        final sample = File(p.join(dir.path, 'beat.wav'));
        if (await sample.exists()) await sample.delete();
        await dir.delete();
      }
    }
  }
}

// Render one mono loop in advance. Never schedule individual sounds on UI timers.
Uint8List _makeBeat() {
  const rate = 24000;
  const length = rate * CalibrationRhythm.durationMs ~/ 1000;
  final b = ByteData(44 + length * 2);
  void u32(int i, int value) => b.setUint32(i, value, Endian.little);
  void u16(int i, int value) => b.setUint16(i, value, Endian.little);
  b.setUint32(0, 0x52494646); // RIFF
  u32(4, b.lengthInBytes - 8);
  b.setUint32(8, 0x57415645); // WAVE
  b.setUint32(12, 0x666d7420); // fmt
  u32(16, 16);
  u16(20, 1);
  u16(22, 1);
  u32(24, rate);
  u32(28, rate * 2);
  u16(32, 2);
  u16(34, 16);
  b.setUint32(36, 0x64617461); // data
  u32(40, length * 2);
  for (final beat in CalibrationRhythm.kicks) {
    final start = (beat.time * rate).round();
    for (var i = 0; i < rate ~/ 7; i++) {
      final t = i / rate;
      final tone = math.sin(
        2 * math.pi * (105 * t + 2.4 * (1 - math.exp(-85 * t))),
      );
      final tick = math.sin(2 * math.pi * 1100 * t);
      final sample =
          tone * math.exp(-46 * t) * .48 + tick * math.exp(-180 * t) * .18;
      b.setInt16(44 + 2 * (start + i), (sample * 32767).round(), Endian.little);
    }
  }
  return b.buffer.asUint8List();
}
