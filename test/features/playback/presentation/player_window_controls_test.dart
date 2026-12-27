import 'package:cedarflake_shizuku/app/window/player_window.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/pages/now_playing_page.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/motion/player_form_motion.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/widgets/track_artwork.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/desktop_semantics_binding.dart';
import '../../../support/fake_playback_backend.dart';
import '../../../support/fake_window_backend.dart';
import '../../../support/window_hit_testing.dart';
import '../../../support/player_fixture.dart';

void main() {
  DesktopSemanticsBinding();

  testWidgets('a delayed resize does not consume the player transition', (
    tester,
  ) async {
    final window = PlayerWindow(FakePlayerWindowHost());
    addTearDown(window.dispose);
    const cover = ValueKey('moving-cover');
    Widget example({bool reduced = false}) => MediaQuery(
      data: MediaQueryData(disableAnimations: reduced),
      child: PlayerWindowScope(
        notifier: window,
        child: const PlayerFormMotion(
          child: Center(
            child: PlayerPartTransition(
              PlayerPart.artwork,
              child: SizedBox.square(key: cover, dimension: 100),
            ),
          ),
        ),
      ),
    );
    Offset center() => tester.getCenter(find.byKey(cover));
    await tester.pumpWidget(example());
    final resting = center();
    for (final change in [
      window.enterMini,
      window.restore,
      window.enterFullscreen,
      window.restore,
    ]) {
      change();
      await tester.pump();
      final start = center();
      expect(start, isNot(resting));
      // The native resize has already taken most of a spring by the time
      // the new frame and the queued vsync reach Flutter.
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 90));
      final firstVisible = (center() - resting).distance;
      expect(firstVisible, greaterThan((start - resting).distance * .8));
      await tester.pump(const Duration(milliseconds: 65));
      expect((center() - resting).distance, inExclusiveRange(0, firstVisible));
      await tester.pumpAndSettle();
      expect(center(), resting);
    }
    window.enterMini();
    await tester.pump();
    window.restore();
    await tester.pumpWidget(example(reduced: true));
    await tester.pump(const Duration(milliseconds: 50));
    expect(center(), resting);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets(
    'fullscreen keeps seek active and dismisses the queue before leaving',
    (tester) async {
      final host = FakePlayerWindowHost();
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
    final host = FakePlayerWindowHost();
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
    await tester.pump();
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
    // Reverse while the hovered button is moving focus to the slider.
    await mouse.moveTo(tester.getCenter(toggle));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    await tester.tap(toggle);
    await tester.pump(const Duration(milliseconds: 70));
    await tester.tap(toggle);
    await tester.pump(const Duration(milliseconds: 65));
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
    // The native host can publish its restored bounds one or more frames later.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 64));
    expect(tester.takeException(), isNull);
    expect(find.byType(NowPlayingPage), findsNothing);
    tester.view.physicalSize = const Size(1100, 760);
    await tester.pump();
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
}
