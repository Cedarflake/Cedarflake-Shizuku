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
  lyrics;

  TagFailure? validate(String value) {
    if (value.length > (this == TagField.lyrics ? 1024 * 1024 : 4096)) {
      return TagFailure.tooLarge;
    }
    if (value.trim().isEmpty || value.contains('\u0000')) {
      return TagFailure.invalid;
    }
    final valid = switch (this) {
      year => RegExp(r'^[1-9][0-9]{3}$').hasMatch(value),
      track || disc => RegExp(r'^[1-9][0-9]{0,5}$').hasMatch(value),
      _ => true,
    };
    return valid ? null : TagFailure.invalid;
  }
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

  // A batch needs neither the lyrics nor the original cover payload.
  TagDocument compact() => TagDocument(
    path: path,
    fileKey: fileKey,
    size: size,
    modifiedMs: modifiedMs,
    revision: revision,
    values: Map.unmodifiable({...values}..remove(TagField.lyrics)),
    artworkKey: artworkKey,
    artworkMimeType: artworkMimeType,
  );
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
