import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/pages/now_playing_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/fake_playback_backend.dart';
import '../../../support/player_fixture.dart';

void main() {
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
      final libraryBounds = tester.getRect(viewport);
      final play = find.byKey(const ValueKey('play-pause'));
      final playY = tester.getCenter(play).dy;
      await tester.tapAt(visibleTrack.center);
      await finishTransitions(tester);
      expect(playback.snapshot.phase, PlaybackPhase.playing);
      expect(tester.getRect(viewport), libraryBounds);
      expect(tester.getCenter(play).dy, playY);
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
      expect(tester.getCenter(play).dy, playY);
      await tester.tap(play);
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
}
