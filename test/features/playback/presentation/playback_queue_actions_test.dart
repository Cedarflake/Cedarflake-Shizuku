import 'dart:io';

import 'package:cedarflake_shizuku/app/presentation/shizuku_app.dart';
import 'package:cedarflake_shizuku/features/library/application/collection_store.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:cedarflake_shizuku/features/library/domain/personal_library.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_backend.dart';
import 'package:cedarflake_shizuku/features/playback/domain/listening_details.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/playback_activity_indicator.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/track_artwork.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:flutter/gestures.dart' show kPressTimeout;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/fake_playback_backend.dart';
import '../../../support/player_fixture.dart';

void main() {
  testWidgets('saving the reordered queue or one entry preserves playback', (
    tester,
  ) async {
    final gateway = _PlaylistGateway();
    final playback = await pumpPlayer(
      tester,
      FakePlaybackBackend(),
      gateway: gateway,
    );
    final session = tester.widget<ShizukuApp>(find.byType(ShizukuApp)).session!;
    Finder key(String id) => find.byKey(ValueKey(id));
    Future<void> tap(Finder target) async {
      await tester.tap(target);
      await finishPlayback(tester, playback);
      await finishTransitions(tester);
    }

    final saveQueue = key('queue-add-to-playlist');
    await tap(key('open-queue'));
    expect(tester.widget<IconButton>(saveQueue).onPressed, isNull);
    await tap(key('close-queue'));
    await tap(key('track-1'));
    session.reorder(1, 0);
    await tap(key('open-queue'));
    await tap(saveQueue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await finishTransitions(tester);
    expect(gateway.saved, isEmpty);
    await tap(saveQueue);
    await tap(find.text('Mix').hitTestable());
    expect(gateway.saved.single.playlistId, 7);
    expect(gateway.saved.single.songs.map((song) => song.id), [2, 1]);
    await tap(key('close-queue'));
    await tap(key('now-playing-entry'));
    await tap(key('open-queue'));
    final s = AppLocalizations.of(tester.element(saveQueue));
    await tap(key('queue-menu-${session.snapshot.entries.first.id}'));
    await tap(find.text(s.addToPlaylist).hitTestable());
    await tap(find.text('Mix').hitTestable());
    expect(gateway.saved.last.songs.single.id, 2);
    expect(session.snapshot.entries.map((entry) => entry.track.id), [2, 1]);
    expect(session.currentIndex, 1);
    expect(playback.snapshot.track!.id, 1);
  });

  testWidgets(
    'queue resolves current metadata and rejects superseded details',
    (tester) async {
      final reader = PendingDetailsReader();
      final playback = await pumpPlayer(
        tester,
        null,
        factory: () async => FakePlaybackBackend(),
        detailsReader: reader,
      );
      final session = tester
          .widget<ShizukuApp>(find.byType(ShizukuApp))
          .session!;
      const tracks = [
        PlaybackTrack(path: 'a.flac', title: 'a.flac'),
        PlaybackTrack(path: 'b.flac', title: 'b.flac'),
        PlaybackTrack(path: 'c.flac', title: 'c.flac'),
      ];
      var selection = session.playCollection(
        () async => tracks,
        selected: tracks.first,
      );
      await finishPlayback(tester, playback);
      await selection;
      final artwork = File('test/fixtures/audio_metadata/cover.png')
          .readAsBytesSync();
      reader.requests['a.flac']!.complete(
        ListeningDetails(
          title: 'First resolved title',
          artist: 'First artist',
          artwork: artwork,
        ),
      );
      await tester.tap(find.byKey(const ValueKey('open-queue')));
      await finishTransitions(tester);
      Finder currentRow() => find.descendant(
        of: find.byKey(ValueKey('queue-entry-${session.snapshot.currentId}')),
        matching: find.byType(ListTile),
      );
      Text currentTitle() =>
          tester.widget<ListTile>(currentRow()).title! as Text;
      Text currentArtist() =>
          tester.widget<ListTile>(currentRow()).subtitle! as Text;
      TrackArtwork currentArtwork() =>
          tester.widget<ListTile>(currentRow()).leading! as TrackArtwork;
      expect(currentTitle().data, 'First resolved title');
      expect(currentArtist().data, 'First artist');
      expect(currentArtwork().bytes, same(artwork));
      selection = session.next();
      await finishPlayback(tester, playback);
      await selection;
      expect(currentTitle().data, 'b.flac');
      expect(currentArtwork().bytes, isNull);
      selection = session.next();
      await finishPlayback(tester, playback);
      await selection;
      reader.requests['b.flac']!.complete(
        const ListeningDetails(title: 'Stale title', artist: 'Stale artist'),
      );
      await finishTransitions(tester);
      expect(currentTitle().data, 'c.flac');
      expect(currentArtwork().bytes, isNull);
      reader.requests['c.flac']!.complete(
        ListeningDetails(
          title: 'Current resolved title',
          artist: 'Current artist',
          artwork: artwork,
        ),
      );
      await finishTransitions(tester);
      expect(currentTitle().data, 'Current resolved title');
      expect(currentArtist().data, 'Current artist');
      expect(currentArtwork().bytes, same(artwork));
      expect(session.snapshot.entries.map((entry) => entry.track), tracks);
      expect(reader.requests.keys, ['a.flac', 'b.flac', 'c.flac']);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('queue activity follows transport without queue edits', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final backend = FakePlaybackBackend();
    final playback = await pumpPlayer(tester, backend);
    final session = tester.widget<ShizukuApp>(find.byType(ShizukuApp)).session!;
    final selection = session.playTrack(
      const PlaybackTrack(path: 'queue-state.flac', title: 'Queue state'),
    );
    await finishPlayback(tester, playback);
    await selection;
    await tester.tap(find.byKey(const ValueKey('open-queue')));
    await finishTransitions(tester);
    final entries = session.snapshot.entries;
    bool activityPlaying() => tester
        .widget<PlaybackActivityIndicator>(
          find.byType(PlaybackActivityIndicator),
        )
        .playing;
    expect(activityPlaying(), isTrue);

    await tester.tap(find.byKey(const ValueKey('play-pause')));
    await finishTransitions(tester);
    expect(playback.snapshot.phase, PlaybackPhase.paused);
    expect(activityPlaying(), isFalse);
    await tester.tap(find.byKey(const ValueKey('play-pause')));
    await finishTransitions(tester);
    expect(playback.snapshot.phase, PlaybackPhase.playing);
    expect(activityPlaying(), isTrue);

    backend.events.add(const PlaybackUpdate(buffering: true));
    await tester.pump();
    expect(activityPlaying(), isFalse);
    backend.events.add(const PlaybackUpdate(buffering: false));
    await tester.pump();
    expect(activityPlaying(), isTrue);

    await tester.tap(find.byKey(const ValueKey('now-playing-entry')));
    await finishTransitions(tester);
    backend.events.add(const PlaybackUpdate(playing: false, buffering: true));
    await tester.pump();
    expect(activityPlaying(), isFalse);
    backend.events.add(const PlaybackUpdate(playing: true, buffering: false));
    await tester.pump();
    expect(activityPlaying(), isTrue);
    backend.events.add(const PlaybackUpdate(completed: true));
    await finishTransitions(tester);
    expect(playback.snapshot.phase, PlaybackPhase.completed);
    expect(activityPlaying(), isFalse);
    expect(session.snapshot.entries, same(entries));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'queue navigation and edits preserve playback and keyboard return',
    (tester) async {
      final engines = <FakePlaybackBackend>[];
      final playback = await pumpPlayer(
        tester,
        null,
        factory: () async {
          final engine = FakePlaybackBackend();
          engines.add(engine);
          return engine;
        },
      );
      await tester.tap(find.byKey(const ValueKey('track-0')));
      await finishPlayback(tester, playback);
      final session = tester
          .widget<ShizukuApp>(find.byType(ShizukuApp))
          .session!;
      expect(session.snapshot.entries, hasLength(20));
      await tester.tap(find.byKey(const ValueKey('next-track')));
      await finishPlayback(tester, playback);
      expect(playback.snapshot.track?.id, 1);
      await tester.tap(find.byKey(const ValueKey('previous-track')));
      await finishPlayback(tester, playback);
      expect(playback.snapshot.track?.id, 0);
      await tester.tap(find.byKey(const ValueKey('open-queue')));
      await finishPlayback(tester, playback);
      final entry = session.snapshot.entries.first;
      final menu = find.byKey(ValueKey('queue-menu-${entry.id}'));
      await tester.tap(menu);
      await finishPlayback(tester, playback);
      await tester.tap(
        find.text(AppLocalizations.of(tester.element(menu)).removeFromQueue),
      );
      await finishPlayback(tester, playback);
      expect(session.snapshot.currentId, isNull);
      expect(playback.snapshot.track?.id, 0);
      expect(engines.last.closed, isFalse);
      await tester.tap(find.byKey(const ValueKey('clear-queue')));
      await tester.pump();
      expect(session.snapshot.entries, isEmpty);
      expect(playback.snapshot.phase, PlaybackPhase.playing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(
        find.byKey(const ValueKey('close-queue')).hitTestable(),
        findsNothing,
      );
      await finishTransitions(tester);
      expect(find.byKey(const ValueKey('close-queue')), findsNothing);
      expect(
        tester
            .widget<IconButton>(find.byKey(const ValueKey('open-queue')))
            .focusNode
            ?.hasFocus,
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('queue drag cannot reorder a replacement collection', (
    tester,
  ) async {
    final playback = await pumpPlayer(
      tester,
      null,
      factory: () async => FakePlaybackBackend(),
    );
    await tester.tap(find.byKey(const ValueKey('track-0')));
    await finishPlayback(tester, playback);
    final session = tester.widget<ShizukuApp>(find.byType(ShizukuApp)).session!;
    await tester.tap(find.byKey(const ValueKey('open-queue')));
    await finishTransitions(tester);
    var entries = session.snapshot.entries;
    final firstId = entries.first.id;
    final secondId = entries[1].id;
    final rowHeight = tester
        .getSize(find.byKey(ValueKey('queue-entry-$firstId')))
        .height;
    final reorder = await tester.startGesture(
      tester.getCenter(find.byKey(ValueKey('queue-drag-$firstId'))),
    );
    await tester.pump(kPressTimeout);
    await reorder.moveBy(const Offset(0, 20));
    await tester.pump();
    await reorder.moveBy(Offset(0, rowHeight * 2));
    await finishTransitions(tester);
    await reorder.up();
    await finishTransitions(tester);
    expect(session.snapshot.entries.first.id, secondId);
    entries = session.snapshot.entries;
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(ValueKey('queue-drag-${entries.first.id}'))),
    );
    await tester.pump(kPressTimeout);
    await gesture.moveBy(const Offset(0, 20));
    await tester.pump();
    await gesture.moveBy(Offset(0, rowHeight * 2));
    await finishTransitions(tester);
    final replacement = List.generate(
      20,
      (index) => PlaybackTrack(
        id: index + 100,
        path: 'new-$index.wav',
        title: 'New $index',
      ),
    );
    final loading = session.playCollection(
      () async => replacement,
      selected: replacement.first,
    );
    await finishPlayback(tester, playback);
    await loading;
    await gesture.up();
    await finishTransitions(tester);
    expect(
      session.snapshot.entries.map((entry) => entry.track.id),
      replacement.map((track) => track.id),
    );
  });
}

class _PlaylistGateway extends PlayerCatalog implements CollectionStore {
  _PlaylistGateway()
    : super(
        0,
        const LibrarySnapshot(
          tracks: [
            TrackSummary(id: 1, sourceId: 1, path: 'a.flac', title: 'Air'),
            TrackSummary(id: 2, sourceId: 1, path: 'b.flac', title: 'Bird'),
          ],
          personal: PersonalLibrary(
            playlists: [
              Playlist(
                id: 7,
                name: 'Mix',
                description: '',
                revision: 1,
                customCover: false,
                trackIds: [],
              ),
            ],
          ),
        ),
      );
  final saved = <SaveQueueToPlaylist>[];

  @override
  Future<int> changeCollection(CollectionChange change) async {
    saved.add(change as SaveQueueToPlaylist);
    return change.songs.length;
  }

  @override
  Future<Uint8List?> playlistCover(int id, int revision) async => null;
  @override
  Future<PlaylistImport> importPlaylist(String path) =>
      throw UnimplementedError();
}
