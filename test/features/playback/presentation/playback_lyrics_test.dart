import 'package:cedarflake_shizuku/app/presentation/shizuku_theme.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/widgets/playback_lyrics.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('a seek completed between frames resumes lyric following', (
    tester,
  ) async {
    await tester.pumpWidget(_host(text: _timedLyrics));
    await tester.pumpAndSettle();
    final view = find.byType(LyricView);
    await tester.sendEventToBinding(
      PointerScrollEvent(
        kind: PointerDeviceKind.mouse,
        position: tester.getCenter(view),
        scrollDelta: const Offset(0, 120),
      ),
    );
    await tester.pumpAndSettle();
    final manual = find.byKey(const ValueKey('lyrics-return'));
    expect(manual, findsOneWidget);
    await tester.pumpWidget(
      _host(
        text: _timedLyrics,
        position: const Duration(seconds: 13),
        completedSeeks: 1,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<LyricView>(view).controller.activeLineIndex, 13);
    expect(manual, findsNothing);
  });

  testWidgets('both lyric offset controls remain usable at double text size', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final offsets = <Duration>[];
    await tester.pumpWidget(
      _host(text: _timedLyrics, onOffsetChanged: offsets.add),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('lyrics-offset')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('lyrics-earlier')).hitTestable(),
    );
    await tester.pumpAndSettle();
    final strings = AppLocalizations.of(
      tester.element(find.byType(PlaybackLyrics)),
    );
    await tester.tap(find.byTooltip(strings.lyricsLater).hitTestable());
    await tester.pumpAndSettle();
    expect(offsets, [const Duration(milliseconds: 100), Duration.zero]);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets(
    'keyboard selection seeks on the offset-adjusted player timeline',
    (tester) async {
      final seeks = <Duration>[];
      final offsets = <Duration>[];
      await tester.pumpWidget(
        _host(
          text: '[offset:200]\n$_timedLyrics',
          offset: const Duration(milliseconds: 500),
          onSeek: seeks.add,
          onOffsetChanged: offsets.add,
        ),
      );
      await tester.pumpAndSettle();
      final focus = tester.widget<FocusableActionDetector>(
        find.byKey(const ValueKey('lyrics-focus')),
      );
      focus.focusNode!.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('lyrics-return')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(seeks, [const Duration(milliseconds: 2300)]);
      expect(find.byKey(const ValueKey('lyrics-return')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('lyrics-offset')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('lyrics-earlier')));
      await tester.pumpAndSettle();
      expect(offsets, [const Duration(milliseconds: 600)]);
      await tester.pumpWidget(_host(trackKey: 'next', text: _timedLyrics));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing);
      expect(offsets, [const Duration(milliseconds: 600)]);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'line taps and selection buttons focus the requested offset time',
    (tester) async {
      final seeks = <Duration>[];
      final starts = <Duration>[];
      await tester.pumpWidget(
        _host(
          text: '[offset:200]\n$_timedLyrics',
          offset: const Duration(milliseconds: 500),
          lineAnchorY: 140,
          disableAnimations: false,
          onSeek: seeks.add,
          onPlayFrom: starts.add,
        ),
      );
      await tester.pumpAndSettle();
      final view = find.byType(LyricView);
      final controller = tester.widget<LyricView>(view).controller;
      Offset anchoredLine() {
        final bounds = tester.getRect(view);
        final anchor = tester.widget<LyricView>(view).preset!.activeAnchor;
        return Offset(
          bounds.left + 40,
          bounds.top + anchor.resolve(bounds.height),
        );
      }

      await controller.scrollToLine(10, animate: false);
      await tester.pumpAndSettle();
      await tester.tapAt(anchoredLine());
      expect(seeks.last, const Duration(milliseconds: 9300));
      expect(controller.activeLineIndex, 10);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('lyrics-seek')), findsNothing);
      await tester.tapAt(anchoredLine());
      expect(seeks.last, const Duration(milliseconds: 9300));
      expect(seeks, hasLength(2));
      await tester.pumpAndSettle();

      await controller.scrollToLine(13, animate: false);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('lyrics-seek')));
      expect(starts.single, const Duration(milliseconds: 12300));
      expect(seeks, hasLength(2));
      expect(controller.activeLineIndex, 13);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('lyrics-seek')), findsNothing);
      await tester.tapAt(anchoredLine());
      expect(seeks.last, const Duration(milliseconds: 12300));
      expect(seeks, hasLength(3));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('new manual input restarts the five-second follow deadline', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(text: _timedLyrics, disableAnimations: false),
    );
    await tester.pumpAndSettle();
    Future<void> scroll() async {
      await tester.sendEventToBinding(
        PointerScrollEvent(
          position: tester.getCenter(find.byType(LyricView)),
          scrollDelta: const Offset(0, 100),
        ),
      );
      await tester.pumpAndSettle();
    }

    await scroll();
    await tester.pump(const Duration(seconds: 4));
    await scroll();
    await tester.pump(const Duration(seconds: 4));
    expect(find.byKey(const ValueKey('lyrics-return')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('lyrics-return')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('hidden views detach progress and a new track clears browsing', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(text: _timedLyrics, offset: const Duration(seconds: 1)),
    );
    await tester.pumpAndSettle();
    final controller = tester
        .widget<LyricView>(find.byType(LyricView))
        .controller;
    await controller.scrollToLine(8, animate: false);
    await tester.pump();
    expect(find.byKey(const ValueKey('lyrics-return')), findsOneWidget);

    await tester.pumpWidget(
      _host(
        text: _timedLyrics,
        offset: const Duration(seconds: 1),
        enabled: false,
      ),
    );
    await tester.pump(const Duration(seconds: 6));
    expect(controller.progressSource, isNull);
    expect(find.byKey(const ValueKey('lyrics-return')), findsOneWidget);

    await tester.pumpWidget(
      _host(
        trackKey: 'second',
        text: '[00:00.00]New opening\n[00:10.00]New ending',
        position: Duration.zero,
      ),
    );
    await tester.pumpAndSettle();
    expect(controller.progressSource, isNotNull);
    expect(controller.timeOffset, Duration.zero);
    expect(controller.activeLine?.text, 'New opening');
    expect(find.byKey(const ValueKey('lyrics-return')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('focus cue follows keyboard navigation, not modifier keys', (
    tester,
  ) async {
    await tester.pumpWidget(_host(text: _timedLyrics));
    await tester.pumpAndSettle();
    final focus = tester
        .widget<FocusableActionDetector>(
          find.byKey(const ValueKey('lyrics-focus')),
        )
        .focusNode!;
    bool cueVisible() {
      final box = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('lyrics-focus-border')),
      );
      final border = (box.decoration as BoxDecoration).border! as Border;
      return border.top.color.a != 0;
    }

    await tester.tapAt(tester.getCenter(find.byType(LyricView)));
    await tester.pumpAndSettle();
    expect(focus.hasFocus, isTrue);
    expect(cueVisible(), isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(cueVisible(), isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(cueVisible(), isTrue);
    await tester.tapAt(tester.getCenter(find.byType(LyricView)));
    await tester.pumpAndSettle();
    expect(cueVisible(), isFalse);

    tester
        .widget<TextButton>(find.byKey(const ValueKey('lyrics-offset')))
        .focusNode!
        .requestFocus();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(focus.hasFocus, isTrue);
    expect(cueVisible(), isTrue);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.tab);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('mouse wheel eases, reverses and keeps line taps available', (
    tester,
  ) async {
    final seeks = <Duration>[];
    await tester.pumpWidget(
      _host(text: _timedLyrics, disableAnimations: false, onSeek: seeks.add),
    );
    await tester.pumpAndSettle();
    final view = find.byType(LyricView);
    final scrollable = tester.state<ScrollableState>(
      find.descendant(of: view, matching: find.byType(Scrollable)),
    );
    final origin = scrollable.position.pixels;
    Future<void> wheel(double delta) async {
      await tester.sendEventToBinding(
        PointerScrollEvent(
          kind: PointerDeviceKind.mouse,
          position: tester.getCenter(view),
          scrollDelta: Offset(0, delta),
        ),
      );
      await tester.pump();
    }

    final jump = find.byKey(const ValueKey('lyrics-seek'));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(view));
    addTearDown(mouse.removePointer);
    await tester.pump();
    expect(jump, findsNothing);

    await wheel(100);
    expect(scrollable.position.pixels, origin);
    await tester.pump(const Duration(milliseconds: 50));
    final intermediate = scrollable.position.pixels;
    expect(intermediate, greaterThan(origin));
    expect(intermediate, lessThan(origin + 100));
    await tester.pump();
    expect(jump, findsOneWidget);
    final target = tester.getCenter(jump);
    expect(target.dy, closeTo(tester.getCenter(view).dy, 0.1));
    await mouse.moveTo(tester.getTopLeft(view) + const Offset(50, 12));
    await tester.pump();
    await wheel(-60);
    await tester.pump(const Duration(milliseconds: 50));
    expect(scrollable.position.pixels, lessThan(intermediate));
    expect(tester.getCenter(jump), target);
    final start = scrollable.position.minScrollExtent;
    scrollable.position.jumpTo(start);
    await wheel(100);
    await wheel(-60);
    await tester.pumpAndSettle();
    expect(scrollable.position.pixels, start);

    await tester
        .widget<LyricView>(view)
        .controller
        .scrollToLine(4, animate: false);
    await tester.pumpAndSettle();
    await wheel(8);
    await tester.pump(const Duration(milliseconds: 30));
    await tester.tapAt(tester.getCenter(view));
    await tester.pumpAndSettle();
    expect(seeks, hasLength(1));

    await wheel(100);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('mouse dragging continues after release', (tester) async {
    await tester.pumpWidget(
      _host(text: _timedLyrics, disableAnimations: false),
    );
    await tester.pumpAndSettle();
    final view = find.byType(LyricView);
    final scrollable = tester.state<ScrollableState>(
      find.descendant(of: view, matching: find.byType(Scrollable)),
    );
    final origin = scrollable.position.pixels;
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.down(tester.getCenter(view));
    for (var step = 1; step <= 5; step++) {
      await mouse.moveBy(
        const Offset(0, -20),
        timeStamp: Duration(milliseconds: step * 20),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await mouse.up(timeStamp: const Duration(milliseconds: 100));
    await tester.pump();
    final released = scrollable.position.pixels;
    expect(released, greaterThan(origin));
    await tester.pump(const Duration(milliseconds: 50));
    expect(scrollable.position.pixels, greaterThan(released));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('untimed text stays scrollable without a synthetic active line', (
    tester,
  ) async {
    const text = 'First plain line\nSecond plain line';
    await tester.pumpWidget(_host(text: text));
    await tester.pumpAndSettle();
    expect(find.text(text), findsOneWidget);
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(find.byType(LyricView), findsNothing);
    expect(find.byKey(const ValueKey('lyrics-offset')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

final _timedLyrics = List.generate(
  16,
  (index) => '[00:${index.toString().padLeft(2, '0')}.00]Line $index',
).join('\n');

Widget _host({
  required String? text,
  String trackKey = 'first',
  Duration position = const Duration(seconds: 2),
  int completedSeeks = 0,
  Duration offset = Duration.zero,
  bool enabled = true,
  bool disableAnimations = true,
  double? lineAnchorY,
  ValueChanged<Duration>? onSeek,
  ValueChanged<Duration>? onPlayFrom,
  ValueChanged<Duration>? onOffsetChanged,
}) => MaterialApp(
  locale: const Locale('zh'),
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: const [
    AppLocalizations.delegate,
    ...GlobalMaterialLocalizations.delegates,
  ],
  theme: shizukuTheme(Brightness.light)
      .copyWith(platform: TargetPlatform.windows),
  home: Scaffold(
    body: Center(
      child: SizedBox(
        width: 380,
        height: 480,
        child: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(disableAnimations: disableAnimations),
            child: TickerMode(
              enabled: enabled,
              child: PlaybackLyrics(
                trackKey: trackKey,
                text: text,
                position: position,
                playing: false,
                canSeek: true,
                pendingSeek: null,
                completedSeeks: completedSeeks,
                offset: offset,
                lineAnchorY: lineAnchorY,
                onSeek: onSeek ?? (_) {},
                onPlayFrom: onPlayFrom ?? (_) {},
                onOffsetChanged: onOffsetChanged ?? (_) {},
                onRetry: () {},
              ),
            ),
          ),
        ),
      ),
    ),
  ),
);
