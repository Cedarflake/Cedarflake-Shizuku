import 'dart:typed_data';

import '../../domain/personal_library.dart';

abstract interface class CollectionStore {
  Future<int> changeCollection(CollectionChange change);
  Future<Uint8List?> playlistCover(int id, int revision);
  Future<String?> playlistFileKey(String path);
  Future<PlaylistImport> importPlaylist(String path);
  Future<void> stopPlaylistImport();
}
