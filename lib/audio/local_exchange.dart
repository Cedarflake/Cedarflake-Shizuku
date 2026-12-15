import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'local_file_access.dart';

Uint8List readLocalBytes(String path, {required int limit}) {
  if (!p.isAbsolute(path) ||
      !isLocalReadablePath(path) ||
      FileSystemEntity.typeSync(path, followLinks: false) !=
          FileSystemEntityType.file) {
    throw const FileSystemException('File unavailable');
  }
  final input = File(path).openSync();
  try {
    final length = input.lengthSync();
    if (length > limit) throw const FormatException('File too large');
    final bytes = input.readSync(length);
    if (bytes.length != length || input.lengthSync() != length) {
      throw const FileSystemException('File changed');
    }
    return bytes;
  } finally {
    input.closeSync();
  }
}

String decodeLocalText(Uint8List bytes, {bool strictUtf8 = false}) {
  try {
    return utf8.decode(bytes);
  } on FormatException {
    if (strictUtf8) rethrow;
    // Older Windows playlists and lyrics can use the active ANSI code page.
    final decoded = systemEncoding.decode(bytes);
    if (decoded.contains('\uFFFD')) rethrow;
    return decoded;
  }
}

/// Publish a user-chosen export only after the sibling copy is complete.
/// Never truncate an existing file, follow a link or write a source track.
void exportLocalFile(String path, Set<String> extensions, List<int> bytes) {
  final parent = p.dirname(path);
  if (!p.isAbsolute(path) ||
      !extensions.contains(p.extension(path).toLowerCase()) ||
      p.basename(path).contains(':') ||
      !isLocalReadablePath(parent)) {
    throw const FileSystemException('Unsupported destination');
  }
  FileStat? target() {
    final type = FileSystemEntity.typeSync(path, followLinks: false);
    if (type == FileSystemEntityType.notFound) return null;
    if (type != FileSystemEntityType.file || !isLocalReadablePath(path)) {
      throw const FileSystemException('Destination unavailable');
    }
    return FileStat.statSync(path);
  }

  final original = target();
  final nonce = Random.secure().nextInt(1 << 32);
  final part = File(p.join(parent, '.shizuku-$pid-$nonce.tmp'));
  part.createSync(exclusive: true);
  var published = false;
  try {
    part.writeAsBytesSync(bytes, flush: true);
    final current = target();
    if (!isLocalReadablePath(part.path) ||
        current?.size != original?.size ||
        current?.modified != original?.modified) {
      throw const FileSystemException('Destination changed');
    }
    part.renameSync(path);
    published = true;
  } finally {
    if (!published && part.existsSync() && isLocalReadablePath(part.path)) {
      part.deleteSync();
    }
  }
}
