import 'dart:convert';

import 'package:sqlite3/sqlite3.dart';

import '../../../../audio/local_file_key.dart';
import '../../../../audio/song_identity.dart';
import '../../../playback/domain/listening_progress.dart';
import '../../../playback/domain/playback_checkpoint.dart';
import '../../../playback/domain/playback_queue.dart';
import '../../../playback/domain/playback_state.dart';
import 'library_schema.dart';

/// Queue rows resolve by catalog token. The current file's last known path
/// and file key guard against resuming a replacement at the old offset.
void savePlayback(
  Database db,
  PlaybackCursor cursor,
  PlaybackOrder? order, {
  String? replacementKey,
}) {
  catalogTransaction(db, () {
    if (order != null) {
      final ranks = {
        for (var i = 0; i < order.baseOrder.length; i++) order.baseOrder[i]: i,
      };
      db.execute('DELETE FROM playback_entries');
      final statement = db.prepare(
        '''INSERT INTO playback_entries(slot,entry_id,song_token,base_slot)
           VALUES(?1,?2,COALESCE((
             SELECT token FROM playback_aliases a JOIN song_identity i USING(track_id)
             WHERE a.previous=?3
           ),?3),?4)''',
      );
      void insert(int slot, QueueEntry entry) {
        final identity = entry.track.identity;
        if (identity == null) throw StateError('Missing catalog identity');
        statement.execute([
          slot,
          entry.id,
          identity.key,
          ranks[entry.id] ?? -1,
        ]);
      }

      try {
        for (var i = 0; i < order.entries.length; i++) {
          insert(i, order.entries[i]);
        }
        final active = cursor.active;
        if (active != null && !ranks.containsKey(active.id)) insert(-1, active);
      } finally {
        statement.close();
      }
    }
    db.execute('DELETE FROM listening_cursor');
    if (cursor.listening case final progress?) {
      db.execute('INSERT INTO listening_cursor VALUES(1,?,?,?,?,?)', [
        progress.pass,
        progress.elapsed.inMicroseconds,
        progress.recent ? 1 : 0,
        progress.counted ? 1 : 0,
        progress.skipped ? 1 : 0,
      ]);
    }
    db.execute(
      '''INSERT OR REPLACE INTO playback_cursor
      (singleton, active_id, active_path, active_file_key, elapsed_us, duration_us, next_slot, shuffled,
       repeat_mode, history, last_visited, priority, origin, source_key)
      VALUES(1,?,?,?,?,?,?,?,?,?,?,?,?,?)''',
      [
        cursor.active?.id,
        cursor.active?.track.path,
        replacementKey ?? cursor.active?.track.identity?.fileKey,
        cursor.position.inMicroseconds,
        cursor.duration.inMicroseconds,
        cursor.detachedNext,
        cursor.shuffle ? 1 : 0,
        cursor.repeat.name,
        jsonEncode(cursor.history),
        cursor.lastVisited,
        jsonEncode(cursor.priority),
        cursor.origin,
        cursor.source?.key,
      ],
    );
  });
}

PlaybackCheckpoint? readPlayback(Database db) {
  final state = db
      .select('SELECT * FROM playback_cursor WHERE singleton=1')
      .singleOrNull;
  if (state == null) return null;
  final activeId = state['active_id'] as int?;
  final next = state['next_slot'] as int;
  final entries = <QueueEntry>[];
  final ranks = <int, int>{};
  QueueEntry? active;
  var detachedNext = 0;
  final rows = db.prepare('''
    SELECT q.slot,q.entry_id,q.base_slot,t.id,t.path,t.title,t.artist,t.album,t.artwork,
           t.track_number,t.disc_number,
           t.duration_ms,t.duration_measured,t.file_key,i.token,i.legacy_key,
           (t.missing=1 OR t.detached_unplayable=1 OR s.state='unavailable' OR EXISTS(
             SELECT 1 FROM issues WHERE source_id=t.source_id
               AND path_key=t.path_key AND code='unplayable'
           )) AS unavailable
      FROM playback_entries q
      JOIN song_identity i ON i.token=q.song_token
      JOIN tracks t ON t.id=i.track_id
      LEFT JOIN sources s ON s.id=t.source_id
      ORDER BY q.slot LIMIT ?
  ''');
  try {
    final cursor = rows.selectCursor([QueueSnapshot.maxEntries + 2]);
    while (cursor.moveNext()) {
      final row = cursor.current;
      final id = row['entry_id'] as int;
      final slot = row['slot'] as int;
      if (slot < 0 && id != activeId) continue;
      final duration = row['duration_ms'] as int?;
      final entry = QueueEntry(
        id: id,
        track: PlaybackTrack(
          id: row['id'] as int,
          identity: SongIdentity(
            row['token'] as String,
            legacyKey: row['legacy_key'] as String?,
            fileKey: row['file_key'] as String?,
          ),
          path: row['path'] as String,
          title: row['title'] as String,
          artist: row['artist'] as String?,
          album: row['album'] as String?,
          trackNumber: row['track_number'] as int?,
          discNumber: row['disc_number'] as int?,
          artworkPath: row['artwork'] as String?,
          unavailable: row['unavailable'] == 1,
          measuredDuration: row['duration_measured'] == 1 && duration != null
              ? Duration(milliseconds: duration)
              : null,
        ),
      );
      if (id == activeId) active = entry;
      if (slot < 0) continue;
      if (entries.length == QueueSnapshot.maxEntries) throw QueueFailure.limit;
      if (slot < next) detachedNext++;
      entries.add(entry);
      ranks[id] = row['base_slot'] as int;
    }
  } finally {
    rows.close();
  }

  final baseOrder = ranks.keys.toList()
    ..sort((a, b) => ranks[a]!.compareTo(ranks[b]!));
  List<int> retained(String column, int limit) {
    final ids = jsonDecode(state[column] as String) as List;
    if (ids.length > limit) {
      throw const FormatException('Invalid playback cursor');
    }
    return ids.whereType<int>().where(ranks.containsKey).toList();
  }

  final last = state['last_visited'] as int?;
  final keepTime = active != null && !_replaced(active.track, state);
  final duration = Duration(microseconds: state['duration_us'] as int);
  final position = Duration(microseconds: state['elapsed_us'] as int);
  if (duration.isNegative || position.isNegative) {
    throw const FormatException('Invalid playback time');
  }
  return (
    order: PlaybackOrder(
      List.unmodifiable(entries),
      List.unmodifiable(baseOrder),
    ),
    cursor: PlaybackCursor(
      active: active,
      listening: keepTime ? _readListening(db) : null,
      origin: state['origin'] as String?,
      source: switch (state['source_key']) {
        final String key => QueueSource(key),
        _ => null,
      },
      position: keepTime ? position : Duration.zero,
      duration: keepTime ? duration : Duration.zero,
      detachedNext: detachedNext,
      shuffle: state['shuffled'] == 1,
      repeat: PlaybackRepeatMode.values.byName(state['repeat_mode'] as String),
      history: retained('history', PlaybackCursor.historyLimit),
      lastVisited: ranks.containsKey(last) ? last : null,
      priority: retained('priority', QueueSnapshot.maxEntries),
    ),
  );
}

ListeningProgress? _readListening(Database db) {
  final row = db.select('SELECT * FROM listening_cursor').singleOrNull;
  if (row == null) return null;
  return ListeningProgress(
    pass: row['pass'] as int,
    elapsed: Duration(microseconds: row['listened_us'] as int),
    recent: row['recent'] == 1,
    counted: row['counted'] == 1,
    skipped: row['skipped'] == 1,
  );
}

bool updateListening(Database db, ListeningEvent event) {
  // Explorer can supply a path before the catalog has finished loading.
  // A catalog selection always uses its durable identity, never a reused path.
  final match = event.token != null
      ? '''SELECT track_id FROM song_identity WHERE token=?1
            OR track_id=(SELECT track_id FROM playback_aliases WHERE previous=?1)'''
      : 'SELECT id AS track_id FROM tracks WHERE path_key=?';
  final track = db.select(match, [
    event.token ?? SongIdentity.pathKey(event.path),
  ]).firstOrNull;
  if (track == null) return false;
  db.execute(
    '''
    INSERT INTO listening_stats(track_id,last_played,plays,counted_pass)
    VALUES(?,?,?,?)
    ON CONFLICT(track_id) DO UPDATE SET
      last_played=coalesce(excluded.last_played,listening_stats.last_played),
      plays=listening_stats.plays + CASE WHEN excluded.counted_pass IS NOT NULL
        AND excluded.counted_pass IS NOT listening_stats.counted_pass THEN 1 ELSE 0 END,
      counted_pass=coalesce(excluded.counted_pass,listening_stats.counted_pass)
    ''',
    [
      track['track_id'],
      event.recentAt,
      event.increment ? 1 : 0,
      event.increment ? event.pass : null,
    ],
  );
  return true;
}

bool _replaced(PlaybackTrack track, Row saved) {
  final key = saved['active_file_key'] as String?;
  if (key == null || saved['active_path'] != track.path) return false;
  // The first synchronization may not yet have seen an overnight replacement.
  // Probe only the current local file, never the whole queue or an offline root.
  final current = track.unavailable || track.path.startsWith(r'\\')
      ? null
      : localFileKey(track.path);
  final known = current ?? track.identity?.fileKey;
  return known != null && key != known;
}
