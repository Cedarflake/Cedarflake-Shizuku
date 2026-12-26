import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cedarflake_shizuku/features/playback/adapters/analysis/mpv_motion_features.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_dynamics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart' as mpv;

void main() {
  test('one kick confirms promptly without retriggering its long tail', () {
    final result = _analyze((time) {
      final age = time - 0.5;
      if (age < 0) return 0;
      return 0.7 * math.sin(2 * math.pi * 90 * age) * math.exp(-age / 0.25);
    }, seconds: 2);
    expect(result.accents, hasLength(1));
    expect(result.accents.single, inInclusiveRange(0.54, 0.65));
  });

  test('a sustained harmonic does not retrigger accents', () {
    final result = _analyze((time) => 0.4 * math.sin(2 * math.pi * 440 * time));
    expect(result.accents.where((time) => time > 1), isEmpty);
    expect(result.features.last.sustain, greaterThan(0.9));
    expect(result.features.last.impactDensity, lessThan(0.01));
    for (final value in result.features) {
      expect(value.energy, inInclusiveRange(0, 1));
      expect(value.activity, inInclusiveRange(0, 1));
      expect(value.sustain, inInclusiveRange(0, 1));
      expect(value.regularity, inInclusiveRange(0, 1));
      expect(value.impactDensity, inInclusiveRange(0, 16));
    }
  });

  test('sustained bass retains harmonic evidence near the spectrum edge', () {
    final result = _analyze(
      (time) =>
          0.6 * math.sin(2 * math.pi * 43 * time) +
          0.15 * math.sin(2 * math.pi * 86 * time),
    );
    expect(
      _mean(result.features.skip(90).map((f) => f.sustain)),
      greaterThan(0.95),
    );
    expect(result.accents.where((time) => time > 1), isEmpty);
  });

  test('repeating percussive attacks differ from pitched note attacks', () {
    final random = math.Random(17);
    final kicks = _analyze((time) {
      final age = time % 0.48;
      return (0.7 * (random.nextDouble() * 2 - 1) +
              0.3 * math.sin(2 * math.pi * 90 * time)) *
          math.exp(-age / 0.025);
    });
    final notes = _analyze((time) {
      final age = time % 0.48;
      return (0.3 * math.sin(2 * math.pi * 440 * time) +
              0.15 * math.sin(2 * math.pi * 880 * time)) *
          math.exp(-age / 0.24);
    });
    final kickTail = kicks.features.skip(90).toList();
    final noteTail = notes.features.skip(90).toList();
    expect(kicks.accents.length, greaterThanOrEqualTo(8));
    expect(notes.accents.length, greaterThanOrEqualTo(8));
    expect(
      _mean(kickTail.map((f) => f.sustain)),
      lessThan(_mean(noteTail.map((f) => f.sustain)) - 0.08),
    );
    expect(_mean(kickTail.map((f) => f.regularity)), greaterThan(0.5));
  });

  test('a seek discards recent rhythm and does not manufacture an onset', () {
    final result = _analyze((time) {
      final age = time % 0.48;
      return math.sin(2 * math.pi * 90 * time) * math.exp(-age / 0.04);
    });
    final before = result.lastSpectrum;
    final after = result.analyzer.process(
      mpv.FftFrame(
        bins: before.bins,
        bands: before.bands,
        timestamp: const Duration(milliseconds: 20),
        sampleRate: before.sampleRate,
        bandLowHz: before.bandLowHz,
        bandHighHz: before.bandHighHz,
      ),
      -8,
      1 / 30,
    );
    expect(after.accent, isNull);
    expect(after.features.impactDensity, 0);
    expect(after.features.regularity, 0);
    expect(after.features.sustain, greaterThan(0.9));
  });
}

({
  MpvMotionFeatures analyzer,
  List<PlaybackMotionFeatures> features,
  List<double> accents,
  mpv.FftFrame lastSpectrum,
})
_analyze(double Function(double) signal, {double seconds = 6}) {
  const sampleRate = 22050;
  final samples = Float32List((sampleRate * seconds).round());
  for (var i = 0; i < samples.length; i++) {
    samples[i] = signal(i / sampleRate);
  }
  final processor = mpv.BandProcessor(
    const mpv.SpectrumSettings(
      fftSize: 1024,
      overlapFactor: 4,
      bandCount: 32,
      minDb: -80,
      maxDb: 0,
    ),
  );
  final analyzer = MpvMotionFeatures();
  final features = <PlaybackMotionFeatures>[];
  final accents = <double>[];
  late mpv.FftFrame lastSpectrum;
  Duration? previousPosition;
  for (var end = 1024; end <= samples.length; end += 735) {
    final chunk = Float32List.sublistView(
      samples,
      math.max(0, end - 4096),
      end,
    );
    var squared = 0.0;
    for (final sample in chunk) {
      squared += sample * sample;
    }
    final db =
        10 * math.log(math.max(1e-12, squared / chunk.length)) / math.ln10;
    processor.process(
      mpv.PcmFrame(
        samples: chunk,
        timestamp: Duration(microseconds: (end / sampleRate * 1e6).round()),
        sampleRate: sampleRate,
        channels: 1,
      ),
      onSpectrum: (spectrum) {
        lastSpectrum = spectrum;
        final previous = previousPosition;
        previousPosition = spectrum.timestamp;
        final value = analyzer.process(
          spectrum,
          db,
          previous == null
              ? 1 / 30
              : (spectrum.timestamp - previous).inMicroseconds / 1e6,
        );
        features.add(value.features);
        if (value.accent != null) {
          accents.add(spectrum.timestamp.inMicroseconds / 1e6);
        }
      },
    );
  }
  return (
    analyzer: analyzer,
    features: features,
    accents: accents,
    lastSpectrum: lastSpectrum,
  );
}

double _mean(Iterable<double> values) =>
    values.reduce((a, b) => a + b) / values.length;
