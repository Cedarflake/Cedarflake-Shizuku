import 'dart:io';

import 'package:cedarflake_shizuku/features/library/adapters/catalog/library_schema.dart';
import 'package:cedarflake_shizuku/features/library/adapters/catalog/sqlite_library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/domain/personal_library.dart';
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
        files.music.path.toLowerCase(),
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
      expect(await target.readAsBytes(), silentWav());
    },
  );
}
