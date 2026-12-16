import 'dart:convert';
import 'dart:isolate';

import 'package:path/path.dart' as p;

import '../../../audio/audio_file.dart';
import '../../../audio/local_exchange.dart';
import '../application/library_gateway.dart';

const _extensions = {'.m3u', '.m3u8'};
const _maxBytes = 16 * 1024 * 1024;
const _maxEntries = 100000;

typedef LocalPlaylist = ({List<String> paths, int skipped, int duplicates});

LocalPlaylist readPlaylist(String file) {
  final extension = p.extension(file).toLowerCase();
  if (!_extensions.contains(extension)) throw LibraryFailure.selection;
  final bytes = readLocalBytes(file, limit: _maxBytes);
  final text = decodeLocalText(bytes, strictUtf8: extension == '.m3u8');
  final paths = <String>[];
  final seen = <String>{};
  var skipped = 0, duplicates = 0;
  for (final line in LineSplitter.split(text)) {
    final entry = line.trim();
    if (entry.isEmpty || entry.startsWith('#')) continue;
    if (paths.length + skipped + duplicates >= _maxEntries) {
      throw LibraryFailure.operation;
    }
    final path = localAudioEntry(entry, root: p.dirname(file));
    if (path == null) {
      skipped++;
    } else if (!seen.add(path.toLowerCase())) {
      duplicates++;
    } else {
      paths.add(path);
    }
  }
  return (paths: paths, skipped: skipped, duplicates: duplicates);
}

String? localAudioEntry(String entry, {String? root}) {
  if (entry.length > 32767 || entry.contains('\u0000')) return null;
  if (entry.toLowerCase().startsWith('file:')) {
    try {
      final uri = Uri.parse(entry);
      if (uri.host.isNotEmpty || uri.hasQuery || uri.hasFragment) return null;
      entry = uri.toFilePath(windows: true);
    } on FormatException {
      return null;
    } on UnsupportedError {
      return null;
    } on ArgumentError {
      return null;
    }
  }
  if (entry.startsWith(r'\') || entry.startsWith('/') || !isAudioPath(entry)) {
    return null;
  }
  // Exclude streams, UNC and drive-relative paths. Nothing in a text playlist
  // should change the device being used or initiate a network fetch.
  if (entry.contains(':') &&
      !RegExp(r'^[a-zA-Z]:[\\/][^:]*$').hasMatch(entry)) {
    return null;
  }
  final path = p.windows.normalize(
    root == null ? entry : p.windows.join(root, entry),
  );
  if (!RegExp(r'^[A-Za-z]:\\').hasMatch(path) ||
      path.contains(RegExp(r'[\x00-\x1f<>"|?*]'))) {
    return null;
  }
  return path;
}

Future<void> writePlaylist(
  String file,
  List<String> tracks, {
  required bool relative,
}) => Isolate.run(() {
  if (tracks.length > _maxEntries) throw LibraryFailure.operation;
  final directory = p.windows.dirname(file);
  final listing = StringBuffer('#EXTM3U\r\n');
  for (final track in tracks) {
    var path = relative ? p.windows.relative(track, from: directory) : track;
    if (path.startsWith('#') || path.trimLeft() != path) path = '.\\$path';
    if (path.contains(RegExp(r'[\r\n\x00]')) || listing.length > _maxBytes) {
      throw LibraryFailure.operation;
    }
    listing.writeln('$path\r');
  }
  final encoded = utf8.encode(listing.toString());
  if (encoded.length > _maxBytes) throw LibraryFailure.operation;
  exportLocalFile(file, _extensions, encoded);
}, debugName: 'playlist-export');
