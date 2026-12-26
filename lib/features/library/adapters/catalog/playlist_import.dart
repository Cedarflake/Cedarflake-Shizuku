import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../../../audio/inspected_audio.dart';
import '../../../../audio/local_file_access.dart';
import '../../../../audio/local_file_key.dart';
import '../../application/library_failure.dart';
import '../../domain/personal_library.dart';
import 'catalog_file.dart';
import 'catalog_job.dart';
import 'library_schema.dart';
import '../files/local_playlist.dart';
import 'personal_catalog.dart';
import 'source_catalog.dart';

class _Moves {
  final verified = <int, ({Row song, String path})>{};
  final reused = <int, ({Row song, String path, CatalogFile file})>{};

  // A playlist can arrive before a watcher. Keep file associations provisional
  // until the membership commits, and never retire a key for a skipped file.
  void record(String path, CatalogFile file, FileMatch match) {
    if (match.moved case final song?) {
      verified.putIfAbsent(song['id'] as int, () => (song: song, path: path));
    } else if (match.reused case final song?) {
      reused[song['id'] as int] = (song: song, path: path, file: file);
    }
  }
}

String? playlistFileKey(String path) {
  final local = localAudioEntry(path);
  if (local == null) return null;
  try {
    return isLocalReadablePath(local) ? localFileKey(local) : null;
  } on FileSystemException {
    return null;
  }
}

extension PlaylistImportJob on CatalogJob {
  Future<int> favoriteFile(FavoriteFile file) async {
    final path = localAudioEntry(file.path);
    if (path == null) throw LibraryFailure.selection;
    try {
      if (!isLocalReadablePath(path)) throw LibraryFailure.unavailable;
      final moves = _Moves();
      final snapshot = CatalogFile.read(path);
      if (_lookup(path) == null) {
        moves.record(path, snapshot, catalog.matchFile(snapshot));
      }
      // Unlike a playlist slot, a new like must have a readable, playable file.
      final commit = await inspector.prepare(
        null,
        path,
        force: true,
        requirePlayable: true,
        snapshot: snapshot,
      );
      if (stopped() || commit == null) throw LibraryFailure.stopped;
      return await _commit(moves, (personal) {
        commit();
        final row = _lookup(path);
        if (row == null ||
            row['absent'] == 1 ||
            (file.expectedFileKey != null &&
                file.expectedFileKey != row['file_key'])) {
          throw LibraryFailure.changed;
        }
        return personal.setFavorites(
          SetFavorites([row['id'] as int], save: true),
        );
      });
    } on AudioInspectionException {
      throw LibraryFailure.inspection;
    } on FileSystemException {
      throw LibraryFailure.unavailable;
    }
  }

  Future<int> saveQueueToPlaylist(SaveQueueToPlaylist change) async {
    if (change.songs.isEmpty) throw LibraryFailure.selection;
    final draft = change.draft;
    final cover = draft == null
        ? null
        : PersonalCatalog.preparePlaylistCover(draft);
    final db = catalog.db;
    final lookup = db.prepare('SELECT id,file_key FROM tracks WHERE id=?');
    final moves = _Moves();
    final staged = <String, CatalogFile>{};
    final tracks = <int>[];
    try {
      for (final (index, song) in change.songs.indexed) {
        if (index % 32 == 0) await Future<void>.delayed(Duration.zero);
        if (stopped()) throw LibraryFailure.stopped;
        // Catalog IDs survive relocation. An offline song keeps its playlist slot.
        final expected = song.expectedFileKey;
        Row? row = song.id == null
            ? null
            : lookup.select([song.id]).firstOrNull;
        if (row == null) {
          // A retired ID alone cannot prove that the file at its old path is unchanged.
          if (song.id != null && expected == null) throw LibraryFailure.changed;
          final path = localAudioEntry(song.path);
          if (path == null) throw LibraryFailure.selection;
          row = _lookup(path);
          if (row == null) {
            if (!isLocalReadablePath(path)) throw LibraryFailure.unavailable;
            final snapshot = CatalogFile.read(path);
            final key = snapshot.key;
            if (expected != null && key != expected) {
              throw LibraryFailure.changed;
            }
            staged[path] = snapshot;
            row = await _stage(path, snapshot, moves, requirePlayable: true);
            if (row == null || row['file_key'] != key) {
              throw LibraryFailure.changed;
            }
          }
        }
        if (expected != null && expected != row['file_key']) {
          throw LibraryFailure.changed;
        }
        tracks.add(row['id'] as int);
      }

      // Another file may have replaced an early import while later files decoded.
      for (final (i, file) in staged.entries.indexed) {
        if (i % 32 == 0) await Future<void>.delayed(Duration.zero);
        if (stopped()) throw LibraryFailure.stopped;
        if (!isLocalReadablePath(file.key) ||
            !file.value.unchangedAt(file.key)) {
          throw LibraryFailure.changed;
        }
      }
      if (stopped()) throw LibraryFailure.stopped;
      final saved = await _commit(moves, (personal) {
        final result = draft == null
            ? personal.appendToPlaylist(change.playlistId!, tracks)
            : personal.insertPlaylist(
                draft.name.trim(),
                draft.description.trim(),
                cover,
                tracks,
              );
        // A duplicate hard link may have been staged but gained no membership.
        if (staged.isNotEmpty) pruneUnreferenced(db);
        return result;
      });
      staged.clear();
      return saved;
    } on AudioInspectionException {
      throw LibraryFailure.inspection;
    } on FileSystemException {
      throw LibraryFailure.unavailable;
    } finally {
      lookup.close();
      if (staged.isNotEmpty) pruneUnreferenced(db);
    }
  }

  Future<PlaylistImport> importPlaylist(String file) async {
    final db = catalog.db;
    try {
      final input = readPlaylist(file);
      var skipped = input.skipped, missing = 0, duplicates = input.duplicates;
      final selected = <({int id, String? key, bool absent})>[];
      final moves = _Moves();
      for (final (index, path) in input.paths.indexed) {
        if (index % 32 == 0) await Future<void>.delayed(Duration.zero);
        if (stopped()) throw LibraryFailure.stopped;
        final row = await _resolve(path, moves);
        if (row == null) {
          skipped++;
          continue;
        }
        selected.add((
          id: row['id'] as int,
          key: row['file_key'] as String?,
          absent: row['absent'] == 1,
        ));
      }
      // A later path may reveal that an earlier, missing song's inode has
      // been reused. Apply that evidence before deciding which entries repeat.
      final members = PlaylistMembership();
      final tracks = <int>[];
      for (final song in selected) {
        final retired = moves.reused.containsKey(song.id);
        if (!members.add(song.id, retired ? null : song.key)) {
          duplicates++;
          continue;
        }
        tracks.add(song.id);
        if (song.absent || retired) missing++;
      }
      if (stopped()) throw LibraryFailure.stopped;
      if (tracks.isEmpty && skipped > 0) throw LibraryFailure.inspection;
      final name = p.basenameWithoutExtension(file).trim();
      final playlist = await _commit(
        moves,
        (personal) => personal.insertPlaylist(
          name.isEmpty ? p.basename(file) : name,
          '',
          null,
          tracks,
        ),
      );
      return (
        playlistId: playlist,
        added: tracks.length,
        duplicates: duplicates,
        skipped: skipped,
        unavailable: missing,
      );
    } on FormatException {
      throw LibraryFailure.inspection;
    } on FileSystemException {
      throw LibraryFailure.unavailable;
    } finally {
      // Until membership commits, new rows are hidden from catalog reads.
      // Startup also prunes staging rows left by an unexpected exit.
      pruneUnreferenced(db);
    }
  }

  Future<int> _commit(_Moves moves, int Function(PersonalCatalog) save) async {
    final db = catalog.db;
    final sources = moves.verified.isEmpty
        ? const <Row>[]
        : db.select('SELECT id,path FROM sources');
    final owners = <String, int?>{};
    for (final (i, move) in moves.verified.values.indexed) {
      if (i % 32 == 0) await Future<void>.delayed(Duration.zero);
      if (stopped()) throw LibraryFailure.stopped;
      owners.putIfAbsent(
        p.dirname(move.path),
        () =>
            sources
                    .where(
                      (row) => p.isWithin(row['path'] as String, move.path),
                    )
                    .firstOrNull?['id']
                as int?,
      );
      if (!confirmedAbsent(move.song['path'] as String) ||
          !isLocalReadablePath(move.path) ||
          !CatalogFile.read(move.path).confirmsMove(move.song)) {
        throw LibraryFailure.changed;
      }
    }
    for (final (i, replacement) in moves.reused.values.indexed) {
      if (i % 32 == 0) await Future<void>.delayed(Duration.zero);
      if (stopped()) throw LibraryFailure.stopped;
      if (!confirmedAbsent(replacement.song['path'] as String) ||
          !isLocalReadablePath(replacement.path) ||
          !replacement.file.unchangedAt(replacement.path)) {
        throw LibraryFailure.changed;
      }
    }
    late final int result;
    catalogTransaction(db, () {
      for (final replacement in moves.reused.values) {
        catalog.retireFileKey(replacement.song);
      }
      for (final move in moves.verified.values) {
        catalog.adoptMove(owners[p.dirname(move.path)], move.path, move.song);
      }
      result = save(PersonalCatalog(db));
    });
    publish(tracksChanged: true);
    return result;
  }

  // Files retained only by personal collections have no directory watcher.
  // Revisit a bounded page without registering or enumerating their parents.
  Future<int> checkDetached(int cursor) async {
    final db = catalog.db;
    final rows = db.select(
      '''
      SELECT id,path,missing,modified,size,file_key,birth_ns,modified_ns FROM tracks
      WHERE source_id IS NULL AND id>? ORDER BY id LIMIT 128
    ''',
      [cursor],
    );
    var changed = false;
    try {
      for (final row in rows) {
        await Future<void>.delayed(Duration.zero);
        if (stopped()) return cursor;
        final path = row['path'] as String;
        cursor = row['id'] as int;
        try {
          if (isLocalReadablePath(path) && await File(path).exists()) {
            final file = CatalogFile.read(path);
            if (row['missing'] == 0 && file.matches(row)) {
              continue;
            }
            final commit = await inspector.prepare(
              null,
              path,
              force: true,
              snapshot: file,
            );
            if (stopped()) return cursor;
            if (commit != null) {
              catalogTransaction(db, commit);
              changed = true;
            }
            continue;
          }
        } on FileSystemException {
          // Offline media keeps its identity and membership.
        } on AudioInspectionException {
          continue;
        } on LibraryFailure {
          continue;
        }
        if (row['missing'] != 1) {
          db.execute(
            'UPDATE tracks SET missing=1 WHERE id=? AND source_id IS NULL',
            [cursor],
          );
          changed = true;
        }
      }
      return rows.length < 128 ? 0 : cursor;
    } finally {
      if (changed) publish(tracksChanged: true);
    }
  }

  Row? _lookup(String path) => catalog.db
      .select(
        """
      SELECT id,file_key,(missing OR detached_unplayable OR source_id IN
        (SELECT id FROM sources WHERE state='unavailable') OR EXISTS(
          SELECT 1 FROM issues WHERE source_id=tracks.source_id AND path_key=tracks.path_key AND code='unplayable'
        )) AS absent
      FROM tracks WHERE path_key=?""",
        [catalog.key(path)],
      )
      .firstOrNull;

  Future<Row?> _stage(
    String path,
    CatalogFile snapshot,
    _Moves moves, {
    bool requirePlayable = false,
  }) async {
    final match = catalog.matchFile(snapshot);
    if (match.moved case final old?) {
      if (requirePlayable && old['absent'] == 1) {
        throw LibraryFailure.inspection;
      }
      moves.record(path, snapshot, match);
      return old;
    }
    final commit = await inspector.prepare(
      null,
      path,
      force: true,
      requirePlayable: requirePlayable,
      snapshot: snapshot,
    );
    if (stopped()) throw LibraryFailure.stopped;
    if (commit != null) catalogTransaction(catalog.db, commit);
    final row = _lookup(path);
    if (row != null) moves.record(path, snapshot, match);
    return row;
  }

  Future<Row?> _resolve(String path, _Moves moves) async {
    final db = catalog.db;
    final existing = _lookup(path);
    if (existing != null) return existing;
    try {
      if (isLocalReadablePath(path) && await File(path).exists()) {
        return await _stage(path, CatalogFile.read(path), moves);
      }
    } on FileSystemException {
      // Keep the playlist slot so a detached drive can be reconnected.
    } on AudioInspectionException {
      return null;
    } on LibraryFailure catch (error) {
      if (error == LibraryFailure.stopped) rethrow;
      return null;
    }
    db.execute(
      '''
      INSERT INTO tracks(path,path_key,title,size,modified,missing) VALUES(?,?,?,0,0,1)
    ''',
      [path, catalog.key(path), p.basename(path)],
    );
    return _lookup(path);
  }
}
