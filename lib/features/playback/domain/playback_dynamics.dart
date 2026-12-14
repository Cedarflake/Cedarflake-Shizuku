import 'dart:math' as math;

/// Signal measurements for decorative motion, independent of output volume.
class PlaybackDynamics {
  const PlaybackDynamics({
    required this.levelDb,
    required this.position,
    this.features,
    this.accent,
    this.generation = 0,
  });

  final double levelDb;
  final Duration position;
  final PlaybackMotionFeatures? features;
  final PlaybackAccent? accent;
  final int generation;
}

/// Causal, normalized audio evidence. Density is weighted attacks per second.
class PlaybackMotionFeatures {
  const PlaybackMotionFeatures({
    required this.energy,
    required this.activity,
    required this.sustain,
    required this.regularity,
    required this.impactDensity,
  });

  final double energy;
  final double activity;
  final double sustain;
  final double regularity;
  final double impactDensity;
}

/// A newly detected onset, consumed once rather than repeated between frames.
class PlaybackAccent {
  const PlaybackAccent({
    required this.strength,
    required this.low,
    required this.confidence,
  });

  final double strength;
  final double low;
  final double confidence;

  /// Selects a peak within a batch of measurements without favoring bass.
  double get peakWeight => strength * confidence;

  /// The same low-frequency weighting drives impact density and wave motion.
  double get impactScore =>
      math.pow(_unit(strength), 0.8) *
      math.pow(_unit(confidence), 1.5) *
      (0.3 + 0.7 * _unit(low));

  static double _unit(double value) =>
      value.isFinite ? value.clamp(0.0, 1.0) : 0;
}

/// One measured attack. Time and local spacing are in seconds.
class PlaybackKick {
  const PlaybackKick(this.time, this.period, this.weight);

  final double time;
  final double period;
  final double weight;
}
