import 'dart:io';

import 'package:cedarflake_shizuku/features/library/adapters/library_schema.dart';
import 'package:cedarflake_shizuku/features/library/adapters/local_playlist.dart';
import 'package:cedarflake_shizuku/features/library/adapters/sqlite_library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/application/library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_browse.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:cedarflake_shizuku/features/library/domain/personal_lists.dart';
import 'package:cedarflake_shizuku/features/library/domain/personal_library.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import '../../support/silent_wav.dart';

void main() {
  late Directory data;
  late Directory folder;
  late SqliteLibraryGateway library;
  late String dbPath;
  setUp(() async {
    data = await Directory.systemTemp.createTemp('shizuku-personal-');
    folder = await Directory(p.join(data.path, 'music')).create();
    dbPath = p.join(data.path, 'library.sqlite');
    library = await SqliteLibraryGateway.open(data.path);
  });
  tearDown(() async {
    await library.close();
    await data.delete(recursive: true);
  });

  Future<LibrarySnapshot> finished() async {
    final clock = Stopwatch()..start();
    while (clock.elapsed < const Duration(seconds: 15)) {
      final state = await library.snapshot();
      if (!state.scanning) return state;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    throw StateError('Scan did not finish');
  }

  Future<LibrarySnapshot> scan() async {
    await library.importFolder(folder.path);
    return finished();
  }

  test(
    'liking an external file retains only that song through a rename',
    () async {
      final song = await File(p.join(folder.path, '独立.wav'))
          .writeAsBytes(silentWav());
      final other = await song.copy(p.join(folder.path, 'other.wav'));
      expect(await library.changeCollection(FavoriteFile(song.path)), 1);
      final first = (await library.snapshot()).tracks.single;
      expect(first.sourceId, isNull);
      final moved = await song.rename(p.join(folder.path, 'moved.wav'));
      expect(await library.changeCollection(FavoriteFile(moved.path)), 0);
      await library.close();
      library = await SqliteLibraryGateway.open(data.path);
      final saved = await library.snapshot();
      expect(saved.sources, isEmpty);
      expect(saved.personal.playlists, isEmpty);
      expect(saved.personal.liked, {first.id});
      expect(saved.tracks.single.path, moved.path);
      expect(saved.tracks.single.identity!.key, first.identity!.key);
      await library.changeCollection(SetFavorites([first.id], save: false));
      expect((await library.snapshot()).tracks, isEmpty);
      expect(await moved.readAsBytes(), silentWav());
      await other.rename(song.path);
      await expectLater(
        library.changeCollection(
          FavoriteFile(song.path, expectedFileKey: first.identity!.fileKey),
        ),
        throwsA(LibraryFailure.changed),
      );
      expect((await library.snapshot()).tracks, isEmpty);
    },
  );

  test(
    'a missing or corrupt external file leaves no favorite or catalog row',
    () async {
      final song = File(p.join(folder.path, 'invalid.wav'));
      await expectLater(
        library.changeCollection(FavoriteFile(song.path)),
        throwsA(LibraryFailure.unavailable),
      );
      await song.writeAsString('invalid');
      await expectLater(
        library.changeCollection(FavoriteFile(song.path)),
        throwsA(LibraryFailure.inspection),
      );
      expect((await library.snapshot()).personal.liked, isEmpty);
      final db = sqlite3.open(dbPath);
      try {
        expect(db.select('SELECT id FROM tracks'), isEmpty);
      } finally {
        db.close();
      }
    },
  );

  PlaylistSong external(File song) =>
      (id: null, path: song.path, expectedFileKey: null);

  test('a mixed queue keeps its order, offline songs and custom cover without importing sibling files', () async {
    final file = await File(p.join(folder.path, 'same.wav'))
        .writeAsBytes(silentWav());
    final track = (await scan()).tracks.single;
    final indexed = (
      id: track.id,
      path: track.path,
      expectedFileKey: track.identity!.fileKey,
    );
    final other = await file.copy(p.join(data.path, 'same.wav'));
    final extra = await file.copy(p.join(data.path, 'extra.wav'));
    await file.copy(p.join(data.path, 'unrelated.wav'));
    await file.delete();
    expect((await scan()).tracks.single.missing, isTrue);
    final cover = await File(
      p.join('test', 'fixtures', 'audio_metadata', 'cover.png'),
    ).readAsBytes();
    final id = await library.changeCollection(
      SaveQueueToPlaylist.create([
        external(other),
        indexed,
        external(other),
        indexed,
      ], PlaylistDraft(name: 'Queue', cover: cover)),
    );
    final initial = await library.snapshot();
    expect(initial.tracks, hasLength(2));
    final outside = initial.tracks.singleWhere((t) => t.sourceId == null);
    final first = initial.personal.playlist(id)!;
    expect(first.trackIds, [outside.id, track.id]);
    expect(await library.playlistCover(id, first.revision), isNotEmpty);
    final moved = await other.rename(p.join(data.path, 'renamed.wav'));
    final append = SaveQueueToPlaylist.append([
      external(moved),
      indexed,
      external(extra),
      external(extra),
    ], id);
    expect(await library.changeCollection(append), 1);
    expect(await library.changeCollection(append), 0);
    final saved = await library.snapshot();
    final list = saved.personal.playlist(id)!;
    expect(list.revision, first.revision + 1);
    expect(saved.sources.single.path, folder.path);
    expect(saved.personal.liked, isEmpty);
    expect(saved.tracks, hasLength(3));
    expect(
      saved.tracks.singleWhere((t) => t.id == outside.id).path,
      moved.path,
    );
    expect(list.trackIds, [
      outside.id,
      track.id,
      saved.tracks.singleWhere((t) => t.path == extra.path).id,
    ]);
  });

  test('a replacement at a retired queue path rolls back the entire playlist append', () async {
    final file = await File(p.join(folder.path, 'old.wav'))
        .writeAsBytes(silentWav());
    final original = (await scan()).tracks.single;
    final other = await file.copy(p.join(data.path, 'valid.wav'));
    await library.removeSource(original.sourceId!);
    await file.rename(p.join(data.path, 'moved.wav'));
    await other.copy(file.path);
    final id = await library.changeCollection(
      const SavePlaylist(PlaylistDraft(name: 'List')),
    );
    final stale = (
      id: original.id,
      path: file.path,
      expectedFileKey: original.identity!.fileKey,
    );
    await expectLater(
      library.changeCollection(
        SaveQueueToPlaylist.append([external(other), stale], id),
      ),
      throwsA(LibraryFailure.changed),
    );
    final saved = await library.snapshot();
    expect(saved.personal.playlist(id)!.trackIds, isEmpty);
    final db = sqlite3.open(dbPath);
    try {
      expect(db.select('SELECT id FROM tracks'), isEmpty);
      expect(db.select('PRAGMA foreign_key_check'), isEmpty);
    } finally {
      db.close();
    }
  });

  test('a v5 folder can be removed and reattached without losing personal membership', () async {
    final path = p.join(folder.path, 'a.wav');
    await File(path).writeAsBytes(silentWav());
    await library.close();
    await File(dbPath).delete();
    final legacy = sqlite3.open(dbPath);
    try {
      legacy.execute(librarySchema);
      ensureSongIdentities(legacy);
      legacy.execute('INSERT INTO sources(id,path,path_key) VALUES(1,?,?)', [
        folder.path,
        folder.path.toLowerCase(),
      ]);
      legacy.execute(
        'INSERT INTO tracks(id,source_id,path,path_key,title,size,modified) VALUES(41,1,?,?,?,0,0)',
        [path, path.toLowerCase(), 'a'],
      );
      legacy.execute(
        "UPDATE song_identity SET token='original' WHERE track_id=41",
      );
    } finally {
      legacy.close();
    }
    library = await SqliteLibraryGateway.open(data.path);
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
    final adopted = await scan();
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

  test(
    'album saves include new tracks without lighting individual hearts',
    () async {
      final fixture = File(
        p.join('test', 'fixtures', 'audio_metadata', 'tagged.flac'),
      );
      await fixture.copy(p.join(folder.path, '1.flac'));
      final first = (await scan()).tracks.single;
      await library.changeCollection(
        SetFavorites([first.id], album: true, save: true),
      );
      await fixture.copy(p.join(folder.path, '2.flac'));
      final all = await scan();
      final ids = all.tracks.map((track) => track.id).toList();
      expect(all.personal.savedAlbumTracks, ids.toSet());
      expect(all.personal.liked, isEmpty);
      expect(all.tracks.map((track) => track.artworkKey).toSet(), hasLength(1));
      final playlist = await library.changeCollection(
        SavePlaylist(
          const PlaylistDraft(name: 'copy'),
          initial: [ids.first, ids.first],
        ),
      );
      expect(await library.changeCollection(AddToPlaylist(playlist, ids)), 1);
      await library.removeSource(all.sources.single.id);
      await library.changeCollection(
        SetFavorites(ids, album: true, save: false),
      );
      expect((await library.snapshot()).total, 2);
      final list = (await library.snapshot()).personal.playlist(playlist)!;
      await library.changeCollection(ArrangePlaylist(list, [ids.last]));
      expect((await library.snapshot()).tracks.single.id, ids.last);
      await expectLater(
        library.changeCollection(DeletePlaylist(list)),
        throwsA(LibraryFailure.changed),
      );
      expect((await library.snapshot()).personal.playlist(playlist)!.trackIds, [
        ids.last,
      ]);
    },
  );

  test(
    'playlist imports ahead of a watcher follow a rename and a moved root',
    () async {
      final original = await File(p.join(folder.path, 'a.wav'))
          .writeAsBytes(silentWav());
      final first = (await scan()).tracks.single;
      await library.changeCollection(SetFavorites([first.id], save: true));
      final file = File(p.join(data.path, 'list.m3u8'));
      final renamed = await original.rename(p.join(folder.path, 'b.wav'));
      await file.writeAsString(renamed.path);
      await library.importPlaylist(file.path);
      final inside = await scan();
      expect(inside.tracks.single.path, renamed.path);
      expect(inside.tracks.single.id, first.id);
      expect(inside.tracks.single.sourceId, first.sourceId);
      final target = await folder.rename(p.join(data.path, 'moved'));
      final newPath = p.join(target.path, 'b.wav');
      await file.writeAsString(newPath);
      await library.importPlaylist(file.path);
      final fromList = await library.snapshot();
      expect(fromList.tracks.single.path, newPath);
      expect(fromList.tracks.single.identity!.key, first.identity!.key);
      await library.relocateSource(first.sourceId!, target.path);
      final rebound = await finished();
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
      final a = await File(p.join(folder.path, 'a.wav')).writeAsBytes(raw);
      final b = await a.copy(p.join(folder.path, 'b.wav'));
      final original = await scan();
      final ids = original.tracks.map((t) => t.id).toList();
      await library.changeCollection(SetFavorites(ids, save: true));
      await a.writeAsBytes([1, 2, 3]);
      await b.writeAsBytes([4, 5, 6]);
      final broken = await scan();
      expect(
        await library.cleanUnplayable(broken.sources.single, expectedCount: 2),
        2,
      );
      final clean = await scan();
      expect(
        clean.tracks.every((t) => t.sourceId == null && !t.playable),
        isTrue,
      );
      expect(clean.sources.single.hasIssues, isFalse);
      await b.writeAsBytes([4, 5, 6, 7]);
      final recurring = await scan();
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

  test('album membership uses the same Windows directory key for browsing and favorites', () async {
    final sample = File(
      p.join('test', 'fixtures', 'audio_metadata', 'tagged.flac'),
    );
    final first = await sample.copy(p.join(folder.path, 'one.flac'));
    final second = await sample.copy(p.join(folder.path, 'two.flac'));
    final file = File(p.join(data.path, 'set.m3u8'));
    await file.writeAsString(first.path);
    await library.importPlaylist(file.path);
    final id = (await library.snapshot()).tracks.single.id;
    await library.changeCollection(SetFavorites([id], save: true, album: true));
    await file.writeAsString(second.path.toUpperCase());
    final imported = await library.importPlaylist(file.path);
    final current = await library.snapshot();
    await library.changeCollection(
      DeletePlaylist(current.personal.playlist(imported.playlistId)!),
    );
    final saved = await library.snapshot();
    const query = LibraryQuery(LibrarySection.albums, (
      order: TrackOrder.title,
      descending: false,
    ));
    expect(query.evaluate(saved).groups.single.count, 2);
    final lists = PersonalLists(saved);
    expect(lists.album(lists.savedAlbums.single.key), hasLength(2));
    expect(saved.personal.savedAlbumTracks, hasLength(2));
  });

  test(
    'rebinding a copied folder joins a playlist imported at the destination',
    () async {
      final oldFile = await File(p.join(folder.path, 'song.wav'))
          .writeAsBytes(silentWav());
      final old = (await scan()).tracks.single;
      await library.changeCollection(SetFavorites([old.id], save: true));
      final destination = await Directory(p.join(data.path, 'copied')).create();
      final target = await oldFile.copy(p.join(destination.path, 'song.wav'));
      await target.setLastModified(await oldFile.lastModified());
      final second = await oldFile.copy(p.join(destination.path, 'second.wav'));
      final input = await File(p.join(data.path, 'mix.m3u8'))
          .writeAsString([target.path, oldFile.path, second.path].join('\n'));
      final imported = await library.importPlaylist(input.path);
      final mixed = await library.snapshot();
      final before = mixed.personal.playlist(imported.playlistId)!;
      expect(before.trackIds, hasLength(3));
      final fresh = mixed.tracks.singleWhere((s) => s.path == target.path);
      await library.recordListening((
        token: fresh.identity!.key,
        path: fresh.path,
        pass: 1,
        recentAt: 100,
        increment: true,
      ));
      await oldFile.delete();
      await folder.delete();
      await library.relocateSource(old.sourceId!, destination.path);
      final joined = await finished();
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
      expect(await target.readAsBytes(), silentWav());
    },
  );

  test('M3U imports local tracks only, preserves missing slots and round trips relative Unicode paths', () async {
    final input = File(p.join(data.path, '聆听.m3u'));
    final other = await Directory(p.join(data.path, 'other')).create();
    final a = await File(p.join(folder.path, '#同名.wav'))
        .writeAsBytes(silentWav());
    final b = await a.copy(p.join(other.path, p.basename(a.path)));
    await a.copy(p.join(other.path, 'not-listed.wav'));
    final uri = b.uri;
    await input.writeAsString(
      '\uFEFF#EXTM3U\r\n#EXTINF:12,Title\nmusic/#同名.wav\n'
      'music/../music/#同名.WAV\nhttps://example.invalid/stream.mp3\n'
      '$uri\nfile://server/share/file.wav\nmusic/missing.wav\n',
    );
    final outcome = await library.importPlaylist(input.path);
    expect(outcome.added, 3);
    expect(outcome.duplicates, 1);
    expect(outcome.skipped, 2);
    expect(outcome.unavailable, 1);
    await input.delete();
    await library.close();
    library = await SqliteLibraryGateway.open(data.path);
    final saved = await library.snapshot();
    expect(saved.sources, isEmpty);
    expect(saved.tracks, hasLength(3));
    final list = saved.personal.playlists.single;
    expect(list.name, '聆听');
    final ids = list.trackIds;
    final reordered = ids.reversed.toList();
    await library.changeCollection(ArrangePlaylist(list, reordered));
    final order = (await library.snapshot()).personal.playlists.single.trackIds;
    expect(order, reordered);
    final paths = [
      for (final id in order) saved.tracks.singleWhere((t) => t.id == id).path,
    ];
    final export = p.join(other.path, '导出.m3u8');
    await writePlaylist(export, paths, relative: true);
    expect(await File(export).readAsString(), isNot(contains(data.path)));
    expect(readPlaylist(export).paths, paths);
    expect(saved.tracks.singleWhere((t) => t.id == ids.last).missing, isTrue);
    await File(paths.first).writeAsBytes(silentWav());
    await library.retryTrack(ids.last);
    expect((await library.snapshot()).tracks.every((t) => t.playable), isTrue);
    await expectLater(
      writePlaylist(a.path, paths, relative: true),
      throwsA(isA<FileSystemException>()),
    );
    expect(await a.readAsBytes(), silentWav());
  });

  test(
    'cancelling a playlist import retains neither a draft nor orphaned tracks',
    () async {
      final file = File(p.join(data.path, 'cancel.m3u8'));
      await file.writeAsString(
        List.generate(2000, (i) => 'missing-$i.wav').join('\n'),
      );
      final importing = expectLater(
        library.importPlaylist(file.path),
        throwsA(LibraryFailure.stopped),
      );
      await library.stop();
      await importing;
      expect((await library.snapshot()).personal.playlists, isEmpty);
      final db = sqlite3.open(dbPath);
      try {
        expect(db.select('SELECT id FROM tracks'), isEmpty);
        expect(db.select('PRAGMA foreign_key_check'), isEmpty);
      } finally {
        db.close();
      }
    },
  );
}
