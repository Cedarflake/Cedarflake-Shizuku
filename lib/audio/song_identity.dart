import 'package:path/path.dart' as p;

/// A catalog entry keeps its key across moves. Only a pre-existing entry
/// can inherit the preference stored under its former path.
class SongIdentity {
  const SongIdentity(this.key, {this.legacyKey, this.fileKey});

  factory SongIdentity.external(String path) {
    final normalized = pathKey(path);
    return SongIdentity('external:$normalized', legacyKey: normalized);
  }

  static String pathKey(String path) {
    final normalized = p.normalize(path);
    return p.style == p.Style.windows ? normalized.toLowerCase() : normalized;
  }

  final String key;
  final String? legacyKey;

  /// Optional physical file evidence, independent of the durable catalog key.
  final String? fileKey;

  bool replacedBy(String? other) =>
      fileKey != null && other != null && fileKey != other;
}
