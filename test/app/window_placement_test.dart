import 'dart:ui';

import 'package:cedarflake_shizuku/app/window/window_placement.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const primary = Rect.fromLTWH(0, 40, 1440, 860);
  const left = Rect.fromLTWH(-1280, 0, 1280, 720);

  test('keeps the previous display and fits the frame to its work area', () {
    const saved = Rect.fromLTWH(-1100, 80, 900, 620);
    expect(WindowPlacement.restoreBounds([primary, left], saved), saved);
    expect(
      WindowPlacement.restoreBounds([
        primary,
        left,
      ], const Rect.fromLTWH(-900, -60, 1200, 900)),
      const Rect.fromLTWH(-1200, 0, 1200, 720),
    );
    expect(
      WindowPlacement.restoreBounds([primary], saved),
      const Rect.fromLTWH(270, 160, 900, 620),
    );
  });

  test('adapts the minimum and default size to a smaller desktop', () {
    const small = Rect.fromLTWH(0, 0, 680, 510);
    expect(WindowPlacement.restoreBounds([small], null), small);
    expect(
      WindowPlacement.restoreBounds([
        primary,
      ], const Rect.fromLTWH(1200, 810, 100, 80)),
      const Rect.fromLTWH(720, 340, 720, 560),
    );
  });

  test(
    'first mini placement follows the current display and its work area',
    () {
      expect(
        WindowPlacement.restoreMiniBounds(
          [primary, left],
          current: const Rect.fromLTWH(-800, 60, 1080, 580),
          saved: null,
        ),
        const Rect.fromLTWH(-452, 16, 436, 192),
      );
      expect(
        WindowPlacement.restoreMiniBounds(
          [primary, left],
          current: primary.inflate(8),
          saved: null,
        ),
        const Rect.fromLTWH(988, 56, 436, 192),
      );
    },
  );

  test('mini restores its own display and fits a reduced work area', () {
    const saved = Rect.fromLTWH(-1100, 80, 350, 180);
    expect(
      WindowPlacement.restoreMiniBounds(
        [primary, left],
        current: primary,
        saved: saved,
      ),
      saved,
    );
    const small = Rect.fromLTWH(20, 40, 400, 190);
    expect(
      WindowPlacement.restoreMiniBounds([small], current: small, saved: null),
      small,
    );
  });

  test('maximizing and then minimizing keeps the last restored frame', () {
    const frame = Rect.fromLTWH(200, 100, 960, 680);
    const saved = WindowPlacement(frame, maximized: false);
    final maximized = saved.capture(primary, minimized: false, maximized: true);
    final minimized = maximized.capture(
      const Rect.fromLTWH(-32000, -32000, 200, 32),
      minimized: true,
      maximized: false,
    );
    expect(minimized.maximized, isTrue);
    expect(minimized.normalBounds, frame);
    final moved = maximized.capture(left, minimized: false, maximized: true);
    expect(moved.normalBounds.center, left.center);
    expect(moved.normalBounds.size, frame.size);
  });
}
