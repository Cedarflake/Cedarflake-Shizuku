import 'dart:io';

import 'package:cedarflake_shizuku/features/library/adapters/library_schema.dart';
import 'package:cedarflake_shizuku/features/library/adapters/local_playlist.dart';
import 'package:cedarflake_shizuku/features/library/adapters/sqlite_library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/application/library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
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

  Future<LibrarySnapshot> scan() async {
    await library.importFolder(folder.path);
    final clock = Stopwatch()..start();
    while (clock.elapsed < const Duration(seconds: 15)) {
      final state = await library.snapshot();
      if (!state.scanning) return state;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    throw StateError('Scan did not finish');
  }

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
