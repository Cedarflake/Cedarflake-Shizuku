import 'dart:math' as math;

import 'equalizer.dart';

extension EqualizerGain on EqualizerProfile {
  double compensation(int sampleRate) => enabled && autoPreamp
      ? -equalizerHeadroom(gains, sampleRate: sampleRate)
      : 0;

  double effectivePreamp(int sampleRate) =>
      enabled ? preamp + compensation(sampleRate) : 0;
}

/// Positive peak gain in dB of the cascaded one-octave peaking filters.
/// This is a steady-state estimate. Transient peaks still need a limiter.
double equalizerHeadroom(List<double> gains, {int sampleRate = 48000}) {
  const frequencies = EqualizerProfile.frequencies;
  assert(gains.length == frequencies.length);
  final bands = <_Band>[];
  var maxGain = 0.0;
  for (final (i, hz) in frequencies.indexed) {
    if (2 * hz >= sampleRate) break;
    final gain = gains[i];
    if (gain == 0) continue;
    maxGain = math.max(maxGain, gain);
    bands.add(_Band(2 * math.pi * hz / sampleRate, gain));
  }
  if (maxGain == 0 || bands.length == 1) return maxGain;

  double powerAt(double x) {
    final sineTerm = x * (1 - x);
    var power = 1.0;
    for (final band in bands) {
      final delta = (x - band.center) * band.inverseAlpha;
      final d = delta * delta;
      power *= (d + sineTerm * band.gain) / (d + sineTerm / band.gain);
    }
    return power;
  }

  // Locate all local maxima on a logarithmic grid, then refine each one.
  // Adjacent boosts and cuts can move the highest point off a band center.
  final step = math.exp(math.ln2 / 12);
  var peak = 1.0;
  var left = 0.0, middle = 0.0;
  var previous = 1.0, current = 1.0;
  for (var hz = 1.0; ; hz *= step) {
    final end = 2 * hz >= sampleRate;
    final right = end ? 1.0 : _sinSquared(math.pi * hz / sampleRate);
    final next = end ? 1.0 : powerAt(right);
    if (current > previous && current >= next) {
      var lo = left, hi = right;
      for (var i = 0; i < 20; i++) {
        final third = (hi - lo) / 3;
        if (powerAt(lo + third) < powerAt(hi - third)) {
          lo += third;
        } else {
          hi -= third;
        }
      }
      peak = math.max(peak, powerAt((lo + hi) / 2));
    }
    if (end) break;
    left = middle;
    middle = right;
    previous = current;
    current = next;
  }
  return 10 * math.log(peak) / math.ln10;
}

// FFmpeg af_biquads.c, equalizer with width_type=o, width=1.
// Evaluate |H|² using x = sin²(w/2) to avoid cancellation at low frequencies.
// https://www.w3.org/TR/audio-eq-cookbook/ (peakingEQ)
class _Band {
  _Band(double w, double db)
    : center = _sinSquared(w / 2),
      gain = math.exp(db * math.ln10 / 20),
      inverseAlpha = _inverseAlpha(w);

  final double center;
  final double gain;
  final double inverseAlpha;

  static double _inverseAlpha(double w) {
    final sine = math.sin(w);
    final e = math.exp(math.ln2 * w / (2 * sine));
    return 2 / (sine * (e - 1 / e));
  }
}

double _sinSquared(double angle) {
  final sine = math.sin(angle);
  return sine * sine;
}
