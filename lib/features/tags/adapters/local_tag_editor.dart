import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../application/tag_editor.dart';
import '../domain/song_tags.dart';
import 'flac_tags.dart';
import 'id3_tags.dart';
import 'tag_file.dart';
import 'tag_header.dart';

class LocalTagEditor implements TagEditor {
  const LocalTagEditor();

  @override
  Future<TagDocument> read(String path, {bool includeArtwork = true}) =>
      Isolate.run(() => readSync(path, includeArtwork: includeArtwork));

  @override
  Future<TagDocument> save(TagDocument original, TagPatch patch) =>
      Isolate.run(() => saveSync(original, patch));

  /// Synchronous entrypoints are for a caller already on a background worker.
  TagDocument readSync(String path, {bool includeArtwork = true}) => _guard(
    () => withTagFile(
      path,
      writing: false,
      run: (stamp) {
        final header = _readHeader(File(path), p.extension(path).toLowerCase());
        return _document(path, stamp, header, includeArtwork);
      },
    ),
  );

  TagDocument saveSync(TagDocument original, TagPatch patch) => _guard(() {
    if (patch.isEmpty) return original;
    final artwork = validatePatch(patch);
    final path = original.path;
    return withTagFile(
      path,
      writing: true,
      run: (stamp) {
        if (stamp.key != original.fileKey ||
            stamp.size != original.size ||
            stamp.modifiedMs != original.modifiedMs) {
          throw TagFailure.changed;
        }
        late TagHeader check;
        final current = replaceTagFile(path, stamp.key, (staged) {
          check = _stage(File(path), stamp, original, patch, artwork, staged);
        });
        return _document(
          path,
          current,
          check,
          original.artwork != null || artwork != null,
        );
      },
    );
  }, writing: true);
}

TagHeader _stage(
  File source,
  TagFileStamp stamp,
  TagDocument original,
  TagPatch patch,
  TagArtwork? artwork,
  File staged,
) {
  final extension = p.extension(source.path).toLowerCase();
  final header = _readHeader(source, extension);
  if (_revision(stamp, header) != original.revision) {
    throw TagFailure.changed;
  }
  final prefix = header.encode(patch, artwork);
  final remainder = stamp.size - header.bytes.length;
  if (remainder + prefix.length > maxEditableFileBytes) {
    throw TagFailure.tooLarge;
  }
  final input = source.openSync();
  try {
    final output = staged.openSync(mode: FileMode.write);
    try {
      output.writeFromSync(prefix);
      input.setPositionSync(header.bytes.length);
      _copyAudio(input, output, remainder);
      output.flushSync();
    } finally {
      output.closeSync();
    }
    final check = _readHeader(staged, extension);
    if (!_equal(check.bytes, prefix)) throw TagFailure.write;
    for (final field in TagField.values) {
      final expected = patch.values.containsKey(field)
          ? patch.values[field]
          : header.values[field];
      if (check.values[field] != expected) throw TagFailure.write;
    }
    final expected = patch.removeArtwork
        ? null
        : artwork?.bytes ?? header.picture?.bytes;
    if (!_equal(expected, check.picture?.bytes)) throw TagFailure.write;
    final verified = staged.openSync();
    try {
      input.setPositionSync(header.bytes.length);
      verified.setPositionSync(prefix.length);
      _copyAudio(input, verified, remainder, verify: true);
    } finally {
      verified.closeSync();
    }
    return check;
  } finally {
    input.closeSync();
  }
}

TagDocument _document(
  String path,
  TagFileStamp stamp,
  TagHeader header,
  bool includeArtwork,
) {
  final picture = header.picture;
  return TagDocument(
    path: path,
    fileKey: stamp.key,
    size: stamp.size,
    modifiedMs: stamp.modifiedMs,
    revision: _revision(stamp, header),
    values: header.values,
    artworkKey: picture == null
        ? null
        : sha256.convert(picture.bytes).toString(),
    artworkMimeType: picture?.mimetype,
    artwork: includeArtwork ? picture?.bytes.asUnmodifiableView() : null,
  );
}

String _revision(TagFileStamp stamp, TagHeader header) =>
    '${stamp.key}:${stamp.size}:${stamp.changeTicks}:${sha256.convert(header.bytes)}';

TagHeader _readHeader(File source, String extension) {
  final input = source.openSync();
  try {
    return switch (extension) {
      '.mp3' => readId3(input),
      '.flac' => readFlac(input),
      _ => throw TagFailure.unsupported,
    };
  } finally {
    input.closeSync();
  }
}

T _guard<T>(T Function() operation, {bool writing = false}) {
  try {
    return operation();
  } on TagFailure {
    rethrow;
  } on FileSystemException catch (error) {
    throw switch (error.osError?.errorCode) {
      2 || 3 => TagFailure.unavailable,
      5 || 19 => TagFailure.readOnly,
      32 || 33 => TagFailure.busy,
      _ => writing ? TagFailure.write : TagFailure.unavailable,
    };
  } on Exception {
    throw TagFailure.invalid;
  } on ArgumentError {
    throw TagFailure.invalid;
  } on StateError {
    throw TagFailure.invalid;
  } on UnsupportedError {
    throw TagFailure.invalid;
  }
}

// Re-read the staged audio independently before replacement. The bounds
// include any opaque trailing metadata (ID3v1, padding and proprietary data).
void _copyAudio(
  RandomAccessFile source,
  RandomAccessFile target,
  int remaining, {
  bool verify = false,
}) {
  final chunk = Uint8List(256 * 1024);
  final copy = verify ? Uint8List(chunk.length) : null;
  while (remaining > 0) {
    final count = remaining.clamp(0, chunk.length);
    if (source.readIntoSync(chunk, 0, count) != count) throw TagFailure.changed;
    if (copy != null) {
      if (target.readIntoSync(copy, 0, count) != count ||
          !_equal(chunk, copy, count)) {
        throw TagFailure.write;
      }
    } else {
      target.writeFromSync(chunk, 0, count);
    }
    remaining -= count;
  }
  if (source.readByteSync() != -1) throw TagFailure.changed;
  if (verify && target.readByteSync() != -1) throw TagFailure.write;
}

bool _equal(Uint8List? a, Uint8List? b, [int? count]) {
  if (a == null || b == null) return a == b;
  if (a.length != b.length) return false;
  final length = count ?? a.length;
  for (var i = 0; i < length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
