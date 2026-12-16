import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:bass_bpm/bass_bpm.dart';
import 'package:cedarflake_shizuku/features/playback/adapters/kick_detector.dart';
import 'package:cedarflake_shizuku/features/playback/adapters/mpv_tempo_analyzer.dart';
import 'package:cedarflake_shizuku/features/playback/adapters/phrase_detector.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_dynamics.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/playback_wave_motion.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('pitched runs carry the wave forward without scheduling a kick', () {
    const rate = 22050;
    final pcm = Float32List(12 * rate);
    const notes = [330, 494, 392, 587];
    for (var i = 0; i < pcm.length; i++) {
      final time = i / rate;
      final frequency = time < 6 ? 3 : 8;
      final beat = time * frequency;
      final pitch = notes[beat.floor() % notes.length];
      final age = (beat - beat.floor()) / frequency;
      final angle = 2 * math.pi * pitch * age;
      pcm[i] =
          (.4 * math.sin(angle) + .12 * math.sin(2 * angle)) *
          math.exp(-4 * age);
    }
    final phrase = detectPhrasing(pcm, const [])!;
    expect(phrase.at(3)!.density, closeTo(3, 1));
    expect(phrase.at(9)!.density, closeTo(8, 1));
    final clock = PlaybackWaveMotion();
    const held = PlaybackMotionFeatures(
      energy: .65,
      activity: .1,
      sustain: .98,
      regularity: .1,
      impactDensity: 0,
    );
    double travel(int from, int to) {
      final before = clock.state.distance;
      for (var frame = from * 60; frame < to * 60; frame++) {
        clock.advance(
          seconds: 1 / 60,
          position: Duration(microseconds: (frame * 1e6 / 60).round()),
          visibleWidth: 480,
          features: held,
          phrasing: phrase,
        );
      }
      return clock.state.distance - before;
    }

    // Compare both sections after the initial wavelength has settled.
    for (var i = 0; i < 480; i++) {
      clock.advance(seconds: 1 / 60, features: held);
    }
    travel(0, 2);
    final sparse = travel(2, 5);
    final span = clock.state.wavelength;
    travel(5, 8);
    expect(travel(8, 11), greaterThan(sparse));
    expect(clock.state.wavelength, lessThan(span));
  });

  test('a sustained broadband drum must repeat before it drives kicks', () {
    const rate = 22050;
    final pcm = Float32List(rate * 6);
    final drum = Float32List(rate ~/ 5);
    final noise = math.Random(23);
    for (var i = 0; i < drum.length; i++) {
      final t = i / rate;
      final phase = t * 2 * math.pi;
      drum[i] =
          (.43 * math.sin(68 * phase) +
              .23 * math.sin(340 * phase) +
              .45 * (noise.nextDouble() - .5)) *
          math.exp(-3 * t);
    }
    pcm.setAll(rate * 2, drum);
    expect(detectKicks(pcm), isEmpty);
    for (var beat = 1; beat < 17; beat++) {
      pcm.setAll(beat * (rate ~/ 3), drum);
    }
    final kicks = detectKicks(pcm);
    for (final beat in [6, 7, 8, 9]) {
      final hit = kicks.singleWhere((k) => (k.time - beat / 3).abs() < .02);
      expect(hit.weight, greaterThan(.35));
    }
  });

  test(
    'native decoding detects tempo and invalidates replaced-file estimates',
    () async {
      final root = await Directory.systemTemp.createTemp('shizuku-tempo-test-');
      final scratch = await Directory('${root.path}/analysis').create();
      final source = File('${root.path}/pulse.wav');
      var allowed = false;
      final analyzer = MpvTempoAnalyzer(
        temporaryDirectory: scratch,
        canAnalyze: () => allowed,
      );
      try {
        await source.writeAsBytes(_wave(90, secondBpm: 140));
        final original = sha256.convert(await source.readAsBytes());
        expect(await _analyze(analyzer, source.path), isNull);
        expect(await scratch.list().toList(), isEmpty);
        allowed = true;
        final first = await _analyze(analyzer, source.path);
        expect(first, closeTo(90, 2));
        expect(await _analyze(analyzer, source.path), first);
        expect(
          await _analyze(
            analyzer,
            source.path,
            start: const Duration(seconds: 24),
          ),
          closeTo(140, 3),
        );
        expect(await _analyze(analyzer, source.path), first);
        expect(sha256.convert(await source.readAsBytes()), original);
        await source.writeAsBytes(_wave(120));
        await source.setLastModified(
          DateTime.now().add(const Duration(seconds: 1)),
        );
        expect(await _analyze(analyzer, source.path), closeTo(120, 3));
        expect(await scratch.list().toList(), isEmpty);
      } finally {
        await root.delete(recursive: true);
      }
    },
  );

  test('silence, unreadable input and cancellation recover without artifacts', () async {
    final root = await Directory.systemTemp.createTemp('shizuku-tempo-test-');
    final scratch = await Directory('${root.path}/analysis').create();
    final source = File('${root.path}/silent.wav');
    final analyzer = MpvTempoAnalyzer(temporaryDirectory: scratch);
    try {
      await source.writeAsBytes(_wave(null));
      final cancelled = analyzer.analyze(
        source.path,
        start: Duration.zero,
        length: const Duration(seconds: 12),
      );
      cancelled.cancel();
      expect(await cancelled.result, isNull);
      expect(await _analyze(analyzer, source.path), isNull);
      expect(await _analyze(analyzer, '${root.path}/missing.wav'), isNull);
      final invalid = await File('${root.path}/invalid.flac')
          .writeAsString('invalid');
      expect(await _analyze(analyzer, invalid.path), isNull);
      expect(await scratch.list().toList(), isEmpty);

      expect(
        () => analyzeMono(Float32List(22050 * 10)..[0] = double.nan),
        throwsArgumentError,
      );
      // A rejected input must not retain the no-sound device or native stream.
      expect(analyzeMono(Float32List(22050 * 10)), isNull);
    } finally {
      await root.delete(recursive: true);
    }
  });
}

Future<double?> _analyze(
  MpvTempoAnalyzer analyzer,
  String path, {
  Duration start = Duration.zero,
}) => analyzer
    .analyze(path, start: start, length: const Duration(seconds: 12))
    .result
    .then((estimate) => estimate?.bpm);

Uint8List _wave(double? bpm, {double? secondBpm}) {
  const rate = 22050;
  final frames = rate * (secondBpm == null ? 20 : 40);
  final bytes = ByteData(44 + frames * 2);
  void text(int offset, String value) {
    for (var i = 0; i < value.length; i++) {
      bytes.setUint8(offset + i, value.codeUnitAt(i));
    }
  }

  text(0, 'RIFF');
  bytes.setUint32(4, bytes.lengthInBytes - 8, Endian.little);
  text(8, 'WAVEfmt ');
  bytes.setUint32(16, 16, Endian.little);
  bytes.setUint16(20, 1, Endian.little);
  bytes.setUint16(22, 1, Endian.little);
  bytes.setUint32(24, rate, Endian.little);
  bytes.setUint32(28, rate * 2, Endian.little);
  bytes.setUint16(32, 2, Endian.little);
  bytes.setUint16(34, 16, Endian.little);
  text(36, 'data');
  bytes.setUint32(40, frames * 2, Endian.little);
  if (bpm != null) {
    for (var i = 0; i < frames; i++) {
      final seconds = i / rate;
      final tempo = seconds >= 20 ? secondBpm ?? bpm : bpm;
      final beat = (seconds % 20) % (60 / tempo);
      final sample = math.sin(2 * math.pi * 160 * beat) * math.exp(-beat * 45);
      bytes.setInt16(44 + i * 2, (sample * 24000).round(), Endian.little);
    }
  }
  return bytes.buffer.asUint8List();
}
