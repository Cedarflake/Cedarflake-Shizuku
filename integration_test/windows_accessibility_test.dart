import 'dart:async';
import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:cedarflake_shizuku/app/presentation/explorer_actions.dart';
import 'package:cedarflake_shizuku/app/presentation/shizuku_app.dart';
import 'package:cedarflake_shizuku/app/window/player_window.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:cedarflake_shizuku/features/library/domain/personal_library.dart';
import 'package:cedarflake_shizuku/features/library/presentation/widgets/collection_tile.dart';
import 'package:cedarflake_shizuku/features/library/presentation/widgets/library_songs_view.dart';
import 'package:cedarflake_shizuku/features/playback/application/ports/playback_backend.dart';
import 'package:cedarflake_shizuku/features/settings/application/appearance_controller.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../test/features/settings/support/appearance_store.dart';
import '../test/support/fake_playback_backend.dart';
import '../test/support/fake_window_backend.dart';
import '../test/support/player_fixture.dart';
import 'support/windows_accessibility.dart';

void main() {
  if (!Platform.isWindows) return;
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late WindowsAccessibility native;
  setUpAll(() async {
    native = await WindowsAccessibility.connect();
  });
  testWidgets(
    'Windows reads songs, folders and playback actions after hovering and switching panels',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1180, 760);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final appearance = AppearanceController(MemoryAppearanceStore());
      addTearDown(appearance.dispose);
      final window = PlayerWindow(FakePlayerWindowHost());
      addTearDown(window.dispose);
      final ready = Completer<void>();
      final backend = FakePlaybackBackend()..onOpen = () => ready.future;
      final catalog = PlayerCatalog(0, _catalog());
      final play = await pumpPlayer(
        tester,
        backend,
        gateway: catalog,
        appearance: appearance,
        playerWindow: window,
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(48, 39));
      addTearDown(mouse.removePointer);
      Finder key(String name) => find.byKey(ValueKey(name)).hitTestable().first;
      Future<void> settle() async {
        for (int i = 0; i < 7; i++) {
          await tester.pump(const Duration(milliseconds: 65));
        }
      }

      Future<void> hover(Finder target) async {
        await mouse.moveTo(tester.getCenter(target));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 640));
        await tester.pump(const Duration(milliseconds: 180));
      }

      Future<void> clickTarget(Finder target, {bool hint = false}) async {
        if (hint) await hover(target);
        final loc = tester.getCenter(target);
        await mouse.moveTo(loc);
        await mouse.down(loc);
        await tester.pump(const Duration(milliseconds: 32));
        await mouse.up();
        await tester.pump();
        await settle();
      }

      Future<void> click(String name, {bool hint = false}) =>
          clickTarget(key(name), hint: hint);

      Future<void> dismiss() async {
        await mouse.moveTo(const Offset(4, 4));
        await tester.pump(const Duration(milliseconds: 220));
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await settle();
      }

      await settle();
      final labels = AppLocalizations.of(
        tester.element(key('library-folders-tab')),
      );
      native.verify('entry', 'Sound 1');
      try {
        await click('track-genre-1', hint: true);
        // The row combines the two names. Only the menu exposes Jazz alone.
        native.verify('genre choices', 'Jazz\n');
        await dismiss();
        native.verify('dismiss genre choices', 'Sound 1', absent: 'Jazz\n');
        await clickTarget(find.text('Sound 3').hitTestable().first);
        native.verify('opening file', labels.loadingTrack);
      } finally {
        ready.complete();
        await finishPlayback(tester, play);
      }
      native.verify('songs', 'Sound 3', absent: labels.loadingTrack);
      await hover(key('playback-seek'));
      backend.events.add(const PlaybackUpdate(playing: false, buffering: true));
      await settle();
      native.verify('waiting for audio', labels.bufferingTrack);
      backend.events.add(const PlaybackUpdate(playing: true, buffering: false));
      await settle();
      native.verify(
        'progress restored',
        'Sound 3',
        absent: labels.bufferingTrack,
      );
      await click('library-folders-tab');
      native.verify('folders', 'Test Music');
      await hover(key('source-menu-1'));
      native.verify('tooltip', labels.sourceActions);
      await click('source-menu-1');
      native.verify('menu', labels.scanAgain);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle();
      await click('source-problems-1', hint: true);
      native.verify('issues', labels.seeScanIssues, absent: labels.scanAgain);
      await dismiss();
      await click('source-menu-3', hint: true);
      native.verify(
        'offline source',
        labels.locateSource,
        absent: labels.seeScanIssues,
      );
      await dismiss();
      await click('source-1', hint: true);
      native.verify('mixed', 'Sound 1', absent: labels.scanAgain);
      await hover(key('track-menu-1'));
      native.verify('song actions', labels.trackActions);
      final songs = find.byType(LibrarySongsView).hitTestable();
      await tester.drag(songs, const Offset(0, -865));
      await settle();
      native.verify('scrolled songs', 'Test Music', absent: 'Sound 1\n');
      await click('collection-subfolders', hint: true);
      native.verify('subfolders', 'Nested');
      final nested = find.text('Nested').hitTestable().first;
      await hover(nested);
      native.verify('subfolder actions', labels.openInFileManager);
      await hover(find.byTooltip(labels.openInFileManager).hitTestable().first);
      native.verify('subfolder Explorer hint', 'Nested');
      await clickTarget(nested);
      native.verify('leaf', 'Another title');
      await click('collection-back');
      await click('collection-back');
      await click('source-2', hint: true);
      native.verify('parents', 'Inside');
      await clickTarget(
        find.byType(FolderTile).hitTestable().first,
        hint: true,
      );
      native.verify('nested', 'Subtitle');
      await click('library-songs-tab');
      await click('library-folders-tab');
      native.verify('reopen folders', labels.folders, absent: labels.scanAgain);
      await click('library-songs-tab');
      await click('open-queue', hint: true);
      native.verify('queue', labels.closeQueue);
      await click('close-queue', hint: true);
      await hover(key('library-sort'));
      native.verify(
        'queue-closed',
        labels.librarySort,
        absent: labels.closeQueue,
      );
      await click('library-sort');
      native.verify('sort', labels.ascending);
      await dismiss();
      await click('library-search-menu', hint: true);
      native.verify('filter', labels.searchHere);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle();
      final app = tester.widget<ShizukuApp>(find.byType(ShizukuApp));
      await click('home-destination');
      await hover(key('track-menu-3'));
      native.verify('recent track menu hint', labels.trackActions);
      final old = catalog.value;
      catalog.value = LibrarySnapshot(
        sources: old.sources,
        tracks: old.tracks,
        history: {...old.history, 3: (lastPlayed: 4, plays: 2)},
        personal: old.personal,
      );
      await app.library!.refresh();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 64));
      native.verify('recent tracks moving', 'Sound 2');
      await settle();
      native.verify('recent tracks settled', 'Sound 1');
      // Both the overview and its compact Recent Added tab open the same
      // album, but publish different semantic subtrees during the transition.
      final recentAlbum = find.widgetWithText(CollectionTile, 'New record');
      await clickTarget(recentAlbum.hitTestable(), hint: true);
      native.verify('recently added album from Home', 'Recently imported');
      await click('collection-back');
      native.verify(
        'return to Home after opening a recent album',
        labels.recentAdded,
        absent: 'Recently imported',
      );
      await click('open-queue');
      tester.view.physicalSize = const Size(1130, 760);
      await settle();
      final recentAddedTab = find.widgetWithText(Tab, labels.recentAdded);
      if (recentAddedTab.hitTestable().evaluate().isNotEmpty) {
        await clickTarget(recentAddedTab.hitTestable());
      }
      await clickTarget(recentAlbum.hitTestable(), hint: true);
      native.verify('recently added album with the queue', 'Recently imported');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle();
      // The explicit Back action is always reachable; keyboard Escape may
      // first dismiss a transient menu or the compact queue.
      if (find
          .byKey(const ValueKey('collection-back'))
          .hitTestable()
          .evaluate()
          .isNotEmpty) {
        await click('collection-back');
      }
      tester.view.physicalSize = const Size(1180, 760);
      await settle();
      if (find
          .byKey(const ValueKey('close-queue'))
          .hitTestable()
          .evaluate()
          .isNotEmpty) {
        await click('close-queue');
      }
      await click('favorites-destination');
      native.verify('favorite songs', labels.likedSongs);
      await click('open-queue');
      await hover(key('favorites-albums'));
      for (final width in [1010.0, 900.0, 820.0, 980.0, 840.0, 1180.0]) {
        tester.view.physicalSize = Size(width, 760);
        await tester.pump(const Duration(milliseconds: 24));
      }
      await settle();
      native.verify(
        'favorites after resizing with the queue',
        labels.savedAlbums,
      );
      await click('favorites-albums');
      final savedAlbum = find.byType(CollectionTile).hitTestable().first;
      await clickTarget(savedAlbum);
      native.verify('saved album detail with the queue', 'Sound 1');
      tester.view.physicalSize = const Size(930, 760);
      await tester.pump(const Duration(milliseconds: 32));
      tester.view.physicalSize = const Size(1180, 760);
      await settle();
      await click('collection-back');
      native.verify(
        'return to favorite albums with the queue',
        labels.savedAlbums,
      );
      final queueMenu = find
          .byWidgetPredicate((widget) {
            final value = widget.key;
            return value is ValueKey<String> &&
                value.value.startsWith('queue-menu-');
          })
          .hitTestable()
          .first;
      await clickTarget(queueMenu, hint: true);
      native.verify('queue row menu', labels.songInformation);
      await dismiss();
      native.verify(
        'queue row menu closed',
        labels.savedAlbums,
        absent: labels.songInformation,
      );
      await click('close-queue');
      await click('playlists-destination');
      await click('playlist-1');
      await click('playlist-menu');
      native.verify('playlist menu', labels.editPlaylist);
      await clickTarget(find.text(labels.editPlaylist).hitTestable().first);
      native.verify('edit playlist dialog', labels.editPlaylist);
      await dismiss();
      await click('settings');
      native.verify(
        'open settings',
        labels.settingsCategories,
        absent: labels.recentPlayed,
      );
      await click('settings-appearance');
      native.verify(
        'settings',
        labels.r7LyricStyle,
        absent: labels.recentPlayed,
      );
      await click('interface-font');
      native.verify('interface font', labels.r7FontSimsun);
      await dismiss();
      await clickTarget(find.text(labels.r7LyricStyle).hitTestable().first);
      native.verify('style dialog', labels.r7ResetLyricStyle);
      await clickTarget(find.text(labels.done).hitTestable().first);
      native.verify(
        'return to settings',
        labels.r7LyricStyle,
        absent: labels.r7ResetLyricStyle,
      );
      await click('library-destination');
      native.verify('return', 'Sound 1', absent: labels.r7LyricStyle);
      await click('playback-rate', hint: true);
      native.verify('rate', labels.resetPlaybackRate);
      await dismiss();
      tester.view.physicalSize = const Size(800, 600);
      await settle();
      await click('playback-more', hint: true);
      native.verify('compact controls', labels.r8Equalizer);
      await dismiss();
      await click('volume-settings', hint: true);
      native.verify('volume', labels.mute);
      await dismiss();
      tester.view.physicalSize = const Size(1180, 760);
      await settle();
      await click('now-playing-entry');
      await tester.tap(
        find.byType(SelectionArea).hitTestable().first,
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await settle();
      expect(find.text(labels.copySongInfo).hitTestable(), findsOneWidget);
      native.verify('song context menu', labels.copySongInfo);
      await dismiss();
      await click('fullscreen-player');
      native.verify('fullscreen', labels.r7ExitFullscreen);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle();
      await click('mini-player');
      tester.view.physicalSize = const Size(368, 177);
      await settle();
      await mouse.moveTo(const Offset(250, 65));
      await settle();
      native.verify('mini player', labels.r7ShowVolume);
      await click('mini-volume', hint: true);
      native.verify('mini volume', labels.r7ShowTransport);
      await click('mini-restore');
      tester.view.physicalSize = const Size(1180, 760);
      await settle();
      native.verify(
        'normal view',
        labels.r7MiniPlayer,
        absent: labels.r7ShowTransport,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      debugPrint('Windows accessibility traversal complete');
    },
  );
}

// Exercise asynchronous browsing, including direct tracks, subfolders and an
// unavailable source. No user files or audio devices are required.
LibrarySnapshot _catalog() {
  final root = p.absolute('Test Music');
  final other = p.absolute('Test Others');
  return LibrarySnapshot(
    personal: const PersonalLibrary(
      liked: {1, 3},
      savedAlbumTracks: {1, 2},
      playlists: [
        Playlist(
          id: 1,
          name: 'Test Playlist',
          description: '',
          trackIds: [1, 3],
          revision: 1,
          customCover: false,
        ),
      ],
    ),
    history: const {
      1: (lastPlayed: 3, plays: 1),
      3: (lastPlayed: 2, plays: 1),
      2: (lastPlayed: 1, plays: 1),
    },
    sources: [
      SourceSummary(
        id: 1,
        path: root,
        state: SourceScanState.complete,
        hasIssues: true,
        missingCount: 1,
      ),
      SourceSummary(id: 2, path: other, state: SourceScanState.complete),
      SourceSummary(
        id: 3,
        path: p.absolute('Offline'),
        state: SourceScanState.unavailable,
      ),
    ],
    tracks: [
      for (int i = 1; i <= 124; i++)
        TrackSummary(
          id: i,
          sourceId: 1,
          path: p.join(root, '$i.wav'),
          title: 'Sound $i',
          artist: 'Artist',
          album: 'Album',
          genre: i == 1 ? 'Jazz; Ambient' : null,
          durationMs: 144000,
        ),
      TrackSummary(
        id: 125,
        sourceId: 1,
        path: p.join(root, 'Nested', '125.wav'),
        title: 'Another title',
        durationMs: 123000,
      ),
      for (int i = 127; i < 4150; i++)
        TrackSummary(
          id: i,
          sourceId: 2,
          path: p.join(other, 'Inside', '$i.wav'),
          title: 'Zed $i',
          durationMs: 123000,
        ),
      TrackSummary(
        id: 4150,
        sourceId: 2,
        path: p.join(other, 'Inside', '4150.wav'),
        title: 'Recently imported',
        artist: 'Test Artist',
        album: 'New record',
        durationMs: 123000,
      ),
      TrackSummary(
        id: 126,
        sourceId: 2,
        path: p.join(other, 'Inside', '126.wav'),
        title: 'Subtitle',
        durationMs: 123000,
      ),
    ],
  );
}
