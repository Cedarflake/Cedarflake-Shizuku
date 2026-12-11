import 'dart:ui' as ui;

import 'package:cedarflake_shizuku/app/presentation/shizuku_theme.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/playback_seek_track.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_dynamics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('continuous audio updates preserve the running wave clock', (
    tester,
  ) async {
    final dynamics = ValueNotifier<PlaybackDynamics?>(null);
    addTearDown(dynamics.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: shizukuTheme(Brightness.light),
        home: Material(
          child: PlaybackSeekTrack(
            playing: true,
            bpm: 120,
            dynamics: dynamics,
            child: Slider(value: 0.7, onChanged: (_) {}),
          ),
        ),
      ),
    );
    final theme = tester.widget<SliderTheme>(
      find.descendant(
        of: find.byType(PlaybackSeekTrack),
        matching: find.byType(SliderTheme),
      ),
    );
    final dynamic shape = theme.data.trackShape;
    final phase = shape.phase as ValueListenable<double>;
    var distance = 0.0;
    for (var frame = 0; frame < 60; frame++) {
      if (frame.isEven) {
        dynamics.value = PlaybackDynamics(
          levelDb: frame % 4 == 0 ? -12 : -11,
          activity: 0.2,
          position: Duration(milliseconds: frame * 16),
        );
      }
      final previous = phase.value;
      await tester.pump(const Duration(milliseconds: 16));
      distance += (phase.value - previous) % 1;
    }
    // Continuous signal updates must not restart the clock and lose elapsed time.
    expect(distance, greaterThan(0.63));

    var signalMs = 960;
    Future<double> periodAfter(
      double level,
      double activity,
      int frames,
    ) async {
      var advance = 0.0;
      for (var frame = 0; frame < frames; frame++) {
        signalMs += 16;
        final previous = phase.value;
        dynamics.value = PlaybackDynamics(
          levelDb: level,
          activity: activity,
          position: Duration(milliseconds: signalMs),
        );
        expect(phase.value, previous);
        await tester.pump(const Duration(milliseconds: 16));
        advance = (phase.value - previous) % 1;
      }
      return 16 / advance;
    }

    await periodAfter(-24, 0.1, 60);
    final accent = await periodAfter(-6, 0.25, 8);
    expect(accent, lessThan(900));
    final release = await periodAfter(-24, 0.1, 1);
    expect(release, greaterThan(accent));
    expect(release, lessThan(900));
    expect(await periodAfter(-24, 0.1, 24), greaterThan(1100));
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.binding.transientCallbackCount, 0);
  });
  testWidgets('wave freezes in place, resumes and retires its ticker', (
    tester,
  ) async {
    final dynamics = ValueNotifier<PlaybackDynamics?>(null);
    addTearDown(dynamics.dispose);
    Widget scene({
      bool playing = false,
      bool reduced = false,
      bool ticking = true,
      double? bpm,
    }) => MaterialApp(
      theme: shizukuTheme(Brightness.light),
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: TickerMode(
          enabled: ticking,
          child: Material(
            child: Center(
              child: SizedBox(
                width: 320,
                child: RepaintBoundary(
                  key: const ValueKey('capture'),
                  child: PlaybackSeekTrack(
                    playing: playing,
                    bpm: bpm,
                    dynamics: dynamics,
                    child: Slider(value: 0.65, onChanged: (_) {}),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    Future<Uint8List> pixels() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('capture')),
      );
      return (await tester.runAsync(() async {
        final image = await boundary.toImage();
        try {
          return (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!
              .buffer
              .asUint8List();
        } finally {
          image.dispose();
        }
      }))!;
    }

    await tester.pumpWidget(scene());
    await tester.pumpAndSettle();
    final initial = await pixels();
    await tester.pumpWidget(scene(playing: true));
    await tester.pump(const Duration(milliseconds: 125));
    expect(await pixels(), isNot(orderedEquals(initial)));

    final beforeTempo = await pixels();
    await tester.pumpWidget(scene(playing: true, bpm: 120));
    expect(await pixels(), orderedEquals(beforeTempo));
    await tester.pump(const Duration(milliseconds: 500));
    expect(await pixels(), isNot(orderedEquals(beforeTempo)));
    await tester.pump(const Duration(milliseconds: 500));
    expect(await pixels(), orderedEquals(beforeTempo));

    final beforeSignal = await pixels();
    dynamics.value = const PlaybackDynamics(
      levelDb: -10,
      activity: 0.4,
      position: Duration(seconds: 1),
    );
    await tester.pump();
    expect(await pixels(), orderedEquals(beforeSignal));
    await tester.pump(const Duration(milliseconds: 125));
    expect(await pixels(), isNot(orderedEquals(beforeSignal)));

    await tester.pumpWidget(scene());
    final paused = await pixels();
    dynamics.value = const PlaybackDynamics(
      levelDb: -6,
      activity: 0.6,
      position: Duration(seconds: 2),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(await pixels(), orderedEquals(paused));
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(scene(playing: true));
    expect(await pixels(), orderedEquals(paused));
    await tester.pump(const Duration(milliseconds: 125));
    expect(await pixels(), isNot(orderedEquals(paused)));

    await tester.pumpWidget(scene(playing: true, reduced: true));
    final reduced = await pixels();
    await tester.pump(const Duration(seconds: 2));
    expect(await pixels(), orderedEquals(reduced));
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(scene(playing: true, ticking: false));
    final hidden = await pixels();
    await tester.pump(const Duration(seconds: 2));
    expect(await pixels(), orderedEquals(hidden));
    await tester.pumpWidget(scene(playing: true));
    expect(await pixels(), orderedEquals(hidden));
    await tester.pump(const Duration(milliseconds: 125));
    expect(await pixels(), isNot(orderedEquals(hidden)));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lowered track retains pointer seeking across its bounds', (
    tester,
  ) async {
    var value = 0.5;
    final committed = <double>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: shizukuTheme(Brightness.light),
        home: Material(
          child: Center(
            child: SizedBox(
              width: 320,
              child: StatefulBuilder(
                builder: (context, setState) => PlaybackSeekTrack(
                  playing: false,
                  child: Slider(
                    key: const ValueKey('seek'),
                    value: value,
                    onChanged: (next) => setState(() => value = next),
                    onChangeEnd: committed.add,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final seek = find.byKey(const ValueKey('seek'));
    final bounds = tester.getRect(seek);
    await tester.tapAt(Offset(bounds.right - 21, bounds.bottom - 2));
    await tester.pumpAndSettle();
    expect(committed.last, greaterThan(0.98));
    await tester.dragFrom(
      Offset(bounds.right - 21, bounds.bottom - 10),
      const Offset(-400, 0),
    );
    await tester.pumpAndSettle();
    expect(committed.last, 0);
    expect(tester.takeException(), isNull);
  });
}
