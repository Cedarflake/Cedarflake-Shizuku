import 'dart:math' as math;
import 'dart:typed_data';

import '../../domain/playback_dynamics.dart';
import 'kick_bands.dart';

/// Bounded, mono 22050 Hz input from the silent tempo decoder. Worker only.
List<PlaybackKick> detectKicks(Float32List mono) {
  if (mono.length < 4 * 22050 ||
      mono.length > 12 * 22050 ||
      mono.any((v) => !v.isFinite)) {
    return const [];
  }
  final bands = KickBands(mono);
  final attack = _attack(bands.rms);
  final candidates = <PlaybackKick>[];
  for (var start = 0; start + kickWindowFrames <= attack.length; start += 300) {
    final pattern = bands.repetition(start);
    if (pattern.score < .116 || pattern.high < .04) continue;
    final repeat =
        _ramp(.10, .40, pattern.score) * _ramp(.035, .22, pattern.high);
    final density = _ramp(1.8, 2.85, 1 / pattern.period);
    final stride = pattern.period / kickFrameSeconds;
    final phase = _fold(attack, start, stride);
    final support = repeat * density * _ramp(1.25, 2.6, phase.contrast);
    if (support <= .085) continue;
    for (
      var t = start + phase.offset;
      t < start + kickWindowFrames;
      t += stride
    ) {
      if ((t - start - kickWindowFrames / 2).abs() > 375) continue;
      var edge = t.round() - 5;
      for (var k = edge + 1; k <= t.round() + 5; k++) {
        if (attack[k] > attack[edge]) edge = k;
      }
      final index = edge - 2;
      final confidence =
          support * _ramp(1.25, 3.3, attack[edge]) * _texture(bands.rms, index);
      if (confidence > .085) {
        candidates.add(
          PlaybackKick(index * kickFrameSeconds, pattern.period, confidence),
        );
      }
    }
  }
  return _supported(candidates);
}

double _ramp(double lo, double hi, double value) {
  final x = ((value - lo) / (hi - lo)).clamp(0.0, 1.0);
  return x * x * (3 - 2 * x);
}

// Approximately 3 ms Gaussian smoothing, applied to levels and novelty.
Float64List _smooth(Float64List source) {
  const weights = [.24946, .20511, .11416, .043, .01096, .00189, .00022];
  final out = Float64List(source.length);
  for (var i = 6; i < source.length - 6; i++) {
    var v = source[i] * weights[0];
    for (var j = 1; j < weights.length; j++) {
      v += weights[j] * (source[i - j] + source[i + j]);
    }
    out[i] = v;
  }
  return out;
}

Float64List _novelty(Float64List rms) {
  final levels = _smooth(rms);
  final n = levels.length;
  final flux = Float64List(n), sums = Float64List(n + 1);
  for (var i = 5; i < n; i++) {
    flux[i] = math.max(0, levels[i] - levels[i - 5]);
    sums[i + 1] = sums[i] + flux[i];
  }
  for (var i = 0; i < n; i++) {
    final a = math.max(0, i - 500), b = math.min(n, i + 500);
    final mean = (sums[b] - sums[a]) / (b - a);
    flux[i] = math.min(14, flux[i] / math.max(.0004, mean));
  }
  return flux;
}

Float64List _attack(List<Float64List> rms) {
  final [low, mid, high] = rms.map(_novelty).toList();
  final out = Float64List(high.length);
  for (var i = 0; i < out.length - 16; i++) {
    var bass = 0.0, body = 0.0;
    for (var j = 0; j <= 16; j++) {
      bass = math.max(bass, low[i + j]);
      if (j <= 12) body = math.max(body, mid[i + j]);
    }
    out[i] = .53 * high[i] + .28 * body + .19 * bass;
  }
  return _smooth(out);
}

// Fold the attacks across adjacent repeats. The winning phase must still
// have a real onset in every individual beat that drives the animation.
({double offset, double contrast}) _fold(
  Float64List attack,
  int start,
  double stride,
) {
  final scores = <double>[];
  var offset = 0.0, best = 0.0;
  final column = <double>[];
  for (var phase = 0.0; phase < stride; phase += .5) {
    column.clear();
    var sum = 0.0;
    for (var i = 0.0; i < kickWindowFrames - stride; i += stride) {
      final x = i + phase;
      final left = x.floor();
      final a = attack[start + left],
          b = attack[start + math.min(left + 1, kickWindowFrames - 1)];
      final sample = a + (b - a) * (x - left);
      sum += sample;
      column.add(sample);
    }
    final score = .65 * _median(column) + .35 * sum / column.length;
    scores.add(score);
    if (score > best) {
      best = score;
      offset = phase;
    }
  }
  return (offset: offset, contrast: best / math.max(.1, _median(scores)));
}

double _median(List<double> values) {
  values.sort();
  return (values[(values.length - 1) ~/ 2] + values[values.length ~/ 2]) * .5;
}

// Repeating clean bass and loud orchestral attacks need not have the
// sustained mid-band harmonics of a distorted kick's tail.
double _texture(List<Float64List> rms, int index) {
  double level(int band, int start, int end) {
    var sum = 0.0;
    for (var i = index + start; i < index + end; i++) {
      final v = rms[band][i];
      sum += v * v;
    }
    return math.sqrt(sum / (end - start));
  }

  double norm(double a, double b, double c) =>
      math.max(.001, math.sqrt(a * a + b * b + c * c));
  final bass = level(0, 25, 78),
      mid = level(1, 25, 78),
      high = level(2, 25, 78);
  final treble = level(2, 0, 78);
  final energy = norm(level(0, 0, 78), level(1, 0, 78), treble);
  return _ramp(.24, .43, mid / math.max(.001, level(1, 0, 25))) *
      _ramp(.21, .36, mid / math.max(.001, bass)) *
      _ramp(.30, .55, bass / norm(bass, mid, high)) *
      _ramp(.10, .27, treble / energy) *
      _ramp(.025, .105, energy);
}

List<PlaybackKick> _supported(List<PlaybackKick> candidates) {
  candidates.sort((a, b) => a.time.compareTo(b.time));
  final hits = <PlaybackKick>[];
  for (final hit in candidates) {
    if (hits.isNotEmpty &&
        hit.time - hits.last.time < math.min(.185, .57 * hit.period)) {
      if (hit.weight > hits.last.weight) hits.last = hit;
    } else {
      hits.add(hit);
    }
  }
  final result = <PlaybackKick>[];
  for (final hit in hits) {
    var first = 0.0, second = 0.0;
    for (final other in hits) {
      final delta = (other.time - hit.time).abs();
      final n = (delta / hit.period).round();
      if (n < 1 ||
          n > 3 ||
          (other.period - hit.period).abs() >= .015 ||
          (delta - n * hit.period).abs() >= .021) {
        continue;
      }
      second = math.max(second, math.min(first, other.weight));
      first = math.max(first, other.weight);
    }
    final weight = hit.weight * _ramp(.12, .63, second);
    if (weight > .085) result.add(PlaybackKick(hit.time, hit.period, weight));
  }
  return result;
}
