import 'library_browse.dart';
import 'library_snapshot.dart';
import 'personal_library.dart';

// History and collection updates can arrive while the same catalog is playing.
// Share only track-derived data, without retaining previous snapshots.
class _CatalogTracks {
  _CatalogTracks(this.tracks);
  final List<TrackSummary> tracks;

  late final byId = {for (final track in tracks) track.id: track};
  // AUTOINCREMENT IDs retain the import order across scans and file moves.
  late final added = tracks.toList()..sort((a, b) => b.id.compareTo(a.id));
  late final newestAlbums = PersonalLists._groups(added);
  late final albums = _indexAlbums();

  Map<CollectionKey, List<TrackSummary>> _indexAlbums() {
    final result = <CollectionKey, List<TrackSummary>>{};
    for (final track in tracks) {
      (result[PersonalLists.albumOf(track)] ??= []).add(track);
    }
    return result;
  }
}

/// Reading recent activity never changes the order captured in a playback selection.
class PersonalLists {
  PersonalLists(this.snapshot) : _catalog = _CatalogTracks(snapshot.tracks);
  PersonalLists._(this.snapshot, this._catalog);
  final LibrarySnapshot snapshot;
  final _CatalogTracks _catalog;

  PersonalLists refresh(LibrarySnapshot next) {
    if (!identical(snapshot.tracks, next.tracks)) return PersonalLists(next);
    if (identical(snapshot.history, next.history) &&
        identical(snapshot.personal, next.personal)) {
      return this;
    }
    return PersonalLists._(next, _catalog);
  }

  TrackSummary? trackById(int id) => _catalog.byId[id];

  List<TrackSummary> ordered(Iterable<int> ids) => [
    for (final id in ids) ?trackById(id),
  ];

  late final liked = ordered(snapshot.personal.liked);
  late final likedAlbums = _groups(liked);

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

  List<TrackSummary> get added => _catalog.added;
  List<LibraryGroup> get newestAlbums => _catalog.newestAlbums;
  late final savedAlbums = _groups(ordered(snapshot.personal.savedAlbumTracks));
  late final savedAlbumSongs = [
    for (final group in savedAlbums) ...album(group.key),
  ];

  static CollectionKey albumOf(TrackSummary track) =>
      albumKey(track.album, track.path);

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
    return <TrackSummary>[...?_catalog.albums[key]]..sort(order.compareTracks);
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
    playlist.trackIds.map(trackById).whereType<TrackSummary>(),
    limit: 4,
  );
}
