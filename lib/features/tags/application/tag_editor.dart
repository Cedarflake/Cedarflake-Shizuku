import '../domain/song_tags.dart';

/// Reports [TagFailure] for unsupported or unsafe files and failed saves.
abstract interface class TagEditor {
  /// Omit artwork bytes in batches. The digest remains available for comparison.
  Future<TagDocument> read(String path, {bool includeArtwork = true});

  /// Commit to the original path only if the draft is still current.
  Future<TagDocument> save(TagDocument original, TagPatch patch);
}
