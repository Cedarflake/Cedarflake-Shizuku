import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:mpv_audio_kit/mpv_audio_kit.dart' as mpv;

import '../domain/playback_dynamics.dart';

/// Causal spectral evidence for motion; owns no decoder, FFT, or playback clock.
class MpvMotionFeatures {
  final _history = ListQueue<({double time, Float64List magnitude})>();
  final _temporal = Float64List(32);
  final _frequency = Float64List(63);
  final _scales = List.generate(3, (_) => _FluxScale());
  final _onsets = _OnsetPeaks();
  final _rhythm = _RhythmEvidence();
  _MelFlux? _mel;
  Float32List? _previousBins;
  double? _previousTime;
  int _sampleRate = 0;
  double _energy = 0;
  double _sustain = 1;
  double _density = 0;
  double _regularity = 0;
  double _nextSeparation = 0;
  double _currentSustain = 1;

  ({PlaybackMotionFeatures features, PlaybackAccent? accent}) process(
    mpv.FftFrame spectrum,
    double levelDb,
    double dt,
  ) {
    final time = spectrum.timestamp.inMicroseconds / 1e6;
    final bins = spectrum.bins;
    if (_sampleRate != spectrum.sampleRate ||
        _previousBins?.length != bins.length ||
        (_previousTime != null &&
            (time <= _previousTime! || time - _previousTime! > 0.25))) {
      _reset();
      _sampleRate = spectrum.sampleRate;
    }
    dt = dt.isFinite && dt > 0 ? dt.clamp(0.001, 0.25) : 1 / 30;
    final rawEnergy = _unit((levelDb + 36) / 30);
    _energy = _previousTime == null
        ? rawEnergy
        : _smooth(_energy, rawEnergy, dt, 0.35);
    if (bins.isEmpty || spectrum.sampleRate <= 60) {
      return (features: _features(0), accent: null);
    }

    final hzPerBin = spectrum.sampleRate / (bins.length * 2);
    final magnitude = Float64List(bins.length);
    final previous = _previousBins;
    for (var i = 0; i < bins.length; i++) {
      final value = _unit(bins[i]);
      // BandProcessor bins are normalized [-80, 0] dB, not linear power.
      magnitude[i] = value == 0
          ? 0
          : math.exp((value * 80 - 80) * math.ln10 / 20);
    }
    final flux = (_mel ??= _MelFlux(bins.length, hzPerBin)).process(magnitude);
    for (var band = 0; band < 3; band++) {
      flux[band] = _scales[band].normalize(flux[band], time);
    }
    final activity = 0.55 * flux[0] + 0.30 * flux[1] + 0.15 * flux[2];

    _history.add((time: time, magnitude: magnitude));
    while (_history.length > 32 || time - _history.first.time > 0.3) {
      _history.removeFirst();
    }
    if (time >= _nextSeparation) {
      // The slow timbre feature uses the middle of the available 300ms window.
      // Its ~150ms delay preserves centered H/P separation for pitched attacks;
      // the independent onset path still responds after its 40ms confirmation.
      final centered = _history.elementAt(_history.length ~/ 2).magnitude;
      _currentSustain = _separate(centered, hzPerBin);
      _nextSeparation = time + 0.03;
    }
    _sustain = _smooth(_sustain, _currentSustain, dt, 0.6);

    PlaybackAccent? candidate;
    if (previous != null && levelDb.isFinite && levelDb >= -48) {
      var confidence = _unit(0.25 + 0.5 * flux[0] + 0.25 * flux[1]);
      if (flux[0] < 0.12 && flux[2] > 0.6) confidence *= 0.5;
      candidate = PlaybackAccent(
        strength: _unit(activity * (0.35 + 0.65 * rawEnergy)),
        low: flux[0],
        confidence: confidence,
      );
    }
    final accent = _onsets.add(time, activity, candidate);

    final score = accent == null
        ? 0.0
        : math.pow(accent.strength, 0.8) *
              math.pow(accent.confidence, 1.5) *
              (0.3 + 0.7 * accent.low);
    final impulse = math.max(0.0, score - 0.2) / 0.8;
    _density = _smooth(_density, impulse / dt, dt, 0.6).clamp(0.0, 16.0);
    final periodicity = _rhythm.add(time, activity);
    _regularity = _smooth(_regularity, periodicity, dt, 0.5);
    _previousBins = bins;
    _previousTime = time;
    return (features: _features(activity), accent: accent);
  }

  PlaybackMotionFeatures _features(double activity) => PlaybackMotionFeatures(
    energy: _energy,
    activity: activity,
    sustain: _sustain,
    regularity: _regularity,
    impactDensity: _density,
  );

  double _separate(Float64List magnitude, double hzPerBin) {
    final radius = (15 * 22050 / 1024 / hzPerBin).round().clamp(1, 31);
    var harmonicEnergy = 0.0;
    var percussiveEnergy = 0.0;
    for (var i = 0; i < magnitude.length; i++) {
      var count = 0;
      for (final entry in _history) {
        _temporal[count++] = entry.magnitude[i];
      }
      final h = _median(_temporal, count);
      count = 0;
      for (var j = i - radius; j <= i + radius; j++) {
        // Reflect the full spectrum; repeating a cropped bass bin mistakes
        // pitched low notes for broadband percussion.
        final reflected = j % (magnitude.length * 2);
        final index = reflected < magnitude.length
            ? reflected
            : magnitude.length * 2 - 1 - reflected;
        _frequency[count++] = magnitude[index];
      }
      final p = _median(_frequency, count);
      final h2 = h * h, p2 = p * p;
      final harmonicMask = h2 == 0 ? 0.0 : h2 / (h2 + 4 * p2);
      final percussiveMask = p2 == 0 ? 0.0 : p2 / (p2 + 4 * h2);
      final power = magnitude[i] * magnitude[i];
      harmonicEnergy += power * harmonicMask * harmonicMask;
      percussiveEnergy += power * percussiveMask * percussiveMask;
    }
    final total = harmonicEnergy + percussiveEnergy;
    return total <= 1e-12 ? 1 : _unit(harmonicEnergy / total);
  }

  void _reset() {
    _history.clear();
    _onsets.reset();
    for (final scale in _scales) {
      scale.reset();
    }
    _rhythm.reset();
    _mel = null;
    _previousBins = null;
    _previousTime = null;
    _energy = 0;
    _sustain = 1;
    _density = 0;
    _regularity = 0;
    _nextSeparation = 0;
    _currentSustain = 1;
  }
}

class _OnsetPeaks {
  final _frames =
      ListQueue<({double time, double value, PlaybackAccent? accent})>();
  double _checkedThrough = double.negativeInfinity;
  double _lastPeak = double.negativeInfinity;

  PlaybackAccent? add(double time, double value, PlaybackAccent? candidate) {
    _frames.add((time: time, value: value, accent: candidate));
    while (_frames.length > 64 || time - _frames.first.time > 0.2) {
      _frames.removeFirst();
    }
    PlaybackAccent? result;
    // Preserve the candidate's original strength while waiting for the
    // documented peak_pick post-average window, instead of consuming a rise.
    for (final frame in _frames) {
      if (frame.time <= _checkedThrough || frame.time > time - 0.04) continue;
      _checkedThrough = frame.time;
      final accent = frame.accent;
      if (accent == null || frame.time - _lastPeak <= 0.08) continue;
      var maximum = 0.0, total = 0.0;
      var count = 0;
      for (final neighbor in _frames) {
        final offset = neighbor.time - frame.time;
        if (offset >= -0.03 && offset < 0.02) {
          maximum = math.max(maximum, neighbor.value);
        }
        if (offset >= -0.12 && offset < 0.04) {
          total += neighbor.value;
          count++;
        }
      }
      if (count > 0 &&
          frame.value >= maximum &&
          frame.value >= total / count + 0.1) {
        _lastPeak = frame.time;
        if (result == null ||
            accent.strength * accent.confidence >
                result.strength * result.confidence) {
          result = accent;
        }
      }
    }
    return result;
  }

  void reset() {
    _frames.clear();
    _checkedThrough = _lastPeak = double.negativeInfinity;
  }
}

class _FluxScale {
  static const _bucketDb = 0.05;
  final _histogram = List<int>.filled(1601, 0);
  int _positive = 0;
  double _scale = 0.5;
  double _nextUpdate = 0;

  double normalize(double value, double time) {
    // A bounded cumulative percentile preserves contrast between sections;
    // a recent-window percentile promotes quiet notes after a strong passage.
    if (value > 0.05) {
      final bucket = (value / _bucketDb).round().clamp(
        0,
        _histogram.length - 1,
      );
      _histogram[bucket]++;
      _positive++;
    }
    if (time >= _nextUpdate) {
      if (_positive > 0) {
        final target = (_positive * 0.9).ceil();
        var count = 0;
        for (var i = 0; i < _histogram.length; i++) {
          count += _histogram[i];
          if (count >= target) {
            _scale = math.max(0.5, i * _bucketDb);
            break;
          }
        }
      }
      _nextUpdate = time + 0.25;
    }
    return _unit(value / _scale);
  }

  void reset() {
    _histogram.fillRange(0, _histogram.length, 0);
    _positive = 0;
    _scale = 0.5;
    _nextUpdate = 0;
  }
}

class _MelFlux {
  _MelFlux(int binCount, double hzPerBin) {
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
        band: frequency < 250 ? 0 : (frequency < 2500 ? 1 : 2),
      ));
    }
  }

  final _filters = <({int start, Float64List weights, int band})>[];
  Float64List? _previous;

  Float64List process(Float64List magnitude) {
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
    final flux = Float64List(3);
    final counts = Int32List(3);
    final previous = _previous;
    if (previous != null) {
      for (var i = 0; i < current.length; i++) {
        final band = _filters[i].band;
        final reference = math.max(
          previous[i],
          math.max(previous[math.max(0, i - 1)], previous[math.min(95, i + 1)]),
        );
        flux[band] += math.max(0.0, current[i] - reference);
        counts[band]++;
      }
      for (var i = 0; i < 3; i++) {
        if (counts[i] > 0) flux[i] /= counts[i];
      }
    }
    _previous = current;
    return flux;
  }
}

double _toMel(double hz) =>
    hz < 1000 ? hz * 3 / 200 : 15 + math.log(hz / 1000) * 27 / math.log(6.4);
double _toHz(double mel) =>
    mel < 15 ? mel * 200 / 3 : 1000 * math.exp((mel - 15) * math.log(6.4) / 27);

class _RhythmEvidence {
  static const _step = 0.03;
  final _ring = Float64List(134);
  final _windowed = Float64List(134);
  int _cursor = 0, _count = 0;
  double? _previousTime, _nextTime;
  double _previous = 0, _floor = 0, _nextUpdate = 0, _value = 0;

  double add(double time, double value) {
    _nextTime ??= time;
    final previousTime = _previousTime ?? time;
    while (_nextTime! <= time) {
      final ratio = time == previousTime
          ? 1.0
          : ((_nextTime! - previousTime) / (time - previousTime)).clamp(
              0.0,
              1.0,
            );
      final sample = _previous + (value - _previous) * ratio;
      _floor = _smooth(_floor, sample, _step, 2);
      _ring[_cursor] = math.max(0, sample - _floor);
      _cursor = (_cursor + 1) % _ring.length;
      _count = math.min(_count + 1, _ring.length);
      _nextTime = _nextTime! + _step;
    }
    _previousTime = time;
    _previous = value;
    if (time < _nextUpdate) return _value;
    _nextUpdate = time + 0.12;
    if (_count < 24) return _value = 0;

    var energy = 0.0;
    for (var i = 0; i < _ring.length; i++) {
      final window = 0.5 - 0.5 * math.cos(2 * math.pi * i / (_ring.length - 1));
      final sample = _ring[(_cursor + i) % _ring.length] * window;
      _windowed[i] = sample;
      energy += sample * sample;
    }
    var peak = 0.0;
    if (energy > 1e-8) {
      for (var lag = 6; lag < 40 && lag * 2 < _count; lag++) {
        var correlation = 0.0;
        for (var i = lag; i < _windowed.length; i++) {
          correlation += _windowed[i] * _windowed[i - lag];
        }
        peak = math.max(peak, correlation / energy);
      }
    }
    return _value = _unit((peak - 0.1) / 0.5);
  }

  void reset() {
    _ring.fillRange(0, _ring.length, 0);
    _cursor = _count = 0;
    _previousTime = _nextTime = null;
    _previous = _floor = _nextUpdate = _value = 0;
  }
}

double _median(Float64List values, int count) {
  for (var i = 1; i < count; i++) {
    final value = values[i];
    var j = i - 1;
    while (j >= 0 && values[j] > value) {
      values[j + 1] = values[j];
      j--;
    }
    values[j + 1] = value;
  }
  final middle = count ~/ 2;
  return count.isOdd
      ? values[middle]
      : (values[middle - 1] + values[middle]) / 2;
}

double _unit(double value) => value.isFinite ? value.clamp(0.0, 1.0) : 0;
double _smooth(double previous, double target, double dt, double seconds) =>
    target + (previous - target) * math.exp(-dt / seconds);
