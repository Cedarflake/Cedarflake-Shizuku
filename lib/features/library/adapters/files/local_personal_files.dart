import 'dart:isolate';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:path/path.dart' as p;

import '../../../../audio/artwork_preview.dart';
import '../../../../audio/local_exchange.dart';
import '../../application/ports/personal_files.dart';
import '../../domain/library_snapshot.dart';
import 'local_playlist.dart';
import 'local_song_file_reader.dart';

class LocalPersonalFiles implements PersonalFiles {
  const LocalPersonalFiles();

  static const _playlists = [
    XTypeGroup(label: 'M3U8', extensions: ['m3u8']),
    XTypeGroup(label: 'M3U', extensions: ['m3u']),
  ];

  @override
  Future<String?> choosePlaylist() async => (await openFile(
    acceptedTypeGroups: const [
      XTypeGroup(label: 'M3U / M3U8', extensions: ['m3u', 'm3u8']),
    ],
  ))?.path;

  static String _name(String name) {
    final clean = name.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_').trim();
    return clean.isEmpty
        ? 'Shizuku'
        : String.fromCharCodes(clean.runes.take(100));
  }

  @override
  Future<bool> exportPlaylist(
    String name,
    List<String> paths, {
    required bool relative,
  }) async {
    final target = await getSaveLocation(
      acceptedTypeGroups: _playlists,
      suggestedName: '${_name(name)}.m3u8',
    );
    if (target == null) return false;
    final path = p.extension(target.path).isEmpty
        ? '${target.path}.m3u8'
        : target.path;
    await writePlaylist(path, paths, relative: relative);
    return true;
  }

  @override
  Future<Uint8List?> chooseCover() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'PNG / JPEG', extensions: ['png', 'jpg', 'jpeg']),
      ],
    );
    if (file == null) return null;
    final path = file.path;
    return Isolate.run(() {
      final bytes = readLocalBytes(path, limit: 8 * 1024 * 1024);
      if (createArtworkPreview(
            bytes,
            bytes.firstOrNull == 0x89 ? 'image/png' : 'image/jpeg',
          ) ==
          null) {
        throw const FormatException('Unsupported image');
      }
      return bytes;
    });
  }

  @override
  Future<Uint8List> albumCover(TrackSummary track) async {
    if (track.playable) {
      final raw = (await readLocalSongFile(track.path))?.tags?.artworkData;
      if (raw != null && raw.isNotEmpty && raw.length <= 8 * 1024 * 1024) {
        return raw;
      }
    }
    final preview = track.artworkPath;
    if (preview == null) throw const FormatException('Artwork unavailable');
    return Isolate.run(
      () => readLocalBytes(preview, limit: artworkPreviewMaxBytes),
    );
  }

  @override
  Future<bool> saveCover(String name, Uint8List bytes) async {
    final png = bytes.firstOrNull == 0x89;
    final extensions = png ? ['png'] : ['jpg', 'jpeg'];
    final target = await getSaveLocation(
      suggestedName: '${_name(name)}.${extensions.first}',
      acceptedTypeGroups: [
        XTypeGroup(label: png ? 'PNG' : 'JPEG', extensions: extensions),
      ],
    );
    if (target == null) return false;
    final path = p.extension(target.path).isEmpty
        ? '${target.path}.${extensions.first}'
        : target.path;
    await Isolate.run(
      () =>
          exportLocalFile(path, {for (final ext in extensions) '.$ext'}, bytes),
    );
    return true;
  }

  @override
  Future<String?> chooseLyrics() async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'LRC / TXT', extensions: ['lrc', 'txt']),
      ],
    );
    if (file == null) return null;
    final path = file.path;
    return Isolate.run(
      () => decodeLocalText(readLocalBytes(path, limit: 1024 * 1024)),
    );
  }
}
