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
    this.unplayableCount = 0,
  });

  factory SourceSummary.fromMap(Map<Object?, Object?> map) => SourceSummary(
    id: map['id'] as int,
    path: map['path'] as String,
    state: SourceScanState.values.byName(map['state'] as String),
    visited: map['visited'] as int,
    hasIssues: map['has_issues'] == 1,
    unplayableCount: map['unplayable_count'] as int,
  );

  final int id;
  final String path;
  final SourceScanState state;
  final int visited;
  final bool hasIssues;
  final int unplayableCount;
}

class TrackSummary {
  const TrackSummary({
    required this.id,
    required this.sourceId,
    required this.path,
    required this.title,
    this.artist,
    this.album,
    this.albumArtist,
    this.discNumber,
    this.trackNumber,
    this.originPath,
    this.missing = false,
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
    albumArtist: map['album_artist'] as String?,
    discNumber: map['disc_number'] as int?,
    trackNumber: map['track_number'] as int?,
    originPath: map['origin_path'] as String?,
    missing: map['missing'] == 1,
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
  final String? albumArtist;
  final int? discNumber;
  final int? trackNumber;
  final String? originPath;
  final bool missing;
  bool get playable => !unplayable && !missing;
  final String? genre;
  final int? durationMs;
  final bool durationMeasured;
  final String? artworkPath;
  final bool unplayable;
}

class ScanIssuePage {
  const ScanIssuePage({
    required this.number,
    required this.total,
    required this.items,
  });
  const ScanIssuePage.empty() : this(number: 0, total: 0, items: const []);

  static const size = 100;
  final int number;
  final int total;
  final List<ScanIssue> items;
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
