import 'package:path/path.dart' as p;

import '../features/library/application/browsing/song_file_reader.dart';
import '../features/library/domain/library_snapshot.dart';
import '../features/playback/domain/playback_state.dart';

/// Resolve the current catalog row once per request. Fresh tags have priority,
/// except for a reader's filename fallback and a previously measured duration.
class SongDetails {
  const SongDetails(this.song, this.track, this.file);

  final PlaybackTrack song;
  final TrackSummary? track;
  final SongFileDetails? file;

  String get path => track?.path ?? song.path;
  String get title {
    final title = file?.tags?.title;
    if (title == null || title == p.basename(path)) {
      return track?.title ?? song.title;
    }
    return title;
  }

  String? get artist => file?.tags?.artist ?? track?.artist ?? song.artist;
  String? get album => file?.tags?.album ?? track?.album ?? song.album;
  String? get albumArtist => file?.tags?.albumArtist ?? track?.albumArtist;
  String? get genre => file?.tags?.genre ?? track?.genre;
  int? get discNumber => file?.tags?.discNumber ?? track?.discNumber;
  int? get trackNumber => file?.tags?.trackNumber ?? track?.trackNumber;
  String? get artworkPath => track?.artworkPath ?? song.artworkPath;

  int? get durationMs =>
      track?.durationMs ??
      song.measuredDuration?.inMilliseconds ??
      file?.durationMs;

  int? get averageBitrateKbps {
    final details = file;
    final duration = durationMs;
    if (details == null ||
        details.bitrate != null ||
        details.codec == null ||
        duration == null ||
        duration <= 0) {
      return null;
    }
    return (details.size * 8 / duration).round();
  }
}
