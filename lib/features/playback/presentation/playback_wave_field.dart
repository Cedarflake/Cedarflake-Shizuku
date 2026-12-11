import 'dart:math' as math;
import 'dart:typed_data';

/// Phase deposited along travelled distance, so changing density cannot stretch
/// waves that are already on screen. The ring covers 16384 logical pixels.
class PlaybackWaveField {
  static const spacing = 4.0;
  static const _capacity = 4096;
  static const _tau = 2 * math.pi;
  static const _initialWaveNumber = _tau / 40;

  final _phases = Float64List(_capacity);
  final _waveNumbers = Float64List(_capacity)..[0] = _initialWaveNumber;
  int _lastIndex = 0;
  double _distance = 0;
  double _phase = 0;
  double _waveNumber = _initialWaveNumber;

  double advance(double distance, double wavelength) {
    final length = distance - _distance;
    if (length <= 0) return _phase;
    final nextWaveNumber = _tau / wavelength;
    final phaseDelta = (_waveNumber + nextWaveNumber) * 0.5 * length;
    final nextPhase = _phase + phaseDelta;
    final nextIndex = (distance / spacing).floor();
    for (var index = _lastIndex + 1; index <= nextIndex; index++) {
      final sample = _interpolate(
        index * spacing - _distance,
        length,
        _phase,
        nextPhase,
        _waveNumber,
        nextWaveNumber,
      );
      _phases[index % _capacity] = sample.phase % _tau;
      _waveNumbers[index % _capacity] = sample.waveNumber;
    }
    _lastIndex = nextIndex;
    _distance = distance;
    _phase = nextPhase % _tau;
    _waveNumber = nextWaveNumber;
    return _phase;
  }

  ({double phase, double waveNumber}) sample(double distance) {
    final oldest = math.max(0, _lastIndex - _capacity + 1);
    if (distance <= oldest * spacing) {
      final waveNumber = _waveNumbers[oldest % _capacity];
      return (
        phase:
            _phases[oldest % _capacity] +
            (distance - oldest * spacing) * waveNumber,
        waveNumber: waveNumber,
      );
    }
    final index = math.min((distance / spacing).floor(), _lastIndex);
    final start = index * spacing;
    final phase = _phases[index % _capacity];
    final waveNumber = _waveNumbers[index % _capacity];
    final end = index == _lastIndex ? _distance : start + spacing;
    if (end <= start) return (phase: phase, waveNumber: waveNumber);
    final nextPhase = index == _lastIndex
        ? _phase
        : _phases[(index + 1) % _capacity];
    return _interpolate(
      distance - start,
      end - start,
      phase,
      phase + (nextPhase - phase) % _tau,
      waveNumber,
      index == _lastIndex ? _waveNumber : _waveNumbers[(index + 1) % _capacity],
    );
  }

  static ({double phase, double waveNumber}) _interpolate(
    double offset,
    double length,
    double start,
    double end,
    double startSlope,
    double endSlope,
  ) {
    final t = (offset / length).clamp(0.0, 1.0);
    final t2 = t * t;
    final t3 = t2 * t;
    return (
      phase:
          (2 * t3 - 3 * t2 + 1) * start +
          (t3 - 2 * t2 + t) * length * startSlope +
          (-2 * t3 + 3 * t2) * end +
          (t3 - t2) * length * endSlope,
      waveNumber:
          ((6 * t2 - 6 * t) * start +
              (3 * t2 - 4 * t + 1) * length * startSlope +
              (-6 * t2 + 6 * t) * end +
              (3 * t2 - 2 * t) * length * endSlope) /
          length,
    );
  }
}
