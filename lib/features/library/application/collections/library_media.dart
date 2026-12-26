import 'dart:typed_data';

import '../../domain/library_snapshot.dart';
import '../library_failure.dart';
import '../library_read_model.dart';
import '../ports/personal_files.dart';

/// Local file exchanges are valid for the lifetime of this catalog only.
class LibraryMedia {
  const LibraryMedia(this._library, this._files);

  final PersonalFiles _files;
  final LibraryReadModel _library;
  bool get _active => !_library.isRetiring && !_library.blocked;

  Future<bool> exportPlaylist(
    String name,
    List<TrackSummary> songs, {
    required bool relative,
  }) async {
    if (!_active) return false;
    final paths = [
      for (final t in songs) _library.trackById(t.id)?.path ?? t.path,
    ];
    return _files.exportPlaylist(name, paths, relative: relative);
  }

  Future<T?> _pick<T>(Future<T?> Function() pick) async {
    if (!_active) return null;
    final value = await pick();
    return _active ? value : null;
  }

  Future<Uint8List?> chooseCover() => _pick(_files.chooseCover);
  Future<String?> chooseLyrics() => _pick(_files.chooseLyrics);

  Future<Uint8List> albumCover(TrackSummary song) async {
    final current = _library.trackById(song.id);
    if (!_active ||
        current == null ||
        (song.identity?.replacedBy(current.identity?.fileKey) ?? false)) {
      throw LibraryFailure.unavailable;
    }
    final bytes = await _files.albumCover(current);
    final latest = _library.trackById(song.id);
    if (!_active ||
        latest == null ||
        latest.identity?.key != current.identity?.key ||
        latest.identity?.fileKey != current.identity?.fileKey) {
      throw LibraryFailure.changed;
    }
    return bytes;
  }

  Future<bool> saveCover(String title, Uint8List bytes) async =>
      _active && await _files.saveCover(title, bytes);
}
