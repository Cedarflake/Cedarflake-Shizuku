import 'package:sqlite3/sqlite3.dart';

import '../../application/library_failure.dart';

/// A playlist may already point to the destination of an explicitly rebound
/// folder. Run inside the relocation transaction, before rewriting paths.
void joinRelocatedSongs(
  Database db,
  int source,
  String previous,
  String destination,
) {
  db.execute('''
    CREATE TEMP TABLE rejoined(
      incoming INTEGER PRIMARY KEY, retained INTEGER UNIQUE, compatible INTEGER NOT NULL
    )
  ''');
  try {
    db.execute(
      '''
      INSERT INTO rejoined
      SELECT extra.id,bound.id,extra.source_id IS NULL AND (
        (extra.file_key IS NOT NULL AND extra.file_key IS bound.file_key)
        OR (extra.size=bound.size AND extra.modified=bound.modified)
        OR (extra.missing=1 AND extra.file_key IS NULL AND extra.size=0)
      )
      FROM tracks bound JOIN tracks extra
        ON extra.path_key=? || substr(bound.path_key,length(?)+1)
      WHERE bound.source_id=? AND extra.id<>bound.id
    ''',
      [destination, previous, source],
    );
    if (db.updatedRows == 0) return;
    if (db
        .select('SELECT 1 FROM rejoined WHERE compatible=0 LIMIT 1')
        .isNotEmpty) {
      throw LibraryFailure.mismatch;
    }
    _mergePlaylists(db);
    _mergeHistory(db);
    db.execute('''
      UPDATE OR IGNORE favorites SET track_id=r.retained
        FROM rejoined r WHERE track_id=r.incoming;
      DELETE FROM tracks WHERE id IN (SELECT incoming FROM rejoined);
    ''');
  } finally {
    db.execute('DROP TABLE temp.rejoined');
  }
}

// Preserve the first occurrence even if a playlist had both copies. Rewrite
// ordinals densely so the next append cannot reuse an occupied slot.
void _mergePlaylists(Database db) {
  db.execute('''
    CREATE TEMP TABLE rejoined_members AS
      SELECT playlist_id,coalesce(retained,track_id) AS song,min(ordinal) AS first_slot
      FROM playlist_songs LEFT JOIN rejoined ON incoming=track_id
      WHERE playlist_id IN (SELECT playlist_id FROM playlist_songs JOIN rejoined ON incoming=track_id)
      GROUP BY playlist_id,coalesce(retained,track_id);
    UPDATE playlists SET revision=revision+1
      WHERE id IN (SELECT playlist_id FROM rejoined_members);
    DELETE FROM playlist_songs WHERE playlist_id IN (SELECT playlist_id FROM rejoined_members);
    INSERT INTO playlist_songs(playlist_id,track_id,ordinal)
      SELECT playlist_id,song,row_number() OVER(PARTITION BY playlist_id ORDER BY first_slot)-1
      FROM rejoined_members;
    DROP TABLE temp.rejoined_members;
  ''');
}

void _mergeHistory(Database db) {
  db.execute('''
    INSERT INTO listening_stats(track_id,last_played,plays,counted_pass)
      SELECT retained,last_played,plays,counted_pass FROM listening_stats
        JOIN rejoined ON incoming=track_id WHERE true
      ON CONFLICT(track_id) DO UPDATE SET
        last_played=CASE WHEN coalesce(excluded.last_played,0)>coalesce(last_played,0)
          THEN excluded.last_played ELSE last_played END,
        plays=plays+excluded.plays,
        counted_pass=CASE WHEN coalesce(excluded.counted_pass,0)>coalesce(counted_pass,0)
          THEN excluded.counted_pass ELSE counted_pass END;
    UPDATE playback_aliases SET track_id=retained FROM rejoined WHERE track_id=incoming;
    INSERT INTO playback_aliases(previous,track_id)
      SELECT token,retained FROM song_identity JOIN rejoined ON track_id=incoming;
    UPDATE playback_entries SET song_token=current.token
      FROM playback_aliases a JOIN song_identity current ON a.track_id=current.track_id
      WHERE song_token=a.previous;
  ''');
}
