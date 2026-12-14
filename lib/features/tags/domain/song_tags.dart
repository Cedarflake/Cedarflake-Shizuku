import 'dart:typed_data';

enum TagField {
  title,
  artist,
  albumArtist,
  album,
  year,
  genre,
  track,
  disc,
  lyrics,
}

enum TagFailure implements Exception {
  unsupported,
  unavailable,
  readOnly,
  changed,
  busy,
  tooLarge,
  invalid,
  write,
}

/// A draft stays bound to this revision of the local file, even after a rescan.
class TagDocument {
  const TagDocument({
    required this.path,
    required this.fileKey,
    required this.size,
    required this.modifiedMs,
    required this.revision,
    required this.values,
    this.artworkKey,
    this.artworkMimeType,
    this.artwork,
  });

  final String path;
  final String fileKey;
  final int size;
  final int modifiedMs;
  final String revision;
  final Map<TagField, String> values;
  final String? artworkKey;
  final String? artworkMimeType;
  final Uint8List? artwork;

  String? operator [](TagField field) => values[field];
}

/// Missing keys keep the original bytes, including multi-valued tags.
/// An explicit null clears the field. Artwork removal is independent.
class TagPatch {
  const TagPatch({
    this.values = const {},
    this.artwork,
    this.removeArtwork = false,
  });

  final Map<TagField, String?> values;
  final Uint8List? artwork;
  final bool removeArtwork;

  bool get isEmpty => values.isEmpty && artwork == null && !removeArtwork;
}
