import 'dart:math' as math;
import 'dart:typed_data';

import '../../domain/playback_dynamics.dart';
import '../../domain/playback_phrasing.dart';
import 'phrase_spectrum.dart';

/// Reuses the tempo worker's 22,050 Hz mono window. All indices here are 10 ms.
PlaybackPhrasing? detectPhrasing(Float32List mono, List<PlaybackKick> kicks) {
  if (mono.length < 4 * 22050 ||
      mono.length > 12 * 22050 ||
      mono.any((v) => !v.isFinite)) {
    return null;
  }
  final s = PhraseSpectrum(mono);
  final n = s.rms.length;
  final level = _mean(s.rms, 11);
  final reference = math.max(.006, _percentile(level, .90));
  final local = _mean(level, 88);
  final presence = _mean(
    _series(n, (i) => _ramp(.12, .62, s.rms[i] / math.max(.001, local[i]))),
    130,
  );
  final change = _mean(s.change, 92);
  final tonal = _mean(s.prominence, 68);
  final bass = _mean(s.bass, 11);
  final share = _mean(
    _series(n, (i) => s.bass[i] / math.max(.001, s.rms[i])),
    80,
  );
  final treble = _mean(
    _series(n, (i) => s.air[i] / math.max(.001, s.rms[i])),
    74,
  );
  final notes = _notes(s, local);
  final density = notes.density;
  final context = _mean(density, 160);
  final background = _mean(context, 450);
  final repetition = _mean(notes.strength, 85);
  final impacts = Float64List(n);
  for (final hit in kicks) {
    if (hit.weight < .28) continue;
    final i = (hit.time * 100).round();
    if (i >= 0 && i < n) impacts[i] = 100;
  }
  final strikes = _smooth(impacts, 75);

  // Speech can have fast attacks too. Require an accompaniment, connected
  // pitches or a persistent beat before adding a second layer of movement.
  // A rapid solo can change pitch as often as speech but has little broadband noise.
  final solo = _series(
    n,
    (i) => _ramp(.32, .4, tonal[i]) * _ramp(.055, .014, treble[i]),
  );
  final backing = _mean(
    _series(n, (i) {
      final continuous = _ramp(.59, .84, presence[i]);
      final pitched = _ramp(.155, .23, tonal[i]) * _ramp(.25, .166, change[i]);
      final bassLine = _ramp(.30, .55, share[i]);
      final bright = _ramp(.12, .235, treble[i]) * _ramp(.263, .208, change[i]);
      return continuous *
          math.max(math.max(solo[i], pitched), math.max(bright, bassLine));
    }),
    240,
  );
  final music = _smooth(
    _series(
      n,
      (i) =>
          _ramp(.0006, .0032, local[i]) *
          math.max(_ramp(.32, 1.8, strikes[i]), _ramp(.28, .69, backing[i])),
    ),
    18,
  );

  final bed = _mean(
    _series(
      n,
      (i) =>
          _ramp(.64, .82, bass[i] / math.max(.001, level[i])) *
          _ramp(.30, .59, bass[i] / reference),
    ),
    75,
  );
  final weight = _smooth(
    _series(
      n,
      (i) =>
          _ramp(.49, .82, bed[i]) *
          _ramp(.25, .19, tonal[i]) *
          _ramp(6.4, 3.7, density[i]),
    ),
    35,
  );

  // A beat gap is too short to lower the pace. Compare with the preceding
  // phrase and release promptly on the first audible return.
  final prior = _mean(level, 63);
  final fading = _mean(
    _series(n, (i) {
      final recent = math.max(
        prior[math.max(0, i - 74)],
        prior[math.max(0, i - 152)],
      );
      final drop =
          20 *
          math.log(
            math.max(.02 * reference, recent) /
                math.max(.01 * reference, level[i]),
          ) /
          math.ln10;
      return _ramp(9.5, 15, drop) * _ramp(.56, .84, recent / reference);
    }),
    16,
  );

  final frames = <PhraseFrame>[];
  for (var i = 0; i < n; i += 100 ~/ PlaybackPhrasing.framesPerSecond) {
    final connected =
        _ramp(.165, .235, tonal[i]) *
        math.max(solo[i], _ramp(.253, .157, change[i])) *
        _ramp(.58, .84, presence[i]);
    final keys =
        connected *
        _ramp(.124, .042, treble[i]) *
        _ramp(.43, 1.62, repetition[i]);
    final run =
        connected *
        _ramp(4.55, 7.15, density[i]) *
        _ramp(.14, .46, notes.chain[i]) *
        _ramp(.85, .44, share[i]);
    frames.add(
      PhraseFrame(
        music: music[i],
        density: density[i],
        contrast: _tanh((density[i] - background[i]) / 1.7),
        contour: _tanh((context[i] - background[i]) / 1.5),
        run: run,
        articulation: keys * _ramp(.94, 3.5, repetition[i]),
        note: notes.envelope[i] * math.max(keys, run),
        bass: weight[i],
        lull:
            _ramp(.32, .75, fading[i]) * _ramp(.56, .23, level[i] / reference),
        strikes: _ramp(.8, 2.5, strikes[i]),
      ),
    );
  }
  return PlaybackPhrasing(frames);
}

({
  Float64List density,
  Float64List strength,
  Float64List chain,
  Float64List envelope,
})
_notes(PhraseSpectrum s, List<double> local) {
  final n = s.rms.length;
  final peaks = _peaks(s.attacks);
  final starts = Float64List(n);
  final strength = Float64List(n);
  final envelope = Float64List(n);
  final chain = Float64List(n);
  final mid = _mean(s.mid, 2);
  for (var p = 0; p < peaks.length; p++) {
    final i = peaks[p];

    final before = p == 0 ? 100 : i - peaks[p - 1];
    final after = p + 1 == peaks.length ? 100 : peaks[p + 1] - i;
    chain[i] = 100 * _ramp(20, 14, math.max(before, after).toDouble());
    final rise =
        (mid[math.min(n - 1, i + 4)] - mid[math.max(0, i - 4)]) /
        math.max(.003, local[i]);
    var change = 0.0;
    for (var j = math.max(0, i - 3); j <= math.min(n - 1, i + 3); j++) {
      change = math.max(change, s.change[j]);
    }
    // A sustained low-frequency bed may have many shallow local maxima
    // relative to its own floor. Count only supported arrivals in that texture.
    final bed =
        _ramp(.58, .8, s.bass[i] / math.max(.001, s.rms[i])) *
        _ramp(.25, .175, s.prominence[i]);
    starts[i] = 100 * (1 - bed * (1 - _ramp(.68, 1.36, s.attacks[i])));
    final novelty = _ramp(.118, .473, change);
    final attack = _ramp(.8, 4.25, s.attacks[i]);
    final gain =
        (.28 + .72 * _ramp(.06, .78, rise)) *
        (.42 * novelty + .58 * attack) *
        _ramp(.33, 1, novelty + .72 * attack) *
        _ramp(.0012, .006, mid[i]);
    if (gain < .115) continue;
    strength[i] = 100 * gain;
    // The tail ends sooner in a run. Overlapping harmonics cannot stack hits.
    final decay = (.25 * after).clamp(4.3, 9.7);
    for (var j = math.max(0, i - 6); j < math.min(n, i + 46); j++) {
      final dt = j - i;
      final value = dt < 0
          ? math.exp(-.5 * dt * dt / (2.7 * 2.7))
          : math.exp(-dt / decay) * (1 + .56 * dt / decay);
      envelope[j] = math.max(envelope[j], (.24 + .76 * gain) * value);
    }
  }
  final count = _smooth(starts, 48);
  final connected = _smooth(chain, 48);
  return (
    density: count,
    strength: strength,
    envelope: envelope,
    chain: _series(n, (i) => connected[i] / math.max(1, count[i])),
  );
}

List<int> _peaks(List<double> input) {
  final threshold = (.5 * _percentile(input, .88)).clamp(.49, 1.12);
  final candidates = <int>[];
  for (var i = 1; i < input.length - 1; i++) {
    final value = input[i];
    if (value < threshold || value <= input[i - 1] || value < input[i + 1]) {
      continue;
    }
    var left = value, right = value;
    for (var j = 1; j <= 7; j++) {
      left = math.min(left, input[math.max(0, i - j)]);
      right = math.min(right, input[math.min(input.length - 1, i + j)]);
    }
    if (value - math.max(left, right) >= threshold) candidates.add(i);
  }
  candidates.sort((a, b) => input[b].compareTo(input[a]));
  final occupied = List<bool>.filled(input.length, false);
  final peaks = <int>[];
  for (final i in candidates) {
    if (occupied[i]) continue;
    peaks.add(i);
    occupied.fillRange(math.max(0, i - 6), math.min(input.length, i + 7), true);
  }
  return peaks..sort();
}

double _percentile(List<double> values, double fraction) {
  final sorted = Float64List.fromList(values)..sort();
  return sorted[((values.length - 1) * fraction).round()];
}

Float64List _series(int n, double Function(int) value) =>
    Float64List(n)..setAll(0, Iterable.generate(n, value));

Float64List _smooth(List<double> data, int radius) =>
    _mean(_mean(data, radius), radius);

Float64List _mean(List<double> data, int radius) {
  final sums = Float64List(data.length + 1);
  for (var i = 0; i < data.length; i++) {
    sums[i + 1] = sums[i] + data[i];
  }
  return _series(data.length, (i) {
    final a = math.max(0, i - radius);
    final b = math.min(data.length, i + radius + 1);
    return (sums[b] - sums[a]) / (b - a);
  });
}

double _ramp(double low, double high, double value) {
  final x = ((value - low) / (high - low)).clamp(0.0, 1.0);
  return x * x * (3 - 2 * x);
}

double _tanh(double value) => 2 / (1 + math.exp(-2 * value)) - 1;
