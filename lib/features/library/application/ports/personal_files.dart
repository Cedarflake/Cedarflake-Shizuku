import 'dart:typed_data';

import '../../domain/library_snapshot.dart';

abstract interface class PersonalFiles {
  Future<String?> choosePlaylist();
  Future<bool> exportPlaylist(
    String name,
    List<String> paths, {
    required bool relative,
  });
  Future<Uint8List?> chooseCover();
  Future<Uint8List> albumCover(TrackSummary track);
  Future<bool> saveCover(String name, Uint8List bytes);
  Future<String?> chooseLyrics();
}
