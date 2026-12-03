enum SourceScanState {
  interrupted,
  scanning,
  complete,
  stopped,
  unavailable,
  failed,
}

enum ScanIssueKind { skipped, metadata, inspection }

class SourceSummary {
  const SourceSummary({
    required this.id,
    required this.path,
    required this.state,
    this.visited = 0,
  });

  factory SourceSummary.fromMap(Map<Object?, Object?> map) => SourceSummary(
    id: map['id'] as int,
    path: map['path'] as String,
    state: SourceScanState.values.byName(map['state'] as String),
    visited: map['visited'] as int,
  );

  final int id;
  final String path;
  final SourceScanState state;
  final int visited;
}

class TrackSummary {
  const TrackSummary({
    required this.id,
    required this.sourceId,
    required this.path,
    required this.title,
    this.artist,
    this.album,
    this.genre,
    this.durationMs,
    this.artworkPath,
  });

  factory TrackSummary.fromMap(Map<Object?, Object?> map) => TrackSummary(
    id: map['id'] as int,
    sourceId: map['source_id'] as int,
    path: map['path'] as String,
    title: map['title'] as String,
    artist: map['artist'] as String?,
    album: map['album'] as String?,
    genre: map['genre'] as String?,
    durationMs: map['duration_ms'] as int?,
    artworkPath: map['artwork'] as String?,
  );

  final int id;
  final int sourceId;
  final String path;
  final String title;
  final String? artist;
  final String? album;
  final String? genre;
  final int? durationMs;
  final String? artworkPath;
}

class ScanIssue {
  const ScanIssue({
    required this.sourceId,
    required this.path,
    required this.kind,
  });

  factory ScanIssue.fromMap(Map<Object?, Object?> map) => ScanIssue(
    sourceId: map['source_id'] as int,
    path: map['path'] as String,
    kind: ScanIssueKind.values.byName(map['code'] as String),
  );

  final int sourceId;
  final String path;
  final ScanIssueKind kind;
}

class LibrarySnapshot {
  const LibrarySnapshot({
    this.sources = const [],
    this.tracks = const [],
    this.issues = const [],
    this.total = 0,
    this.page = 0,
  });

  factory LibrarySnapshot.fromMap(Map<Object?, Object?> map) => LibrarySnapshot(
    sources: List.unmodifiable(
      (map['sources'] as List).map(
        (row) => SourceSummary.fromMap(Map<Object?, Object?>.from(row as Map)),
      ),
    ),
    tracks: List.unmodifiable(
      (map['tracks'] as List).map(
        (row) => TrackSummary.fromMap(Map<Object?, Object?>.from(row as Map)),
      ),
    ),
    issues: List.unmodifiable(
      (map['issues'] as List).map(
        (row) => ScanIssue.fromMap(Map<Object?, Object?>.from(row as Map)),
      ),
    ),
    total: map['total'] as int,
    page: map['page'] as int,
  );

  final List<SourceSummary> sources;
  final List<TrackSummary> tracks;
  final List<ScanIssue> issues;
  final int total;
  final int page;

  bool get scanning =>
      sources.any((source) => source.state == SourceScanState.scanning);
}
