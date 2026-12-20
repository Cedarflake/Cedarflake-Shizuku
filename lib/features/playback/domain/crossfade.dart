import 'dart:math' as math;

class Crossfade {
  const Crossfade({this.enabled = false, this.seconds = defaultSeconds})
    : assert(seconds >= minSeconds && seconds <= maxSeconds);

  // A short track needs at least four times as much audio as its overlap.
  static const minTrackToFadeRatio = 4;
  static const defaultSeconds = 5;
  static const minSeconds = 1;
  static const maxSeconds = 12;
  static const manualDuration = Duration(milliseconds: 300);

  final bool enabled;
  final int seconds;

  factory Crossfade.fromJson(Object? value) {
    if (value is! Map) return const Crossfade();
    final seconds = value['seconds'];
    return Crossfade(
      enabled: value['enabled'] == true,
      seconds: seconds is int && seconds >= minSeconds && seconds <= maxSeconds
          ? seconds
          : defaultSeconds,
    );
  }

  Map<String, Object> toJson() => {'enabled': enabled, 'seconds': seconds};

  /// Length in media time. The output rate converts it to wall time once.
  Duration overlap({
    required Duration outgoing,
    required Duration incoming,
    required double rate,
    required bool continuous,
    bool manual = false,
  }) {
    if (!enabled || continuous && !manual || !rate.isFinite || rate <= 0) {
      return Duration.zero;
    }
    final limit =
        math.min(outgoing.inMicroseconds, incoming.inMicroseconds) ~/
        minTrackToFadeRatio;
    if (limit <= 0) return Duration.zero;
    final requested = manual ? manualDuration : Duration(seconds: seconds);
    return Duration(
      microseconds: math.min(limit, (requested.inMicroseconds * rate).round()),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Crossfade &&
      other.enabled == enabled &&
      other.seconds == seconds;

  @override
  int get hashCode => Object.hash(enabled, seconds);
}
