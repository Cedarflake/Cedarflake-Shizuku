import 'dart:async';
import 'dart:io';

import 'package:cedarflake_shizuku/app/presentation/shizuku_app.dart';
import 'package:cedarflake_shizuku/app/presentation/action_menu_button.dart';
import 'package:cedarflake_shizuku/app/window/window_controller.dart';
import 'package:cedarflake_shizuku/app/window/player_window.dart';
import 'package:cedarflake_shizuku/features/library/application/collection_store.dart';
import 'package:cedarflake_shizuku/features/library/application/library_controller.dart';
import 'package:cedarflake_shizuku/features/library/application/library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/application/song_file_reader.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:cedarflake_shizuku/features/library/domain/personal_library.dart';
import 'package:cedarflake_shizuku/features/playback/application/listening_controller.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_backend.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_controller.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_session.dart';
import 'package:cedarflake_shizuku/features/playback/domain/listening_details.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/now_playing_page.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/playback_activity_indicator.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/track_artwork.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:flutter/gestures.dart'
    show
        PointerDeviceKind,
        PointerScrollEvent,
        kPressTimeout,
        kSecondaryMouseButton;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_playback_backend.dart';
import '../../support/fake_window_backend.dart';
import '../../support/window_hit_testing.dart';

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
    'fullscreen keeps seek active and dismisses the queue before leaving',
    (tester) async {
      final host = _FormHost();
      final window = PlayerWindow(host);
      addTearDown(window.dispose);
      final backend = FakePlaybackBackend();
      final player = await pumpPlayer(tester, backend, playerWindow: window);
      await tester.tap(find.byKey(const ValueKey('track-0')));
      await finishPlayback(tester, player);
      await tester.tap(find.byKey(const ValueKey('now-playing-entry')));
      await finishTransitions(tester);
      await tester.tap(find.byKey(const ValueKey('fullscreen-player')));
      await finishTransitions(tester);
      expect(host.form, PlayerForm.fullscreen);
      final queue = find.byKey(const ValueKey('open-queue')).hitTestable();
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 300));
      expect(queue, findsNothing);
      final seek = find.byKey(const ValueKey('playback-seek')).hitTestable();
      expect(seek, findsOneWidget);
      await tester.tap(seek);
      await finishTransitions(tester);
      expect(backend.seeks, isNotEmpty);
      await tester.tap(queue);
      await finishTransitions(tester);
      expect(find.byKey(const ValueKey('close-queue')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await finishTransitions(tester);
      expect(find.byKey(const ValueKey('close-queue')), findsNothing);
      expect(host.form, PlayerForm.fullscreen);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await finishTransitions(tester);
      expect(host.form, PlayerForm.regular);
      expect(find.byType(NowPlayingPage), findsOneWidget);
      expect(backend.opened, hasLength(1));
    },
  );

  testWidgets('mini controls replace metadata and return to the same session', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final host = _FormHost();
    final window = PlayerWindow(host);
    addTearDown(window.dispose);
    final backend = FakePlaybackBackend();
    final player = await pumpPlayer(
      tester,
      backend,
      playerWindow: window,
      nativeRegions: true,
    );
    await tester.tap(find.byKey(const ValueKey('track-0')));
    await finishPlayback(tester, player);
    await tester.tap(find.byKey(const ValueKey('now-playing-entry')));
    await finishTransitions(tester);
    await tester.tap(find.byKey(const ValueKey('mini-player')));
    tester.view.physicalSize = const Size(304, 158);
    await finishTransitions(tester);
    expect(host.form, PlayerForm.mini);
    expect(hitsDragRegion(tester, const Offset(150, 8)), isTrue);
    expect(hitsDragRegion(tester, const Offset(150, 28)), isTrue);
    final favorite = find
        .byKey(const ValueKey('playback-favorite'))
        .hitTestable();
    final cover = tester.getRect(find.byType(TrackArtwork));
    await tester.tapAt(cover.center);
    await finishTransitions(tester);
    expect(favorite, findsNothing);
    expect(hitsDragRegion(tester, const Offset(50, 28)), isFalse);
    final play = find.byKey(const ValueKey('play-pause')).hitTestable();
    expect(play, findsNothing);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(200, 60));
    addTearDown(mouse.removePointer);
    await finishTransitions(tester);
    expect(hitsDragRegion(tester, Offset(cover.right + 4, 28)), isTrue);
    expect(tester.getRect(favorite).overlaps(cover), isFalse);
    for (final key in [
      'playback-favorite',
      'shuffle',
      'repeat',
      'mini-volume',
      'mini-pin',
      'mini-restore',
      'seek-back',
      'seek-forward',
      'play-pause',
      'playback-seek',
    ]) {
      final target = find.byKey(ValueKey(key)).hitTestable();
      expect(
        hitsDragRegion(tester, tester.getCenter(target)),
        isFalse,
        reason: key,
      );
    }
    await tester.tap(find.byKey(const ValueKey('mini-pin')));
    await tester.pump();
    expect(host.pinned, isTrue);
    await tester.tap(play);
    await finishTransitions(tester);
    expect(backend.playing.last, isFalse);

    final seek = find.byKey(const ValueKey('playback-seek'));
    final toggle = find.byKey(const ValueKey('mini-volume'));
    final volume = find.byKey(const ValueKey('playback-volume')).hitTestable();
    final level = player.snapshot.volume;
    final shuffle = find.byKey(const ValueKey('shuffle')).hitTestable();
    final repeat = find.byKey(const ValueKey('repeat')).hitTestable();
    await tester.tap(shuffle);
    await tester.tap(repeat);
    await finishTransitions(tester);
    expect(tester.widget<IconButton>(shuffle).isSelected, isTrue);
    expect(tester.widget<IconButton>(repeat).isSelected, isTrue);
    await tester.tap(toggle);
    await finishTransitions(tester);
    expect(player.snapshot.volume, level);
    expect(play, findsNothing);
    expect(seek.hitTestable(), findsOneWidget);
    await mouse.down(tester.getCenter(volume));
    await mouse.moveTo(const Offset(20, 70));
    await finishTransitions(tester);
    expect(volume, findsOneWidget);
    await mouse.up();
    await finishTransitions(tester);
    expect(player.snapshot.volume, 0);
    expect(volume, findsNothing);
    expect(play, findsNothing);
    expect(favorite, findsNothing);
    await mouse.moveTo(const Offset(200, 60));
    await finishTransitions(tester);
    expect(play, findsOneWidget);

    final center = tester.getCenter(seek);
    await mouse.moveTo(center);
    await tester.pump();
    expect(backend.seeks, isEmpty);
    await mouse.down(center);
    await mouse.moveBy(const Offset(40, 0));
    await tester.pump();
    final preview = tester.widget<Slider>(seek).value;
    expect(backend.seeks, isEmpty);
    await mouse.up();
    await finishTransitions(tester);
    expect(backend.seeks.single.inMilliseconds, closeTo(preview, 1));
    await mouse.moveTo(const Offset(150, 8));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await finishTransitions(tester);
    final focused = find.byElementPredicate(
      (element) => element == FocusManager.instance.primaryFocus?.context,
    );
    expect(find.descendant(of: favorite, matching: focused), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await finishTransitions(tester);
    expect(find.descendant(of: shuffle, matching: focused), findsOneWidget);
    expect(play, findsOneWidget);
    await tester.tap(toggle);
    await finishTransitions(tester);
    expect(volume, findsOneWidget);
    await tester.tap(toggle);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(toggle);
    await finishTransitions(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await finishTransitions(tester);
    expect(player.snapshot.volume, greaterThan(0));
    await mouse.moveTo(tester.getCenter(toggle));
    await finishTransitions(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await finishTransitions(tester);
    expect(host.form, PlayerForm.mini);
    expect(play, findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('mini-restore')));
    tester.view.physicalSize = const Size(1100, 760);
    await finishTransitions(tester);
    expect(host.form, PlayerForm.regular);
    expect(find.byType(NowPlayingPage), findsOneWidget);
    expect(tester.widget<IconButton>(shuffle).isSelected, isTrue);
    expect(tester.widget<IconButton>(repeat).isSelected, isTrue);
    expect(backend.opened, hasLength(1));
    expect(backend.playing.last, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await finishTransitions(tester);
    expect(find.byType(NowPlayingPage), findsNothing);
  });

  testWidgets(
    'file details follow the selected row without changing playback',
    (tester) async {
      final backend = FakePlaybackBackend();
      final requests = <String>[];
      final pending = Completer<SongFileDetails?>();
      final player = await pumpPlayer(
        tester,
        backend,
        trackCount: 3,
        readSongFile: (path) async {
          requests.add(path);
          if (requests.length == 1) return pending.future;
          return const SongFileDetails(
            size: 2048,
            sampleRate: 48000,
            codec: 'flac',
          );
        },
      );
      final menu = find.byKey(const ValueKey('track-menu-1'));
      final labels = AppLocalizations.of(tester.element(menu));
      await tester.tap(menu);
      await finishTransitions(tester);
      expect(requests, isEmpty);
      await tester.tap(find.text(labels.songInformation));
      await finishTransitions(tester);
      expect(requests, ['track-1.flac']);
      expect(backend.opened, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await finishTransitions(tester);
      await tester.tap(find.byKey(const ValueKey('track-0')));
      await finishPlayback(tester, player);
      await tester.tap(find.byKey(const ValueKey('open-queue')));
      await finishTransitions(tester);
      final session = tester
          .widget<ShizukuApp>(find.byType(ShizukuApp))
          .session!;
      final id = session.snapshot.entries.last.id;
      await tester.tap(find.byKey(ValueKey('queue-menu-$id')));
      await finishTransitions(tester);
      await tester.tap(find.text(labels.songInformation));
      await finishTransitions(tester);
      pending.complete(const SongFileDetails(size: 100, sampleRate: 44100));
      await finishTransitions(tester);
      expect(requests, ['track-1.flac', 'track-2.flac']);
      expect(find.text('48000 Hz'), findsOneWidget);
      expect(find.text('44100 Hz'), findsNothing);
      expect(player.snapshot.track?.id, 0);
      expect(backend.opened, hasLength(1));
      expect(session.snapshot.entries, hasLength(3));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await finishTransitions(tester);
    },
  );

  testWidgets(
    'song menu dismisses before the player and copies only available tags',
    (tester) async {
      final copied = <String>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      const name = 'A long title that is truncated on screen · 交响曲「清晨」';
      const artist = 'Artist A, Artist B';
      const album = 'Volume 1';
      final playback = await pumpPlayer(
        tester,
        null,
        factory: () async => FakePlaybackBackend(),
        catalog: const LibrarySnapshot(
          tracks: [
            TrackSummary(
              id: 1,
              sourceId: 1,
              path: '1.flac',
              title: name,
              artist: artist,
              album: album,
            ),
            TrackSummary(id: 2, sourceId: 1, path: '2.flac', title: 'Untitled'),
          ],
        ),
      );
      await tester.tap(find.byKey(const ValueKey('track-1')));
      await finishPlayback(tester, playback);
      await tester.tap(find.byKey(const ValueKey('now-playing-entry')));
      await finishTransitions(tester);
      final title = find.byType(SelectionArea).hitTestable().first;
      final s = AppLocalizations.of(tester.element(title));
      Future<void> openMenu() async {
        await tester.tap(
          title,
          buttons: kSecondaryMouseButton,
          kind: PointerDeviceKind.mouse,
        );
        await finishTransitions(tester);
      }

      await openMenu();
      await tester.tap(find.text(s.songInformation));
      await finishTransitions(tester);
      expect(find.text(s.songFileUnavailable), findsOneWidget);
      expect(playback.snapshot.track?.id, 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await finishTransitions(tester);
      await openMenu();
      expect(find.text(s.copySongInfo), findsOneWidget);
      final cover = find.descendant(
        of: find.byType(NowPlayingPage),
        matching: find.byType(TrackArtwork),
      );
      await tester.tapAt(
        tester.getTopLeft(cover) + const Offset(18, 18),
        kind: PointerDeviceKind.mouse,
      );
      await finishTransitions(tester);
      expect(find.text(s.copySongInfo), findsNothing);
      expect(copied, isEmpty);

      final material = MaterialLocalizations.of(tester.element(title));
      final start = tester.getTopLeft(title) + const Offset(2, 12);
      final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await pointer.down(start);
      await pointer.moveTo(start + const Offset(110, 0));
      await pointer.up();
      await tester.pump();
      await tester.tapAt(
        start + const Offset(35, 0),
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await finishTransitions(tester);
      expect(find.text(material.selectAllButtonLabel), findsNothing);
      final copy = find.text(material.copyButtonLabel);
      await pointer.moveTo(tester.getCenter(copy));
      await tester.pump();
      await tester.tap(copy, kind: PointerDeviceKind.mouse);
      await finishTransitions(tester);
      await pointer.removePointer();
      expect(copied.single, isNotEmpty);
      expect(name, startsWith(copied.single));
      expect(copied.single, isNot(name));
      copied.clear();

      for (final label in [
        s.copySongInfo,
        s.copySongTitle,
        s.copyArtistName,
        s.copyAlbumName,
      ]) {
        await openMenu();
        await tester.tap(find.text(label));
        await finishTransitions(tester);
        expect(find.text(s.copySongInfo), findsNothing);
      }
      expect(copied, ['$name - $artist - $album', name, artist, album]);
      await openMenu();
      await tester.tap(find.byKey(const ValueKey('next-track')).hitTestable());
      await finishPlayback(tester, playback);
      expect(find.text(s.copySongInfo), findsNothing);
      await openMenu();
      expect(find.text(s.copyArtistName), findsNothing);
      expect(find.text(s.copyAlbumName), findsNothing);
      await tester.tap(find.text(s.copySongInfo));
      await finishTransitions(tester);
      expect(copied.last, 'Untitled');

      await openMenu();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await finishTransitions(tester);
      expect(find.text(s.copySongInfo), findsNothing);
      expect(title, findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await finishTransitions(tester);
      expect(find.byType(NowPlayingPage), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'folder playback, album order and search each build the displayed collection',
    (tester) async {
      const catalog = LibrarySnapshot(
        sources: [
          SourceSummary(
            id: 1,
            path: r'C:\Music',
            state: SourceScanState.complete,
          ),
        ],
        tracks: [
          TrackSummary(
            id: 1,
            sourceId: 1,
            path: r'C:\Music\A.flac',
            title: 'Air',
            artist: 'Mina',
            album: 'North',
            trackNumber: 2,
          ),
          TrackSummary(
            id: 2,
            sourceId: 1,
            path: r'C:\Music\CD\B.flac',
            title: 'Bird',
            artist: 'Mina',
            album: 'North',
            trackNumber: 1,
          ),
          TrackSummary(
            id: 3,
            sourceId: 1,
            path: r'C:\Music\C.flac',
            title: 'Cold',
            artist: 'Ren',
            album: 'North',
            trackNumber: 1,
          ),
          TrackSummary(
            id: 4,
            sourceId: 1,
            path: r'C:\Music\D.flac',
            title: 'Dusk',
            artist: 'Mina',
            album: 'North',
            missing: true,
          ),
        ],
      );
      tester.view.physicalSize = const Size(1087, 747);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final playback = await pumpPlayer(
        tester,
        FakePlaybackBackend(),
        catalog: catalog,
      );
      final session = tester
          .widget<ShizukuApp>(find.byType(ShizukuApp))
          .session!;
      Iterable<int?> ids() => session.snapshot.entries.map((e) => e.track.id);
      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.tap(target);
        await finishPlayback(tester, playback);
      }

      Finder byKey(String key) => find.byKey(ValueKey(key));
      final field = find.byType(EditableText);
      Future<void> filter(String choice) async {
        await tap(byKey('library-search-menu'));
        await tap(byKey('search-$choice'));
      }

      await tap(byKey('library-folders-tab'));
      await tester.enterText(field, 'North');
      await finishTransitions(tester);
      await filter('all');
      expect(byKey('track-1'), findsOneWidget);
      await filter('current');
      expect(byKey('track-1'), findsOneWidget);
      expect(byKey('track-2'), findsOneWidget);
      await filter('albums');
      await tap(find.text('North').first);
      await tap(byKey('settings'));
      await tap(byKey('library-destination'));
      expect(tester.widget<EditableText>(field).controller.text, isEmpty);
      await tap(byKey('source-1'));
      final subfolders = byKey('collection-subfolders');
      expect(subfolders, findsOneWidget);
      expect(find.text('CD'), findsNothing);
      expect(byKey('track-2'), findsNothing);
      await tap(byKey('track-3'));
      expect(ids(), [1, 3]);
      expect(playback.snapshot.track!.id, 3);
      final s = AppLocalizations.of(tester.element(byKey('track-3')));
      final append = find.byTooltip(s.addToQueue).hitTestable();
      await tap(append);
      expect(ids(), [1, 3, 1, 2, 3]);
      expect(session.currentIndex, 1);
      final position = tester.getTopLeft(byKey('track-3'));
      await tap(byKey('track-choice-3'));
      expect(byKey('library-folders-tab').hitTestable(), findsOneWidget);
      expect(tester.getTopLeft(byKey('track-3')), position);
      await tap(append);
      expect(ids(), [1, 3, 1, 2, 3, 3]);
      expect(session.currentIndex, 1);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await finishTransitions(tester);
      expect(tester.getTopLeft(byKey('track-3')), position);
      await tap(byKey('collection-play'));
      expect(ids(), [1, 2, 3]);
      await tap(byKey('collection-shuffle'));
      expect(ids(), unorderedEquals([1, 2, 3]));
      expect(session.snapshot.shuffle, isTrue);
      await tap(subfolders);
      await tap(find.text('CD'));
      expect(subfolders, findsNothing);
      expect(byKey('track-2'), findsOneWidget);
      await tap(byKey('collection-play'));
      expect(ids(), [2]);
      expect(session.snapshot.shuffle, isFalse);
      await tap(byKey('collection-back'));
      await tap(byKey('library-albums-tab'));
      expect(find.text('North'), findsNWidgets(2));
      await tap(find.text('North').first);
      await tap(byKey('collection-play'));
      expect(ids(), [3, 1]);
      await tap(append);
      expect(ids(), [3, 1, 3, 1]);
      await tester.showKeyboard(field);
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: 'minA',
          composing: TextRange(start: 0, end: 4),
        ),
      );
      await finishTransitions(tester);
      expect(byKey('collection-back'), findsOneWidget);
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(text: 'minA'),
      );
      await finishTransitions(tester);
      await tap(byKey('track-2'));
      expect(ids(), [1, 2]);
      await tester.enterText(find.byType(EditableText), 'nothing matches');
      await finishTransitions(tester);
      expect(byKey('track-2'), findsNothing);
      expect(ids(), [1, 2]);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await finishTransitions(tester);
      expect(byKey('collection-back'), findsOneWidget);
      await tap(byKey('library-folders-tab'));
      expect(subfolders, findsOneWidget);
      await tap(byKey('library-locate'));
      expect(byKey('track-2').hitTestable(), findsOneWidget);
      expect(byKey('library-locate'), findsNothing);
      expect(ids(), [1, 2]);

      await tester.enterText(field, 'Cold');
      await finishTransitions(tester);
      expect(byKey('track-3'), findsOneWidget);
      await tap(byKey('favorites-destination'));
      await tap(byKey('library-destination'));
      expect(tester.widget<EditableText>(field).controller.text, isEmpty);
      expect(byKey('track-2'), findsOneWidget);
      await tap(byKey('library-albums-tab'));
      expect(byKey('track-1'), findsOneWidget);
      expect(byKey('track-3'), findsOneWidget);
      expect(byKey('track-2'), findsNothing);
      expect(byKey('collection-back'), findsOneWidget);
      await tap(byKey('library-folders-tab'));
      expect(tester.widget<EditableText>(field).controller.text, isEmpty);
      expect(byKey('track-2'), findsOneWidget);
      expect(byKey('track-3'), findsNothing);
      await tester.enterText(field, 'Cold');
      await finishTransitions(tester);
      expect(byKey('track-3'), findsOneWidget);
      await filter('current');
      expect(byKey('track-3'), findsNothing);
      await tester.enterText(field, 'nort');
      await finishTransitions(tester);
      expect(byKey('track-2'), findsOneWidget);
      expect(byKey('track-1'), findsNothing);
      final input = tester.widget<EditableText>(field);
      input.controller.selection = const TextSelection.collapsed(offset: 2);
      await filter('albums');
      expect(input.focusNode.hasFocus, isTrue);
      expect(
        input.controller.selection,
        const TextSelection.collapsed(offset: 2),
      );
      expect(find.text('North'), findsOneWidget);
      expect(byKey('track-2'), findsNothing);
      await tap(find.text('North'));
      expect(byKey('track-2'), findsOneWidget);
      await tap(byKey('collection-back'));
      await filter('all');
      expect(find.text('North'), findsNWidgets(2));
      await filter('songs');
      expect(byKey('track-3'), findsOneWidget);
      await tap(byKey('library-search-menu'));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await finishTransitions(tester);
      expect(tester.widget<EditableText>(field).controller.text, 'nort');
      await tester.showKeyboard(field);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await finishTransitions(tester);
      expect(byKey('track-2'), findsOneWidget);
      expect(byKey('track-3'), findsNothing);
      expect(ids(), [1, 2]);
      await tap(byKey('collection-back'));
      expect(subfolders, findsOneWidget);
      expect(byKey('track-3'), findsOneWidget);
      expect(playback.snapshot.track!.id, 2);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets('list scrolling dismisses hover hints and preserves actions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final playback = await pumpPlayer(tester, FakePlaybackBackend());
    await tester.tap(find.byKey(const ValueKey('track-0')));
    await finishPlayback(tester, playback);
    await tester.tap(find.byKey(const ValueKey('open-queue')));
    await finishTransitions(tester);
    final strings = AppLocalizations.of(
      tester.element(find.byType(ActionMenuButton).first),
    );
    final hint = find.text(strings.trackActions, findRichText: true);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);

    for (final listKey in ['library-songs', 'queue-list']) {
      final list = find.byKey(PageStorageKey(listKey));
      Finder menu() => find
          .descendant(of: list, matching: find.byType(ActionMenuButton))
          .hitTestable()
          .first;
      await mouse.moveTo(tester.getCenter(menu()));
      await tester.pump(const Duration(seconds: 1));
      expect(hint, findsOneWidget);
      final position = tester.getCenter(menu());
      final scroll = tester
          .state<ScrollableState>(
            find.descendant(of: list, matching: find.byType(Scrollable)).first,
          )
          .position;
      final origin = scroll.pixels;
      final target = (origin + 800).clamp(
        scroll.minScrollExtent,
        scroll.maxScrollExtent,
      );
      await tester.sendEventToBinding(
        PointerScrollEvent(
          position: position,
          scrollDelta: const Offset(0, 800),
        ),
      );
      await tester.pump();
      expect(scroll.pixels, origin, reason: listKey);
      await tester.pump(const Duration(milliseconds: 50));
      expect(scroll.pixels, greaterThan(origin), reason: listKey);
      expect(scroll.pixels, lessThan(target), reason: listKey);
      await tester.pump(const Duration(milliseconds: 200));
      expect(scroll.pixels, closeTo(target, .01), reason: listKey);
      expect(hint, findsNothing, reason: listKey);
      expect(tester.takeException(), isNull);

      await mouse.moveTo(Offset.zero);
      await tester.pump();
      await mouse.moveTo(tester.getCenter(menu()));
      await tester.pump(const Duration(seconds: 1));
      expect(hint, findsOneWidget);
      await tester.tap(menu());
      await finishTransitions(tester);
      expect(find.byType(MenuItemButton).hitTestable(), findsWidgets);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await finishTransitions(tester);
      await mouse.moveTo(Offset.zero);
      await tester.pump(const Duration(milliseconds: 250));
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets(
    'hovered list menus retire without blocking playback pointer input',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final playback = await pumpPlayer(tester, FakePlaybackBackend());
      await tester.tap(find.byKey(const ValueKey('track-0')));
      await finishPlayback(tester, playback);
      await tester.tap(find.byKey(const ValueKey('open-queue')));
      await finishTransitions(tester);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);

      for (final listKey in ['library-songs', 'queue-list']) {
        final list = find.byKey(PageStorageKey(listKey));
        final scrollable = tester.state<ScrollableState>(
          find.descendant(of: list, matching: find.byType(Scrollable)).first,
        );
        scrollable.position.jumpTo(700);
        await tester.pump();
        final menu = find
            .descendant(of: list, matching: find.byType(ActionMenuButton))
            .hitTestable()
            .first;
        await mouse.moveTo(tester.getCenter(menu));
        scrollable.position.jumpTo(0);
        await tester.pump();
        await mouse.moveBy(const Offset(0, 5));
        await tester.pump();
        expect(tester.takeException(), isNull);

        final playing = playback.snapshot.playWhenReady;
        await mouse.down(
          tester.getCenter(find.byKey(const ValueKey('play-pause'))),
        );
        await mouse.up();
        await finishTransitions(tester);
        expect(playback.snapshot.playWhenReady, !playing);
      }
    },
  );

  testWidgets('lyric dialogs and mouse double taps preserve player controls', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final reader = _DetailsReader();
    final backend = FakePlaybackBackend();
    final playback = await pumpPlayer(tester, backend, detailsReader: reader);
    await tester.tap(find.byKey(const ValueKey('track-0')));
    await finishPlayback(tester, playback);
    reader.requests['track-0.flac']!.complete(
      const ListeningDetails(
        lyrics: '[00:00.00]First line\n[00:02.00]Second line',
      ),
    );
    await finishTransitions(tester);
    await tester.tap(find.byKey(const ValueKey('now-playing-entry')));
    await finishTransitions(tester);
    await tester.tap(find.byKey(const ValueKey('lyrics-offset')));
    await finishTransitions(tester);
    expect(find.byType(Dialog).hitTestable(), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await finishTransitions(tester);
    expect(find.byType(Dialog), findsNothing);
    expect(
      find.byKey(const ValueKey('now-playing-back')).hitTestable(),
      findsOneWidget,
    );
    expect(
      tester
          .widget<TextButton>(find.byKey(const ValueKey('lyrics-offset')))
          .focusNode
          ?.hasFocus,
      isTrue,
    );
    final lyrics = tester.getRect(find.byKey(const ValueKey('lyrics-focus')));
    final cover = find.descendant(
      of: find.byType(NowPlayingPage),
      matching: find.byType(TrackArtwork),
    );
    final blank = Offset(lyrics.right - 150, tester.getCenter(cover).dy);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    for (var tap = 0; tap < 2; tap++) {
      await mouse.down(blank);
      await tester.pump(const Duration(milliseconds: 16));
      await mouse.up();
      await tester.pump(const Duration(milliseconds: 80));
    }
    await finishPlayback(tester, playback);
    expect(backend.seeks, isNotEmpty);
    await mouse.down(
      tester.getCenter(find.byKey(const ValueKey('play-pause'))),
    );
    await mouse.up();
    await finishTransitions(tester);
    expect(playback.snapshot.phase, PlaybackPhase.paused);
    await mouse.removePointer();
    await tester.tap(find.byKey(const ValueKey('open-queue')));
    await finishTransitions(tester);
    await tester.tap(find.byKey(const ValueKey('lyrics-offset')));
    await finishTransitions(tester);
    tester.view.physicalSize = const Size(720, 560);
    await finishTransitions(tester);
    expect(FocusScope.of(tester.element(find.byType(Dialog))).hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await finishTransitions(tester);
    expect(find.byType(Dialog), findsNothing);
    expect(
      FocusScope.of(tester.element(find.byKey(const ValueKey('close-queue'))))
          .hasFocus,
      isTrue,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await finishTransitions(tester);
    expect(find.byKey(const ValueKey('close-queue')), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await finishTransitions(tester);
    expect(find.byKey(const ValueKey('now-playing-back')), findsNothing);
    expect(find.byKey(const ValueKey('track-0')).hitTestable(), findsOneWidget);
    expect(backend.opened, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'queue resolves current metadata and rejects superseded details',
    (tester) async {
      final reader = _DetailsReader();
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

  testWidgets('buffering preserves a pause action while output is idle', (
    tester,
  ) async {
    final backend = FakePlaybackBackend();
    final playback = await pumpPlayer(tester, backend);
    await tester.tap(find.byKey(const ValueKey('track-0')));
    await finishTransitions(tester);
    backend.events.add(const PlaybackUpdate(playing: false, buffering: true));
    await tester.pump();

    final control = find.byKey(const ValueKey('play-pause'));
    expect(playback.snapshot.phase, PlaybackPhase.paused);
    expect(
      tester.widget<IconButton>(control).tooltip,
      AppLocalizations.of(tester.element(control)).pause,
    );
    await tester.tap(control);
    await tester.pump();
    expect(backend.playing, [true, false]);
    expect(playback.snapshot.playWhenReady, isFalse);
    expect(
      tester.widget<IconButton>(control).tooltip,
      AppLocalizations.of(tester.element(control)).play,
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'scaled playback navigation preserves the library and returns focus',
    (tester) async {
      tester.view.physicalSize = const Size(720, 560);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(
            reduceMotion: true,
            disableAnimations: true,
          );
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final backend = FakePlaybackBackend();
      final playback = await pumpPlayer(tester, backend);
      final track = find.byKey(const ValueKey('track-0'));
      final viewport = find
          .ancestor(of: track, matching: find.byType(Scrollable))
          .first;
      final visibleTrack = tester
          .getRect(track)
          .intersect(tester.getRect(viewport));
      expect(visibleTrack.isEmpty, isFalse);
      await tester.tapAt(visibleTrack.center);
      await finishTransitions(tester);
      expect(playback.snapshot.phase, PlaybackPhase.playing);
      expect(tester.takeException(), isNull);
      final position = tester.getTopLeft(track);
      final entry = find.byKey(const ValueKey('now-playing-entry'));
      await tester.tap(entry);
      await finishTransitions(tester);
      expect(
        find.byKey(const ValueKey('now-playing-back')).hitTestable(),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('window-maximize')).hitTestable(),
        findsOneWidget,
      );
      expect(track.hitTestable(), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('play-pause')));
      await finishTransitions(tester);
      expect(playback.snapshot.phase, PlaybackPhase.paused);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await finishTransitions(tester);
      expect(tester.getTopLeft(track), position);
      expect(tester.widget<InkWell>(entry).focusNode?.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await finishTransitions(tester);
      expect(
        find.byKey(const ValueKey('now-playing-back')).hitTestable(),
        findsOneWidget,
      );
      expect(backend.opened, hasLength(1));
    },
  );

  testWidgets(
    'returning from a wider player retains the bottom library position',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final backend = FakePlaybackBackend();
      await pumpPlayer(tester, backend);
      await tester.tap(find.byKey(const ValueKey('navigation-menu')));
      await finishTransitions(tester);
      final firstTrack = find.byKey(const ValueKey('track-0'));
      await tester.tap(firstTrack);
      await finishTransitions(tester);
      final libraryScroll = tester.state<ScrollableState>(
        find.ancestor(of: firstTrack, matching: find.byType(Scrollable)).first,
      );
      libraryScroll.position.jumpTo(libraryScroll.position.maxScrollExtent);
      await finishTransitions(tester);
      final lastTrack = find.byKey(const ValueKey('track-19'));
      expect(lastTrack.hitTestable(), findsOneWidget);
      final position = tester.getTopLeft(lastTrack);
      final offset = libraryScroll.position.pixels;
      final viewport = libraryScroll.position.viewportDimension;
      await tester.tap(find.byKey(const ValueKey('now-playing-entry')));
      await finishTransitions(tester);
      expect(
        find.byKey(const ValueKey('window-maximize')).hitTestable(),
        findsOneWidget,
      );
      expect(libraryScroll.position.viewportDimension, viewport);
      expect(libraryScroll.position.pixels, offset);
      expect(lastTrack.hitTestable(), findsNothing);
      await tester.tap(
        find.byKey(const ValueKey('now-playing-entry')).hitTestable(),
      );
      await finishTransitions(tester);
      await tester.pump();
      expect(lastTrack.hitTestable(), findsOneWidget);
      expect(
        tester
            .widget<InkWell>(find.byKey(const ValueKey('now-playing-entry')))
            .focusNode
            ?.hasFocus,
        isTrue,
      );
      expect(tester.getTopLeft(lastTrack), position);
      expect(libraryScroll.position.pixels, offset);
      expect(tester.takeException(), isNull);
      expect(backend.opened, hasLength(1));
    },
  );

  testWidgets('rate and EQ remain available across compact and full controls', (
    tester,
  ) async {
    final backend = FakePlaybackBackend();
    final playback = await pumpPlayer(tester, backend);
    final rate = find.byKey(const ValueKey('playback-rate'));
    await tester.tap(rate);
    await finishTransitions(tester);
    final slider = find.byKey(const ValueKey('rate-slider'));
    await tester.tapAt(tester.getCenter(slider));
    await finishTransitions(tester);
    expect(playback.audio.rate, 1.3);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await finishTransitions(tester);
    expect(playback.audio.rate, 1.2);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await finishTransitions(tester);
    expect(slider, findsNothing);
    await tester.tap(find.byKey(const ValueKey('playback-more')));
    await finishTransitions(tester);
    await tester.tap(find.byKey(const ValueKey('playback-eq')));
    await finishTransitions(tester);
    final gain = find.byKey(const ValueKey('eq-band-125'));
    await tester.tapAt(tester.getCenter(gain) - const Offset(0, 28));
    await finishTransitions(tester);
    expect(playback.audio.options.equalizer.gains[2], greaterThan(0));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await finishTransitions(tester);
    tester.view.physicalSize = const Size(1360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await finishTransitions(tester);
    expect(find.byKey(const ValueKey('playback-more')), findsNothing);
    expect(
      find.byKey(const ValueKey('playback-eq')).hitTestable(),
      findsOneWidget,
    );
    expect(find.text('x1.2'), findsOneWidget);
    await tester.tap(rate);
    await finishTransitions(tester);
    await tester.tap(find.byKey(const ValueKey('rate-reset')));
    await finishTransitions(tester);
    expect(playback.audio.rate, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await finishTransitions(tester);
    await tester.tap(find.byKey(const ValueKey('settings')).hitTestable());
    await finishTransitions(tester);
    final pitch = find.byKey(const ValueKey('playback-pitch'));
    await tester.ensureVisible(pitch);
    await finishTransitions(tester);
    await tester.tap(pitch);
    await finishTransitions(tester);
    final strings = AppLocalizations.of(tester.element(pitch));
    await tester.tap(find.text(strings.followRate).hitTestable());
    await finishTransitions(tester);
    expect(playback.audio.preservePitch, isFalse);
    final page = find.byKey(const ValueKey('open-equalizer'));
    await tester.ensureVisible(page);
    await finishTransitions(tester);
    await tester.tap(page);
    await finishTransitions(tester);
    expect(rate.hitTestable(), findsOneWidget);
    expect(
      find.byKey(const ValueKey('library-destination')).hitTestable(),
      findsOneWidget,
    );
    expect(
      tester
          .widget<Switch>(find.byKey(const ValueKey('equalizer-enabled')))
          .value,
      isTrue,
    );
    await tester.tapAt(tester.getCenter(gain) + const Offset(0, 30));
    await finishTransitions(tester);
    expect(playback.audio.options.equalizer.gains[2], lessThan(0));
    final value = playback.audio.options.equalizer.gains[2];
    expect(value * 2, (value * 2).round());
    final scroll = Scrollable.of(tester.element(gain)).position;
    expect(scroll.extentAfter, greaterThan(0));
    final bandPosition = tester.getCenter(gain);
    for (final delta in [120.0, 120.0, -120.0]) {
      await tester.sendEventToBinding(
        PointerScrollEvent(
          position: bandPosition,
          scrollDelta: Offset(0, delta),
        ),
      );
    }
    await finishTransitions(tester);
    expect(
      playback.audio.options.equalizer.gains[2],
      closeTo(value - .1, .001),
    );
    expect(tester.getCenter(gain), bandPosition);
    final thumb = bandPosition + const Offset(0, 30);
    await tester.tapAt(thumb);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(thumb);
    await finishTransitions(tester);
    expect(playback.audio.options.equalizer.gains[2], 0);
    final compensation = find.byKey(const ValueKey('eq-auto-preamp'));
    await tester.ensureVisible(compensation);
    await finishTransitions(tester);
    await tester.tap(compensation);
    await finishTransitions(tester);
    expect(playback.audio.options.equalizer.autoPreamp, isFalse);
    final range = find.byKey(const ValueKey('eq-extended-range'));
    await tester.ensureVisible(range);
    await finishTransitions(tester);
    await tester.tap(range);
    await finishTransitions(tester);
    expect(playback.audio.options.equalizer.bandRange, 12);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await finishTransitions(tester);
    expect(page.hitTestable(), findsOneWidget);
    expect(playback.audio.preservePitch, isFalse);
    expect(backend.opened, isEmpty);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('volume popover adjusts, dismisses and retires across resizing', (
    tester,
  ) async {
    final backend = FakePlaybackBackend();
    final playback = await pumpPlayer(tester, backend);
    await tester.tap(find.byKey(const ValueKey('track-0')));
    await finishTransitions(tester);
    await tester.tap(find.byKey(const ValueKey('volume-settings')));
    await finishTransitions(tester);
    final popover = find.byKey(const ValueKey('volume-popover'));
    expect(popover.hitTestable(), findsOneWidget);
    expect(find.byKey(const ValueKey('track-0')).hitTestable(), findsOneWidget);
    final volume = find.byKey(const ValueKey('playback-volume'));
    await tester.tapAt(tester.getCenter(volume) - const Offset(30, 0));
    await finishTransitions(tester);
    expect(playback.snapshot.volume, lessThan(0.7));
    final previousVolume = playback.snapshot.volume;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await finishTransitions(tester);
    expect(playback.snapshot.volume, greaterThan(previousVolume));
    final audibleVolume = playback.snapshot.volume;
    final mute = find.byKey(const ValueKey('mute-volume'));
    await tester.tap(mute);
    await finishTransitions(tester);
    expect(playback.snapshot.volume, 0);
    expect(popover.hitTestable(), findsOneWidget);
    await tester.tap(mute);
    await finishTransitions(tester);
    expect(playback.snapshot.volume, audibleVolume);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await finishTransitions(tester);
    expect(popover, findsNothing);
    final volumeButton = find.byKey(const ValueKey('volume-settings'));
    expect(tester.widget<IconButton>(volumeButton).focusNode?.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await finishTransitions(tester);
    expect(popover.hitTestable(), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('play-pause')));
    await finishTransitions(tester);
    expect(popover, findsNothing);
    expect(playback.snapshot.phase, PlaybackPhase.paused);
    await tester.tap(volumeButton);
    await finishTransitions(tester);
    expect(popover.hitTestable(), findsOneWidget);
    tester.view.physicalSize = const Size(1280, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await finishTransitions(tester);
    expect(popover, findsNothing);
    expect(volumeButton, findsNothing);
    expect(volume.hitTestable(), findsOneWidget);
    final seek = find.byKey(const ValueKey('playback-seek'));
    await tester.tap(seek);
    await finishTransitions(tester);
    final previous = backend.seeks.last;
    final focusedSlider = find.descendant(
      of: seek,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Focus && (widget.focusNode?.hasPrimaryFocus ?? false),
      ),
    );
    for (var step = 0; step < 100 && focusedSlider.evaluate().isEmpty; step++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(focusedSlider, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await finishTransitions(tester);
    expect(backend.seeks.last, greaterThan(previous));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'interrupted page transition can return without duplicate controls',
    (tester) async {
      final backend = FakePlaybackBackend();
      await pumpPlayer(tester, backend);
      await tester.tap(find.byKey(const ValueKey('track-0')));
      await finishTransitions(tester);
      await tester.tap(find.byKey(const ValueKey('now-playing-entry')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      final page = tester.renderObject<RenderBox>(find.byType(NowPlayingPage));
      expect(page.getTransformTo(null).getMaxScaleOnAxis(), closeTo(1, .001));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await finishTransitions(tester);
      expect(find.byKey(const ValueKey('now-playing-back')), findsNothing);
      expect(find.byKey(const ValueKey('play-pause')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('track-0')).hitTestable(),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('resizing an open player keeps the compact entry usable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final backend = FakePlaybackBackend();
    final playback = await pumpPlayer(tester, backend);
    await tester.tap(find.byKey(const ValueKey('track-0')));
    await finishPlayback(tester, playback);
    await tester.tap(find.byKey(const ValueKey('navigation-menu')));
    await finishTransitions(tester);
    final entry = find.byKey(const ValueKey('now-playing-entry'));
    await tester.tap(entry);
    await finishTransitions(tester);
    tester.view.physicalSize = const Size(720, 560);
    await tester.pump();
    expect(tester.takeException(), isNull);
    await finishTransitions(tester);
    expect(entry.hitTestable(), findsOneWidget);
    await tester.tap(entry.hitTestable());
    await finishTransitions(tester);
    expect(find.byType(NowPlayingPage), findsNothing);
    expect(entry.hitTestable(), findsOneWidget);
    await tester.tap(entry);
    await finishTransitions(tester);
    expect(find.byType(NowPlayingPage), findsOneWidget);
    expect(backend.opened, hasLength(1));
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

  testWidgets('navigation overshoot keeps an inline queue interactive', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1300, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await pumpPlayer(tester, FakePlaybackBackend());
    await tester.tap(find.byKey(const ValueKey('open-queue')));
    await finishTransitions(tester);
    final track = find.byKey(const ValueKey('track-0'));
    final menu = find.byKey(const ValueKey('navigation-menu'));
    final rail = find.byKey(const ValueKey('navigation-rail'));
    // Measure at rest, then exercise the breakpoint on both sides of the spring.
    await tester.tap(menu);
    await finishTransitions(tester);
    final expanded = tester.getSize(rail).width.roundToDouble();
    await tester.tap(menu);
    await finishTransitions(tester);
    const contentWithQueue = 504 + 376 + 16;
    final breakpoint = expanded + contentWithQueue;
    tester.view.physicalSize = Size(breakpoint + 1, 800);
    await finishTransitions(tester);
    final modalFrames = <int>[];
    var widestRail = 0.0;
    expect(track.hitTestable(), findsOneWidget);
    await tester.tap(menu);
    await tester.pump();
    for (var frame = 0; frame < 45; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      final railWidth = tester.getSize(rail).width;
      if (railWidth > widestRail) widestRail = railWidth;
      if (tester
          .widgetList<ModalBarrier>(find.byType(ModalBarrier))
          .any((barrier) => barrier.dismissible)) {
        modalFrames.add(frame);
      }
    }
    expect(widestRail, greaterThan(tester.getSize(rail).width));
    expect(modalFrames, isEmpty, reason: 'Rail peaked at $widestRail px');
    expect(track.hitTestable(), findsOneWidget);
    expect(tester.widget<IconButton>(menu).focusNode?.hasFocus, isTrue);
    tester.view.physicalSize = Size(breakpoint - 1, 800);
    await finishTransitions(tester);
    expect(track.hitTestable(), findsNothing);
    tester.view.physicalSize = Size(breakpoint + 1, 800);
    await finishTransitions(tester);
    expect(track.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'modal queue retains accessible actions and restores the player content',
    (tester) async {
      tester.view.physicalSize = const Size(720, 560);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final playback = await pumpPlayer(tester, FakePlaybackBackend());
      await tester.tap(find.byKey(const ValueKey('track-0')));
      await finishPlayback(tester, playback);
      await tester.tap(find.byKey(const ValueKey('now-playing-entry')));
      await finishTransitions(tester);
      final strings = AppLocalizations.of(
        tester.element(find.byType(NowPlayingPage)),
      );
      final content = find.semantics.byLabel(
        RegExp(RegExp.escape(strings.lyricsUnavailable)),
      );
      final panel = find.semantics.byLabel(
        RegExp(RegExp.escape(strings.playbackQueue)),
      );
      final close = find.semantics.descendant(
        of: panel,
        matching: find.semantics.byPredicate(
          (node) => node.tooltip == strings.closeQueue,
        ),
      );
      expect(content, findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('open-queue')));
      await finishTransitions(tester);
      expect(content, findsNothing);
      expect(panel, findsOneWidget);
      expect(close, findsOneWidget);
      expect(
        find.semantics.descendant(
          of: panel,
          matching: find.semantics.byPredicate(
            (node) => node.tooltip == strings.clearQueue,
          ),
        ),
        findsOneWidget,
      );
      tester.semantics.tap(close);
      await finishTransitions(tester);
      expect(close, findsNothing);
      expect(content, findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets('queue motion reverses and preserves one panel across pages', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final playback = await pumpPlayer(tester, FakePlaybackBackend());
    await tester.tap(find.byKey(const ValueKey('track-0')));
    await finishPlayback(tester, playback);
    final toggle = find.byKey(const ValueKey('open-queue'));
    final close = find.byKey(const ValueKey('close-queue'));
    await tester.tap(toggle);
    await tester.pump();
    final enteringFrom = tester.getTopLeft(close).dx;
    await tester.pump(const Duration(milliseconds: 80));
    final beforeReverse = tester.getTopLeft(close);
    expect(beforeReverse.dx, lessThan(enteringFrom));
    await tester.tap(toggle);
    await tester.pump();
    expect(tester.getTopLeft(close), beforeReverse);
    expect(close.hitTestable(), findsNothing);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(toggle);
    await finishTransitions(tester);
    expect(close.hitTestable(), findsOneWidget);
    final list = find.byKey(const PageStorageKey('queue-list'));
    final scroll = tester.widget<ReorderableListView>(list).scrollController!;
    scroll.jumpTo(scroll.position.maxScrollExtent);
    final offset = scroll.offset;
    await tester.tap(find.byKey(const ValueKey('now-playing-entry')));
    await tester.tap(find.byKey(const ValueKey('now-playing-entry')));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 280));
    expect(list, findsOneWidget);
    expect(scroll.positions, hasLength(1));
    expect(scroll.offset, offset);
    await tester.tap(
      find.byKey(const ValueKey('now-playing-entry')).hitTestable(),
    );
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(NowPlayingPage), findsOneWidget);
    expect(
      find.descendant(of: find.byType(NowPlayingPage), matching: list),
      findsNothing,
    );
    final outgoingQueue =
        tester
                .widget<NowPlayingPage>(find.byType(NowPlayingPage))
                .supportingPanel!
            as SnapshotWidget;
    expect(outgoingQueue.controller.allowSnapshotting, isTrue);
    expect(list, findsOneWidget);
    expect(scroll.positions, hasLength(1));
    expect(close.hitTestable(), findsNothing);
    await finishTransitions(tester);
    expect(outgoingQueue.controller.allowSnapshotting, isFalse);
    expect(list, findsOneWidget);
    expect(scroll.positions, hasLength(1));
    expect(scroll.offset, offset);
    final firstTrack = find.byKey(const ValueKey('track-0'));
    tester.view.physicalSize = const Size(720, 560);
    await tester.pump();
    await tester.pump();
    final narrowStart = tester.getSize(firstTrack).width;
    await tester.pump(const Duration(milliseconds: 80));
    expect(tester.getSize(firstTrack).width, greaterThan(narrowStart));
    await finishTransitions(tester);
    expect(close.hitTestable(), findsOneWidget);
    expect(firstTrack, findsOneWidget);
    expect(firstTrack.hitTestable(), findsNothing);
    final contentBounds = tester.getRect(firstTrack);
    final leavingFrom = tester.getTopLeft(close).dx;
    await tester.tapAt(contentBounds.topLeft + const Offset(8, 8));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.getTopLeft(close).dx, greaterThan(leavingFrom));
    await finishTransitions(tester);
    expect(close, findsNothing);
    expect(firstTrack.hitTestable(), findsOneWidget);
    expect(tester.getRect(firstTrack), contentBounds);
    expect(tester.widget<IconButton>(toggle).focusNode?.hasFocus, isTrue);
    await tester.tap(toggle);
    await finishTransitions(tester);
    tester.view.physicalSize = const Size(1400, 800);
    await tester.pump();
    await tester.pump();
    final wideStart = tester.getSize(firstTrack).width;
    await tester.pump(const Duration(milliseconds: 80));
    expect(tester.getSize(firstTrack).width, lessThan(wideStart));
    await finishTransitions(tester);
    expect(firstTrack.hitTestable(), findsOneWidget);
    expect(close.hitTestable(), findsOneWidget);
    expect(scroll.positions, hasLength(1));
    expect(scroll.offset, 0);
    tester.view.physicalSize = const Size(720, 560);
    await finishTransitions(tester);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(reduceMotion: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(close, findsNothing);
    expect(tester.widget<IconButton>(toggle).focusNode?.hasFocus, isTrue);
    await tester.tap(toggle);
    await tester.pump();
    expect(close.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed library retry leaves the seek bar accessible', (
    tester,
  ) async {
    final backend = FakePlaybackBackend();
    final player = await pumpPlayer(
      tester,
      backend,
      catalog: const LibrarySnapshot(
        tracks: [
          TrackSummary(id: 1, sourceId: 1, path: 'a.flac', title: 'A'),
          TrackSummary(
            id: 2,
            sourceId: 1,
            path: 'b.flac',
            title: 'B',
            unplayable: true,
          ),
        ],
      ),
    );
    await tester.tap(find.byKey(const ValueKey('track-1')));
    await finishPlayback(tester, player);
    final row = find.byKey(const ValueKey('track-2'));
    final s = AppLocalizations.of(tester.element(row));
    await tester.tap(find.descendant(of: row, matching: find.text(s.retry)));
    await finishTransitions(tester);
    final message = find.descendant(
      of: find.byType(SnackBar),
      matching: find.text(s.audioPlaybackFailed),
    );
    expect(message, findsOneWidget);
    final play = find.byKey(const ValueKey('play-pause'));
    expect(
      tester.getBottomLeft(message).dy,
      lessThan(tester.getTopLeft(play).dy),
    );
    await tester.tap(find.byKey(const ValueKey('playback-seek')));
    await finishPlayback(tester, player);
    expect(backend.seeks, isNotEmpty);
    await tester.tap(find.byKey(const ValueKey('home-destination')));
    await finishTransitions(tester);
    expect(row, findsNothing);
    final retry = find.widgetWithText(SnackBarAction, s.retry);
    await tester.tap(retry);
    await finishTransitions(tester);
    expect(message, findsOneWidget);
    expect(retry.hitTestable(), findsOneWidget);
    expect(player.snapshot.track?.id, 1);
  });

  testWidgets('output error replaces a skip notice and retries immediately', (
    tester,
  ) async {
    var attempts = 0;
    final playback = await pumpPlayer(
      tester,
      null,
      factory: () async {
        final attempt = attempts++;
        return FakePlaybackBackend()
          ..onOpen = () async {
            if (attempt == 0) {
              throw const PlaybackBackendException(PlaybackFailure.missingFile);
            }
            if (attempt == 1) {
              throw const PlaybackBackendException(PlaybackFailure.output);
            }
          };
      },
    );
    await tester.tap(find.byKey(const ValueKey('track-0')));
    for (
      var step = 0;
      step < 40 && playback.snapshot.failure != PlaybackFailure.output;
      step++
    ) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 25));
    }
    await finishTransitions(tester);
    expect(playback.snapshot.failure, PlaybackFailure.output);
    final strings = AppLocalizations.of(
      tester.element(find.byKey(const ValueKey('play-pause'))),
    );
    final notice = find.byType(SnackBar);
    expect(
      find.descendant(
        of: notice,
        matching: find.text(strings.audioOutputFailed),
      ),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(of: notice, matching: find.byType(SnackBarAction)),
    );
    await finishPlayback(tester, playback);
    expect(playback.snapshot.phase, PlaybackPhase.playing);
    expect(playback.snapshot.track?.id, 1);
    expect(attempts, 3);
  });

  testWidgets(
    'locate a distant selection without changing playback or pulling either list during browsing',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final backend = FakePlaybackBackend();
      final playback = await pumpPlayer(tester, backend, trackCount: 4150);
      final session = tester
          .widget<ShizukuApp>(find.byType(ShizukuApp))
          .session!;
      Finder button(String name) => find.byKey(ValueKey(name));
      ScrollPosition position(String key) => tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byKey(PageStorageKey(key)),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position;
      var library = position('library-songs');
      library.jumpTo(library.maxScrollExtent * .65);
      await finishTransitions(tester);
      final visible = find
          .descendant(
            of: find.byKey(const PageStorageKey('library-songs')),
            matching: find.byType(ListTile),
          )
          .hitTestable();
      await tester.tap(visible.at(2));
      await finishPlayback(tester, playback);
      final trackId = playback.snapshot.track!.id!;
      expect(trackId, greaterThan(2000));
      expect(button('library-locate'), findsNothing);
      expect(session.canPrevious, isTrue);
      await tester.tap(button('open-queue'));
      await finishTransitions(tester);
      final entry = button('queue-entry-${session.snapshot.currentId}');
      expect(entry.hitTestable(), findsOneWidget);
      expect(button('queue-locate'), findsNothing);

      final queue = position('queue-list');
      final before = library.pixels;
      await tester.tap(button('favorites-destination'));
      await finishTransitions(tester);
      await tester.tap(button('library-destination'));
      await finishTransitions(tester);
      library = position('library-songs');
      expect(library.pixels, before);
      expect(button('track-$trackId').hitTestable(), findsOneWidget);
      expect(entry.hitTestable(), findsOneWidget);
      library.jumpTo(0);
      queue.jumpTo(queue.maxScrollExtent);
      await finishTransitions(tester);
      expect(button('queue-locate'), findsOneWidget);
      expect(button('library-locate'), findsOneWidget);
      await tester.tap(button('library-locate'));
      await finishTransitions(tester);
      expect(button('track-$trackId').hitTestable(), findsOneWidget);
      expect(button('library-locate'), findsNothing);
      expect(queue.pixels, queue.maxScrollExtent);
      await tester.tap(button('queue-locate'));
      await finishTransitions(tester);
      expect(entry.hitTestable(), findsOneWidget);
      expect(button('queue-locate'), findsNothing);
      expect(backend.opened, hasLength(1));
      expect(playback.snapshot.track!.id, trackId);
      session.clear();
      await finishTransitions(tester);
      expect(button('queue-locate'), findsNothing);
      library.jumpTo(0);
      await finishTransitions(tester);
      expect(button('library-locate'), findsOneWidget);
      await tester.tap(button('library-folders-tab'));
      await finishTransitions(tester);
      expect(button('library-locate'), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets('dragging either scrollbar skips offscreen tracks', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final playback = await pumpPlayer(
      tester,
      FakePlaybackBackend(),
      trackCount: 500,
    );
    await tester.tap(find.byKey(const ValueKey('track-0')));
    await finishPlayback(tester, playback);
    await tester.tap(find.byKey(const ValueKey('play-pause')));
    await tester.tap(find.byKey(const ValueKey('open-queue')));
    await tester.pumpAndSettle();

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    addTearDown(mouse.removePointer);
    for (final name in ['library-songs', 'queue-list']) {
      final list = find.byKey(PageStorageKey(name));
      final scroll = tester
          .state<ScrollableState>(
            find.descendant(of: list, matching: find.byType(Scrollable)).first,
          )
          .position;
      final rect = tester.getRect(list);
      final thumb = rect.topRight + const Offset(-6, 32);
      scroll.jumpTo(1);
      await tester.pump();
      await mouse.moveTo(thumb);
      await tester.pumpAndSettle();

      // Count new rows, including rows discarded before the frame is painted.
      var rows = 0;
      final previous = debugOnRebuildDirtyWidget;
      debugOnRebuildDirtyWidget = (element, builtOnce) {
        previous?.call(element, builtOnce);
        if (!builtOnce && element.widget is ListTile) rows++;
      };
      try {
        await mouse.down(thumb);
        await mouse.moveTo(rect.bottomRight - const Offset(3, 4));
        await tester.pump();
        expect(scroll.extentAfter, closeTo(0, .01), reason: name);
        await mouse.moveTo(thumb - const Offset(0, 8));
        await tester.pump();
        expect(scroll.extentBefore, closeTo(0, .01), reason: name);
      } finally {
        debugOnRebuildDirtyWidget = previous;
        await mouse.up();
      }
      expect(rows, lessThan(50), reason: name);
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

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

  testWidgets('a repeated collection error keeps retry reachable', (
    tester,
  ) async {
    final playback = await pumpPlayer(tester, FakePlaybackBackend());
    final session = tester.widget<ShizukuApp>(find.byType(ShizukuApp)).session!;
    const track = PlaybackTrack(id: 0, path: 'track.wav', title: 'Track');
    var attempts = 0;
    await session.playCollection(() async {
      if (++attempts < 3) throw StateError('catalog unavailable');
      return [track];
    }, selected: track);
    await tester.pumpAndSettle();
    final action = find.descendant(
      of: find.byType(SnackBar),
      matching: find.byType(SnackBarAction),
    );
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(action.hitTestable(), findsOneWidget);
    await tester.tap(action);
    await finishPlayback(tester, playback);
    expect(attempts, 3);
    expect(playback.snapshot.phase, PlaybackPhase.playing);
  });

  testWidgets('failure action reopens the selected source', (tester) async {
    var failed = true;
    final backends = <FakePlaybackBackend>[];
    final playback = await pumpPlayer(
      tester,
      null,
      factory: () async {
        final backend = FakePlaybackBackend()
          ..onOpen = () async {
            if (failed) {
              throw const PlaybackBackendException(PlaybackFailure.missingFile);
            }
          };
        backends.add(backend);
        return backend;
      },
    );
    await tester.tap(find.byKey(const ValueKey('track-0')));
    final session = tester.widget<ShizukuApp>(find.byType(ShizukuApp)).session!;
    for (var step = 0; step < 80 && !session.snapshot.exhausted; step++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 25));
    }
    expect(session.snapshot.exhausted, isTrue);
    expect(playback.snapshot.phase, PlaybackPhase.failed);
    expect(
      find.byKey(const ValueKey('play-pause')).hitTestable(),
      findsOneWidget,
    );
    failed = false;
    await tester.tap(find.byKey(const ValueKey('play-pause')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    for (
      var step = 0;
      step < 40 && playback.snapshot.phase != PlaybackPhase.playing;
      step++
    ) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(playback.snapshot.phase, PlaybackPhase.playing);
    expect(backends.last.opened, backends.first.opened);
  });
}

Future<PlaybackController> pumpPlayer(
  WidgetTester tester,
  FakePlaybackBackend? backend, {
  PlayerWindow? playerWindow,
  bool nativeRegions = false,
  Future<PlaybackBackend> Function()? factory,
  ListeningDetailsReader? detailsReader,
  ReadSongFile? readSongFile,
  int trackCount = 20,
  LibrarySnapshot? catalog,
  LibraryGateway? gateway,
}) async {
  final library = LibraryController(
    () async => gateway ?? _Gateway(trackCount, catalog),
  );
  final playback = PlaybackController(factory ?? () async => backend!);
  final window = WindowController(FakeWindowBackend());
  final listening = detailsReader == null
      ? null
      : ListeningController(playback, detailsReader, _Offsets());
  addTearDown(() async {
    if (detailsReader is _DetailsReader) detailsReader.completePending();
    await listening?.retire();
    listening?.dispose();
    await playback.retire();
    playback.dispose();
    await library.retire();
    library.dispose();
    await window.retire();
    window.dispose();
  });
  await library.initialize();
  final session = PlaybackSession(playback);
  addTearDown(session.dispose);
  final app = ShizukuApp(
    window: window,
    library: library,
    session: session,
    listening: listening,
    explorer: (_, {required select}) async => false,
    readSongFile: readSongFile ?? (_) async => null,
    nativeRegions: nativeRegions,
    selectFolder: () async => null,
  );
  await tester.pumpWidget(
    playerWindow == null
        ? app
        : PlayerWindowScope(notifier: playerWindow, child: app),
  );
  await finishTransitions(tester);
  return playback;
}

class _FormHost implements PlayerWindowHost {
  PlayerForm form = PlayerForm.regular;
  bool pinned = false;

  @override
  void changeForm(PlayerForm form, {required bool pinned}) {
    this.form = form;
    this.pinned = form == PlayerForm.mini && pinned;
  }

  @override
  void pinMini(bool pinned) => this.pinned = pinned;
}

class _PlaylistGateway extends _Gateway implements CollectionStore {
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

class _Gateway implements LibraryGateway {
  _Gateway(this.trackCount, this.catalog);
  final LibrarySnapshot? catalog;
  final int trackCount;

  @override
  Future<int?> reviewIssues() async => null;
  @override
  Future<void> retryTrack(int id) async {}
  @override
  Future<int> retryScanIssues(SourceSummary source, {String? path}) async => 0;

  @override
  Future<ScanIssuePage> scanIssues(int sourceId, {int page = 0}) async =>
      const ScanIssuePage.empty();

  @override
  Stream<void> get changes => const Stream.empty();
  @override
  Future<LibrarySnapshot> snapshot() async =>
      catalog ??
      LibrarySnapshot(
        tracks: List.generate(
          trackCount,
          (id) => TrackSummary(
            id: id,
            sourceId: 1,
            path: 'track-$id.flac',
            title: '星の航路 — 長い原曲名が途中で切れても操作できる $id',
            artist: 'Shizuku Fixture',
          ),
        ),
      );
  @override
  Future<void> importFolder(String path) async {}
  @override
  Future<void> removeSource(int sourceId) async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> close() async {}
}

Future<void> finishTransitions(WidgetTester tester) async {
  // Playback keeps a continuous wave ticker after finite UI transitions finish.
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

Future<void> finishPlayback(
  WidgetTester tester,
  PlaybackController playback,
) async {
  for (var step = 0; step < 40; step++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 25));
    if (playback.snapshot.phase != PlaybackPhase.loading) break;
  }
  await finishTransitions(tester);
  expect(playback.snapshot.phase, isNot(PlaybackPhase.loading));
}

class _DetailsReader implements ListeningDetailsReader {
  final requests = <String, Completer<ListeningDetails>>{};
  @override
  Future<ListeningDetails> read(PlaybackTrack track) =>
      (requests[track.path] = Completer<ListeningDetails>()).future;

  void completePending() {
    for (final request in requests.values) {
      if (!request.isCompleted) request.complete(const ListeningDetails());
    }
  }
}

class _Offsets implements LyricOffsetStore {
  @override
  Duration read(String path) => Duration.zero;
  @override
  bool save(String path, Duration offset) => true;
}
