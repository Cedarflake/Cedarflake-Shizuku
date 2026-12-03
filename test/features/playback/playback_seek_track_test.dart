import 'dart:ui' as ui;

import 'package:cedarflake_shizuku/app/presentation/shizuku_theme.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/playback_seek_track.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('wave freezes in place, resumes and retires its ticker', (
    tester,
  ) async {
    Widget scene({
      bool playing = false,
      bool reduced = false,
      bool ticking = true,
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

    await tester.pumpWidget(scene());
    final paused = await pixels();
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

  testWidgets('lowered track retains pointer, keyboard and semantic seeking', (
    tester,
  ) async {
    var value = 0.5;
    final committed = <double>[];
    final focus = FocusNode();
    addTearDown(focus.dispose);
    final semantics = tester.ensureSemantics();
    try {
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
                      label: 'Seek position',
                      focusNode: focus,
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
      focus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(committed.last, greaterThan(0));
      expect(
        tester
            .getSemantics(find.bySemanticsLabel('Seek position'))
            .getSemanticsData()
            .hasAction(ui.SemanticsAction.increase),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    } finally {
      semantics.dispose();
    }
  });
}
