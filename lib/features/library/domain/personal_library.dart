import 'dart:typed_data';

class PersonalLibrary {
  const PersonalLibrary({
    this.liked = const {},
    this.savedAlbumTracks = const {},
    this.playlists = const [],
  });

  /// Iteration preserves the explicit order in which songs were liked.
  final Set<int> liked;
  final Set<int> savedAlbumTracks;
  final List<Playlist> playlists;

  Playlist? playlist(int id) =>
      playlists.where((list) => list.id == id).firstOrNull;
}

class Playlist {
  const Playlist({
    required this.id,
    required this.name,
    required this.description,
    required this.trackIds,
    required this.revision,
    required this.customCover,
  });

  final int id;
  final String name;
  final String description;
  final List<int> trackIds;
  final int revision;
  final bool customCover;
}

class PlaylistDraft {
  const PlaylistDraft({
    required this.name,
    this.description = '',
    this.cover,
    this.resetCover = false,
  });

  final String name;
  final String description;
  final Uint8List? cover;
  final bool resetCover;
}

sealed class CollectionChange {
  const CollectionChange();
}

final class FavoriteFile extends CollectionChange {
  const FavoriteFile(this.path, {this.expectedFileKey});
  final String path;
  final String? expectedFileKey;
}

typedef PlaylistSong = ({int? id, String path, String? expectedFileKey});

/// A known physical file can have more than one catalog path. Offline songs
/// without a file key still have independent, stable catalog identifiers.
class PlaylistMembership {
  final _ids = <int>{};
  final _files = <String>{};

  bool contains(int? id, String? fileKey) =>
      (id != null && _ids.contains(id)) ||
      (fileKey != null && _files.contains(fileKey));

  bool add(int? id, String? fileKey) {
    if (contains(id, fileKey)) return false;
    if (id != null) _ids.add(id);
    if (fileKey != null) _files.add(fileKey);
    return true;
  }
}

final class SaveQueueToPlaylist extends CollectionChange {
  const SaveQueueToPlaylist.create(this.songs, PlaylistDraft this.draft)
    : playlistId = null;
  const SaveQueueToPlaylist.append(this.songs, int this.playlistId)
    : draft = null;

  final List<PlaylistSong> songs;
  final PlaylistDraft? draft;
  final int? playlistId;
}

/// These changes only reference catalog entries and require no file inspection.
sealed class CatalogChange extends CollectionChange {
  const CatalogChange();
}

final class SetFavorites extends CatalogChange {
  const SetFavorites(this.tracks, {required this.save, this.album = false});
  final List<int> tracks;
  final bool save;
  final bool album;
}

final class SavePlaylist extends CatalogChange {
  const SavePlaylist(this.draft, {this.original, this.initial = const []});
  final PlaylistDraft draft;
  final Playlist? original;
  final List<int> initial;
}

final class DeletePlaylist extends CatalogChange {
  const DeletePlaylist(this.playlist);
  final Playlist playlist;
}

final class AddToPlaylist extends CatalogChange {
  const AddToPlaylist(this.playlistId, this.tracks);
  final int playlistId;
  final List<int> tracks;
}

final class ArrangePlaylist extends CatalogChange {
  const ArrangePlaylist(this.playlist, this.tracks);
  final Playlist playlist;
  final List<int> tracks;
}

typedef PlaylistImport = ({
  int playlistId,
  int added,
  int duplicates,
  int skipped,
  int unavailable,
});
