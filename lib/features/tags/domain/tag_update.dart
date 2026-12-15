import 'song_tags.dart';

/// The record id and token bind this edit to a catalog song. The document
/// independently protects the particular file that was shown for editing.
class TagUpdate {
  const TagUpdate({
    required this.id,
    required this.token,
    required this.original,
    required this.patch,
  });

  final int id;
  final String token;
  final TagDocument original;
  final TagPatch patch;
}

typedef EditedFile = ({String token, String before, String after});

class TagResult {
  const TagResult({
    this.edited = const {},
    this.failures = const {},
    this.needsRefresh = const {},
  });

  final Map<int, EditedFile> edited;
  final Map<int, TagFailure> failures;

  /// Replacement succeeded. Never write these files a second time on retry.
  final Set<int> needsRefresh;
}
