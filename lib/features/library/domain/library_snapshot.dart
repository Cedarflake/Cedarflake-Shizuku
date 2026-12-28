import '../../../audio/song_identity.dart';
import 'personal_library.dart';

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
    this.checkedOnResume,
    this.hasIssues = false,
    this.unplayableCount = 0,
    this.missingCount = 0,
  });

  final int id;
  final String path;
  final SourceScanState state;
  final int visited;
  // The final check after a resumed scan revisits previously counted entries.
  final int? checkedOnResume;
  final bool hasIssues;
  final int unplayableCount;
  final int missingCount;

  bool get hasProblems =>
      state != SourceScanState.scanning &&
      (hasIssues || (state != SourceScanState.unavailable && missingCount > 0));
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
    this.identity,
    this.missing = false,
    this.genre,
    this.durationMs,
    this.durationMeasured = false,
    this.artworkPath,
    this.artworkKey,
    this.unplayable = false,
  });

  final int id;
  final int? sourceId;
  final String path;
  final String title;
  final String? artist;
  final String? album;
  final String? albumArtist;
  final int? discNumber;
  final int? trackNumber;
  final SongIdentity? identity;
  final bool missing;
  bool get playable => !unplayable && !missing;
  final String? genre;
  final int? durationMs;
  final bool durationMeasured;
  final String? artworkPath;
  final String? artworkKey;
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

  final int sourceId;
  final String path;
  final ScanIssueKind kind;
}

typedef ListeningStats = ({int? lastPlayed, int plays});

class LibrarySnapshot {
  const LibrarySnapshot({
    this.sources = const [],
    this.tracks = const [],
    this.pendingReviews = 0,
    this.history = const {},
    this.personal = const PersonalLibrary(),
  });
  final Map<int, ListeningStats> history;
  final PersonalLibrary personal;
  final int pendingReviews;
  bool get needsReview => pendingReviews > 0;

  final List<SourceSummary> sources;
  final List<TrackSummary> tracks;
  int get total => tracks.length;

  bool get scanning =>
      sources.any((source) => source.state == SourceScanState.scanning);
}
