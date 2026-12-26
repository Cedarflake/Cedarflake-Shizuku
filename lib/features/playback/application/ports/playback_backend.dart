import '../../domain/playback_state.dart';
import '../../domain/playback_dynamics.dart';
import '../audio/playback_audio.dart';

abstract interface class PlaybackDynamicsSource {
  Stream<PlaybackDynamics> get dynamics;
}

typedef PlaybackSuccessor = ({
  int entryId,
  PlaybackTrack track,
  bool continuous,
  bool manual,
  bool album,
});

/// Resolve only the occurrence after a buffered clip, without changing the
/// session's audible cursor or retaining an additional copy of the queue.
typedef SuccessorLookup = PlaybackSuccessor? Function(PlaybackSuccessor);

/// An opt-in mixed output has a different source clock from native file playback.
/// The controller opens a new output only when changing those two modes.
abstract interface class MixedPlaybackBackend {
  bool get mixing;
  bool get canTransition;
}

abstract interface class PreparedPlaybackBackend {
  Future<void> prepare(
    PlaybackSuccessor? successor, {
    SuccessorLookup? following,
  });
}

class PlaybackUpdate {
  const PlaybackUpdate({
    this.sampleRate,
    this.position,
    this.duration,
    this.playing,
    this.buffering,
    this.completed,
    this.seekable,
    this.failure,
    this.advanced,
    this.rejected,
  });

  final int? sampleRate;
  final Duration? position;
  final Duration? duration;

  /// Actual output may stop temporarily during buffering and seeking.
  final bool? playing;
  final bool? buffering;
  final bool? completed;
  final bool? seekable;
  final PlaybackFailure? failure;
  final PlaybackSuccessor? advanced;
  final PlaybackSuccessor? rejected;
}

class PlaybackBackendException implements Exception {
  const PlaybackBackendException(this.failure);
  final PlaybackFailure failure;
}

/// A single source lifetime. Close joins native retirement and is retryable.
abstract interface class PlaybackBackend {
  Stream<PlaybackUpdate> get updates;
  Future<void> configure(PlaybackOptions options);

  /// Opens paused at the initial media position, including after recovery.
  Future<void> open(PlaybackTrack track, {Duration start = Duration.zero});

  /// Submits transport intent; output state arrives through [updates].
  Future<void> setPlaying(bool playing);
  Future<void> seek(Duration position);
  Future<void> setVolume(double volume);
  Future<void> close();
}
