enum SourceScanState {
  interrupted,
  scanning,
  complete,
  stopped,
  unavailable,
  failed,
}

enum ScanIssueKind { skipped, metadata, inspection, unplayable }

class SourceSummary {
  const SourceSummary({
    required this.id,
    required this.path,
    required this.state,
    this.visited = 0,
    this.hasIssues = false,
  });

  factory SourceSummary.fromMap(Map<Object?, Object?> map) => SourceSummary(
    id: map['id'] as int,
    path: map['path'] as String,
    state: SourceScanState.values.byName(map['state'] as String),
    visited: map['visited'] as int,
    hasIssues: map['has_issues'] == 1,
  );

  final int id;
  final String path;
  final SourceScanState state;
  final int visited;
  final bool hasIssues;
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
    this.durationMeasured = false,
    this.artworkPath,
    this.unplayable = false,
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
    durationMeasured: map['duration_measured'] == 1,
    artworkPath: map['artwork'] as String?,
    unplayable: map['unplayable'] == 1,
  );

  final int id;
  final int sourceId;
  final String path;
  final String title;
  final String? artist;
  final String? album;
  final String? genre;
  final int? durationMs;
  final bool durationMeasured;
  final String? artworkPath;
  final bool unplayable;
}

class ScanIssue {
  static const displayLimit = 100;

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
    this.pendingReviews = 0,
  });
  final int pendingReviews;
  bool get needsReview => pendingReviews > 0;

  final List<SourceSummary> sources;
  final List<TrackSummary> tracks;
  int get total => tracks.length;

  bool get scanning =>
      sources.any((source) => source.state == SourceScanState.scanning);
}
