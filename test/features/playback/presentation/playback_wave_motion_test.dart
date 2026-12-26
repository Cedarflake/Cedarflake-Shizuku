import 'dart:math' as math;

import 'package:cedarflake_shizuku/features/playback/domain/playback_dynamics.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_phrasing.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/motion/playback_wave_motion.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('equal media time moves the wave equally at 30, 60 and 120 Hz', () {
    double distance(int fps, double rate) {
      final wave = PlaybackWaveMotion();
      for (var i = 0; i < fps; i++) {
        wave.advance(seconds: rate / fps);
      }
      return wave.state.distance;
    }

    final baseline = distance(60, 1);
    for (final fps in [30, 60, 120]) {
      for (final rate in [0.5, 1.0, 1.5, 2.0]) {
        expect(distance(fps, rate), closeTo(baseline * rate, 1e-6));
      }
    }
  });

  test('peak selection and perceived impact weight bass differently', () {
    const treble = PlaybackAccent(strength: 1, low: 0, confidence: 1);
    const bass = PlaybackAccent(strength: 0.7, low: 1, confidence: 1);
    expect(treble.peakWeight, greaterThan(bass.peakWeight));
    expect(treble.impactScore, lessThan(bass.impactScore));
  });

  test(
    'scheduled kicks survive overlapping windows without doubling or drifting',
    () {
      final motion = PlaybackWaveMotion();
      final baseline = PlaybackWaveMotion();
      final peaks = <int>[];
      for (var frame = 0; frame < 180; frame++) {
        final before = motion.state;
        final current = motion.advance(
          seconds: 1 / 60,
          position: Duration(milliseconds: (frame ~/ 3) * 50),
          kicks: [
            PlaybackKick(frame < 61 ? 1 : 1.002, .337, 1),
            const PlaybackKick(1.337, .337, 1),
          ],
          accent: frame == 64 || frame == 84
              ? const PlaybackAccent(strength: 1, low: 1, confidence: 1)
              : null,
          visibleWidth: 1500,
        );
        baseline.advance(seconds: 1 / 60, visibleWidth: 1500);
        expect(current.distance, greaterThan(before.distance));
        if (current.speed > 150 && before.speed <= 150) peaks.add(frame);
      }
      expect(peaks, hasLength(2));
      expect(peaks[0], closeTo(60, 1));
      expect(peaks[1], closeTo(80, 1));
      expect(motion.state.distance, closeTo(baseline.state.distance, 1e-6));
    },
  );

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
      expect(impulsive.speed, greaterThan(flowing.speed));
      run(_sustained, 300);
      expect(clock.state.flow, greaterThan(clock.state.pulse));
      expect(clock.state.speed, lessThan(impulsive.speed));
    },
  );

  test(
    'a dense phrase eases the catch without changing the scheduled strike',
    () {
      final motion = PlaybackWaveMotion();
      final reference = PlaybackWaveMotion();
      final phrase = PlaybackPhrasing(
        List.filled(
          3 * PlaybackPhrasing.framesPerSecond,
          const PhraseFrame(
            music: 1,
            density: 11,
            contrast: 0,
            contour: 0,
            run: 0,
            articulation: 0,
            note: 0,
            bass: 0,
            lull: 0,
            strikes: 1,
          ),
        ),
        start: 20,
      );
      const hits = [PlaybackKick(21, .333, 1)];
      var catchTravel = 0.0, originalCatch = 0.0;
      for (var frame = 0; frame < 120; frame++) {
        final position = Duration(
          microseconds: 20000000 + (frame * 1e6 / 60).round(),
        );
        final base = reference.advance(
          seconds: 1 / 60,
          position: position,
          kicks: hits,
          features: _percussive,
        );
        final current = motion.advance(
          seconds: 1 / 60,
          position: position,
          kicks: hits,
          features: _percussive,
          phrasing: phrase,
        );
        if (frame >= 59 && frame <= 62) {
          expect(current.speed, closeTo(base.speed, 1e-6));
          expect(current.amplitude, closeTo(base.amplitude, 1e-6));
        }
        if (frame >= 64 && frame <= 72) {
          catchTravel += current.speed / 60;
          originalCatch += base.speed / 60;
        }
      }
      expect(catchTravel, greaterThan(originalCatch));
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
      expect(state.speed, inInclusiveRange(1, 320));
    }
    expect(speeds.reduce(math.min), lessThan(steady * 0.8));
    expect(speeds.last, closeTo(steady, 0.02));
    final previous = clock.state;
    clock.clearTransient();
    expect(clock.state, same(previous));
    expect(clock.advance(seconds: 0), same(previous));
  });

  test(
    'uniform spacing changes without overtaking translation at either end',
    () {
      final clock = PlaybackWaveMotion();
      for (var frame = 0; frame < 1800; frame++) {
        final width = [240.0, 900.0, 1800.0, 8000.0][frame ~/ 150 % 4];
        final positions = [0.0, width / 4, width / 2, width];
        final before = clock.state;
        final phases = positions.map(before.phaseAt).toList();
        final state = clock.advance(
          seconds: 1 / 60,
          visibleWidth: width,
          features: frame % 600 < 300 ? _percussive : _sustained,
          accent: frame % 8 == 0
              ? const PlaybackAccent(strength: 1, low: 1, confidence: 1)
              : null,
        );
        final shift = state.distance - before.distance;
        expect(shift, greaterThan(0));
        for (var i = 0; i < positions.length; i++) {
          final x = positions[i];
          final translated =
              state.anchor +
              (x - state.anchor) * state.wavelength / before.wavelength +
              shift;
          expect(
            translated - x,
            inInclusiveRange(shift * 0.8 - 1e-9, shift * 1.2 + 1e-9),
          );
          final difference = state.phaseAt(translated) - phases[i];
          expect(
            math.atan2(math.sin(difference), math.cos(difference)),
            closeTo(0, 1e-8),
          );
          expect(
            state.phaseAt(x + state.wavelength) - state.phaseAt(x),
            closeTo(2 * math.pi, 1e-9),
          );
          expect(
            state.height(x + state.wavelength),
            closeTo(state.height(x), 1e-9),
          );
        }
        if (frame % 300 == 0) {
          for (final x in positions) {
            const h = 0.001;
            final numericalSlope =
                (state.height(x + h) - state.height(x - h)) / (2 * h);
            expect(state.slope(x), closeTo(numericalSlope, 1e-5));
          }
        }
      }
      final before = clock.state;
      final phase = before.phaseAt(600);
      clock.clearTransient();
      final after = clock.advance(seconds: 1 / 60, features: _sustained);
      final translated =
          after.anchor +
          (600 - after.anchor) * after.wavelength / before.wavelength +
          after.distance -
          before.distance;
      final difference = after.phaseAt(translated) - phase;
      expect(
        math.atan2(math.sin(difference), math.cos(difference)),
        closeTo(0, 1e-8),
      );
    },
  );

  test('dense accents cannot accumulate braking or reverse the wave', () {
    for (final interval in [30, 15, 8, 5]) {
      final baseline = PlaybackWaveMotion();
      final accented = PlaybackWaveMotion();
      for (var frame = 0; frame < 900; frame++) {
        final reference = baseline.advance(
          seconds: 1 / 60,
          features: _percussive,
        );
        final previousDistance = accented.state.distance;
        final state = accented.advance(
          seconds: 1 / 60,
          features: _percussive,
          accent: frame < 600 && frame % interval == 0
              ? const PlaybackAccent(strength: 1, low: 1, confidence: 1)
              : null,
        );
        expect(state.distance, greaterThan(previousDistance));
        expect(
          state.distance - reference.distance,
          inInclusiveRange(-1e-8, 12),
        );
      }
      expect(accented.state.distance, closeTo(baseline.state.distance, 1e-7));
    }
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
