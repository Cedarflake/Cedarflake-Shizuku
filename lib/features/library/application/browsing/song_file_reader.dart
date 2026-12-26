import '../../../../audio/inspected_audio.dart';

typedef ReadSongFile = Future<SongFileDetails?> Function(String path);

class SongFileDetails {
  const SongFileDetails({
    required this.size,
    this.tags,
    this.codec,
    this.channels,
    this.bitDepth,
    this.sampleRate,
    this.bitrate,
    this.durationMs,
  });

  final int size;
  final InspectedAudio? tags;
  final String? codec;
  final int? channels;
  final int? bitDepth;
  final int? sampleRate;
  final int? bitrate;
  final int? durationMs;
}
