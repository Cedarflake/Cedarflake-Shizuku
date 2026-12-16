import '../domain/playback_state.dart';
import '../domain/playback_dynamics.dart';
import 'playback_audio.dart';

abstract interface class PlaybackDynamicsSource {
  Stream<PlaybackDynamics> get dynamics;
}

typedef PlaybackSuccessor = ({int entryId, PlaybackTrack track});

abstract interface class PreparedPlaybackBackend {
  Future<void> prepare(PlaybackSuccessor? successor);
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
}

class PlaybackBackendException implements Exception {
  const PlaybackBackendException(this.failure);
  final PlaybackFailure failure;
}

/// A single source lifetime. Close joins native retirement and is retryable.
abstract interface class PlaybackBackend {
  Stream<PlaybackUpdate> get updates;
  Future<void> configure(PlaybackOptions options);
  Future<void> open(String path);

  /// Submits transport intent; output state arrives through [updates].
  Future<void> setPlaying(bool playing);
  Future<void> seek(Duration position);
  Future<void> setVolume(double volume);
  Future<void> close();
}
