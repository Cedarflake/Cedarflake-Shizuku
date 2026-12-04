import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;

import '../../library/adapters/dart_audio_metadata_reader.dart';
import '../../library/adapters/local_file_access.dart';
import '../../library/domain/inspected_audio.dart';
import '../application/listening_controller.dart';
import '../domain/listening_details.dart';
import '../domain/playback_state.dart';

class LocalListeningDetailsReader implements ListeningDetailsReader {
  const LocalListeningDetailsReader();

  @override
  Future<ListeningDetails> read(PlaybackTrack track) => Isolate.run(
    () => _read(track.path, track.artworkPath == null),
    debugName: 'listening-details',
  );
}

const _maxLyricsBytes = 256 * 1024;
const _maxLyricLineCharacters = 4096;
const _maxExpandedLyricsLines = 5000;
const _maxLayoutCharacters = 256 * 1024;
final _lrcTimeTag = RegExp(r'\[(\d{1,}):(\d{2})(?:[.:](\d{1,}))?\]');

ListeningDetails _read(String path, bool readArtwork) {
  InspectedAudio? audio;
  var unavailable = false;
  try {
    if (isLocalReadableEntry(path)) {
      audio = DartAudioMetadataReader(
        maxArtworkBytes: readArtwork ? 8 * 1024 * 1024 : 0,
      ).read(path);
    } else {
      unavailable = true;
    }
  } catch (_) {
    unavailable = true;
  }
  String? lyrics;
  final sidecar = File(p.setExtension(path, '.lrc'));
  try {
    if (sidecar.existsSync()) {
      if (!isLocalReadableEntry(sidecar.path)) {
        unavailable = true;
      } else {
        final file = sidecar.openSync();
        try {
          final bytes = file.readSync(_maxLyricsBytes + 1);
          if (bytes.length > _maxLyricsBytes) {
            unavailable = true;
          } else {
            lyrics = utf8.decode(bytes).replaceFirst(RegExp(r'^\uFEFF'), '');
          }
        } finally {
          file.closeSync();
        }
      }
    }
  } on FileSystemException {
    unavailable = true;
  } on FormatException {
    unavailable = true;
  }
  if (lyrics == null || lyrics.trim().isEmpty) lyrics = audio?.lyrics;
  if (lyrics != null && !_withinLyricsBudget(lyrics)) {
    lyrics = null;
    unavailable = true;
  }
  if (lyrics?.trim().isEmpty ?? false) lyrics = null;
  return ListeningDetails(
    title: audio?.title,
    artist: audio?.artist,
    album: audio?.album,
    artwork: audio?.artworkData,
    lyrics: lyrics,
    lyricsUnavailable: unavailable && lyrics == null,
  );
}

bool _withinLyricsBudget(String lyrics) {
  if (lyrics.length > _maxLayoutCharacters) return false;
  var expandedLines = 0;
  var layoutCharacters = 0;
  for (final line in lyrics.split('\n')) {
    if (line.length > _maxLyricLineCharacters) return false;
    var timeTags = 0;
    var tagCharacters = 0;
    for (final tag in _lrcTimeTag.allMatches(line)) {
      timeTags++;
      tagCharacters += tag.end - tag.start;
    }
    // LRC expands each time tag into a separately laid-out copy of the text.
    final copies = timeTags == 0 ? 1 : timeTags;
    expandedLines += copies;
    layoutCharacters += (line.length - tagCharacters) * copies;
    if (expandedLines > _maxExpandedLyricsLines ||
        layoutCharacters > _maxLayoutCharacters) {
      return false;
    }
  }
  return true;
}
