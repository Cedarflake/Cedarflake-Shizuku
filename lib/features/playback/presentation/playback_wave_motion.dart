import 'dart:math' as math;

import '../domain/playback_dynamics.dart';

typedef _Mix = ({double pulse, double elastic, double flow});

class PlaybackWaveState {
  const PlaybackWaveState({
    this.phase = 0,
    this.speed = 4 / 3,
    this.amplitude = 3,
    this.wavelength = 40,
    this.sharpness = 0,
    this.impact = 0,
    this.pulse = 0,
    this.elastic = 0,
    this.flow = 1,
  });

  /// Radians at x = 0, independent of viewport width and playback progress.
  final double phase;
  final double speed;
  final double amplitude;
  final double wavelength;
  final double sharpness;
  final double impact;
  final double pulse;
  final double elastic;
  final double flow;

  double height(double x) {
    final angle = x / wavelength * _tau - phase;
    final sine = math.sin(angle);
    final edged = _tanh(sine * 2.2) / _tanh(2.2);
    final bounce = elastic * impact * 0.16;
    return amplitude *
        (sine * (1 - sharpness) +
            edged * sharpness +
            bounce * math.sin(angle * 2)) /
        (1 + bounce);
  }

  double slope(double x) {
    final angle = x / wavelength * _tau - phase;
    final cosine = math.cos(angle);
    final edge = _tanh(math.sin(angle) * 2.2);
    final bounce = elastic * impact * 0.16;
    return amplitude *
        _tau /
        wavelength *
        (cosine * (1 - sharpness) +
            (1 - edge * edge) * 2.2 * cosine / _tanh(2.2) * sharpness +
            bounce * 2 * math.cos(angle * 2)) /
        (1 + bounce);
  }
}

/// One continuously integrated gesture, blending audio evidence rather than genres.
class PlaybackWaveMotion {
  PlaybackWaveState _state = const PlaybackWaveState();
  double _time = 0;
  double _lastAccent = double.negativeInfinity;
  double _accentStrength = 0;
  double _evidence = 0;
  double _energy = 0;
  double _activity = 0;
  double _sustain = 0;
  double _regularity = 0;
  double _baseSpeed = 4 / 3;
  double _baseAmplitude = 3;
  double _baseWavelength = 40;
  double _edge = 0;
  bool _fresh = true;

  PlaybackWaveState get state => _state;

  /// Seek/new-source evidence retires without moving the displayed wave.
  void clearTransient() {
    _lastAccent = double.negativeInfinity;
    _accentStrength = 0;
    _evidence = 0;
    _fresh = true;
  }

  PlaybackWaveState advance({
    required double seconds,
    PlaybackMotionFeatures? features,
    PlaybackAccent? accent,
    double? bpm,
  }) {
    if (!seconds.isFinite || seconds <= 0) return _state;
    final dt = math.min(seconds, 1 / 30);
    _time += dt;
    final source = features;
    final target = source == null
        ? (pulse: 0.0, elastic: 0.0, flow: 1.0)
        : _mixture(source);
    final energy = _unit(source?.energy ?? 0);
    final activity = _unit(source?.activity ?? 0);
    final sustain = _unit(source?.sustain ?? 0);
    final regularity = _unit(source?.regularity ?? 0);
    if (_fresh) {
      _energy = energy;
      _activity = activity;
      _sustain = sustain;
      _regularity = regularity;
      _fresh = false;
    }
    _energy = _approach(_energy, energy, dt, 0.22);
    _activity = _approach(_activity, activity, dt, 0.3);
    _sustain = _approach(_sustain, sustain, dt, 0.75);
    _regularity = _approach(_regularity, regularity, dt, 0.9);

    final score = accent == null ? 0.0 : accentScore(accent);
    final sinceAccent = _time - _lastAccent;
    final threshold = math.max(
      0.14 + 0.42 * math.exp(-sinceAccent / 0.09),
      _accentStrength *
          math.exp(-sinceAccent / 0.3) *
          (0.5 + 0.35 * math.exp(-sinceAccent / 0.12)),
    );
    if (score >= threshold && sinceAccent >= 0.075) {
      _accentStrength = score;
      _lastAccent = _time;
      _evidence = math.max(_evidence, score);
    }
    _evidence *= math.exp(-dt / 0.6);

    final mix = (
      pulse: _approach(_state.pulse, target.pulse, dt, 0.45),
      elastic: _approach(_state.elastic, target.elastic, dt, 0.45),
      flow: _approach(_state.flow, target.flow, dt, 0.45),
    );
    double blend(double pulse, double elastic, double flow) =>
        pulse * target.pulse + elastic * target.elastic + flow * target.flow;
    final fallback = bpm == null || !bpm.isFinite || bpm <= 0
        ? 4 / 3
        : 1000 / (120000 / bpm).clamp(500, 1800);
    _baseSpeed = _approach(
      _baseSpeed,
      source == null ? fallback : blend(1.12, 1.1, 0.79),
      dt,
      0.65,
    );
    _baseAmplitude = _approach(
      _baseAmplitude,
      source == null ? 3 : blend(2.8, 3.1, 2.3),
      dt,
      0.65,
    );
    _baseWavelength = _approach(
      _baseWavelength,
      source == null ? 40 : blend(38, 43, 70),
      dt,
      0.65,
    );
    _edge = _approach(_edge, blend(0.34, 0.14, 0.01), dt, 0.65);

    final age = _time - _lastAccent;
    final impulse = _accentStrength * math.exp(-age / 0.075);
    final shove = _accentStrength * math.exp(-age / 0.02);
    final hold = _accentStrength * _gaussian(age, 0.06, 0.025);
    final rebound = _accentStrength * _gaussian(age, 0.135, 0.05);
    final speed = _approach(
      _state.speed,
      (_baseSpeed +
              _energy * 0.28 +
              _activity * 0.12 -
              mix.flow * _sustain * 0.12 +
              mix.pulse *
                  (0.8 + _regularity * 0.2) *
                  (2.8 * shove - 3.2 * hold + 0.35 * rebound) +
              mix.elastic * (0.7 * shove - 0.3 * hold + 0.48 * rebound))
          .clamp(0.16, 2.85),
      dt,
      0.022,
    );
    _state = PlaybackWaveState(
      phase: (_state.phase + (_state.speed + speed) * 0.5 * dt * _tau) % _tau,
      speed: speed,
      amplitude: _approach(
        _state.amplitude,
        (_baseAmplitude +
                _energy * 0.65 +
                mix.flow * _sustain * 0.25 +
                mix.pulse * 2.25 * impulse +
                mix.elastic *
                    _accentStrength *
                    (1.8 * _gaussian(age, 0.035, 0.035) - 0.65 * rebound) +
                mix.flow * 0.22 * impulse)
            .clamp(2, 6),
        dt,
        0.025,
      ),
      wavelength: _approach(
        _state.wavelength,
        _baseWavelength + mix.flow * _sustain * 8 - _activity * 2,
        dt,
        0.85,
      ),
      sharpness: _approach(
        _state.sharpness,
        (_edge * _evidence + mix.pulse * 0.5 * impulse).clamp(0, 0.78),
        dt,
        0.025,
      ),
      impact: _approach(_state.impact, impulse, dt, 0.012),
      pulse: mix.pulse,
      elastic: mix.elastic,
      flow: mix.flow,
    );
    return _state;
  }
}

double accentScore(PlaybackAccent accent) =>
    math.pow(_unit(accent.strength), 0.8) *
    math.pow(_unit(accent.confidence), 1.5) *
    (0.3 + 0.7 * _unit(accent.low));

_Mix _mixture(PlaybackMotionFeatures features) {
  final energy = _unit(features.energy);
  final sustain = _unit(features.sustain);
  final percussion = math.sqrt(_unit((1 - sustain) / 0.24));
  final impact =
      _unit(features.impactDensity / 1.5) * (0.12 + 0.88 * percussion);
  final pulse = 0.03 + math.pow(impact, 1.8) * (0.45 + energy * 1.8);
  final elastic =
      0.04 +
      _unit(features.regularity) *
          (0.25 + 0.9 * energy) *
          (1 - impact * 0.4) *
          (0.5 + impact * 0.5) *
          1.15;
  final flow =
      0.06 +
      math.pow(1 - impact, 1.4) * (0.15 + sustain * 0.9 + (1 - energy) * 0.55);
  final total = pulse + elastic + flow;
  return (pulse: pulse / total, elastic: elastic / total, flow: flow / total);
}

const _tau = math.pi * 2;
double _unit(double value) => value.isFinite ? value.clamp(0, 1) : 0;
double _approach(double value, double target, double dt, double seconds) =>
    target + (value - target) * math.exp(-dt / seconds);
double _gaussian(double age, double center, double width) =>
    math.exp(-0.5 * math.pow((age - center) / width, 2));
double _tanh(double value) => 2 / (1 + math.exp(-2 * value)) - 1;
