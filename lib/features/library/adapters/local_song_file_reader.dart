import 'dart:io';
import 'dart:isolate';

import 'package:mpv_audio_kit/library_probe.dart';
import 'package:path/path.dart' as p;

import '../application/song_file_reader.dart';
import '../domain/inspected_audio.dart';
import 'dart_audio_metadata_reader.dart';
import 'legacy_id3.dart';
import 'local_file_access.dart';

Future<SongFileDetails?> readLocalSongFile(String path) =>
    Isolate.run(() => _inspect(path), debugName: 'song-information');

SongFileDetails? _inspect(String path) {
  try {
    if (!p.isAbsolute(path) || !isLocalReadablePath(path)) return null;
    final file = File(path);
    final before = file.statSync();
    if (before.type != FileSystemEntityType.file) return null;

    InspectedAudio? tags;
    try {
      tags = const DartAudioMetadataReader().read(path);
    } on AudioInspectionException catch (error) {
      if (error.reason == AudioInspectionFailure.unavailable) return null;
      tags = recoverId3v1(file);
    }

    final stream = LibraryProbe.describe(path);
    final after = file.statSync();
    if (after.type != before.type ||
        after.modified != before.modified ||
        after.size != before.size ||
        !isLocalReadablePath(path)) {
      return null;
    }
    final codec = stream?.codec;
    final pcm = RegExp(r'^pcm_[suf](\d+)(le|be)?$').firstMatch(codec ?? '');
    return SongFileDetails(
      size: before.size,
      tags: tags,
      codec: codec,
      sampleRate: stream?.sampleRate,
      channels: stream?.channels,
      bitrate: stream?.bitrate,
      bitDepth: tags?.bitDepth ?? (pcm == null ? null : int.tryParse(pcm[1]!)),
      durationMs: stream?.durationMs ?? tags?.durationMs,
    );
  } on FileSystemException {
    return null;
  }
}
