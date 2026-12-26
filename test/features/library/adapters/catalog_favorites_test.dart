import 'dart:io';

import 'package:cedarflake_shizuku/features/library/adapters/catalog/sqlite_library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/application/library_failure.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_browse.dart';
import 'package:cedarflake_shizuku/features/library/domain/personal_lists.dart';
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

  test(
    'liking an external file retains only that song through a rename',
    () async {
      final song = await File(p.join(files.music.path, '独立.wav'))
          .writeAsBytes(silentWav());
      final other = await song.copy(p.join(files.music.path, 'other.wav'));
      expect(await library.changeCollection(FavoriteFile(song.path)), 1);
      final first = (await library.snapshot()).tracks.single;
      expect(first.sourceId, isNull);
      final moved = await song.rename(p.join(files.music.path, 'moved.wav'));
      expect(await library.changeCollection(FavoriteFile(moved.path)), 0);
      await library.close();
      library = await files.open();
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
      final song = File(p.join(files.music.path, 'invalid.wav'));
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
      final db = sqlite3.open(files.database);
      try {
        expect(db.select('SELECT id FROM tracks'), isEmpty);
      } finally {
        db.close();
      }
    },
  );

  test(
    'album saves include new tracks without lighting individual hearts',
    () async {
      final fixture = File(
        p.join('test', 'fixtures', 'audio_metadata', 'tagged.flac'),
      );
      await fixture.copy(p.join(files.music.path, '1.flac'));
      final first = (await files.scan(library)).tracks.single;
      await library.changeCollection(
        SetFavorites([first.id], album: true, save: true),
      );
      await fixture.copy(p.join(files.music.path, '2.flac'));
      final all = await files.scan(library);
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

  test('album membership uses the same Windows directory key for browsing and favorites', () async {
    final sample = File(
      p.join('test', 'fixtures', 'audio_metadata', 'tagged.flac'),
    );
    final first = await sample.copy(p.join(files.music.path, 'one.flac'));
    final second = await sample.copy(p.join(files.music.path, 'two.flac'));
    final file = File(p.join(files.scratch.path, 'set.m3u8'));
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
}
