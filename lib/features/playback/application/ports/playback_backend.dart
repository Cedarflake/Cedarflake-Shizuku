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

/// The source clock is fixed for this backend's lifetime. Changing the fade
/// preference updates future envelopes without changing the current clock.
abstract interface class MixedPlaybackBackend {
  bool get mixing;
  bool get canTransition;
  bool get transitioning;
}

abstract interface class PreparedPlaybackBackend {
  /// [defer] leaves an uncommitted successor for the session to open at EOF.
  /// A handoff already in progress still owns its original occurrence.
  Future<void> prepare(
    PlaybackSuccessor? successor, {
    SuccessorLookup? following,
    bool defer = false,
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
