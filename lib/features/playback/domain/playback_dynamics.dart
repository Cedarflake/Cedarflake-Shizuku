/// Signal measurements for decorative motion, independent of output volume.
class PlaybackDynamics {
  const PlaybackDynamics({
    required this.levelDb,
    required this.activity,
    required this.position,
    this.features,
    this.accent,
    this.generation = 0,
  });

  final double levelDb;
  final double activity;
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
}

/// One measured attack. Time and local spacing are in seconds.
class PlaybackKick {
  const PlaybackKick(this.time, this.period, this.weight);

  final double time;
  final double period;
  final double weight;
}
