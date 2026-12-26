import 'dart:typed_data';

import '../../../../audio/song_identity.dart';
import '../../domain/library_snapshot.dart';
import '../../domain/personal_library.dart';
import '../ports/collection_store.dart';
import '../library_failure.dart';
import '../library_read_model.dart';

/// A queue can contain external files. Only the confirmed save may import them.
class PlaylistSelection {
  const PlaylistSelection.tracks(this.tracks) : _queue = null;
  const PlaylistSelection._fromQueue(this.tracks, this._queue);

  final List<TrackSummary> tracks;
  final List<PlaylistSong>? _queue;
  int get length => _queue?.length ?? tracks.length;
}

class LibraryCollections {
  const LibraryCollections(this._library, this._store);

  final LibraryReadModel _library;
  final CollectionStore? Function() _store;

  Future<int> _change(CollectionChange change) async {
    final store = _store();
    if (store == null) throw LibraryFailure.unavailable;
    return store.changeCollection(change);
  }

  /// A playing file can outlive its catalog ID when its last personal
  /// reference is removed. Never transfer a favorite to a replaced file.
  ({bool liked, Future<int> Function()? change}) favoriteForSong(
    int? id,
    String path,
    SongIdentity? identity,
  ) {
    final original = id == null ? null : _library.trackById(id);
    final track = original ?? _library.trackByPath(path);
    final replaced = identity?.replacedBy(track?.identity?.fileKey) ?? false;
    final liked =
        track != null &&
        !replaced &&
        _library.snapshot.personal.liked.contains(track.id);
    if (replaced || _library.loading || _store() == null) {
      return (liked: liked, change: null);
    }
    final change = track == null
        ? FavoriteFile(path, expectedFileKey: identity?.fileKey)
        : SetFavorites([track.id], save: !liked);
    return (liked: liked, change: () => _change(change));
  }

  bool saved(List<TrackSummary> tracks, {bool album = false}) {
    final data = _library.snapshot.personal;
    final saved = album ? data.savedAlbumTracks : data.liked;
    return tracks.isNotEmpty &&
        tracks.every((track) => saved.contains(track.id));
  }

  Future<int> toggleFavorites(
    List<TrackSummary> tracks, {
    bool album = false,
  }) => _change(
    SetFavorites(
      [for (final t in tracks) t.id],
      save: !saved(tracks, album: album),
      album: album,
    ),
  );

  Future<PlaylistSelection> fromQueue(List<PlaylistSong> queue) async {
    final known = <TrackSummary>[];
    for (final song in queue) {
      final id = song.id;
      final track =
          (id == null ? null : _library.trackById(id)) ??
          _library.trackByPath(song.path);
      if (track != null &&
          !(track.identity?.replacedBy(song.expectedFileKey) ?? false)) {
        known.add(track);
      }
    }
    // An external single may have no catalog ID or file key. Resolve only
    // this case, without importing it or inspecting an entire queue.
    if (known.isEmpty && queue.length == 1) {
      final song = queue.single;
      if (song.id == null && song.expectedFileKey == null) {
        final key = await _store()?.playlistFileKey(song.path);
        if (key != null) {
          return PlaylistSelection._fromQueue(known, [
            (id: null, path: song.path, expectedFileKey: key),
          ]);
        }
      }
    }
    return PlaylistSelection._fromQueue(known, queue);
  }

  bool alreadyIn(Playlist list, PlaylistSelection selection) {
    if (selection.length != 1) return false;
    final song = selection.tracks.firstOrNull;
    final key =
        song?.identity?.fileKey ?? selection._queue?.single.expectedFileKey;
    if (song == null && key == null) return false;
    final selected = PlaylistMembership()..add(song?.id, key);
    return list.trackIds.any(
      (id) => selected.contains(
        id,
        key == null ? null : _library.trackById(id)?.identity?.fileKey,
      ),
    );
  }

  Future<int> append(int id, PlaylistSelection selection) {
    final queue = selection._queue;
    return _change(
      queue == null
          ? AddToPlaylist(id, [for (final song in selection.tracks) song.id])
          : SaveQueueToPlaylist.append(queue, id),
    );
  }

  Future<int> savePlaylist(
    PlaylistDraft draft, {
    Playlist? original,
    PlaylistSelection initial = const PlaylistSelection.tracks([]),
  }) {
    final queue = initial._queue;
    if (queue != null) {
      if (original != null) throw LibraryFailure.selection;
      return _change(SaveQueueToPlaylist.create(queue, draft));
    }
    return _change(
      SavePlaylist(
        draft,
        original: original,
        initial: [for (final song in initial.tracks) song.id],
      ),
    );
  }

  Future<int> deletePlaylist(Playlist list) => _change(DeletePlaylist(list));

  Future<int> arrangePlaylist(Playlist list, List<int> ids) =>
      _change(ArrangePlaylist(list, ids));

  Future<Uint8List?> playlistCover(Playlist list) async {
    if (!list.customCover) return null;
    try {
      return await _store()?.playlistCover(list.id, list.revision);
    } on LibraryFailure {
      return null;
    }
  }
}
