import 'dart:typed_data';

enum AudioInspectionWarning {
  unsupportedMetadata,
  artworkTooLarge,
  invalidArtwork,
  unsupportedArtwork,
}

enum AudioInspectionFailure { unavailable, invalidData, unsupportedFormat }

class InspectedAudio {
  const InspectedAudio({
    required this.title,
    this.artist,
    this.album,
    this.albumArtist,
    this.discNumber,
    this.trackNumber,
    this.genre,
    this.year,
    this.bitDepth,
    this.lyrics,
    this.durationMs,
    this.durationFromSamples = false,
    this.artworkData,
    this.artworkMimeType,
    this.warnings = const [],
  });

  final String title;
  final String? artist;
  final String? album;
  final String? albumArtist;
  final int? discNumber;
  final int? trackNumber;
  final String? genre;
  final int? year;
  final int? bitDepth;
  final String? lyrics;
  final int? durationMs;
  final bool durationFromSamples;
  final Uint8List? artworkData;
  final String? artworkMimeType;
  final List<AudioInspectionWarning> warnings;
}

class AudioInspectionException implements Exception {
  const AudioInspectionException({
    required this.path,
    required this.reason,
    this.details,
  });

  final String path;
  final AudioInspectionFailure reason;
  final String? details;

  @override
  String toString() =>
      'AudioInspectionException(${reason.name}, $path, $details)';
}
