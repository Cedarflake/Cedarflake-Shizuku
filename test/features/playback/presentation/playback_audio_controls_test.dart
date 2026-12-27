import 'dart:async';

import 'package:cedarflake_shizuku/features/playback/application/ports/playback_backend.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/widgets/playback_bar.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/widgets/playback_seek_track.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/desktop_semantics_binding.dart';
import '../../../support/fake_playback_backend.dart';
import '../../../support/player_fixture.dart';

void main() {
  DesktopSemanticsBinding();

  testWidgets(
    'a pending crossfade is applied at the first pause without cutting the current output',
    (tester) async {
      final outputs = <FakeMixedBackend>[];
      final playback = await pumpPlayer(
        tester,
        null,
        factory: () async {
          final next = FakeMixedBackend();
          outputs.add(next);
          return next;
        },
      );
      await tester.tap(find.byKey(const ValueKey('track-0')));
      await finishPlayback(tester, playback);
      await tester.tap(find.byKey(const ValueKey('settings')).hitTestable());
      await finishTransitions(tester);
      final toggle = find.byKey(const ValueKey('crossfade-enabled'));
      final slider = find.byKey(const ValueKey('crossfade-duration'));
      expect(slider, findsNothing);
      await tester.ensureVisible(toggle);
      await finishTransitions(tester);
      await tester.tap(toggle);
      await finishTransitions(tester);
      final pending = find.text(
        AppLocalizations.of(tester.element(slider)).crossfadePending,
      );
      expect(pending, findsOneWidget);
      expect(outputs.single.closeCalls, 0);
      await tester.tap(find.byKey(const ValueKey('play-pause')));
      await finishPlayback(tester, playback);
      expect(pending, findsNothing);
      expect(outputs.last.mixing, isTrue);
      expect(playback.snapshot.playWhenReady, isFalse);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'the crossfade switch retains the last keyboard duration while disabled',
    (tester) async {
      final playback = await pumpPlayer(tester, FakePlaybackBackend());
      await tester.tap(find.byKey(const ValueKey('settings')).hitTestable());
      await finishTransitions(tester);
      final toggle = find.byKey(const ValueKey('crossfade-enabled'));
      final slider = find.byKey(const ValueKey('crossfade-duration'));
      expect(slider, findsNothing);
      await tester.ensureVisible(toggle);
      await finishTransitions(tester);
      await tester.tap(toggle);
      await finishTransitions(tester);
      await tester.ensureVisible(slider);
      await finishTransitions(tester);
      await tester.tap(slider);
      await finishTransitions(tester);
      final focus = find.descendant(
        of: slider,
        matching: find.byWidgetPredicate(
          (widget) => widget is Focus && widget.focusNode != null,
        ),
      );
      tester.widget<Focus>(focus.first).focusNode!.requestFocus();
      await tester.pump();
      final initial = playback.audio.crossfade.seconds;
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await finishTransitions(tester);
      expect(playback.audio.crossfade.seconds, initial + 1);
      await tester.ensureVisible(toggle);
      await finishTransitions(tester);
      await tester.tap(toggle);
      await finishTransitions(tester);
      expect(slider, findsNothing);
      expect(playback.audio.crossfade.enabled, isFalse);
      expect(playback.audio.crossfade.seconds, initial + 1);
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(reduceMotion: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pump();
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pump();
      expect(tester.widget<Slider>(slider).value, initial + 1);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'opening and changing songs use the seek lane until the file is ready',
    (tester) async {
      final ready = Completer<void>();
      final first = FakePlaybackBackend();
      final next = FakePlaybackBackend()..onOpen = () => ready.future;
      final playback = await pumpPlayer(
        tester,
        null,
        factory: () async => first.opened.isEmpty ? first : next,
      );
      await tester.tap(find.byKey(const ValueKey('track-0')));
      await finishTransitions(tester);
      final bar = find.byType(PlaybackBar);
      final seek = find.byKey(const ValueKey('playback-seek'));
      final waiting = find.descendant(
        of: bar,
        matching: find.byType(LinearProgressIndicator),
      );
      final before = tester.getRect(bar);
      final lane = tester.getRect(seek);
      expect(playback.snapshot.phase, PlaybackPhase.playing);
      await tester.tap(find.byKey(const ValueKey('track-1')));
      try {
        for (var step = 0; step < 40 && next.opened.isEmpty; step++) {
          await tester.runAsync(() => Future<void>.delayed(Duration.zero));
          await tester.pump(const Duration(milliseconds: 25));
        }
        await finishTransitions(tester);
        expect(next.opened, ['track-1.flac']);
        expect(playback.snapshot.phase, PlaybackPhase.loading);
        expect(waiting, findsOneWidget);
        expect(tester.getRect(bar), before);
        expect(lane.contains(tester.getCenter(waiting)), isTrue);
        expect(
          find.descendant(
            of: bar,
            matching: find.byType(CircularProgressIndicator),
          ),
          findsNothing,
        );
        await tester.dragFrom(tester.getCenter(waiting), const Offset(80, 0));
        await tester.pump();
        expect(waiting, findsOneWidget);
        expect(next.seeks, isEmpty);
      } finally {
        ready.complete();
        await finishPlayback(tester, playback);
      }
      expect(playback.snapshot.phase, PlaybackPhase.playing);
      expect(next.seeks, isEmpty);
      expect(waiting, findsNothing);
      expect(tester.getRect(bar), before);
      expect(tester.getRect(seek), lane);
    },
  );

  testWidgets(
    'buffering keeps the bar and pause button in place without a second track',
    (tester) async {
      final backend = FakePlaybackBackend();
      final playback = await pumpPlayer(tester, backend);
      await tester.tap(find.byKey(const ValueKey('track-0')));
      await finishTransitions(tester);
      final control = find.byKey(const ValueKey('play-pause'));
      final seek = find.byType(PlaybackSeekTrack);
      final strings = AppLocalizations.of(tester.element(control));
      final buffering = find.semantics.byLabel(strings.bufferingTrack);
      final bar = find.byType(PlaybackBar);
      (Rect, Offset, Offset) geometry() => (
        tester.getRect(bar),
        tester.getCenter(control),
        tester.getCenter(seek),
      );
      final playing = geometry();
      backend.events.add(const PlaybackUpdate(playing: false, buffering: true));
      await tester.pump();

      expect(geometry(), playing);
      expect(buffering, findsOneWidget);
      final indicator = find.descendant(
        of: bar,
        matching: find.byType(LinearProgressIndicator),
      );
      expect(indicator, findsOneWidget);
      expect(find.byKey(const ValueKey('playback-seek')), findsNothing);
      expect(
        tester.getRect(seek).contains(tester.getCenter(indicator)),
        isTrue,
      );
      expect(playback.snapshot.phase, PlaybackPhase.paused);
      expect(tester.widget<IconButton>(control).tooltip, strings.pause);
      await tester.tap(control);
      await tester.pump();
      expect(backend.playing, [true, false]);
      expect(playback.snapshot.playWhenReady, isFalse);
      expect(tester.widget<IconButton>(control).tooltip, strings.play);
      backend.events.add(const PlaybackUpdate(buffering: false));
      await tester.pump();
      expect(buffering, findsNothing);
      expect(geometry(), playing);
      expect(tester.takeException(), isNull);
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
    expect(focusedSlider, findsOneWidget);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    expect(focusedSlider, findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(focusedSlider, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await finishTransitions(tester);
    expect(backend.seeks.last, greaterThan(previous));
    expect(tester.takeException(), isNull);
  });
}
