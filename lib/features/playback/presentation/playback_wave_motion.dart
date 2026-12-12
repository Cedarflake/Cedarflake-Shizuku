import 'dart:math' as math;

import '../domain/playback_dynamics.dart';
import '../domain/playback_phrasing.dart';
import 'kick_motion.dart';
import 'phrase_motion.dart';

typedef _Mix = ({double pulse, double elastic, double flow});

class PlaybackWaveState {
  const PlaybackWaveState({
    this.phase = 0,
    this.speed = 160 / 3,
    this.distance = 0,
    this.anchor = 0,
    this.amplitude = 3,
    this.wavelength = 40,
    this.sharpness = 0,
    this.impact = 0,
    this.pulse = 0,
    this.elastic = 0,
    this.flow = 1,
  });

  /// Radians at [anchor], compensated when the visible midpoint changes.
  final double phase;

  /// Translation in logical pixels per second, independent of wavelength.
  final double speed;
  final double distance;
  final double anchor;
  final double amplitude;
  final double wavelength;
  final double sharpness;
  final double impact;
  final double pulse;
  final double elastic;
  final double flow;

  double phaseAt(double x) => (x - anchor) / wavelength * _tau - phase;

  double height(double x) {
    final angle = phaseAt(x);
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
    final angle = phaseAt(x);
    final waveNumber = _tau / wavelength;
    final cosine = math.cos(angle);
    final edge = _tanh(math.sin(angle) * 2.2);
    final bounce = elastic * impact * 0.16;
    return amplitude *
        waveNumber *
        (cosine * (1 - sharpness) +
            (1 - edge * edge) * 2.2 * cosine / _tanh(2.2) * sharpness +
            bounce * 2 * math.cos(angle * 2)) /
        (1 + bounce);
  }
}

/// One continuously integrated gesture, blending audio evidence rather than genres.
class PlaybackWaveMotion {
  final _kick = KickMotion();
  final _phrase = PhraseMotion();
  PlaybackWaveState _state = const PlaybackWaveState();
  double _time = 0;
  double _lastAccent = double.negativeInfinity;
  double _accentStrength = 0;
  double _evidence = 0;
  double _energy = 0;
  double _activity = 0;
  double _sustain = 0;
  double _regularity = 0;
  double _baseSpeed = 160 / 3;
  double _travelSpeed = 160 / 3;
  double _kickOffset = 0;
  double _kickVelocity = 0;
  double _baseAmplitude = 3;
  double _baseWavelength = 40;
  double _edge = 0;
  bool _fresh = true;

  PlaybackWaveState get state => _state;

  /// Seek/new-source evidence retires without moving the displayed wave.
  void clearTransient() {
    _kick.reset();
    _phrase.reset();
    _lastAccent = double.negativeInfinity;
    _accentStrength = 0;
    _kickOffset = _kickVelocity = 0;
    _evidence = 0;
    _fresh = true;
  }

  PlaybackWaveState advance({
    required double seconds,
    double visibleWidth = 0,
    PlaybackMotionFeatures? features,
    PlaybackAccent? accent,
    double? bpm,
    Duration position = Duration.zero,
    List<PlaybackKick> kicks = const [],
    PlaybackPhrasing? phrasing,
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

    _kick.advance(
      position: position,
      seconds: seconds,
      speed: _travelSpeed,
      kicks: kicks,
    );
    // A scheduled stroke owns its attack, including the delayed live onset.
    final score = accent == null
        ? 0.0
        : accentScore(accent) * (1 - _kick.strength);
    final sinceAccent = _time - _lastAccent;
    final threshold = math.max(
      0.14 + 0.42 * math.exp(-sinceAccent / 0.09),
      _accentStrength *
          math.exp(-sinceAccent / 0.3) *
          (0.5 + 0.35 * math.exp(-sinceAccent / 0.12)),
    );
    final newAccent = score >= threshold && sinceAccent >= 0.075;
    if (newAccent) {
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
        ? 160 / 3
        : 40000 / (120000 / bpm).clamp(500, 1800);
    _baseSpeed = _approach(
      _baseSpeed,
      source == null ? fallback : blend(64, 48, 28),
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
    final rebound = _accentStrength * _gaussian(age, 0.135, 0.05);
    final previousSpeed = _travelSpeed;
    _travelSpeed = _approach(
      _travelSpeed,
      _baseSpeed + _energy * 10 + _activity * 6 - mix.flow * _sustain * 4,
      dt,
      0.22,
    );
    final travel = (previousSpeed + _travelSpeed) * 0.5 * dt;
    if (newAccent) {
      _kickVelocity = math.min(
        220,
        _kickVelocity +
            score * (mix.pulse * (180 + 40 * _regularity) + mix.elastic * 100),
      );
    }
    // A critically damped forward displacement returns to zero. Dense accents
    // can interrupt it without accumulating deceleration.
    const stiffness = 25.0;
    final velocity = _kickVelocity + stiffness * _kickOffset;
    final decay = math.exp(-stiffness * dt);
    final nextOffset = (_kickOffset + velocity * dt) * decay;
    _kickVelocity = (_kickVelocity - stiffness * velocity * dt) * decay;
    final minimumOffset = math.max(0.0, _kickOffset - travel * 0.65);
    if (nextOffset < minimumOffset) {
      _kickVelocity = (minimumOffset - _kickOffset) / dt;
    }
    final previousOffset = _kickOffset;
    _kickOffset = math.max(nextOffset, minimumOffset);
    final base = _kick.travel(travel + _kickOffset - previousOffset);
    final sourceTime = _kick.sourceTime;
    final protected = _kick.strength >= .28;
    _phrase.advance(
      frame: sourceTime == null ? null : phrasing?.at(sourceTime),
      dt: dt,
      cruise: _travelSpeed,
      energy: _energy,
      pulse: mix.pulse,
      wavelength: _baseWavelength + mix.flow * _sustain * 8,
    );
    final shift = _phrase.travel(
      base,
      _travelSpeed,
      dt,
      protected: protected,
      releasing: _kick.releasing,
    );
    final distance = _state.distance + shift;
    final speed = shift / dt;
    final desiredWavelength = _approach(
      _state.wavelength,
      (_baseWavelength + mix.flow * _sustain * 8 - _activity * 2 + _phrase.span)
          .clamp(35, 84),
      dt,
      0.85,
    );
    final anchor = visibleWidth.isFinite
        ? math.max(0.0, visibleWidth) / 2
        : _state.anchor;
    // Uniform spacing must stretch as it changes. Limit the extra crest travel
    // at both visible ends to 20% of translation, including during accent holds.
    final maximumChange =
        _state.wavelength *
        math.min(shift * .2, 28.2 * dt) /
        math.max(1, anchor);
    final wavelength = desiredWavelength.clamp(
      _state.wavelength - maximumChange,
      _state.wavelength + maximumChange,
    );
    final phase =
        _state.phase +
        (_state.anchor - anchor) * _tau / _state.wavelength +
        shift * _tau / wavelength;
    _state = PlaybackWaveState(
      phase: phase % _tau,
      speed: speed,
      distance: distance,
      anchor: anchor,
      amplitude: _approach(
        _state.amplitude,
        (_baseAmplitude +
                (protected ? 0 : _phrase.height) +
                _energy * 0.65 +
                mix.flow * _sustain * 0.25 +
                mix.pulse * 2.25 * impulse +
                mix.elastic *
                    _accentStrength *
                    (1.8 * _gaussian(age, 0.035, 0.035) - 0.65 * rebound) +
                mix.flow * 0.22 * impulse +
                _baseAmplitude *
                    (.96 * _kick.pressure - .23 * _kick.compression))
            .clamp(2, 6),
        dt,
        _kick.strength > 0 ? .008 : .025,
      ),
      wavelength: wavelength,
      sharpness: _approach(
        _state.sharpness,
        (_edge * _evidence +
                mix.pulse * 0.5 * impulse +
                .58 * _kick.pressure +
                (protected ? 0 : _phrase.edge))
            .clamp(0, 0.78),
        dt,
        _kick.strength > 0 ? .008 : .025,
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
