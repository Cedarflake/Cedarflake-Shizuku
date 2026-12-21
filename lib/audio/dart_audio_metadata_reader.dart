import 'dart:io';
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart' as metadata;
import 'package:path/path.dart' as paths;

import 'audio_metadata_reader.dart';
import 'inspected_audio.dart';
import 'legacy_id3.dart';

class DartAudioMetadataReader implements AudioMetadataReader {
  const DartAudioMetadataReader({this.maxArtworkBytes = 8 * 1024 * 1024})
    : assert(maxArtworkBytes >= 0);

  /// Bounds returned artwork. The pinned parser separately enforces its input
  /// allocation budget before materializing metadata.
  final int maxArtworkBytes;

  static const _extensions = {
    '.mp3',
    '.flac',
    '.m4a',
    '.mp4',
    '.wav',
    '.ogg',
    '.opus',
  };

  @override
  InspectedAudio? readWithRecovery(String path) {
    try {
      return read(path);
    } on AudioInspectionException catch (error) {
      if (error.reason == AudioInspectionFailure.unavailable) rethrow;
      return recoverId3v1(File(path));
    }
  }

  @override
  InspectedAudio read(String path) {
    try {
      final file = File(path);
      if (file.lengthSync() == 0) {
        throw AudioInspectionException(
          path: path,
          reason: AudioInspectionFailure.invalidData,
          details: 'The file is empty.',
        );
      }
      final extension = paths.extension(path).toLowerCase();
      if (extension == '.aac') {
        return InspectedAudio(
          title: paths.basename(path),
          warnings: const [AudioInspectionWarning.unsupportedMetadata],
        );
      }
      if (!_extensions.contains(extension)) {
        throw AudioInspectionException(
          path: path,
          reason: AudioInspectionFailure.unsupportedFormat,
        );
      }

      // The package owns its read-only file handle and closes it in finally.
      final parsed = metadata.readAllMetadata(
        file,
        getImage: maxArtworkBytes > 0,
      );
      final fields = _fields(parsed);
      final artwork = _inspectArtwork(
        _frontCover(fields.pictures),
        maxArtworkBytes,
      );
      final durationMs = fields.duration?.inMilliseconds;

      return InspectedAudio(
        title: _present(fields.title) ?? paths.basename(path),
        artist: _present(fields.artist),
        album: _present(fields.album),
        albumArtist: _present(fields.albumArtist),
        discNumber: fields.discNumber,
        trackNumber: fields.trackNumber,
        genre: _present(fields.genre),
        year: switch (parsed) {
          metadata.Mp3Metadata() => parsed.year ?? parsed.originalReleaseYear,
          metadata.VorbisMetadata() => parsed.date.firstOrNull?.year,
          metadata.Mp4Metadata() => parsed.year?.year,
          metadata.RiffMetadata() => parsed.year?.year,
          metadata.ApeMetadata() => parsed.date?.year,
        },
        bitDepth: parsed is metadata.VorbisMetadata
            ? parsed.bitsPerSample
            : null,
        lyrics: _present(fields.lyrics),
        durationMs: durationMs != null && durationMs > 0 ? durationMs : null,
        durationFromSamples:
            parsed is metadata.RiffMetadata && parsed.validFrames != null,
        artworkData: artwork.data,
        artworkMimeType: artwork.mimeType,
        warnings: artwork.warnings,
      );
    } on FileSystemException catch (error) {
      throw AudioInspectionException(
        path: path,
        reason: AudioInspectionFailure.unavailable,
        details: error.message,
      );
    } on metadata.MetadataParserException catch (error) {
      throw AudioInspectionException(
        path: path,
        reason: AudioInspectionFailure.invalidData,
        details: error.message,
      );
    } on metadata.NoMetadataParserException {
      throw AudioInspectionException(
        path: path,
        reason: AudioInspectionFailure.invalidData,
        details: 'The file does not contain a supported audio container.',
      );
    }
  }
}

typedef _MetadataFields = ({
  String? title,
  String? artist,
  String? album,
  String? albumArtist,
  int? discNumber,
  int? trackNumber,
  String? genre,
  String? lyrics,
  Duration? duration,
  List<metadata.Picture> pictures,
});

_MetadataFields _fields(Object parsed) => switch (parsed) {
  metadata.Mp3Metadata() => (
    albumArtist: parsed.bandOrOrchestra,
    discNumber: parsed.discNumber,
    trackNumber: parsed.trackNumber,
    title: parsed.songName,
    lyrics: parsed.lyric,
    // TPE1 is the track performer; TPE2 can identify a compilation's album artist.
    artist: _present(parsed.leadPerformer) ?? _present(parsed.bandOrOrchestra),
    album: parsed.album,
    genre: _joined(parsed.genres),
    duration: parsed.duration,
    pictures: parsed.pictures,
  ),
  metadata.VorbisMetadata() => (
    albumArtist: _joined(parsed.albumArtist),
    discNumber: parsed.discNumber,
    trackNumber: parsed.trackNumber.firstOrNull,
    title: parsed.title.firstOrNull,
    lyrics: parsed.lyric,
    artist: _joined(parsed.artist),
    album: parsed.album.firstOrNull,
    genre: _joined(parsed.genres),
    duration: parsed.duration,
    pictures: parsed.pictures,
  ),
  metadata.Mp4Metadata() => (
    albumArtist: null,
    discNumber: parsed.discNumber,
    trackNumber: parsed.trackNumber,
    lyrics: parsed.lyrics,
    title: parsed.title,
    artist: parsed.artist,
    album: parsed.album,
    genre: parsed.genre,
    duration: parsed.duration,
    pictures: [?parsed.picture],
  ),
  metadata.RiffMetadata() => (
    albumArtist: null,
    discNumber: null,
    trackNumber: parsed.trackNumber,
    lyrics: null,
    title: parsed.title,
    artist: parsed.artist,
    album: parsed.album,
    genre: parsed.genre,
    duration: parsed.duration,
    pictures: parsed.pictures,
  ),
  metadata.ApeMetadata() => (
    albumArtist: parsed.albumArtist,
    discNumber: parsed.discNumber,
    trackNumber: parsed.trackNumber,
    lyrics: parsed.lyric,
    title: parsed.title,
    artist: parsed.artist,
    album: parsed.album,
    genre: _joined(parsed.genres),
    duration: parsed.duration,
    pictures: parsed.pictures,
  ),
  _ => throw StateError(
    'The metadata adapter received an unknown result type.',
  ),
};

metadata.Picture? _frontCover(List<metadata.Picture> pictures) {
  metadata.Picture? fallback;
  for (final picture in pictures) {
    if (picture.bytes.isEmpty) continue;
    if (picture.pictureType == metadata.PictureType.coverFront) return picture;
    fallback ??= picture;
  }
  return fallback;
}

String? _present(String? value) =>
    value == null || value.trim().isEmpty ? null : value;

String? _joined(List<String> values) {
  final present = values.where((value) => _present(value) != null);
  return present.isEmpty ? null : present.join('; ');
}

typedef _InspectedArtwork = ({
  Uint8List? data,
  String? mimeType,
  List<AudioInspectionWarning> warnings,
});

_InspectedArtwork _inspectArtwork(metadata.Picture? picture, int maximumBytes) {
  if (picture == null) return (data: null, mimeType: null, warnings: const []);
  final bytes = picture.bytes;
  if (bytes.lengthInBytes > maximumBytes) {
    return _rejectedArtwork(AudioInspectionWarning.artworkTooLarge);
  }

  final ({int width, int height})? dimensions;
  final String mimeType;
  if (_hasPrefix(bytes, const [137, 80, 78, 71, 13, 10, 26, 10])) {
    if (bytes.length < 33 ||
        ByteData.sublistView(bytes).getUint32(8) != 13 ||
        !_hasPrefix(Uint8List.sublistView(bytes, 12), const [73, 72, 68, 82])) {
      return _rejectedArtwork(AudioInspectionWarning.invalidArtwork);
    }
    final header = ByteData.sublistView(bytes);
    dimensions = (width: header.getUint32(16), height: header.getUint32(20));
    mimeType = 'image/png';
  } else if (_hasPrefix(bytes, const [255, 216])) {
    dimensions = _jpegDimensions(bytes);
    mimeType = 'image/jpeg';
  } else {
    return _rejectedArtwork(AudioInspectionWarning.unsupportedArtwork);
  }

  if (dimensions == null || dimensions.width == 0 || dimensions.height == 0) {
    return _rejectedArtwork(AudioInspectionWarning.invalidArtwork);
  }
  if (dimensions.width > 4096 ||
      dimensions.height > 4096 ||
      dimensions.width * dimensions.height > 16 * 1024 * 1024) {
    return _rejectedArtwork(AudioInspectionWarning.artworkTooLarge);
  }
  return (
    data: bytes.asUnmodifiableView(),
    mimeType: mimeType,
    warnings: const [],
  );
}

_InspectedArtwork _rejectedArtwork(AudioInspectionWarning warning) =>
    (data: null, mimeType: null, warnings: List.unmodifiable([warning]));

bool _hasPrefix(Uint8List bytes, List<int> prefix) {
  if (bytes.length < prefix.length) return false;
  for (var index = 0; index < prefix.length; index++) {
    if (bytes[index] != prefix[index]) return false;
  }
  return true;
}

({int width, int height})? _jpegDimensions(Uint8List bytes) {
  var offset = 2;
  ({int width, int height})? dimensions;
  for (var markers = 0; markers < 1024 && offset < bytes.length; markers++) {
    if (bytes[offset] != 0xff) return null;
    while (offset < bytes.length && bytes[offset] == 0xff) {
      offset++;
    }
    if (offset >= bytes.length) return null;
    final marker = bytes[offset++];
    if (marker == 0xda) return dimensions;
    if (marker == 0xd9 || marker == 0x00) return null;
    if (marker == 0x01 || (marker >= 0xd0 && marker <= 0xd7)) continue;
    if (offset + 2 > bytes.length) return null;
    final size = (bytes[offset] << 8) | bytes[offset + 1];
    if (size < 2 || size > bytes.length - offset) return null;
    final isFrame =
        marker >= 0xc0 &&
        marker <= 0xcf &&
        marker != 0xc4 &&
        marker != 0xc8 &&
        marker != 0xcc;
    if (isFrame) {
      if (size < 8) return null;
      final current = (
        width: (bytes[offset + 5] << 8) | bytes[offset + 6],
        height: (bytes[offset + 3] << 8) | bytes[offset + 4],
      );
      if (dimensions != null && dimensions != current) return null;
      dimensions = current;
    }
    offset += size;
  }
  return null;
}
