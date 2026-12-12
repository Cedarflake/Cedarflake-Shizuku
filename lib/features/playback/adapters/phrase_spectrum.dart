import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fftea/fftea.dart';

import 'mel_flux.dart';

/// Centered on the existing mono tempo buffer. All envelopes share a 10 ms grid.
class PhraseSpectrum {
  PhraseSpectrum(Float32List pcm) {
    final fft = FFT(_size);
    final window = Window.hanning(_size);
    final work = Float64x2List(_size);
    final flux = MelFlux(_size ~/ 2, _hz, lag: 2, midCutoff: 4000);
    final projection = _PitchBands();
    final pitches = <Float64List>[];
    for (var i = 0; i * _rate < pcm.length * 100; i++) {
      final start = (i * _rate / 100).round() - _size ~/ 2;
      for (var j = 0; j < _size; j++) {
        final index = start + j;
        final x = index < 0 || index >= pcm.length ? 0.0 : pcm[index];
        work[j] = Float64x2(x * window[j], 0);
      }
      fft.inPlaceFft(work);
      final magnitude = work.discardConjugates().magnitudes();
      final low = _rms(magnitude, 32, 162);
      final body = _rms(magnitude, 162, 3600);
      final high = _rms(magnitude, 3600, 8000);
      final level = math.sqrt(low * low + body * body + high * high);
      bass.add(low);
      mid.add(body);
      air.add(high);
      rms.add(level);
      final bands = flux.process(magnitude, rangeDb: 80);
      attacks.add(level < .0018 ? 0 : bands[1]);
      final tone = projection.measure(magnitude);
      prominence.add(tone.prominence);
      pitches.add(tone.clean);
    }

    // Compare adjacent 40 ms neighborhoods. Small pitch bends stay on one note.
    final mean = List.generate(pitches.length, (i) {
      final frame = Float64List(pitches.first.length);
      for (var j = i - 2; j <= i + 1; j++) {
        final source = pitches[j.clamp(0, pitches.length - 1)];
        for (var k = 0; k < frame.length; k++) {
          frame[k] += .25 * source[k];
        }
      }
      return frame;
    });
    for (var i = 0; i < mean.length; i++) {
      change.add(
        mid[i] < .0009
            ? 0
            : _novelty(
                mean[math.max(0, i - 3)],
                mean[math.min(mean.length - 1, i + 3)],
              ),
      );
    }
  }

  static const _size = 1024;
  static const _rate = 22050;
  static const _hz = _rate / _size;

  final bass = <double>[];
  final mid = <double>[];
  final air = <double>[];
  final rms = <double>[];
  final attacks = <double>[];
  final prominence = <double>[];
  final change = <double>[];

  static double _rms(Float64List bins, int from, int to) {
    var power = 0.0;
    final end = (to / _hz).ceil();
    for (var i = (from / _hz).ceil(); i < end; i++) {
      power += bins[i] * bins[i];
    }
    return math.sqrt(power) / _size;
  }

  static double _novelty(Float64List before, Float64List after) {
    var rise = 0.0, dot = 0.0, prev = 0.0, next = 0.0;
    for (var j = 0; j < after.length; j++) {
      final nearby = math.max(
        before[j],
        math.max(
          before[math.max(j - 1, 0)],
          before[math.min(j + 1, before.length - 1)],
        ),
      );
      final gain = math.max(0.0, after[j] - .91 * nearby);
      rise += gain * gain;
      dot += before[j] * after[j];
      prev += before[j] * before[j];
      next += after[j] * after[j];
    }
    return .4 * rise / math.max(.003, .5 * (prev + next)) +
        .6 * (1 - dot / math.max(.003, math.sqrt(prev * next)));
  }
}

class _PitchBands {
  _PitchBands() {
    for (var note = -18; note <= 40; note++) {
      final weights = <(int, double)>[];
      var sum = 0.0;
      for (var bin = 1; bin * PhraseSpectrum._hz < 4300; bin++) {
        final hz = bin * PhraseSpectrum._hz;
        if (hz <= 160) continue;
        final pitch = 12 * math.log(hz / 440) / math.ln2;
        final weight = 1 - (pitch - note).abs() / 1.3;
        if (weight <= 0) continue;
        weights.add((bin, weight));
        sum += weight;
      }
      _bands.add([for (final (bin, weight) in weights) (bin, weight / sum)]);
    }
  }

  final _bands = <List<(int, double)>>[];

  ({double prominence, Float64List clean}) measure(Float64List bins) {
    final tone = Float64List(_bands.length);
    var total = 0.0, peaks = 0.0;
    for (var i = 0; i < tone.length; i++) {
      for (final (bin, weight) in _bands[i]) {
        tone[i] += bins[bin] * weight;
      }
      total += tone[i];
    }
    final clean = Float64List(tone.length);
    for (var i = 0; i < tone.length; i++) {
      var neighbors = 0.0;
      for (var j = i - 3; j <= i + 3; j++) {
        neighbors += tone[j.clamp(0, tone.length - 1)];
      }
      final floor = neighbors / 7;
      peaks += math.max(0.0, tone[i] - floor);
      clean[i] = math.sqrt(math.max(0.0, tone[i] - .85 * floor));
    }
    return (prominence: peaks / math.max(total, 1e-6), clean: clean);
  }
}
