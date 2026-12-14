import '../domain/song_tags.dart';
import '../domain/tag_update.dart';

/// A write shares the catalog's mutation queue with scans and synchronization.
abstract interface class TagStore {
  Future<TagDocument> readTags(String path, {required bool includeArtwork});
  Future<TagResult> writeTags(
    List<TagUpdate> edits, {
    required void Function(int) progress,
  });
  Future<void> stopTagWrite();
}
