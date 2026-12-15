import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../../audio/inspected_audio.dart';
import '../../../audio/local_file_access.dart';
import '../../../audio/local_file_key.dart';
import '../application/library_gateway.dart';
import '../domain/personal_library.dart';
import 'catalog_job.dart';
import 'library_schema.dart';
import 'local_playlist.dart';
import 'personal_catalog.dart';

extension PlaylistImportJob on CatalogJob {
  Future<PlaylistImport> importPlaylist(String file) async {
    final db = catalog.db;
    try {
      final input = readPlaylist(file);
      var skipped = input.skipped, missing = 0, duplicates = input.duplicates;
      final files = <String>{};
      final tracks = <int>[];
      final moves = <int, ({Row song, String path})>{};
      for (final (index, path) in input.paths.indexed) {
        if (index % 32 == 0) await Future<void>.delayed(Duration.zero);
        if (stopped()) throw LibraryFailure.stopped;
        final row = await _resolve(path, moves);
        if (row == null) {
          skipped++;
          continue;
        }
        final key = row['file_key'] as String?;
        if (key != null && !files.add(key)) {
          duplicates++;
          continue;
        }
        tracks.add(row['id'] as int);
        if (row['absent'] == 1) missing++;
      }
      if (stopped()) throw LibraryFailure.stopped;
      if (tracks.isEmpty && skipped > 0) throw LibraryFailure.inspection;
      final name = p.basenameWithoutExtension(file).trim();
      final sources = moves.isEmpty
          ? const <Row>[]
          : db.select('SELECT id,path FROM sources');
      final owners = <String, int?>{};
      for (final (i, move) in moves.values.indexed) {
        if (i % 32 == 0) await Future<void>.delayed(Duration.zero);
        if (stopped()) throw LibraryFailure.stopped;
        owners.putIfAbsent(
          p.windows.dirname(move.path),
          () =>
              sources
                      .where(
                        (row) => p.windows.isWithin(
                          row['path'] as String,
                          move.path,
                        ),
                      )
                      .firstOrNull?['id']
                  as int?,
        );
        if (!isLocalPathAbsent(move.song['path'] as String) ||
            !isLocalReadablePath(move.path) ||
            localFileKey(move.path) != move.song['file_key']) {
          throw LibraryFailure.changed;
        }
      }
      late final int playlist;
      catalogTransaction(db, () {
        for (final move in moves.values) {
          catalog.adoptMove(
            owners[p.windows.dirname(move.path)],
            move.path,
            move.song,
          );
        }
        playlist = PersonalCatalog(db).insertPlaylist(
          name.isEmpty ? p.basename(file) : name,
          '',
          null,
          tracks,
        );
      });
      publish(tracksChanged: true);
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

  // Files retained only by personal collections have no directory watcher.
  // Revisit a bounded page without registering or enumerating their parents.
  Future<int> checkDetached(int cursor) async {
    final db = catalog.db;
    final rows = db.select(
      '''
      SELECT id,path,missing,modified,size FROM tracks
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
          if (isLocalReadablePath(path)) {
            final file = await File(path).stat();
            if (file.type == FileSystemEntityType.file) {
              if (row['missing'] == 0 &&
                  row['size'] == file.size &&
                  row['modified'] == file.modified.millisecondsSinceEpoch) {
                continue;
              }
              final commit = await inspector.prepare(null, path, force: true);
              if (stopped()) return cursor;
              if (commit != null) {
                catalogTransaction(db, commit);
                changed = true;
              }
              continue;
            }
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

  Future<Row?> _resolve(
    String path,
    Map<int, ({Row song, String path})> moves,
  ) async {
    final db = catalog.db;
    final key = catalog.key(path);
    Row? lookup() => db
        .select(
          """
      SELECT id,file_key,(missing OR detached_unplayable OR source_id IN
        (SELECT id FROM sources WHERE state='unavailable') OR EXISTS(
          SELECT 1 FROM issues WHERE source_id=tracks.source_id AND path_key=tracks.path_key AND code='unplayable'
        )) AS absent
      FROM tracks WHERE path_key=?""",
          [key],
        )
        .firstOrNull;
    final existing = lookup();
    if (existing != null) return existing;
    try {
      if (isLocalReadablePath(path) && await File(path).exists()) {
        // A playlist can beat the folder watcher to a renamed file. Keep
        // the original token and defer rebinding until membership commits.
        final old = catalog.movedSong(localFileKey(path));
        if (old != null) {
          moves.putIfAbsent(old['id'] as int, () => (song: old, path: path));
          return old;
        }
        final commit = await inspector.prepare(null, path, force: true);
        if (stopped()) throw LibraryFailure.stopped;
        if (commit != null) catalogTransaction(db, commit);
        return lookup();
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
      [path, key, p.basename(path)],
    );
    return lookup();
  }
}
