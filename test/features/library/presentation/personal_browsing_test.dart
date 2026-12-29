import 'package:cedarflake_shizuku/app/presentation/shizuku_app.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:cedarflake_shizuku/features/library/domain/personal_library.dart';
import 'package:cedarflake_shizuku/features/library/presentation/widgets/collection_tile.dart';
import 'package:cedarflake_shizuku/features/library/presentation/widgets/record_artwork.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/widgets/track_artwork.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/browser_fixture.dart';
import '../../../support/desktop_semantics_binding.dart';
import '../../../support/fake_playback_backend.dart';
import '../../../support/player_fixture.dart'
    show finishPlayback, finishTransitions, pumpPlayer;

Finder _item(String name) => find.byKey(ValueKey(name));

const _recentIds = [9, 3, 7, 2, 4, 8, 6];

LibrarySnapshot _catalog({bool coverFixture = false}) => LibrarySnapshot(
  tracks: [
    for (int id = 1; id <= 48; id++)
      TrackSummary(
        id: id,
        sourceId: 1,
        path: 'song-$id.flac',
        title: 'Track $id',
        album: id >= 47 ? 'Summer' : 'Winter $id',
        artworkPath: coverFixture
            ? switch (id) {
                47 || 48 => 'test/fixtures/audio_metadata/cover.png',
                45 => 'assets/branding/shizuku.png',
                _ => null,
              }
            : null,
        genre: switch (id) {
          1 || 9 => 'House; R&B/Soul; house',
          2 => ' House ',
          29 => 'R&B/Soul',
          7 => ' ; ',
          _ => null,
        },
        missing: id == 5,
      ),
  ],
  history: {
    for (final id in _recentIds.indexed)
      id.$2: (lastPlayed: 100 - id.$1, plays: 1),
  },
  personal: PersonalLibrary(
    liked: const {9, 2, 7},
    savedAlbumTracks: const {47, 48},
    playlists: [
      Playlist(
        id: 1,
        revision: 1,
        name: 'Mix',
        description: '',
        customCover: false,
        trackIds: [for (int i = 48; i > 0; i--) i],
      ),
    ],
  ),
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await finishTransitions(tester);
  final session = tester.widget<ShizukuApp>(find.byType(ShizukuApp)).session!;
  await finishPlayback(tester, session.playback);
}

Future<List<FakePlaybackBackend>> _pump(
  WidgetTester tester,
  Size size, {
  BrowserGateway? gateway,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final players = <FakePlaybackBackend>[];
  await pumpPlayer(
    tester,
    null,
    gateway: gateway,
    catalog: gateway == null ? _catalog() : null,
    factory: () async {
      final next = FakePlaybackBackend();
      players.add(next);
      return next;
    },
  );
  return players;
}

void main() {
  DesktopSemanticsBinding();

  testWidgets('first history entry leaves Escape with the open search menu', (
    tester,
  ) async {
    final catalog = browserSnapshot(SourceScanState.complete);
    final gateway = BrowserGateway(catalog);
    final library = await pumpLibrary(tester, gateway);
    await tester.tap(_item('home-destination'));
    await tester.pumpAndSettle();
    final trigger = _item('library-search-menu');
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(trigger));
    await mouse.down(tester.getCenter(trigger));
    await mouse.up();
    await tester.pumpAndSettle();
    final choice = _item('search-songs').hitTestable();
    expect(choice, findsOneWidget);

    final id = catalog.tracks.single.id;
    gateway.value = LibrarySnapshot(
      sources: catalog.sources,
      tracks: catalog.tracks,
      history: {id: (lastPlayed: 100, plays: 1)},
    );
    await library.refresh();
    await tester.pumpAndSettle();
    expect(_item('track-$id'), findsOneWidget);
    expect(choice, findsOneWidget);
    // Returning to the trigger used to put its tooltip ahead of the open
    // menu in the Escape handler chain.
    await mouse.moveTo(const Offset(8, 7));
    await tester.pumpAndSettle();
    await mouse.moveTo(tester.getCenter(trigger));
    await tester.pumpAndSettle();
    final hint = AppLocalizations.of(tester.element(trigger)).filterSearch;
    expect(tester.getSemantics(trigger).getSemanticsData().tooltip, hint);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(choice, findsNothing);
    expect(tester.getSemantics(trigger).getSemanticsData().tooltip, isNotEmpty);
    await mouse.removePointer();
  });

  testWidgets(
    'refreshing a search suspends actions and retains surviving selections',
    (tester) async {
      final tracks = [
        for (var id = 1; id <= 512; id++)
          TrackSummary(
            id: id,
            sourceId: 1,
            path: '/songs/$id.wav',
            title: 'Tone ${id.toString().padLeft(3, '0')}',
          ),
      ];
      final gateway = BrowserGateway(
        LibrarySnapshot(tracks: tracks.sublist(0, 4)),
      );
      final library = await pumpLibrary(tester, gateway);
      await tester.enterText(find.byType(EditableText), 'Tone');
      await tester.pumpAndSettle();
      final first = _item('track-choice-1');
      final s = AppLocalizations.of(tester.element(first));
      await tester.tap(_item('track-choice-2'));
      await tester.pumpAndSettle();
      await tester.tap(first);
      await tester.pumpAndSettle();
      expect(find.text(s.songsSelected(2)), findsOneWidget);

      // Supersede a worker query before it publishes its result.
      gateway.value = LibrarySnapshot(tracks: tracks);
      await library.refresh();
      await tester.pump();
      expect(first, findsOneWidget);
      expect(first.hitTestable(), findsNothing);
      expect(_item('library-search-menu').hitTestable(), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);

      gateway.value = LibrarySnapshot(
        tracks: [tracks[0], tracks[2], tracks[3]],
      );
      await library.refresh();
      await tester.pumpAndSettle();
      expect(first.hitTestable(), findsOneWidget);
      expect(find.text(s.songsSelected(1)), findsOneWidget);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.tap(_item('track-4'));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(find.text(s.songsSelected(3)), findsOneWidget);
    },
  );

  testWidgets(
    'artwork and keyboard selection play next in visible order, skipping unavailable songs',
    (tester) async {
      final players = await _pump(tester, const Size(1080, 860));
      Iterable<String> opened() => players.expand((p) => p.opened);
      final session = tester
          .widget<ShizukuApp>(find.byType(ShizukuApp))
          .session!;
      final s = AppLocalizations.of(tester.element(_item('track-1')));
      await _tap(tester, _item('track-2'));
      await _tap(tester, _item('track-choice-6'));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await _tap(tester, _item('track-3'));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await _tap(tester, _item('track-1'));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      expect(find.text(s.songsSelected(5)), findsOneWidget);
      expect(opened(), ['song-2.flac']);
      await _tap(tester, _item('track-menu-4'));
      await _tap(tester, find.text(s.playNext).hitTestable());
      expect(session.snapshot.entries.take(7).map((e) => e.track.id), [
        1,
        2,
        1,
        3,
        4,
        6,
        3,
      ]);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(find.text(s.songsSelected(48)), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await finishTransitions(tester);
      expect(find.text(s.songsSelected(48)), findsNothing);
      await _tap(tester, _item('track-4'));
      expect(opened().last, 'song-4.flac');
      expect(session.snapshot.entries.length, 47);
    },
  );

  testWidgets(
    'cancelled sleeve gestures and motion changes keep the chosen album',
    (tester) async {
      await _pump(tester, const Size(1100, 760));
      await _tap(tester, _item('library-albums-tab'));
      final sleeve = _item('record-sleeve');
      final title = _item('record-title');
      String current() => tester
          .widget<Text>(find.descendant(of: title, matching: find.byType(Text)))
          .data!;
      final first = current();
      final gesture = await tester.startGesture(tester.getCenter(sleeve));
      await gesture.moveBy(const Offset(-28, 0));
      await gesture.moveBy(const Offset(-50, 0));
      await tester.pump();
      await gesture.cancel();
      await tester.pumpAndSettle();
      expect(current(), first);

      // A second pointer turns the record before the first drag finishes.
      final interrupted = await tester.startGesture(tester.getCenter(sleeve));
      await interrupted.moveBy(const Offset(-30, 0));
      await tester.pump();
      await tester.tap(_item('next-album'));
      await tester.pump();
      final chosen = current();
      expect(chosen, isNot(first));
      await interrupted.moveBy(const Offset(-60, 0));
      await interrupted.up();
      await tester.pumpAndSettle();
      expect(current(), chosen);
      await _tap(tester, _item('previous-album'));
      expect(current(), first);

      await tester.drag(sleeve, const Offset(-100, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 65));
      final next = current();
      expect(next, isNot(first));
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      for (final reduce in [true, false]) {
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            FakeAccessibilityFeatures(reduceMotion: reduce);
        await tester.pumpAndSettle();
        expect(current(), next);
      }
      await _tap(tester, _item('previous-album'));
      expect(current(), first);
      await _tap(tester, _item('library-songs-tab'));
      expect(_item('track-1').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets('the returning cover follows Home reflow with the queue open', (
    tester,
  ) async {
    await _pump(tester, const Size(1370, 760));
    await _tap(tester, _item('track-1'));
    await _tap(tester, _item('home-destination'));
    await _tap(tester, _item('open-queue'));
    final tile = find.widgetWithText(CollectionTile, 'Summer');
    await _tap(tester, tile);
    tester.view.physicalSize = const Size(1144, 760);
    await finishTransitions(tester);

    // The covered Home route starts its two-column reflow on pop.
    final back = _item('collection-back');
    final route = ModalRoute.of(tester.element(back))!;
    final frame = route.reverseTransitionDuration ~/ 20;
    await tester.tap(back);
    await tester.pump();
    for (var i = 1; i < 20; i++) {
      await tester.pump(frame);
    }
    final shuttle = _item('album-cover-flight');
    expect(shuttle, findsOneWidget);
    final before = tester.getRect(shuttle);
    await finishTransitions(tester);
    final after = tester.getRect(
      find.descendant(of: tile, matching: find.byType(Hero)),
    );
    expect((after.center - before.center).distance, lessThan(4));
    expect((after.width - before.width).abs(), lessThan(4));
    expect(_item('close-queue'), findsOneWidget);
  });

  testWidgets('album artwork and card share each frame of the surface tint', (
    tester,
  ) async {
    await _pump(tester, const Size(1180, 760));
    await _tap(tester, _item('home-destination'));
    await _tap(tester, find.widgetWithText(CollectionTile, 'Summer'));

    Color paperColor() {
      final paper = tester.widget<RecordPaper>(find.byType(RecordPaper));
      final material = paper.child as Material;
      expect(material.color, paper.color);
      expect(material.animationDuration, Duration.zero);
      final artwork = tester.element(find.byType(RecordArtwork));
      expect(artwork.getInheritedWidgetOfExactType<RecordPaper>(), same(paper));
      return paper.color;
    }

    final before = paperColor();
    await tester.tap(_item('next-album'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 110));
    final mid = paperColor();
    expect(mid, isNot(before));

    await tester.tap(_item('previous-album'));
    await tester.pump();
    expect(paperColor(), mid);
    await finishTransitions(tester);
    expect(paperColor(), before);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rapid album turns skip intermediate cover requests', (
    tester,
  ) async {
    await _pump(
      tester,
      const Size(1180, 760),
      gateway: BrowserGateway(_catalog(coverFixture: true)),
    );
    await _tap(tester, _item('home-destination'));
    await _tap(tester, find.widgetWithText(CollectionTile, 'Summer'));
    Set<String?> coverPaths() => tester
        .widgetList<TrackArtwork>(
          find.descendant(
            of: find.byType(RecordArtwork),
            matching: find.byType(TrackArtwork),
          ),
        )
        .map((cover) => cover.path)
        .toSet();

    expect(
      tester.widget<RecordArtwork>(find.byType(RecordArtwork)).album.artwork,
      'test/fixtures/audio_metadata/cover.png',
    );
    final initial = coverPaths();
    expect(initial, {'test/fixtures/audio_metadata/cover.png'});
    await tester.tap(_item('next-album'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    expect(find.text('Winter 46'), findsOneWidget);
    expect(coverPaths(), initial);

    await tester.tap(_item('next-album'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    expect(find.text('Winter 45'), findsOneWidget);
    expect(coverPaths(), initial);
    await tester.pump(const Duration(milliseconds: 50));
    expect(coverPaths(), {'assets/branding/shizuku.png'});
    await finishTransitions(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'album details return to their original section across layout changes',
    (tester) async {
      await _pump(tester, const Size(1100, 760));
      final s = AppLocalizations.of(tester.element(_item('home-destination')));
      final album = find.text('Summer').hitTestable();
      await _tap(tester, _item('home-destination'));
      await _tap(tester, album);
      expect(_item('track-48').hitTestable(), findsOneWidget);
      tester.view.physicalSize = const Size(760, 760);
      await finishTransitions(tester);
      await _tap(tester, find.byTooltip(s.goBack));
      expect(album, findsOneWidget);
      for (final width in [1100, 760, 1100, 760]) {
        tester.view.physicalSize = Size(width.toDouble(), 760);
        await tester.pump(const Duration(milliseconds: 40));
      }
      await finishTransitions(tester);
      expect(album, findsOneWidget);
      await _tap(tester, _item('favorites-destination'));
      await _tap(tester, _item('favorites-albums'));
      await _tap(tester, album);
      expect(_item('track-47').hitTestable(), findsOneWidget);
      await _tap(tester, find.byTooltip(s.goBack));
      expect(album, findsOneWidget);
      expect(_item('track-9').hitTestable(), findsNothing);
    },
  );

  testWidgets(
    'genre links isolate menu and selection actions and restore the scrolled song',
    (tester) async {
      final players = await _pump(tester, const Size(1180, 760));
      final multi = _item('track-genre-1');
      final single = _item('track-genre-2');
      final s = AppLocalizations.of(tester.element(multi));
      final back = _item('collection-back');
      final choice = find.text('R&B/Soul').hitTestable();
      for (final link in [single, multi, _item('track-album-2')]) {
        final target = find.descendant(of: link, matching: find.byType(Text));
        expect(
          tester.getSemantics(target),
          isSemantics(isButton: true, hasTapAction: true),
        );
      }
      await _tap(tester, multi);
      expect(choice, findsOneWidget);
      expect(find.byType(MenuItemButton).hitTestable(), findsNWidgets(2));
      // Dismissing over a different song must not start that song.
      await _tap(tester, find.text('Track 2').hitTestable());
      expect(choice, findsNothing);
      expect(players, isEmpty);

      // Arrow keys must stay in the menu, and Escape must return to its trigger.
      Future<void> key(LogicalKeyboardKey key) async {
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
      }

      await _tap(tester, multi);
      await key(LogicalKeyboardKey.arrowDown);
      await key(LogicalKeyboardKey.escape);
      expect(choice, findsNothing);
      await key(LogicalKeyboardKey.enter);
      expect(choice, findsOneWidget);
      await key(LogicalKeyboardKey.arrowDown);
      await key(LogicalKeyboardKey.enter);
      expect(_item('track-29').hitTestable(), findsOneWidget);
      expect(_item('track-2'), findsNothing);
      await _tap(tester, back);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await _tap(tester, multi);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await _tap(tester, single);
      expect(find.text(s.songsSelected(2)), findsOneWidget);
      expect(choice, findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await finishTransitions(tester);
      await _tap(tester, single);
      expect(back, findsOneWidget);
      expect(_item('track-1'), findsOneWidget);
      expect(_item('track-9'), findsOneWidget);
      expect(_item('track-3'), findsNothing);
      await _tap(tester, back);

      final scroll = Scrollable.of(tester.element(single)).position;
      scroll.jumpTo(1010);
      await tester.pumpAndSettle();
      final unknown = _item('track-genre-18').hitTestable();
      final at = tester.getCenter(unknown);
      await _tap(tester, unknown);
      expect(find.text(s.unknownGenre), findsOneWidget);
      expect(find.text(s.groupCount(44)), findsOneWidget);
      final group = Scrollable.of(tester.element(_item('track-10'))).position;
      group.jumpTo(group.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(_item('track-7').hitTestable(), findsOneWidget);
      expect(_item('track-2'), findsNothing);
      await _tap(tester, back);
      expect(tester.getCenter(unknown), at);
      expect(players, isEmpty);
    },
  );

  testWidgets(
    'a genre from liked songs opens the whole group without replacing the queue or Songs location',
    (tester) async {
      final players = await _pump(tester, const Size(1180, 760));
      final session = tester
          .widget<ShizukuApp>(find.byType(ShizukuApp))
          .session!;
      await _tap(tester, _item('track-album-1'));
      expect(_item('record-title'), findsOneWidget);
      await _tap(tester, _item('favorites-destination'));
      await _tap(tester, find.text('Track 2').hitTestable());
      final queue = session.snapshot.entries;
      final entry = session.snapshot.currentId;
      await _tap(tester, _item('track-genre-9'));
      await _tap(tester, find.text('R&B/Soul').hitTestable());
      await finishTransitions(tester);
      expect(_item('track-29').hitTestable(), findsOneWidget);
      expect(_item('track-9').hitTestable(), findsOneWidget);
      expect(_item('track-2').hitTestable(), findsNothing);
      expect(session.snapshot.entries, same(queue));
      expect(session.snapshot.currentId, entry);
      expect(players, hasLength(1));
      await _tap(tester, _item('collection-play'));
      expect(session.snapshot.entries.map((e) => e.track.id), [1, 29, 9]);
      await _tap(tester, _item('collection-back'));
      expect(_item('track-genre-9').hitTestable(), findsOneWidget);
      await _tap(tester, _item('library-destination'));
      expect(_item('record-title'), findsOneWidget);
    },
  );

  testWidgets(
    'Recently played keeps the promoted song tappable and preserves the captured queue',
    (tester) async {
      final catalog = _catalog();
      final gateway = BrowserGateway(catalog);
      await _pump(tester, const Size(1100, 760), gateway: gateway);
      await _tap(tester, _item('home-destination'));
      final promoted = _item('track-3');
      final prior = _item('track-9');
      await _tap(tester, promoted);
      final app = tester.widget<ShizukuApp>(find.byType(ShizukuApp));
      final session = app.session!;
      Iterable<int?> queue() => session.snapshot.entries.map((e) => e.track.id);
      final top = tester.getCenter(prior);
      final second = tester.getCenter(promoted);
      final element = promoted.evaluate().single;

      gateway.value = LibrarySnapshot(
        tracks: catalog.tracks,
        personal: catalog.personal,
        history: {...catalog.history, 3: (lastPlayed: 120, plays: 2)},
      );
      await app.library!.refresh();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 32));
      expect(promoted.evaluate().single, same(element));
      final moving = tester.getCenter(promoted);
      expect(moving.dy, inExclusiveRange(top.dy, second.dy));
      expect(tester.getCenter(prior).dy, inExclusiveRange(top.dy, second.dy));
      expect(queue(), _recentIds);

      await tester.tapAt(moving);
      await finishPlayback(tester, session.playback);
      expect(session.playback.snapshot.track?.id, 3);
      expect(queue(), [3, 9, ..._recentIds.skip(2)]);
      expect(tester.getCenter(promoted), top);
      expect(tester.getCenter(prior), second);
    },
  );

  testWidgets(
    'Home scrolls recent songs and albums independently across tab switches',
    (tester) async {
      await _pump(tester, const Size(1100, 640));
      await _tap(tester, _item('track-1'));
      await _tap(tester, _item('home-destination'));
      final s = AppLocalizations.of(tester.element(_item('home-resume')));
      final recent = find.byKey(const PageStorageKey('home-recent'));
      final added = find.byKey(const PageStorageKey('home-added'));
      final oldestAlbum = find.descendant(
        of: added,
        matching: find.text('Winter 1'),
      );
      Future<void> scrollToEnd(Finder section) async {
        final position = tester
            .state<ScrollableState>(
              find
                  .descendant(of: section, matching: find.byType(Scrollable))
                  .first,
            )
            .position;
        position.jumpTo(position.maxScrollExtent);
        await finishTransitions(tester);
      }

      await scrollToEnd(recent);
      expect(_item('track-9').hitTestable(), findsNothing);
      expect(find.text('Summer').hitTestable(), findsOneWidget);
      await scrollToEnd(added);
      for (final width in [1920, 1520, 1100]) {
        tester.view.physicalSize = Size(width.toDouble(), 640);
        await finishTransitions(tester);
        expect(oldestAlbum.hitTestable(), findsOneWidget);
      }
      expect(_item('track-8').hitTestable(), findsOneWidget);
      expect(_item('home-resume').hitTestable(), findsOneWidget);
      expect(find.text(s.recentPlayed).hitTestable(), findsOneWidget);
      expect(find.text(s.recentAdded).hitTestable(), findsOneWidget);

      tester.view.physicalSize = const Size(760, 640);
      await finishTransitions(tester);
      expect(_item('track-8').hitTestable(), findsOneWidget);
      await _tap(tester, find.widgetWithText(Tab, s.recentAdded));
      expect(find.text('Summer').hitTestable(), findsNothing);
      await scrollToEnd(added);
      await _tap(tester, find.widgetWithText(Tab, s.recentPlayed));
      expect(_item('track-8').hitTestable(), findsOneWidget);
      await _tap(tester, _item('track-8'));
      final session = tester
          .widget<ShizukuApp>(find.byType(ShizukuApp))
          .session!;
      expect(session.playback.snapshot.track?.id, 8);
      expect(
        session.snapshot.entries.map((entry) => entry.track.id),
        _recentIds,
      );
      await _tap(tester, find.widgetWithText(Tab, s.recentAdded));
      expect(oldestAlbum.hitTestable(), findsOneWidget);
    },
  );

  testWidgets(
    'switching favorite panels only presents the controls of the active source',
    (tester) async {
      final players = await _pump(tester, const Size(1100, 760));
      final session = tester
          .widget<ShizukuApp>(find.byType(ShizukuApp))
          .session!;
      final play = _item('collection-play').hitTestable();
      await _tap(tester, _item('favorites-destination'));
      await _tap(tester, _item('track-2'));
      final liked = session.snapshot.entries;
      final occurrence = session.snapshot.currentId;
      await _tap(tester, play);
      expect(session.playback.snapshot.playWhenReady, isFalse);
      await tester.tap(_item('favorites-albums'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 96));
      await tester.tap(_item('favorites-songs'));
      await finishTransitions(tester);
      await _tap(tester, play);
      expect(session.snapshot.entries, same(liked));
      expect(session.snapshot.currentId, occurrence);
      expect(players, hasLength(1));
      expect(session.playback.snapshot.playWhenReady, isTrue);

      await _tap(tester, _item('favorites-albums'));
      expect(session.snapshot.entries, same(liked));
      expect(players, hasLength(1));
      await _tap(tester, play);
      expect(session.snapshot.entries.map((e) => e.track.id), [47, 48]);
      await _tap(tester, _item('favorites-songs'));
      await _tap(tester, play);
      expect(session.snapshot.entries.map((e) => e.track.id), [9, 2, 7]);
      expect(session.currentIndex, 0);
    },
  );

  testWidgets(
    'Home, Favorites and playlist details capture their own order and locate the current song under the pinned header',
    (tester) async {
      final players = await _pump(tester, const Size(840, 680));
      Iterable<String> opened() => players.expand((p) => p.opened);
      final session = tester
          .widget<ShizukuApp>(find.byType(ShizukuApp))
          .session!;
      Iterable<int?> ids() => session.snapshot.entries.map((e) => e.track.id);
      await _tap(tester, _item('home-destination'));
      await _tap(tester, _item('track-7'));
      expect(ids(), _recentIds);
      await _tap(tester, _item('home-resume'));
      expect(session.playback.snapshot.playWhenReady, isFalse);
      await _tap(tester, _item('favorites-destination'));
      expect(ids(), _recentIds);
      await _tap(tester, _item('track-2'));
      expect(ids(), [9, 2, 7]);
      await _tap(tester, _item('playlists-destination'));
      await _tap(tester, _item('playlist-1'));
      await _tap(tester, _item('track-48'));
      expect(ids().take(3), [48, 47, 46]);
      expect(_item('playlist-locate'), findsNothing);
      final position = Scrollable.of(tester.element(_item('track-48')))
          .position;
      position.jumpTo(position.maxScrollExtent);
      await finishTransitions(tester);
      await _tap(tester, _item('track-choice-1'));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await finishTransitions(tester);
      expect(_item('track-1').hitTestable(), findsOneWidget);
      final s = AppLocalizations.of(tester.element(_item('track-1')));
      await _tap(tester, find.byTooltip(s.goBack));
      expect(_item('playlist-1').hitTestable(), findsOneWidget);
      await _tap(tester, _item('playlist-1'));
      expect(_item('track-1').hitTestable(), findsOneWidget);
      expect(ids().take(3), [48, 47, 46]);
      await _tap(tester, _item('playlist-locate'));
      expect(_item('track-48').hitTestable(), findsOneWidget);
      final order = session.snapshot.entries;
      await _tap(tester, _item('collection-play'));
      expect(session.playback.snapshot.playWhenReady, isFalse);
      await _tap(tester, _item('collection-play'));
      expect(session.playback.snapshot.playWhenReady, isTrue);
      expect(session.snapshot.entries, same(order));
      expect(opened(), ['song-7.flac', 'song-2.flac', 'song-48.flac']);
    },
  );
}
