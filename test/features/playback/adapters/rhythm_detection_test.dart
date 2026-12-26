import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cedarflake_shizuku/features/playback/adapters/analysis/kick_detector.dart';
import 'package:cedarflake_shizuku/features/playback/adapters/analysis/phrase_detector.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_dynamics.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/motion/playback_wave_motion.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
}
