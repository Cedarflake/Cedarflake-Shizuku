import '../features/library/application/library_controller.dart';
import '../features/library/domain/library_browse.dart';
import '../features/library/domain/library_snapshot.dart';
import '../features/playback/domain/playback_queue.dart';
import '../features/playback/domain/playback_state.dart';

PlaybackTrack libraryPlaybackTrack(TrackSummary track) => PlaybackTrack(
  id: track.id,
  originPath: track.originPath,
  path: track.path,
  title: track.title,
  artist: track.artist,
  album: track.album,
  artworkPath: track.artworkPath,
  measuredDuration: track.durationMeasured && track.durationMs != null
      ? Duration(milliseconds: track.durationMs!)
      : null,
);

Future<List<PlaybackTrack>> readPlaybackTracks(
  LibraryController library,
  LibrarySelection selection,
) async {
  if (library.isRetiring || library.failure == 'storage') {
    throw QueueFailure.load;
  }
  final tracks = selection.tracks
      .map((track) => library.trackById(track.id))
      .whereType<TrackSummary>()
      .where((t) => t.playable);
  if (tracks.length > QueueSnapshot.maxEntries) throw QueueFailure.limit;
  return tracks.map(libraryPlaybackTrack).toList(growable: false);
}

PlaybackTrack resolveLibraryTrack(
  LibraryController library,
  PlaybackTrack track,
) {
  final id = track.id;
  if (id == null) return track;
  final current = library.trackById(id);
  if (current == null || !current.playable || current.path == track.path) {
    return track;
  }
  return libraryPlaybackTrack(current);
}
