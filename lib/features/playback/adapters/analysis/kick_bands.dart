import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fftea/fftea.dart';

// Third-order Butterworth band passes, 22050 Hz input. Each row is
// (gain, numerator, denominator) with the leading coefficients normalized.
typedef _Section = (double, double, double, double, double);
const _filters = <List<_Section>>[
  [
    // 35–155 Hz
    (.000004831071, 2, 1, -1.96594425039, .966377367699),
    (1, 0, -1, -1.971322218315, .973050157021),
    (1, -2, 1, -1.993041941373, .993152329167),
  ],
  [
    // 155–800 Hz
    (.00065109449, 2, 1, -1.822002207866, .831239393993),
    (1, 0, -1, -1.816670394043, .860099960079),
    (1, -2, 1, -1.965829908381, .967959099658),
  ],
  [
    // 800–4800 Hz
    (.078180390043, 2, 1, -.355606481795, .451396304404),
    (1, 0, -1, -1.010835879546, .218893596096),
    (1, -2, 1, -1.779475220322, .83131911476),
  ],
];

const _rate = 11025;
const _hop = 22;
const kickFrameSeconds = _hop / _rate;
const kickWindowFrames = 1600;

class KickBands {
  KickBands(Float32List pcm)
    : _bands = [for (final filter in _filters) _filter(pcm, filter)] {
    for (final band in _bands) {
      final levels = Float64List(band.length ~/ _hop);
      for (var i = 0; i < levels.length; i++) {
        var power = 0.0;
        for (var j = i * _hop; j < (i + 1) * _hop; j++) {
          power += band[j] * band[j];
        }
        levels[i] = math.sqrt(power / _hop);
      }
      rms.add(levels);
    }
  }

  final List<Float32List> _bands;
  final rms = <Float64List>[];
  final _fft = FFT(65536);
  final _work = Float64x2List(65536);

  static Float32List _filter(Float32List pcm, List<_Section> sections) {
    final buffer = Float64List.fromList(pcm);
    for (final (gain, b1, b2, a1, a2) in sections) {
      var z1 = 0.0, z2 = 0.0;
      for (var i = 0; i < buffer.length; i++) {
        final x = buffer[i] * gain;
        final y = x + z1;
        z1 = b1 * x - a1 * y + z2;
        z2 = b2 * x - a2 * y;
        buffer[i] = y;
      }
    }
    // The highest pass band ends below the new Nyquist frequency.
    final out = Float32List(pcm.length ~/ 2);
    for (var i = 0; i < out.length; i++) {
      out[i] = buffer[i * 2];
    }
    return out;
  }

  // Zero padding prevents correlation with the opposite edge of the window.
  Float64List _correlations(Float32List band, int start) {
    const size = kickWindowFrames * _hop;
    for (var i = 0; i < size; i++) {
      _work[i] = Float64x2(band[start + i], 0);
    }
    _work.fillRange(size, _work.length, Float64x2.zero());
    _fft.inPlaceFft(_work);
    for (var i = 0; i < _work.length; i++) {
      final value = _work[i];
      _work[i] = Float64x2(value.x * value.x + value.y * value.y, 0);
    }
    _fft.inPlaceInverseFft(_work);
    final total = math.max(1e-8, _work[0].x);
    final corr = Float64List((_rate * 1.13).ceil());
    for (var i = 1; i < corr.length; i++) {
      corr[i] =
          math.max(_work[i - 1].x, math.max(_work[i].x, _work[i + 1].x)) /
          total;
    }
    return corr;
  }

  ({double period, double score, double high}) repetition(int start) {
    final [low, mid, high] = [
      for (final b in _bands) _correlations(b, start * _hop),
    ];
    double combined(int i) => .20 * low[i] + .37 * mid[i] + .43 * high[i];
    var best = 0.0, lag = 0;
    for (var i = (_rate * .205).round(); i < _rate * .56; i++) {
      final score = combined(i) + .32 * combined(i * 2);
      if (score > best) {
        best = score;
        lag = i;
      }
    }
    return (period: lag / _rate, score: best, high: high[lag]);
  }
}
