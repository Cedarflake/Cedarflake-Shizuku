import 'package:cedarflake_shizuku/features/playback/presentation/pages/now_playing_page.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/fake_playback_backend.dart';
import '../../../support/player_fixture.dart';

void main() {
  testWidgets('navigation overshoot keeps an inline queue interactive', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1300, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await pumpPlayer(tester, FakePlaybackBackend());
    await tester.tap(find.byKey(const ValueKey('open-queue')));
    await finishTransitions(tester);
    final track = find.byKey(const ValueKey('track-0'));
    final menu = find.byKey(const ValueKey('navigation-menu'));
    final rail = find.byKey(const ValueKey('navigation-rail'));
    // Measure at rest, then exercise the breakpoint on both sides of the spring.
    await tester.tap(menu);
    await finishTransitions(tester);
    final expanded = tester.getSize(rail).width.roundToDouble();
    await tester.tap(menu);
    await finishTransitions(tester);
    const contentWithQueue = 504 + 376 + 16;
    final breakpoint = expanded + contentWithQueue;
    tester.view.physicalSize = Size(breakpoint + 1, 800);
    await finishTransitions(tester);
    final modalFrames = <int>[];
    var widestRail = 0.0;
    expect(track.hitTestable(), findsOneWidget);
    await tester.tap(menu);
    await tester.pump();
    for (var frame = 0; frame < 45; frame++) {
      await tester.pump(const Duration(milliseconds: 16));
      final railWidth = tester.getSize(rail).width;
      if (railWidth > widestRail) widestRail = railWidth;
      if (tester
          .widgetList<ModalBarrier>(find.byType(ModalBarrier))
          .any((barrier) => barrier.dismissible)) {
        modalFrames.add(frame);
      }
    }
    expect(widestRail, greaterThan(tester.getSize(rail).width));
    expect(modalFrames, isEmpty, reason: 'Rail peaked at $widestRail px');
    expect(track.hitTestable(), findsOneWidget);
    expect(tester.widget<IconButton>(menu).focusNode?.hasFocus, isTrue);
    tester.view.physicalSize = Size(breakpoint - 1, 800);
    await finishTransitions(tester);
    expect(track.hitTestable(), findsNothing);
    tester.view.physicalSize = Size(breakpoint + 1, 800);
    await finishTransitions(tester);
    expect(track.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'modal queue retains accessible actions and restores the player content',
    (tester) async {
      tester.view.physicalSize = const Size(720, 560);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final playback = await pumpPlayer(tester, FakePlaybackBackend());
      await tester.tap(find.byKey(const ValueKey('track-0')));
      await finishPlayback(tester, playback);
      await tester.tap(find.byKey(const ValueKey('now-playing-entry')));
      await finishTransitions(tester);
      final strings = AppLocalizations.of(
        tester.element(find.byType(NowPlayingPage)),
      );
      final content = find.semantics.byLabel(
        RegExp(RegExp.escape(strings.lyricsUnavailable)),
      );
      final panel = find.semantics.byLabel(
        RegExp(RegExp.escape(strings.playbackQueue)),
      );
      final close = find.semantics.descendant(
        of: panel,
        matching: find.semantics.byPredicate(
          (node) => node.tooltip == strings.closeQueue,
        ),
      );
      expect(content, findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('open-queue')));
      await finishTransitions(tester);
      expect(content, findsNothing);
      expect(panel, findsOneWidget);
      expect(close, findsOneWidget);
      expect(
        find.semantics.descendant(
          of: panel,
          matching: find.semantics.byPredicate(
            (node) => node.tooltip == strings.clearQueue,
          ),
        ),
        findsOneWidget,
      );
      tester.semantics.tap(close);
      await finishTransitions(tester);
      expect(close, findsNothing);
      expect(content, findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets('queue motion reverses and preserves one panel across pages', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final playback = await pumpPlayer(tester, FakePlaybackBackend());
    await tester.tap(find.byKey(const ValueKey('track-0')));
    await finishPlayback(tester, playback);
    final toggle = find.byKey(const ValueKey('open-queue'));
    final close = find.byKey(const ValueKey('close-queue'));
    await tester.tap(toggle);
    await tester.pump();
    final enteringFrom = tester.getTopLeft(close).dx;
    await tester.pump(const Duration(milliseconds: 80));
    final beforeReverse = tester.getTopLeft(close);
    expect(beforeReverse.dx, lessThan(enteringFrom));
    await tester.tap(toggle);
    await tester.pump();
    expect(tester.getTopLeft(close), beforeReverse);
    expect(close.hitTestable(), findsNothing);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(toggle);
    await finishTransitions(tester);
    expect(close.hitTestable(), findsOneWidget);
    final list = find.byKey(const PageStorageKey('queue-list'));
    final scroll = tester.widget<ReorderableListView>(list).scrollController!;
    scroll.jumpTo(scroll.position.maxScrollExtent);
    final offset = scroll.offset;
    await tester.tap(find.byKey(const ValueKey('now-playing-entry')));
    await tester.tap(find.byKey(const ValueKey('now-playing-entry')));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 280));
    expect(list, findsOneWidget);
    expect(scroll.positions, hasLength(1));
    expect(scroll.offset, offset);
    await tester.tap(
      find.byKey(const ValueKey('now-playing-entry')).hitTestable(),
    );
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(NowPlayingPage), findsOneWidget);
    expect(
      find.descendant(of: find.byType(NowPlayingPage), matching: list),
      findsNothing,
    );
    final outgoingQueue =
        tester
                .widget<NowPlayingPage>(find.byType(NowPlayingPage))
                .supportingPanel!
            as SnapshotWidget;
    expect(outgoingQueue.controller.allowSnapshotting, isTrue);
    expect(list, findsOneWidget);
    expect(scroll.positions, hasLength(1));
    expect(close.hitTestable(), findsNothing);
    await finishTransitions(tester);
    expect(outgoingQueue.controller.allowSnapshotting, isFalse);
    expect(list, findsOneWidget);
    expect(scroll.positions, hasLength(1));
    expect(scroll.offset, offset);
    final firstTrack = find.byKey(const ValueKey('track-0'));
    tester.view.physicalSize = const Size(720, 560);
    await tester.pump();
    await tester.pump();
    final narrowStart = tester.getSize(firstTrack).width;
    await tester.pump(const Duration(milliseconds: 80));
    expect(tester.getSize(firstTrack).width, greaterThan(narrowStart));
    await finishTransitions(tester);
    expect(close.hitTestable(), findsOneWidget);
    expect(firstTrack, findsOneWidget);
    expect(firstTrack.hitTestable(), findsNothing);
    final contentBounds = tester.getRect(firstTrack);
    final leavingFrom = tester.getTopLeft(close).dx;
    await tester.tapAt(contentBounds.topLeft + const Offset(8, 8));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.getTopLeft(close).dx, greaterThan(leavingFrom));
    await finishTransitions(tester);
    expect(close, findsNothing);
    expect(firstTrack.hitTestable(), findsOneWidget);
    expect(tester.getRect(firstTrack), contentBounds);
    expect(tester.widget<IconButton>(toggle).focusNode?.hasFocus, isTrue);
    await tester.tap(toggle);
    await finishTransitions(tester);
    tester.view.physicalSize = const Size(1400, 800);
    await tester.pump();
    await tester.pump();
    final wideStart = tester.getSize(firstTrack).width;
    await tester.pump(const Duration(milliseconds: 80));
    expect(tester.getSize(firstTrack).width, lessThan(wideStart));
    await finishTransitions(tester);
    expect(firstTrack.hitTestable(), findsOneWidget);
    expect(close.hitTestable(), findsOneWidget);
    expect(scroll.positions, hasLength(1));
    expect(scroll.offset, 0);
    tester.view.physicalSize = const Size(720, 560);
    await finishTransitions(tester);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(reduceMotion: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(close, findsNothing);
    expect(tester.widget<IconButton>(toggle).focusNode?.hasFocus, isTrue);
    await tester.tap(toggle);
    await tester.pump();
    expect(close.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
