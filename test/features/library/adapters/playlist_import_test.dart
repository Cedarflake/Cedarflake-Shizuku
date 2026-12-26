import 'dart:io';

import 'package:cedarflake_shizuku/features/library/adapters/files/local_playlist.dart';
import 'package:cedarflake_shizuku/features/library/adapters/catalog/sqlite_library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/application/library_failure.dart';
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

  PlaylistSong external(File song) =>
      (id: null, path: song.path, expectedFileKey: null);

  test('two new hard links cannot claim a missing favorite or duplicate a playlist entry', () async {
    final original = await File(p.join(files.music.path, 'original.wav'))
        .writeAsBytes(shortWav());
    final first = (await files.scan(library)).tracks.single;
    await library.changeCollection(SetFavorites([first.id], save: true));
    final moved = await original.rename(p.join(files.music.path, 'moved.wav'));
    final alias = p.join(files.music.path, 'alias.wav');
    final result = await Process.run('ln', [moved.path, alias]);
    expect(result.exitCode, 0, reason: result.stderr.toString());

    final scan = await files.scan(library);
    expect(scan.tracks, hasLength(3));
    expect(scan.tracks.singleWhere((t) => t.missing).id, first.id);
    expect(scan.personal.liked, {first.id});
    final input = await File(p.join(files.scratch.path, 'links.m3u8'))
        .writeAsString([original.path, moved.path, alias].join('\n'));
    final imported = await library.importPlaylist(input.path);
    expect(imported.added, 2);
    expect(imported.unavailable, 1);
    expect(imported.duplicates, 1);
  }, skip: Platform.isWindows);

  test(
    'case-sensitive volumes keep distinct tracks and ignore symbolic links',
    () async {
      final first = await File(p.join(files.music.path, 'Song.wav'))
          .writeAsBytes(shortWav());
      final second = File(p.join(files.music.path, 'song.wav'));
      if (await second.exists()) return;
      await first.copy(second.path);
      final link = await Link(p.join(files.music.path, 'alias.wav'))
          .create(first.path);
      final scan = await files.scan(library);
      expect(
        scan.tracks.map((t) => t.path),
        unorderedEquals([first.path, second.path]),
      );
      final paths = [first.path, second.path];
      final playlist = p.join(files.scratch.path, 'roundtrip.m3u8');
      await writePlaylist(playlist, paths, relative: true);
      expect(readPlaylist(playlist).paths, paths);
      expect(await link.target(), first.path);
    },
    skip: Platform.isWindows,
  );

  test('a mixed queue keeps its order, offline songs and custom cover without importing sibling files', () async {
    final file = await File(p.join(files.music.path, 'same.wav'))
        .writeAsBytes(silentWav());
    final track = (await files.scan(library)).tracks.single;
    final indexed = (
      id: track.id,
      path: track.path,
      expectedFileKey: track.identity!.fileKey,
    );
    final other = await file.copy(p.join(files.scratch.path, 'same.wav'));
    final key = await library.playlistFileKey(other.path);
    expect(key, isNotNull);
    expect(key, isNot(indexed.expectedFileKey));
    expect(
      await library.playlistFileKey('https://example.invalid/song.wav'),
      isNull,
    );
    expect((await library.snapshot()).tracks, hasLength(1));
    final extra = await file.copy(p.join(files.scratch.path, 'extra.wav'));
    await file.copy(p.join(files.scratch.path, 'unrelated.wav'));
    await file.delete();
    expect((await files.scan(library)).tracks.single.missing, isTrue);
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
    final moved = await other.rename(p.join(files.scratch.path, 'renamed.wav'));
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
    expect(saved.sources.single.path, files.music.path);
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
    final file = await File(p.join(files.music.path, 'old.wav'))
        .writeAsBytes(silentWav());
    final original = (await files.scan(library)).tracks.single;
    final other = await file.copy(p.join(files.scratch.path, 'valid.wav'));
    await library.removeSource(original.sourceId!);
    await file.rename(p.join(files.scratch.path, 'moved.wav'));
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
    final db = sqlite3.open(files.database);
    try {
      expect(db.select('SELECT id FROM tracks'), isEmpty);
      expect(db.select('PRAGMA foreign_key_check'), isEmpty);
    } finally {
      db.close();
    }
  });

  test('M3U imports local tracks only, preserves missing slots and round trips relative Unicode paths', () async {
    final input = File(p.join(files.scratch.path, '聆听.m3u'));
    final other = await Directory(p.join(files.scratch.path, 'other')).create();
    final a = await File(p.join(files.music.path, '#同名.wav'))
        .writeAsBytes(silentWav());
    final b = await a.copy(p.join(other.path, p.basename(a.path)));
    await a.copy(p.join(other.path, 'not-listed.wav'));
    final uri = b.uri;
    final extension = Platform.isWindows ? 'WAV' : 'wav';
    await input.writeAsString(
      '\uFEFF#EXTM3U\r\n#EXTINF:12,Title\nmusic/#同名.wav\n'
      'music/../music/#同名.$extension\nhttps://example.invalid/stream.mp3\n'
      '$uri\nfile://server/share/file.wav\nmusic/missing.wav\n',
    );
    final outcome = await library.importPlaylist(input.path);
    expect(outcome.added, 3);
    expect(outcome.duplicates, 1);
    expect(outcome.skipped, 2);
    expect(outcome.unavailable, 1);
    await input.delete();
    await library.close();
    library = await files.open();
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
    expect(
      await File(export).readAsString(),
      isNot(contains(files.scratch.path)),
    );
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
      final file = File(p.join(files.scratch.path, 'cancel.m3u8'));
      await file.writeAsString(
        List.generate(2000, (i) => 'missing-$i.wav').join('\n'),
      );
      final importing = expectLater(
        library.importPlaylist(file.path),
        throwsA(LibraryFailure.stopped),
      );
      await library.stopPlaylistImport();
      await importing;
      expect((await library.snapshot()).personal.playlists, isEmpty);
      final db = sqlite3.open(files.database);
      try {
        expect(db.select('SELECT id FROM tracks'), isEmpty);
        expect(db.select('PRAGMA foreign_key_check'), isEmpty);
      } finally {
        db.close();
      }
    },
  );
}
