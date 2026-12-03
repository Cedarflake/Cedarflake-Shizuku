import '../domain/inspected_audio.dart';

abstract interface class AudioMetadataReader {
  /// Reads metadata synchronously on the inspection worker, preserving the file.
  InspectedAudio read(String path);
}
