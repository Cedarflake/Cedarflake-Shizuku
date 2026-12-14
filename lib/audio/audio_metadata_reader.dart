import 'inspected_audio.dart';

abstract interface class AudioMetadataReader {
  /// Strict read for consumers that distinguish unreadable and missing tags.
  InspectedAudio read(String path);

  /// Recover legacy tags when possible. An unavailable file still fails.
  InspectedAudio? readWithRecovery(String path);
}
