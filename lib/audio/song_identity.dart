import 'package:path/path.dart' as p;

/// A catalog entry keeps its key across moves. Only a pre-existing entry
/// can inherit the preference stored under its former path.
class SongIdentity {
  const SongIdentity(this.key, {this.legacyKey});

  factory SongIdentity.external(String path) {
    final normalized = pathKey(path);
    return SongIdentity('external:$normalized', legacyKey: normalized);
  }

  static String pathKey(String path) => p.windows.normalize(path).toLowerCase();

  final String key;
  final String? legacyKey;
}
