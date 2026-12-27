import 'dart:io';

import 'package:cedarflake_shizuku/app/library_playback.dart';
import 'package:cedarflake_shizuku/features/library/adapters/catalog/sqlite_library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/application/library_controller.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_browse.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_controller.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_session.dart';
import 'package:cedarflake_shizuku/features/tags/adapters/local_tag_editor.dart';
import 'package:cedarflake_shizuku/features/tags/domain/song_tags.dart';
import 'package:cedarflake_shizuku/features/tags/domain/tag_update.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../support/fake_playback_backend.dart';

void main() {
  late Directory temp;
  late SqliteLibraryGateway catalog;
  late LibraryController library;
  late List<TrackSummary> tracks;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('shizuku-edit-catalog-');
    final music = await Directory(p.join(temp.path, 'music')).create();
    for (final ext in ['mp3', 'flac']) {
      await File(p.join('test', 'fixtures', 'audio_metadata', 'tagged.$ext'))
          .copy(p.join(music.path, 'sample.$ext'));
    }
    catalog = await SqliteLibraryGateway.open(
      temp.path,
      editor: const LocalTagEditor(),
    );
    library = LibraryController(() async => catalog);
    addTearDown(() async {
      await library.retire();
      library.dispose();
      await temp.delete(recursive: true);
    });
    await library.initialize();
    await library.importFolder(music.path);
    final clock = Stopwatch()..start();
    while (library.importing ||
        library.snapshot.scanning ||
        library.snapshot.total < 2) {
      if (clock.elapsed > const Duration(seconds: 20)) {
        throw StateError('Catalog did not finish');
      }
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    tracks = library.snapshot.tracks;
  });

  Future<TagUpdate> edit(TrackSummary track, String title) async => TagUpdate(
    id: track.id,
    token: track.identity!.key,
    original: await catalog.readTags(track.path, includeArtwork: false),
    patch: TagPatch(values: {TagField.title: title}),
  );

  test('a replacement preserves queue occurrences and the playback cursor, even when the song is detached', () async {
    final backend = FakePlaybackBackend();
    final player = PlaybackController(() async => backend);
    final session = PlaybackSession(player);
    addTearDown(() async {
      await session.retire();
      session.dispose();
      player.dispose();
    });
    final song = libraryPlaybackTrack(tracks.first);
    await session.playCollection(
      () async => [song],
      selected: song,
      source: LibrarySources.recent,
    );
    session.append(song);
    await session.togglePlaying();
    await player.seek(const Duration(seconds: 5));
    final original = session.checkpoint()!;
    await catalog.savePlayback(original.cursor, order: original.order);
    Future<void> update(String name) async {
      final result = await catalog.writeTags([
        await edit(library.trackById(song.id!)!, name),
      ], progress: (_) {});
      expect(result.failures, isEmpty);
      expect(result.needsRefresh, isEmpty);
      // The five-second timer may run while later files are still being saved.
      await catalog.savePlayback(session.checkpoint()!.cursor);
      await refreshEditedTracks(library, session, result.edited);
      expect(player.snapshot.track!.title, name);
      expect(player.snapshot.position, const Duration(seconds: 5));
      expect(player.snapshot.playWhenReady, isFalse);
      expect(backend.opened, [song.path]);
      final restored = await catalog.readPlayback();
      expect(restored!.cursor.active!.track.title, name);
      expect(
        restored.cursor.source,
        session.snapshot.entries.isEmpty ? null : LibrarySources.recent,
      );
      expect(restored.cursor.position, const Duration(seconds: 5));
    }

    await update('Changed');
    expect(
      session.snapshot.entries.map((e) => e.id),
      original.order.entries.map((e) => e.id),
    );
    expect(session.snapshot.entries.map((e) => e.track.title), [
      'Changed',
      'Changed',
    ]);
    session.clear();
    final detached = session.checkpoint()!;
    await catalog.savePlayback(detached.cursor, order: detached.order);
    await update('Detached');
    expect(session.snapshot.entries, isEmpty);
    expect((await catalog.readPlayback())!.order.entries, isEmpty);
  });

  test('batch errors are per file and a stale draft cannot replace a newer recording', () async {
    final first = await edit(tracks.first, 'A');
    final second = await edit(tracks.last, 'B');
    final stale = File(tracks.last.path);
    await stale.rename('${stale.path}.old');
    await File('${stale.path}.old').copy(tracks.last.path);
    final bytes = await File(tracks.last.path).readAsBytes();
    final result = await catalog.writeTags([first, second], progress: (_) {});
    expect(result.failures, {second.id: TagFailure.changed});
    expect(result.edited.keys, [first.id]);
    expect(result.needsRefresh, isEmpty);
    expect(await File(tracks.last.path).readAsBytes(), bytes);
    final saved = (await catalog.snapshot()).tracks.firstWhere(
      (t) => t.id == first.id,
    );
    expect(saved.title, 'A');
    expect(saved.identity!.key, first.token);
    expect(saved.identity!.fileKey, isNot(first.original.fileKey));
    final retry = await catalog.writeTags([first], progress: (_) {});
    expect(retry.failures, {first.id: TagFailure.changed});
  });
}
