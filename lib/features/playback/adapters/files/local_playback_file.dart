import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;

import '../../../../audio/ima_wave.dart';
import '../../../../audio/local_file_access.dart';
import '../../../../audio/local_file_key.dart';

typedef PlaybackFileStamp = ({String? key, int length, int modified});

/// Inspect on a worker immediately before probing or opening media. A queue
/// entry can outlive a mount, be replaced, or acquire a link in an ancestor.
PlaybackFileStamp inspectPlaybackFile(String path, {String? expectedKey}) {
  if (!p.isAbsolute(path) || !isLocalReadablePath(path)) {
    throw const FormatException('Unsupported local audio path');
  }
  final stat = FileStat.statSync(path);
  if (stat.type != FileSystemEntityType.file) {
    throw const FileSystemException('Audio file unavailable');
  }
  final key = localFileKey(path);
  if (expectedKey != null && key != expectedKey) {
    throw const FormatException('Audio file changed');
  }
  return (
    key: key,
    length: stat.size,
    modified: stat.modified.microsecondsSinceEpoch,
  );
}

Future<String> localPlaybackUri(String path, {String? expectedKey}) =>
    Isolate.run(() {
      inspectPlaybackFile(path, expectedKey: expectedKey);
      if (imaWaveDurationMs(path) != null) return 'mak-ima://$path';
      return Uri.file(path, windows: Platform.isWindows).toString();
    });
