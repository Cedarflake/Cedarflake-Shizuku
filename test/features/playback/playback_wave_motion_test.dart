import 'dart:math' as math;

import 'package:cedarflake_shizuku/features/playback/domain/playback_dynamics.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/playback_wave_motion.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'one song changes expression without resetting phase or jumping shape',
    () {
      final clock = PlaybackWaveMotion();
      void run(PlaybackMotionFeatures features, int frames) {
        for (var i = 0; i < frames; i++) {
          final previous = clock.state;
          final state = clock.advance(seconds: 1 / 60, features: features);
          expect((state.phase - previous.phase) % (2 * math.pi), lessThan(0.3));
          expect((state.wavelength - previous.wavelength).abs(), lessThan(1));
          expect(state.pulse + state.elastic + state.flow, closeTo(1, 1e-9));
        }
      }

      run(_sustained, 300);
      final flowing = clock.state;
      expect(flowing.flow, greaterThan(flowing.pulse));
      run(_percussive, 300);
      final impulsive = clock.state;
      expect(impulsive.pulse, greaterThan(impulsive.flow));
      expect(impulsive.wavelength, lessThan(flowing.wavelength));
      run(_sustained, 300);
      expect(clock.state.flow, greaterThan(clock.state.pulse));
    },
  );

  test('an accent interrupts and recovers once without reversing the wave', () {
    final clock = PlaybackWaveMotion();
    for (var i = 0; i < 300; i++) {
      clock.advance(seconds: 1 / 60, features: _percussive);
    }
    final steady = clock.state.speed;
    final speeds = <double>[];
    for (var i = 0; i < 60; i++) {
      final state = clock.advance(
        seconds: 1 / 60,
        features: _percussive,
        accent: i == 0
            ? const PlaybackAccent(strength: 1, low: 1, confidence: 1)
            : null,
      );
      speeds.add(state.speed);
      expect(state.speed, inInclusiveRange(0.16, 2.85));
    }
    expect(speeds.reduce(math.min), lessThan(steady * 0.8));
    expect(speeds.last, closeTo(steady, 0.02));
    final previous = clock.state;
    clock.clearTransient();
    expect(clock.state, same(previous));
    expect(clock.advance(seconds: 0), same(previous));
  });

  test('invalid measurements and missing analysis retain bounded motion', () {
    final clock = PlaybackWaveMotion();
    for (var i = 0; i < 300; i++) {
      final state = clock.advance(
        seconds: 1 / 60,
        features: i < 150
            ? const PlaybackMotionFeatures(
                energy: double.nan,
                activity: double.infinity,
                sustain: -1,
                regularity: double.nan,
                impactDensity: double.infinity,
              )
            : null,
        bpm: double.nan,
      );
      expect(state.phase.isFinite, isTrue);
      expect(state.amplitude, inInclusiveRange(2, 6));
      expect(state.height(300).isFinite, isTrue);
      expect(state.slope(300).isFinite, isTrue);
    }
    final before = clock.state;
    expect(clock.advance(seconds: double.nan), same(before));
  });
}

const _sustained = PlaybackMotionFeatures(
  energy: 0.8,
  activity: 0.3,
  sustain: 0.99,
  regularity: 0.1,
  impactDensity: 0.1,
);
const _percussive = PlaybackMotionFeatures(
  energy: 0.8,
  activity: 0.3,
  sustain: 0.4,
  regularity: 0.9,
  impactDensity: 2,
);
