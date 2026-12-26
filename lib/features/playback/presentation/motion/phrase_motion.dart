import 'dart:math' as math;

import '../../domain/playback_phrasing.dart';

/// Adds phrase-scale movement around the existing audio and kick clocks.
class PhraseMotion {
  double _drive = 0;
  double _span = 0;
  double _weight = 0;
  double _tail = 0;
  double _moving = 0;
  double _pace = 0;
  double _recovery = 0;
  double _note = 0;

  void reset() {
    _drive = _span = _weight = _tail = _moving = 0;
    _pace = _recovery = _note = 0;
  }

  void advance({
    required PhraseFrame? frame,
    required double dt,
    required double cruise,
    required double energy,
    required double pulse,
    required double wavelength,
  }) {
    final rate = frame?.density ?? 0;
    final fast = 2 / (1 + math.exp(-2 * (rate - 5.6) / 2.35)) - 1;
    final change = frame?.contrast ?? 0;
    final contour = frame?.contour ?? 0;
    final strikes = frame?.strikes ?? 0;
    final music = frame?.music ?? 0;
    final intensity = music * (.74 + .26 * _ramp(.17, .82, energy));
    final room = 1 - strikes;
    final keys = (frame?.articulation ?? 0) * _ramp(.5, .135, pulse);
    final run = frame?.run ?? 0;
    final support = music * room;
    final line = support * keys * (1 - run) * _ramp(66, 42, cruise);
    final aim = (21 + 4.5 * rate).clamp(34.0, 68.0);
    final lift = run * (aim - cruise).clamp(-6.0, 26.0);
    final texture = (1 - run) * (1 - keys);

    // Slower envelopes carry the phrase across overlapping analysis windows.
    _moving = _ease(_moving, _ramp(54, 71, cruise), dt, .75);
    final lull = music * (frame?.lull ?? 0) * _moving;
    final bass =
        support *
        (frame?.bass ?? 0) *
        _ramp(.685, .94, energy) *
        _ramp(48, 64, wavelength);
    final drift = change * (6.4 + 3.1 * strikes) + 2.45 * fast + 3.05 * contour;
    final ensemble = texture * (4.9 * fast + 3.6 * _ramp(4.15, 7.1, rate));
    final drive = intensity * drift + support * (lift + ensemble) + 7.4 * line;
    _drive = _ease(_drive, drive, dt, .13);
    _pace = _ease(_pace, lull, dt, .075);
    _recovery = _ease(
      _recovery,
      music * strikes * _ramp(5.8, 10.4, rate),
      dt,
      .1,
    );
    _weight = _ease(
      _weight,
      .99 * bass + support * (.19 * run + .13 * _ramp(5, 8, rate)),
      dt,
      .14,
    );

    final span =
        -intensity * (2.45 * change + .95 * fast + 1.33 * contour) -
        support * (texture * 3.4 * fast + run * _ramp(4, 8, rate) * 8) -
        6.2 * line +
        5.4 * lull;
    _span = _ease(_span, span * room, dt, .28);

    // The note envelope already includes decay. Subtract its slow component
    // so closely spaced attacks do not double the underlying phrase speed.
    final note = support * (frame?.note ?? 0) * _ramp(.52, .16, pulse);
    _note = _ease(_note, note, dt, .014);
    _tail = _ease(_tail, _note, dt, .135);
  }

  double get span => _span;
  double get height => _weight + 1.22 * _note - .22 * _tail - .74 * _pace;
  double get edge => .052 * _note;

  double travel(
    double base,
    double cruise,
    double dt, {
    required bool protected,
    required bool releasing,
  }) {
    if (protected) {
      if (!releasing) return base;
      return base + .52 * _recovery * math.max(0.0, cruise * dt - base);
    }
    final push = (_drive + 17 * _note - 9.5 * _tail) * dt;
    final distance = base + push;
    return math.max(
      .4 * base,
      distance - .44 * _pace * math.max(0.0, distance - 14 * dt),
    );
  }
}

double _ease(double value, double target, double dt, double seconds) =>
    target + (value - target) * math.exp(-dt / seconds);

double _ramp(double low, double high, double value) {
  final x = ((value - low) / (high - low)).clamp(0.0, 1.0);
  return x * x * (3 - 2 * x);
}
