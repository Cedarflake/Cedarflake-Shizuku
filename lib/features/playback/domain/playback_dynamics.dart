/// Signal measurements for decorative motion, independent of output volume.
class PlaybackDynamics {
  const PlaybackDynamics({
    required this.levelDb,
    required this.activity,
    required this.position,
  });

  final double levelDb;
  final double activity;
  final Duration position;
}
