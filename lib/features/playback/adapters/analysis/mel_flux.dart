import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

/// Positive log-power changes shared by live accents and windowed note detection.
class MelFlux {
  MelFlux(
    int binCount,
    double hzPerBin, {
    this.lag = 1,
    double midCutoff = 2500,
  }) : assert(lag > 0) {
    final low = _toMel(30);
    final high = _toMel(math.min(8000, binCount * hzPerBin));
    final edges = List.generate(98, (i) => _toHz(low + (high - low) * i / 97));
    for (var i = 0; i < 96; i++) {
      final start = (edges[i] / hzPerBin).ceil().clamp(0, binCount);
      final end = (edges[i + 2] / hzPerBin).ceil().clamp(start, binCount);
      final weights = Float64List(end - start);
      final area = 2 / (edges[i + 2] - edges[i]);
      for (var j = start; j < end; j++) {
        final hz = j * hzPerBin;
        weights[j - start] =
            math.max(
              0.0,
              math.min(
                (hz - edges[i]) / (edges[i + 1] - edges[i]),
                (edges[i + 2] - hz) / (edges[i + 2] - edges[i + 1]),
              ),
            ) *
            area;
      }
      final frequency = _toHz(low + (high - low) * i / 95);
      _filters.add((
        start: start,
        weights: weights,
        band: frequency < 250 ? 0 : (frequency < midCutoff ? 1 : 2),
      ));
    }
  }

  final _filters = <({int start, Float64List weights, int band})>[];
  final int lag;
  final _history = ListQueue<Float64List>();

  Float64List process(Float64List magnitude, {double? rangeDb}) {
    final current = Float64List(96);
    for (var i = 0; i < _filters.length; i++) {
      final filter = _filters[i];
      var power = 0.0;
      for (var j = 0; j < filter.weights.length; j++) {
        final value = magnitude[filter.start + j];
        power += value * value * filter.weights[j];
      }
      current[i] = 10 * math.log(math.max(power, 1e-12)) / math.ln10;
    }
    // Ignore changes buried below the analysis range of the current chord.
    final floor = rangeDb == null
        ? double.negativeInfinity
        : current.reduce(math.max) - rangeDb;
    final flux = Float64List(3);
    final counts = Int32List(3);
    if (_history.length == lag) {
      final previous = _history.removeFirst();
      for (var i = 0; i < current.length; i++) {
        final band = _filters[i].band;
        final reference = math.max(
          math.max(floor, previous[i]),
          math.max(previous[math.max(0, i - 1)], previous[math.min(95, i + 1)]),
        );
        flux[band] += math.max(0.0, current[i] - reference);
        counts[band]++;
      }
      for (var i = 0; i < 3; i++) {
        if (counts[i] > 0) flux[i] /= counts[i];
      }
    }
    _history.addLast(current);
    return flux;
  }
}

double _toMel(double hz) =>
    hz < 1000 ? hz * 3 / 200 : 15 + math.log(hz / 1000) * 27 / math.log(6.4);
double _toHz(double mel) =>
    mel < 15 ? mel * 200 / 3 : 1000 * math.exp((mel - 15) * math.log(6.4) / 27);
