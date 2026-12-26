import 'dart:math' as math;

import '../../domain/playback_dynamics.dart';

/// A time-locked stroke. New analysis windows may refine future hits, but
/// cannot replace a gesture in flight or replay an earlier onset.
class KickMotion {
  PlaybackKick? _active;
  Duration? _reported;
  double _clock = 0;
  double _reportAge = 0;
  double _correction = 0;
  double _scale = 1;
  double _velocity = 0;
  double _offset = 0;
  double pressure = 0;
  double compression = 0;
  double? get sourceTime => _reportAge <= .5 ? _clock : null;
  bool get releasing {
    final hit = _active;
    return hit != null && _clock >= hit.time + .036 * _scale;
  }

  double get strength => _active?.weight ?? 0;

  void reset() {
    _reported = null;
    _active = null;
    _offset = pressure = compression = 0;
  }

  void _sync(Duration position, double seconds) {
    _clock += seconds;
    _reportAge += seconds;
    if (position == _reported) return;
    final sample = position.inMicroseconds / Duration.microsecondsPerSecond;
    final error = sample - _clock;
    if (_reported == null || error.abs() > .105) {
      _active = null;
      _clock = sample;
    }
    _reported = position;
    _reportAge = 0;
    _correction = sample - _clock;
  }

  void advance({
    required Duration position,
    required double seconds,
    required List<PlaybackKick> kicks,
    required double speed,
  }) {
    _sync(position, seconds);
    final adjustment = _correction.clamp(-seconds * .12, seconds * .12);
    _clock += adjustment;
    _correction -= adjustment;
    if (_active case final hit? when _clock >= hit.time + .228 * _scale) {
      _active = null;
    }
    if (_active == null && _reportAge <= .5) {
      for (var i = 0; i < kicks.length; i++) {
        final hit = kicks[i];
        final until = hit.time - _clock;
        if (until > .070) break;
        if (until < 0) continue;
        var spacing = hit.period;
        if (i > 0) spacing = math.min(spacing, hit.time - kicks[i - 1].time);
        if (i + 1 < kicks.length) {
          spacing = math.min(spacing, kicks[i + 1].time - hit.time);
        }
        _scale = math.min(1, spacing / .333);
        if (until > .070 * _scale || _scale <= 0) continue;
        _active = hit;
        _velocity = speed;
        break;
      }
    }
    final hit = _active;
    pressure = compression = 0;
    if (hit == null) return;
    final t = (_clock - hit.time) / _scale;
    final strike = _ease((t + .022) / .042);
    final release = ((.166 - t) / .146).clamp(0.0, 1.0);
    pressure = hit.weight * strike * release * release;
    compression = hit.weight * _ease((t + .070) / .048) * (1 - strike);
  }

  // Offset is relative to ordinary travel and returns to zero each beat.
  // The floor reserves forward motion even during a coincident spring return.
  double travel(double baseline) {
    final hit = _active;
    final desired = hit == null
        ? 0.0
        : _lead((_clock - hit.time) / _scale) * _scale * _velocity * hit.weight;
    final delta = (desired - _offset).clamp(-.975 * baseline, 4.5 * baseline);
    _offset += delta;
    return baseline + delta;
  }

  static double _lead(double t) {
    if (t < -.022) return -.024 * _ease((t + .070) / .048);
    if (t < .036) return -.024 + .132 * _ease((t + .022) / .058);
    if (t < .068) return .108 - .97 * (t - .036);
    final remaining = (.228 - t) / .160;
    return .07696 * remaining * remaining;
  }

  static double _ease(double t) {
    final x = t.clamp(0.0, 1.0);
    return x * x * (3 - 2 * x);
  }
}
