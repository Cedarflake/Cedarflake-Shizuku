import 'dart:io';

import 'package:cedarflake_shizuku/audio/song_identity.dart';
import 'package:cedarflake_shizuku/features/library/adapters/catalog/catalog_file.dart';
import 'package:cedarflake_shizuku/features/library/adapters/catalog/library_schema.dart';
import 'package:cedarflake_shizuku/features/library/adapters/catalog/sqlite_library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/application/library_failure.dart';
import 'package:cedarflake_shizuku/features/library/domain/personal_library.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_checkpoint.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_queue.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../../support/silent_wav.dart';
import '../support/catalog_fixture.dart';

void main() {
  late CatalogFixture files;
  late SqliteLibraryGateway library;
  setUp(() async {
    files = await CatalogFixture.create();
    library = await files.open();
  });

  Future<void> reconnect(PlaybackRebindings links) async {
    await library.close();
    library = await SqliteLibraryGateway.open(files.catalog, rebindings: links);
    addTearDown(library.close);
  }

  test('a v5 folder can be removed and reattached without losing personal membership', () async {
    final path = p.join(files.music.path, 'a.wav');
    await File(path).writeAsBytes(silentWav());
    await library.close();
    await File(files.database).delete();
    final legacy = sqlite3.open(files.database);
    try {
      legacy.execute(librarySchema);
      ensureSongIdentities(legacy);
      legacy.execute('INSERT INTO sources(id,path,path_key) VALUES(1,?,?)', [
        files.music.path,
        SongIdentity.pathKey(files.music.path),
      ]);
      legacy.execute(
        'INSERT INTO tracks(id,source_id,path,path_key,title,size,modified) VALUES(41,1,?,?,?,0,0)',
        [path, SongIdentity.pathKey(path), 'a'],
      );
      legacy.execute(
        "UPDATE song_identity SET token='original' WHERE track_id=41",
      );
    } finally {
      legacy.close();
    }
    library = await files.open();
    expect((await library.snapshot()).tracks.single.identity!.key, 'original');
    await library.changeCollection(const SetFavorites([41], save: true));
    final id = await library.changeCollection(
      const SavePlaylist(PlaylistDraft(name: 'Mix'), initial: [41]),
    );
    await library.removeSource(1);
    final retained = await library.snapshot();
    expect(retained.sources, isEmpty);
    expect(retained.tracks.single.sourceId, isNull);
    expect(retained.personal.playlist(id)!.trackIds, [41]);
    final adopted = await files.scan(library);
    expect(adopted.tracks.single.sourceId, adopted.sources.single.id);
    expect(adopted.tracks.single.identity!.key, 'original');
    await library.removeSource(adopted.sources.single.id);
    await library.changeCollection(
      DeletePlaylist(adopted.personal.playlist(id)!),
    );
    expect((await library.snapshot()).personal.liked, {41});
    await library.changeCollection(const SetFavorites([41], save: false));
    expect((await library.snapshot()).tracks, isEmpty);
    expect(await File(path).readAsBytes(), silentWav());
  });

  test('a v6 catalog keeps favorites and tokens while learning file evidence on rescan', () async {
    final song = await File(p.join(files.music.path, 'old.wav'))
        .writeAsBytes(shortWav());
    final first = (await files.scan(library)).tracks.single;
    await library.changeCollection(SetFavorites([first.id], save: true));
    await library.close();
    final old = sqlite3.open(files.database);
    try {
      old.execute('''
        ALTER TABLE tracks DROP COLUMN birth_ns;
        ALTER TABLE tracks DROP COLUMN modified_ns;
        ALTER TABLE issues DROP COLUMN birth_ns;
        ALTER TABLE issues DROP COLUMN modified_ns;
        ALTER TABLE issues DROP COLUMN file_key;
      ''');
    } finally {
      old.close();
    }
    library = await files.open();
    final restored = await files.scan(library);
    expect(restored.personal.liked, {first.id});
    expect(restored.tracks.single.identity!.key, first.identity!.key);
    final db = sqlite3.open(files.database);
    try {
      expect(db.userVersion, 6);
      expect(db.select('PRAGMA foreign_key_check'), isEmpty);
      expect(
        CatalogFile.read(song.path)
            .matches(db.select('SELECT * FROM tracks').single),
        isTrue,
      );
    } finally {
      db.close();
    }
  });

  for (final viaPlaylist in [false, true]) {
    test(
      'a recycled file key keeps old likes separate during ${viaPlaylist ? 'playlist import' : 'folder scan'}',
      () async {
        final old = await File(p.join(files.music.path, 'first.wav'))
            .writeAsBytes(silentWav(seconds: 1, sampleRate: 16000));
        final first = (await files.scan(library)).tracks.single;
        await library.changeCollection(SetFavorites([first.id], save: true));
        final next = await File(p.join(files.music.path, 'later.wav'))
            .writeAsBytes(silentWav(seconds: 2, sampleRate: 8000));
        await old.delete();
        final current = CatalogFile.read(next.path);
        expect(current.key, isNotNull);
        final db = sqlite3.open(files.database);
        try {
          // Force the collision independently of the host's inode allocator.
          db.execute(
            'UPDATE tracks SET file_key=?,modified=?,modified_ns=?,birth_ns=? WHERE id=?',
            [
              current.key,
              current.modified,
              current.modifiedNs,
              (current.birthNs ?? 0) + 1,
              first.id,
            ],
          );
        } finally {
          db.close();
        }
        int? list;
        if (viaPlaylist) {
          final playlist = await File(p.join(files.scratch.path, 'both.m3u8'))
              .writeAsString('${old.path}\n${next.path}\n');
          final imported = await library.importPlaylist(playlist.path);
          expect(imported.duplicates, 0);
          expect(imported.added, 2);
          expect(imported.unavailable, 1);
          list = imported.playlistId;
        }
        final scan = await files.scan(library);
        expect(scan.tracks, hasLength(2));
        final missing = scan.tracks.singleWhere((t) => t.id == first.id);
        final added = scan.tracks.singleWhere((t) => t.playable);
        expect(missing.missing, isTrue);
        expect(missing.identity!.key, first.identity!.key);
        expect(missing.identity!.fileKey, isNull);
        expect(scan.personal.liked, {first.id});
        expect(added.identity!.key, isNot(first.identity!.key));
        expect(added.durationMs, 2000);
        list ??= await library.changeCollection(
          SavePlaylist(
            const PlaylistDraft(name: 'Both'),
            initial: [first.id, added.id],
          ),
        );
        expect((await library.snapshot()).personal.playlist(list)!.trackIds, [
          first.id,
          added.id,
        ]);
      },
    );
  }

  test('an existing song can be replaced with a recycled key without merging playlist slots', () async {
    final a = await File(p.join(files.music.path, 'a.wav'))
        .writeAsBytes(silentWav(seconds: 1));
    final b = await File(p.join(files.music.path, 'b.wav'))
        .writeAsBytes(silentWav(seconds: 2));
    final initial = await files.scan(library);
    final first = initial.tracks.singleWhere((item) => item.path == a.path);
    final second = initial.tracks.singleWhere((item) => item.path == b.path);
    await library.changeCollection(SetFavorites([first.id], save: true));
    await a.delete();
    await File(p.join(files.scratch.path, 'replacement.wav'))
        .writeAsBytes(silentWav(seconds: 3))
        .then((file) => file.rename(b.path));
    final key = CatalogFile.read(b.path).key;
    expect(key, isNotNull);
    final db = sqlite3.open(files.database);
    try {
      db.execute('UPDATE tracks SET file_key=? WHERE id=?', [key, first.id]);
    } finally {
      db.close();
    }
    final updated = await files.scan(library);
    final offline = updated.tracks.singleWhere((item) => item.id == first.id);
    expect(offline.missing, isTrue);
    expect(offline.identity!.fileKey, isNull);
    expect(updated.personal.liked, {first.id});
    expect(
      updated.tracks.singleWhere((item) => item.id == second.id).durationMs,
      3000,
    );
    final ids = [first.id, second.id];
    final list = await library.changeCollection(
      SavePlaylist(const PlaylistDraft(name: 'Both'), initial: ids),
    );
    expect((await library.snapshot()).personal.playlist(list)!.trackIds, ids);
  });

  for (final detached in [false, true]) {
    test(
      'a restored song leaves a damaged replacement behind on ${detached ? 'playlist import' : 'rescan'}',
      () async {
        final a = await File(p.join(files.music.path, 'a.wav'))
            .writeAsBytes(silentWav(seconds: 2));
        final first = (await files.scan(library)).tracks.single;
        await library.changeCollection(SetFavorites([first.id], save: true));
        final original = await a.rename(
          p.join(files.scratch.path, 'original.wav'),
        );
        await a.writeAsBytes([1, 2, 3]);
        final damaged = await files.scan(library);
        expect(damaged.tracks.single.playable, isFalse);
        await a.delete();
        final moved = await original.rename(
          p.join(detached ? files.scratch.path : files.music.path, 'b.wav'),
        );
        if (detached) {
          final playlist = await File(
            p.join(files.scratch.path, 'restored.m3u8'),
          ).writeAsString(moved.path);
          final result = await library.importPlaylist(playlist.path);
          expect(result.unavailable, 0);
        }
        final restored = await files.scan(library);
        expect(restored.tracks.single.id, first.id);
        expect(restored.tracks.single.path, moved.path);
        expect(restored.tracks.single.playable, isTrue);
        expect(restored.personal.liked, {first.id});
        expect(restored.sources.single.unplayableCount, 0);
      },
    );
  }

  test(
    'playlist imports ahead of a watcher follow a rename and a moved root',
    () async {
      final original = await File(p.join(files.music.path, 'a.wav'))
          .writeAsBytes(silentWav());
      final first = (await files.scan(library)).tracks.single;
      await library.changeCollection(SetFavorites([first.id], save: true));
      final file = File(p.join(files.scratch.path, 'list.m3u8'));
      final renamed = await original.rename(p.join(files.music.path, 'b.wav'));
      await file.writeAsString(renamed.path);
      await library.importPlaylist(file.path);
      final inside = await files.scan(library);
      expect(inside.tracks.single.path, renamed.path);
      expect(inside.tracks.single.id, first.id);
      expect(inside.tracks.single.sourceId, first.sourceId);
      final target = await files.music.rename(
        p.join(files.scratch.path, 'moved'),
      );
      final newPath = p.join(target.path, 'b.wav');
      await file.writeAsString(newPath);
      await library.importPlaylist(file.path);
      final fromList = await library.snapshot();
      expect(fromList.tracks.single.path, newPath);
      expect(fromList.tracks.single.identity!.key, first.identity!.key);
      await library.relocateSource(first.sourceId!, target.path);
      final rebound = await waitForScan(library);
      expect(rebound.tracks.single.sourceId, first.sourceId);
      expect(rebound.tracks.single.playable, isTrue);
      expect(rebound.personal.liked.single, first.id);
      expect(rebound.personal.playlists.map((list) => list.trackIds), [
        [first.id],
        [first.id],
      ]);
    },
  );

  test(
    'dismissed files stay detached until corrected, including a targeted retry',
    () async {
      final raw = silentWav();
      final a = await File(p.join(files.music.path, 'a.wav')).writeAsBytes(raw);
      final b = await a.copy(p.join(files.music.path, 'b.wav'));
      final original = await files.scan(library);
      final ids = original.tracks.map((t) => t.id).toList();
      await library.changeCollection(SetFavorites(ids, save: true));
      await a.writeAsBytes([1, 2, 3]);
      await b.writeAsBytes([4, 5, 6]);
      final broken = await files.scan(library);
      expect(
        await library.cleanUnplayable(broken.sources.single, expectedCount: 2),
        2,
      );
      final clean = await files.scan(library);
      expect(
        clean.tracks.every((t) => t.sourceId == null && !t.playable),
        isTrue,
      );
      expect(clean.sources.single.hasIssues, isFalse);
      await b.writeAsBytes([4, 5, 6, 7]);
      final recurring = await files.scan(library);
      expect(recurring.sources.single.hasIssues, isTrue);
      await b.writeAsBytes(raw);
      await library.retryScanIssues(recurring.sources.single, path: b.path);
      await library.changeCollection(SetFavorites(ids, save: false));
      final remaining = await library.snapshot();
      expect(remaining.tracks.single.path, b.path);
      expect(remaining.tracks.single.sourceId, original.sources.single.id);
      expect(remaining.tracks.single.playable, isTrue);
      expect(remaining.sources.single.hasIssues, isFalse);
    },
  );

  test(
    'rebinding a copied folder joins a playlist imported at the destination',
    () async {
      final oldFile = await File(p.join(files.music.path, 'song.wav'))
          .writeAsBytes(silentWav());
      final old = (await files.scan(library)).tracks.single;
      await library.changeCollection(SetFavorites([old.id], save: true));
      final destination = await Directory(p.join(files.scratch.path, 'copied'))
          .create();
      final target = await oldFile.copy(p.join(destination.path, 'song.wav'));
      await target.setLastModified(await oldFile.lastModified());
      final second = await oldFile.copy(p.join(destination.path, 'second.wav'));
      final input = await File(p.join(files.scratch.path, 'mix.m3u8'))
          .writeAsString([target.path, oldFile.path, second.path].join('\n'));
      final imported = await library.importPlaylist(input.path);
      final mixed = await library.snapshot();
      final before = mixed.personal.playlist(imported.playlistId)!;
      expect(before.trackIds, hasLength(3));
      final fresh = mixed.tracks.singleWhere((s) => s.path == target.path);
      final links = PlaybackRebindings(() => [fresh.identity!.key]);
      await reconnect(links);
      final playing = PlaybackTrack(
        id: fresh.id,
        path: fresh.path,
        title: fresh.title,
        identity: fresh.identity,
      );
      final order = PlaybackOrder(
        [QueueEntry(id: 9, track: playing), QueueEntry(id: 3, track: playing)],
        [3, 9],
      );
      final cursor = PlaybackCursor(
        active: order.entries.last,
        position: const Duration(milliseconds: 41),
        duration: const Duration(seconds: 1),
        detachedNext: 2,
        shuffle: true,
        repeat: PlaybackRepeatMode.off,
        history: const [9],
        lastVisited: 3,
        priority: const [],
      );
      await library.savePlayback(cursor, order: order);
      await library.recordListening((
        token: fresh.identity!.key,
        path: fresh.path,
        pass: 1,
        recentAt: 100,
        increment: true,
      ));
      await oldFile.delete();
      await files.music.delete();
      await library.relocateSource(old.sourceId!, destination.path);
      final joined = await waitForScan(library);
      final ordered = joined.personal.playlist(before.id)!;
      expect(ordered.trackIds, [old.id, before.trackIds.last]);
      expect(joined.total, 2);
      expect(joined.history[old.id]?.plays, 1);
      expect(joined.personal.liked, {old.id});
      expect(
        joined.tracks.singleWhere((s) => s.id == old.id).path,
        target.path,
      );
      expect(ordered.revision, greaterThan(before.revision));
      // A live queue can deliver another event for the destination token.
      await library.recordListening((
        token: fresh.identity!.key,
        path: fresh.path,
        pass: 2,
        recentAt: 120,
        increment: true,
      ));
      expect((await library.snapshot()).history[old.id]?.plays, 2);
      final merged = (await library.readPlayback())!;
      expect(merged.order.entries.map((e) => e.track.id), [old.id, old.id]);

      // A catalog retry opens a new worker while playback still has the
      // destination's pre-merge identity in its queue and pending history.
      await reconnect(links);
      await library.savePlayback(cursor, order: order);
      await library.recordListening((
        token: fresh.identity!.key,
        path: fresh.path,
        pass: 3,
        recentAt: 150,
        increment: true,
      ));
      final restored = (await library.readPlayback())!;
      expect(restored.order.entries.map((e) => e.track.id), [old.id, old.id]);
      expect(restored.order.baseOrder, [3, 9]);
      expect(restored.cursor.active?.id, 3);
      expect(restored.cursor.position, cursor.position);
      expect(restored.cursor.history, [9]);
      expect((await library.snapshot()).history[old.id]?.plays, 3);

      // Restarting the application restores the saved queue but grants no
      // authority to a stale token from the previous session.
      await library.close();
      library = await files.open();
      await library.recordListening((
        token: fresh.identity!.key,
        path: fresh.path,
        pass: 4,
        recentAt: 180,
        increment: true,
      ));
      expect((await library.snapshot()).history[old.id]?.plays, 3);
      expect((await library.readPlayback())!.cursor.active?.track.id, old.id);
      expect(await target.readAsBytes(), silentWav());
    },
  );

  test(
    'a song selected during a move survives a failed watch refresh',
    () async {
      final file = await File(p.join(files.music.path, 'song.wav'))
          .writeAsBytes(silentWav());
      final original = (await files.scan(library)).tracks.single;
      final copy = await Directory(p.join(files.scratch.path, 'copy')).create();
      final song = await file.copy(p.join(copy.path, 'song.wav'));
      await song.setLastModified(await file.lastModified());
      await library.changeCollection(FavoriteFile(song.path));
      final token = (await library.snapshot()).tracks
          .singleWhere((s) => s.path == song.path)
          .identity!
          .key;
      await file.delete();
      await files.music.delete();
      final queued = <String>[];
      final links = PlaybackRebindings(() => queued);
      await reconnect(links);
      await library.startSynchronization();
      final db = sqlite3.open(files.database);
      try {
        // Only the source summary needs the issue code. The move can commit.
        db.execute('PRAGMA busy_timeout=3000');
        db.execute('ALTER TABLE issues RENAME COLUMN code TO deferred_code');
        final move = library.relocateSource(original.sourceId!, copy.path);
        queued.add(token);
        await expectLater(move, throwsA(LibraryFailure.storage));
        expect(db.select('SELECT path FROM tracks').single['path'], song.path);
        db.execute('ALTER TABLE issues RENAME COLUMN deferred_code TO code');
      } finally {
        db.close();
      }
      await reconnect(links);
      await library.recordListening((
        token: token,
        path: song.path,
        pass: 1,
        recentAt: 10,
        increment: true,
      ));
      expect((await library.snapshot()).history[original.id]?.plays, 1);
    },
  );
}
