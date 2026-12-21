import 'dart:typed_data';

/// The decoder owns one bounded byte stream and reads whole stereo frames.
abstract interface class PcmPipe {
  /// Local destination passed to mpv's untimed PCM writer.
  String get path;

  /// Return available interleaved stereo samples without waiting.
  Float32List? read(int maxFrames);

  /// Unblock any pending writer and release the stream.
  void close();
}
