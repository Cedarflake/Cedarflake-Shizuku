import 'package:path/path.dart' as p;

import '../../../audio/song_identity.dart';

enum PlaybackPhase {
  idle,
  loading,
  paused,
  playing,
  completed,
  failed,
  closing,
}

enum PlaybackFailure {
  missingFile,
  invalidMedia,
  output,
  unavailable,
  operation,
}

class PlaybackTrack {
  const PlaybackTrack({
    this.id,
    this.identity,
    required this.path,
    required this.title,
    this.artist,
    this.album,
    this.discNumber,
    this.trackNumber,
    this.artworkPath,
    this.measuredDuration,
    this.unavailable = false,
  });

  final int? id;
  final SongIdentity? identity;
  final String path;
  final String title;
  final String? artist;
  final String? album;
  final int? discNumber;
  final int? trackNumber;
  final String? artworkPath;
  final Duration? measuredDuration;
  final bool unavailable;

  bool continuesAlbum(PlaybackTrack previous) {
    final name = album?.trim().toLowerCase();
    if (name == null ||
        name.isEmpty ||
        previous.album?.trim().toLowerCase() != name ||
        !p.windows.equals(
          p.windows.dirname(path),
          p.windows.dirname(previous.path),
        )) {
      return false;
    }
    final disc = discNumber ?? 1;
    final priorDisc = previous.discNumber ?? 1;
    if (disc == priorDisc + 1) return trackNumber == 1;
    return disc == priorDisc &&
        previous.trackNumber != null &&
        trackNumber == previous.trackNumber! + 1;
  }
}

class PlaybackSnapshot {
  const PlaybackSnapshot({
    this.track,
    this.phase = PlaybackPhase.idle,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.volume = 0.7,
    this.rate = 1,
    this.buffering = false,
    this.playWhenReady = false,
    this.seekable = false,
    this.pendingSeek,
    this.failure,
  });

  final PlaybackTrack? track;
  final PlaybackPhase phase;
  final Duration position;
  final Duration duration;
  final double volume;
  final double rate;
  final bool buffering;
  // User intent stays stable while actual output stops for buffering or seeking.
  final bool playWhenReady;
  final bool seekable;
  final Duration? pendingSeek;
  final PlaybackFailure? failure;

  bool get canControl =>
      phase == PlaybackPhase.playing ||
      phase == PlaybackPhase.paused ||
      phase == PlaybackPhase.completed;
  bool get canSeek => canControl && seekable && duration > Duration.zero;
}
