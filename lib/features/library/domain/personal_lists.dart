import 'package:path/path.dart' as p;

import 'library_browse.dart';
import 'library_snapshot.dart';
import 'personal_library.dart';

/// Each projection is evaluated at most once for a catalog revision. Reading
/// recent activity never changes the order captured in a playback selection.
class PersonalLists {
  PersonalLists(this.snapshot);
  final LibrarySnapshot snapshot;

  late final _tracks = {for (final track in snapshot.tracks) track.id: track};

  List<TrackSummary> ordered(Iterable<int> ids) => [
    for (final id in ids) ?_tracks[id],
  ];

  late final liked = ordered(snapshot.personal.liked);

  late final recent =
      ordered(
        snapshot.history.keys.where(
          (id) => snapshot.history[id]!.lastPlayed != null,
        ),
      )..sort(
        (a, b) => snapshot.history[b.id]!.lastPlayed!.compareTo(
          snapshot.history[a.id]!.lastPlayed!,
        ),
      );

  // AUTOINCREMENT IDs retain the import order across scans and file moves.
  late final added = snapshot.tracks.toList()
    ..sort((a, b) => b.id.compareTo(a.id));

  late final newestAlbums = _groups(added);
  late final savedAlbums = _groups(ordered(snapshot.personal.savedAlbumTracks));

  static CollectionKey albumOf(TrackSummary track) => (
    section: LibrarySection.albums,
    name: track.album?.toLowerCase(),
    directory: p.windows.dirname(track.path),
    sourceId: null,
  );

  static List<LibraryGroup> _groups(Iterable<TrackSummary> tracks) {
    final groups = <CollectionKey, LibraryGroup>{};
    for (final track in tracks) {
      final key = albumOf(track);
      (groups[key] ??= LibraryGroup(key, track.album)).add(track);
    }
    return groups.values.toList();
  }

  List<TrackSummary> album(CollectionKey key) {
    const order = (order: TrackOrder.sequence, descending: false);
    return snapshot.tracks.where((t) => albumOf(t) == key).toList()
      ..sort(order.compareTracks);
  }

  static List<TrackSummary> covers(
    Iterable<TrackSummary> tracks, {
    int? limit,
  }) {
    final seen = <Object>{};
    final result = <TrackSummary>[];
    for (final track in tracks) {
      if (track.artworkPath == null ||
          !seen.add(track.artworkKey ?? albumOf(track))) {
        continue;
      }
      result.add(track);
      if (limit != null && result.length >= limit) break;
    }
    return result;
  }

  List<TrackSummary> playlistArt(Playlist playlist) => covers(
    playlist.trackIds.map((id) => _tracks[id]).whereType<TrackSummary>(),
    limit: 4,
  );
}
