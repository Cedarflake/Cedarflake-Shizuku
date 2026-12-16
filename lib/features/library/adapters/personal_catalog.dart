import 'dart:typed_data';

import 'package:sqlite3/sqlite3.dart';

import '../application/library_gateway.dart';
import '../domain/library_browse.dart';
import '../domain/personal_library.dart';
import 'library_artwork_preview.dart';
import 'library_schema.dart';

class PersonalCatalog {
  const PersonalCatalog(this.db);
  final Database db;

  PersonalLibrary read() {
    final liked = <int>{};
    final albums = <int>{};
    for (final row in db.select(
      'SELECT track_id,album FROM favorites ORDER BY id DESC',
    )) {
      (row['album'] == 1 ? albums : liked).add(row['track_id'] as int);
    }
    final songs = <int, List<int>>{};
    final query = db.prepare(
      'SELECT playlist_id,track_id FROM playlist_songs ORDER BY playlist_id,ordinal',
    );
    try {
      final rows = query.selectCursor();
      while (rows.moveNext()) {
        final row = rows.current;
        (songs[row['playlist_id'] as int] ??= []).add(row['track_id'] as int);
      }
    } finally {
      query.close();
    }
    final lists = db.select(
      'SELECT id,name,description,revision,cover IS NOT NULL AS custom FROM playlists ORDER BY id DESC',
    );
    return PersonalLibrary(
      liked: Set.unmodifiable(liked),
      savedAlbumTracks: Set.unmodifiable(albums),
      playlists: List.unmodifiable([
        for (final row in lists)
          Playlist(
            id: row['id'] as int,
            name: row['name'] as String,
            description: row['description'] as String,
            revision: row['revision'] as int,
            customCover: row['custom'] == 1,
            trackIds: List.unmodifiable(songs[row['id']] ?? const <int>[]),
          ),
      ]),
    );
  }

  Uint8List? cover(int id, int revision) =>
      db.select('SELECT cover FROM playlists WHERE id=? AND revision=?', [
            id,
            revision,
          ]).firstOrNull?['cover']
          as Uint8List?;

  /// Track anchors follow moves. Songs subsequently added to a saved album
  /// join that album without acquiring individual likes.
  void extendSavedAlbums() {
    final anchors = db.select('''
      SELECT id,path,album FROM tracks WHERE id IN (SELECT track_id FROM favorites WHERE album=1)
    ''');
    if (anchors.isEmpty) return;
    CollectionKey key(Row row) =>
        albumKey(row['album'] as String?, row['path'] as String);
    final albums = anchors.map(key).toSet();
    final additions = <int>[];
    final query = db.prepare('''
      SELECT id,path,album FROM tracks WHERE id NOT IN (SELECT track_id FROM favorites WHERE album=1)
    ''');
    try {
      final rows = query.selectCursor();
      while (rows.moveNext()) {
        if (albums.contains(key(rows.current))) {
          additions.add(rows.current['id'] as int);
        }
      }
    } finally {
      query.close();
    }
    if (additions.isNotEmpty) {
      catalogTransaction(
        db,
        () => setFavorites(SetFavorites(additions, save: true, album: true)),
      );
    }
  }

  // Decode and bound custom artwork before acquiring the database lock.
  static Uint8List? preparePlaylistCover(PlaylistDraft draft) {
    if (draft.name.trim().isEmpty) throw LibraryFailure.operation;
    final bytes = draft.cover;
    if (bytes == null) return null;
    final cover = createLibraryArtworkPreview(
      bytes,
      bytes.firstOrNull == 0x89 ? 'image/png' : 'image/jpeg',
    );
    if (cover == null) throw LibraryFailure.inspection;
    return cover;
  }

  ({int result, bool removed}) apply(CatalogChange change) {
    final cover = change is SavePlaylist
        ? preparePlaylistCover(change.draft)
        : null;
    var result = 0;
    var removed = false;
    catalogTransaction(db, () {
      switch (change) {
        case SetFavorites():
          result = setFavorites(change);
        case SavePlaylist(:final draft, :final original, :final initial):
          if (original == null) {
            result = insertPlaylist(
              draft.name.trim(),
              draft.description.trim(),
              cover,
              initial,
            );
          } else {
            db.execute(
              '''
              UPDATE playlists SET name=?,description=?,revision=revision+1,
                cover=CASE WHEN ? THEN ? ELSE cover END WHERE id=? AND revision=?
            ''',
              [
                draft.name.trim(),
                draft.description.trim(),
                draft.resetCover || cover != null ? 1 : 0,
                cover,
                original.id,
                original.revision,
              ],
            );
            _checkRevision();
            result = original.id;
          }
        case DeletePlaylist(:final playlist):
          db.execute('DELETE FROM playlists WHERE id=? AND revision=?', [
            playlist.id,
            playlist.revision,
          ]);
          _checkRevision();
        case AddToPlaylist(:final playlistId, :final tracks):
          result = appendToPlaylist(playlistId, tracks);
        case ArrangePlaylist(:final playlist, :final tracks):
          db.execute(
            'UPDATE playlists SET revision=revision+1 WHERE id=? AND revision=?',
            [playlist.id, playlist.revision],
          );
          _checkRevision();
          final previous = _ids(playlist.id).toSet();
          if (tracks.toSet().length != tracks.length ||
              !previous.containsAll(tracks)) {
            throw LibraryFailure.changed;
          }
          db.execute('DELETE FROM playlist_songs WHERE playlist_id=?', [
            playlist.id,
          ]);
          _insert(playlist.id, tracks, 0);
      }
      removed = pruneUnreferenced(db);
    });
    return (result: result, removed: removed);
  }

  void _checkRevision() {
    if (db.updatedRows != 1) throw LibraryFailure.changed;
  }

  int setFavorites(SetFavorites change) {
    final query = db.prepare(
      change.save
          ? 'INSERT OR IGNORE INTO favorites(track_id,album) VALUES(?,?)'
          : 'DELETE FROM favorites WHERE track_id=? AND album=?',
    );
    try {
      var changed = 0;
      for (final id in change.tracks) {
        query.execute([id, change.album ? 1 : 0]);
        changed += db.updatedRows;
      }
      return changed;
    } finally {
      query.close();
    }
  }

  int insertPlaylist(
    String name,
    String description,
    Uint8List? cover,
    List<int> initial,
  ) {
    db.execute('INSERT INTO playlists(name,description,cover) VALUES(?,?,?)', [
      name,
      description,
      cover,
    ]);
    final id = db.lastInsertRowId;
    if (initial.isNotEmpty) _append(id, initial);
    return id;
  }

  List<int> _ids(int list) => [
    for (final row in db.select(
      'SELECT track_id FROM playlist_songs WHERE playlist_id=? ORDER BY ordinal',
      [list],
    ))
      row['track_id'] as int,
  ];

  int appendToPlaylist(int playlistId, List<int> tracks) {
    final result = _append(playlistId, tracks);
    if (result > 0) {
      db.execute('UPDATE playlists SET revision=revision+1 WHERE id=?', [
        playlistId,
      ]);
    }
    return result;
  }

  int _append(int list, List<int> tracks) {
    if (db.select('SELECT 1 FROM playlists WHERE id=?', [list]).isEmpty) {
      throw LibraryFailure.changed;
    }
    final existing = _ids(list);
    final seen = existing.toSet();
    final files = <String>{};
    final lookup = db.prepare('SELECT file_key FROM tracks WHERE id=?');
    final added = <int>[];
    try {
      String? fileKey(int id) {
        final row = lookup.select([id]).firstOrNull;
        if (row == null) throw LibraryFailure.changed;
        return row['file_key'] as String?;
      }

      for (final id in existing) {
        if (fileKey(id) case final key?) files.add(key);
      }
      for (final id in tracks) {
        if (!seen.add(id)) continue;
        final key = fileKey(id);
        if (key == null || files.add(key)) added.add(id);
      }
    } finally {
      lookup.close();
    }
    _insert(list, added, existing.length);
    return added.length;
  }

  void _insert(int list, List<int> ids, int start) {
    final insert = db.prepare(
      'INSERT INTO playlist_songs(playlist_id,track_id,ordinal) VALUES(?,?,?)',
    );
    try {
      for (final id in ids) {
        insert.execute([list, id, start++]);
      }
    } finally {
      insert.close();
    }
  }
}
