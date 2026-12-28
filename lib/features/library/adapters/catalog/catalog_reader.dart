import 'package:sqlite3/sqlite3.dart';

import '../../../../audio/song_identity.dart';
import '../../domain/library_browse.dart';
import '../../domain/library_snapshot.dart';
import '../../domain/personal_library.dart';
import 'library_schema.dart';
import 'personal_catalog.dart';

typedef CatalogUpdate = ({
  int pendingReviews,
  Map<int, ListeningStats>? history,
  PersonalLibrary? personal,
  List<SourceSummary> sources,
  List<TrackSummary>? tracks,
});

class CatalogReader {
  CatalogReader(this.db);

  final Database db;

  bool _tracksChanged = true;
  bool _collectionsChanged = true;
  void invalidateCollections() => _collectionsChanged = true;
  bool _historyChanged = true;
  void invalidateHistory() => _historyChanged = true;
  void invalidateTracks() {
    _tracksChanged = true;
    _historyChanged = true;
    _collectionsChanged = true;
  }

  Map<int, ListeningStats> _history() => Map.unmodifiable({
    for (final row in db.select(
      'SELECT track_id,last_played,plays FROM listening_stats',
    ))
      row['track_id'] as int: (
        lastPlayed: row['last_played'] as int?,
        plays: row['plays'] as int,
      ),
  });

  // This worker publishes to one ordered reply port. Even overlapping reads
  // need just one copy of the full list between track mutations.
  CatalogUpdate snapshot({int? checkedOnResume}) {
    final update = (
      pendingReviews:
          db.select('SELECT count(*) AS n FROM issue_review').single['n']
              as int,
      sources: sources(checkedOnResume: checkedOnResume),
      tracks: _tracksChanged ? _readTracks() : null,
      history: _historyChanged ? _history() : null,
      personal: _collectionsChanged ? PersonalCatalog(db).read() : null,
    );
    _tracksChanged = false;
    _collectionsChanged = false;
    _historyChanged = false;
    return update;
  }

  List<SourceSummary> sources({int? checkedOnResume}) => List.unmodifiable(
    db
        .select('''
      SELECT sources.*, EXISTS(
        SELECT 1 FROM issues WHERE source_id = sources.id AND code <> 'dismissed'
      ) AS has_issues,
      (SELECT count(*) FROM issues i WHERE i.source_id=sources.id AND $unplayableCandidate)
          AS unplayable_count,
      (SELECT count(*) FROM tracks WHERE source_id=sources.id AND missing=1)
          AS missing_count
      FROM sources ORDER BY id
    ''')
        .map((row) => _source(row, checkedOnResume)),
  );

  ScanIssuePage issues(int source, int page) {
    const filter = "FROM issues WHERE source_id=? AND code<>'dismissed'";
    final total =
        db.select('SELECT count(*) AS n $filter', [source]).single['n'] as int;
    if (total == 0) return const ScanIssuePage.empty();

    // A retry can remove the last item on the page being viewed.
    final number = page.clamp(0, (total - 1) ~/ ScanIssuePage.size);
    final rows = db.select(
      'SELECT source_id,path,code $filter ORDER BY path_key LIMIT ? OFFSET ?',
      [source, ScanIssuePage.size, number * ScanIssuePage.size],
    );
    return ScanIssuePage(
      number: number,
      total: total,
      items: List.unmodifiable(rows.map(_issue)),
    );
  }

  List<TrackSummary> _readTracks() {
    final statement = db.prepare(
      'SELECT id,source_id,path,title,artist,album,genre,duration_ms,duration_measured,artwork,artwork_key, '
      'album_artist,disc_number,track_number,token,legacy_key,file_key, '
      "(missing=1 OR source_id IN (SELECT id FROM sources WHERE state='unavailable')) AS missing, "
      "(detached_unplayable=1 OR EXISTS(SELECT 1 FROM issues i WHERE i.source_id=tracks.source_id AND i.path_key=tracks.path_key AND i.code='unplayable')) AS unplayable "
      'FROM tracks JOIN song_identity ON track_id=tracks.id WHERE source_id IS NOT NULL OR $retainedTrack',
    );
    try {
      final rows = statement.selectCursor();
      final tracks = <TrackSummary>[
        for (; rows.moveNext();) _track(rows.current),
      ]..sort(compareTrackTitles);
      return List.unmodifiable(tracks);
    } finally {
      statement.close();
    }
  }
}

TrackSummary _track(Row map) => TrackSummary(
  id: map['id'] as int,
  sourceId: map['source_id'] as int?,
  path: map['path'] as String,
  title: map['title'] as String,
  artist: map['artist'] as String?,
  album: map['album'] as String?,
  albumArtist: map['album_artist'] as String?,
  discNumber: map['disc_number'] as int?,
  trackNumber: map['track_number'] as int?,
  identity: SongIdentity(
    map['token'] as String,
    legacyKey: map['legacy_key'] as String?,
    fileKey: map['file_key'] as String?,
  ),
  missing: map['missing'] == 1,
  genre: map['genre'] as String?,
  durationMs: map['duration_ms'] as int?,
  durationMeasured: map['duration_measured'] == 1,
  artworkPath: map['artwork'] as String?,
  artworkKey: map['artwork_key'] as String?,
  unplayable: map['unplayable'] == 1,
);

SourceSummary _source(Row map, int? checkedOnResume) => SourceSummary(
  id: map['id'] as int,
  path: map['path'] as String,
  state: SourceScanState.values.byName(map['state'] as String),
  visited: map['visited'] as int,
  checkedOnResume: map['state'] == SourceScanState.scanning.name
      ? checkedOnResume
      : null,
  hasIssues: map['has_issues'] == 1,
  unplayableCount: map['unplayable_count'] as int,
  missingCount: map['missing_count'] as int,
);

ScanIssue _issue(Row map) => ScanIssue(
  sourceId: map['source_id'] as int,
  path: map['path'] as String,
  kind: ScanIssueKind.values.byName(map['code'] as String),
);
