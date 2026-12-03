import 'package:cedarflake_shizuku/app/presentation/shizuku_app.dart';
import 'package:cedarflake_shizuku/app/window/window_controller.dart';
import 'package:cedarflake_shizuku/features/library/application/library_controller.dart';
import 'package:cedarflake_shizuku/features/library/application/library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_backend.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_controller.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_playback_backend.dart';
import '../../support/fake_window_backend.dart';

void main() {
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
      expect(libraryScroll.position.viewportDimension, viewport);
      expect(libraryScroll.position.pixels, offset);
      expect(lastTrack.hitTestable(), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await finishTransitions(tester);
      expect(lastTrack.hitTestable(), findsOneWidget);
      expect(tester.getTopLeft(lastTrack), position);
      expect(libraryScroll.position.pixels, offset);
      expect(tester.takeException(), isNull);
      expect(backend.opened, hasLength(1));
    },
  );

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
    tester.view.physicalSize = const Size(1000, 760);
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
    for (var step = 0; step < 50 && focusedSlider.evaluate().isEmpty; step++) {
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
      await tester.pump(const Duration(milliseconds: 50));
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
    await finishTransitions(tester);
    expect(playback.snapshot.phase, PlaybackPhase.failed);
    expect(
      find.byKey(const ValueKey('retry-playback')).hitTestable(),
      findsOneWidget,
    );
    failed = false;
    await tester.tap(find.byKey(const ValueKey('retry-playback')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    for (
      var step = 0;
      step < 40 && playback.snapshot.phase != PlaybackPhase.playing;
      step++
    ) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(playback.snapshot.phase, PlaybackPhase.playing);
    expect(find.byKey(const ValueKey('retry-playback')), findsNothing);
    expect(backends.last.opened, backends.first.opened);
  });
}

Future<PlaybackController> pumpPlayer(
  WidgetTester tester,
  FakePlaybackBackend? backend, {
  Future<PlaybackBackend> Function()? factory,
}) async {
  final library = LibraryController(() async => _Gateway());
  final playback = PlaybackController(factory ?? () async => backend!);
  final window = WindowController(FakeWindowBackend());
  addTearDown(() async {
    await playback.retire();
    playback.dispose();
    await library.retire();
    library.dispose();
    await window.retire();
    window.dispose();
  });
  await library.initialize();
  await tester.pumpWidget(
    ShizukuApp(
      window: window,
      library: library,
      playback: playback,
      nativeRegions: false,
      selectFolder: () async => null,
    ),
  );
  await finishTransitions(tester);
  return playback;
}

class _Gateway implements LibraryGateway {
  @override
  Stream<void> get changes => const Stream.empty();
  @override
  Future<LibrarySnapshot> snapshot(int page) async => LibrarySnapshot(
    total: 20,
    tracks: List.generate(
      20,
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
  Future<void> stop() async {}
  @override
  Future<void> close() async {}
}

Future<void> finishTransitions(WidgetTester tester) async {
  // Playback keeps a continuous wave ticker after finite UI transitions finish.
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}
