import 'package:cedarflake_shizuku/app/presentation/shizuku_app.dart';
import 'package:cedarflake_shizuku/app/presentation/action_menu_button.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, PointerScrollEvent;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_playback_backend.dart';
import '../../support/player_fixture.dart';

void main() {
  testWidgets('list scrolling dismisses hover hints and preserves actions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final playback = await pumpPlayer(tester, FakePlaybackBackend());
    await tester.tap(find.byKey(const ValueKey('track-0')));
    await finishPlayback(tester, playback);
    await tester.tap(find.byKey(const ValueKey('open-queue')));
    await finishTransitions(tester);
    final strings = AppLocalizations.of(
      tester.element(find.byType(ActionMenuButton).first),
    );
    final hint = find.text(strings.trackActions, findRichText: true);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);

    for (final listKey in ['library-songs', 'queue-list']) {
      final list = find.byKey(PageStorageKey(listKey));
      Finder menu() => find
          .descendant(of: list, matching: find.byType(ActionMenuButton))
          .hitTestable()
          .first;
      await mouse.moveTo(tester.getCenter(menu()));
      await tester.pump(const Duration(seconds: 1));
      expect(hint, findsOneWidget);
      final position = tester.getCenter(menu());
      final scroll = tester
          .state<ScrollableState>(
            find.descendant(of: list, matching: find.byType(Scrollable)).first,
          )
          .position;
      final origin = scroll.pixels;
      final target = (origin + 800).clamp(
        scroll.minScrollExtent,
        scroll.maxScrollExtent,
      );
      await tester.sendEventToBinding(
        PointerScrollEvent(
          position: position,
          scrollDelta: const Offset(0, 800),
        ),
      );
      await tester.pump();
      expect(scroll.pixels, origin, reason: listKey);
      await tester.pump(const Duration(milliseconds: 50));
      expect(scroll.pixels, greaterThan(origin), reason: listKey);
      expect(scroll.pixels, lessThan(target), reason: listKey);
      await tester.pump(const Duration(milliseconds: 200));
      expect(scroll.pixels, closeTo(target, .01), reason: listKey);
      expect(hint, findsNothing, reason: listKey);
      expect(tester.takeException(), isNull);

      await mouse.moveTo(Offset.zero);
      await tester.pump();
      await mouse.moveTo(tester.getCenter(menu()));
      await tester.pump(const Duration(seconds: 1));
      expect(hint, findsOneWidget);
      await tester.tap(menu());
      await finishTransitions(tester);
      expect(find.byType(MenuItemButton).hitTestable(), findsWidgets);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await finishTransitions(tester);
      await mouse.moveTo(Offset.zero);
      await tester.pump(const Duration(milliseconds: 250));
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets(
    'hovered list menus retire without blocking playback pointer input',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final playback = await pumpPlayer(tester, FakePlaybackBackend());
      await tester.tap(find.byKey(const ValueKey('track-0')));
      await finishPlayback(tester, playback);
      await tester.tap(find.byKey(const ValueKey('open-queue')));
      await finishTransitions(tester);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);

      for (final listKey in ['library-songs', 'queue-list']) {
        final list = find.byKey(PageStorageKey(listKey));
        final scrollable = tester.state<ScrollableState>(
          find.descendant(of: list, matching: find.byType(Scrollable)).first,
        );
        scrollable.position.jumpTo(700);
        await tester.pump();
        final menu = find
            .descendant(of: list, matching: find.byType(ActionMenuButton))
            .hitTestable()
            .first;
        await mouse.moveTo(tester.getCenter(menu));
        scrollable.position.jumpTo(0);
        await tester.pump();
        await mouse.moveBy(const Offset(0, 5));
        await tester.pump();
        expect(tester.takeException(), isNull);

        final playing = playback.snapshot.playWhenReady;
        await mouse.down(
          tester.getCenter(find.byKey(const ValueKey('play-pause'))),
        );
        await mouse.up();
        await finishTransitions(tester);
        expect(playback.snapshot.playWhenReady, !playing);
      }
    },
  );

  testWidgets(
    'locate a distant selection without changing playback or pulling either list during browsing',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final backend = FakePlaybackBackend();
      final playback = await pumpPlayer(tester, backend, trackCount: 4150);
      final session = tester
          .widget<ShizukuApp>(find.byType(ShizukuApp))
          .session!;
      Finder button(String name) => find.byKey(ValueKey(name));
      ScrollPosition position(String key) => tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byKey(PageStorageKey(key)),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position;
      var library = position('library-songs');
      library.jumpTo(library.maxScrollExtent * .65);
      await finishTransitions(tester);
      final visible = find
          .descendant(
            of: find.byKey(const PageStorageKey('library-songs')),
            matching: find.byType(ListTile),
          )
          .hitTestable();
      await tester.tap(visible.at(2));
      await finishPlayback(tester, playback);
      final trackId = playback.snapshot.track!.id!;
      expect(trackId, greaterThan(2000));
      expect(button('library-locate'), findsNothing);
      expect(session.canPrevious, isTrue);
      await tester.tap(button('open-queue'));
      await finishTransitions(tester);
      final entry = button('queue-entry-${session.snapshot.currentId}');
      expect(entry.hitTestable(), findsOneWidget);
      expect(button('queue-locate'), findsNothing);

      final queue = position('queue-list');
      final before = library.pixels;
      await tester.tap(button('favorites-destination'));
      await finishTransitions(tester);
      await tester.tap(button('library-destination'));
      await finishTransitions(tester);
      library = position('library-songs');
      expect(library.pixels, before);
      expect(button('track-$trackId').hitTestable(), findsOneWidget);
      expect(entry.hitTestable(), findsOneWidget);
      library.jumpTo(0);
      queue.jumpTo(queue.maxScrollExtent);
      await finishTransitions(tester);
      expect(button('queue-locate'), findsOneWidget);
      expect(button('library-locate'), findsOneWidget);
      await tester.tap(button('library-locate'));
      await finishTransitions(tester);
      expect(button('track-$trackId').hitTestable(), findsOneWidget);
      expect(button('library-locate'), findsNothing);
      expect(queue.pixels, queue.maxScrollExtent);
      await tester.tap(button('queue-locate'));
      await finishTransitions(tester);
      expect(entry.hitTestable(), findsOneWidget);
      expect(button('queue-locate'), findsNothing);
      expect(backend.opened, hasLength(1));
      expect(playback.snapshot.track!.id, trackId);
      session.clear();
      await finishTransitions(tester);
      expect(button('queue-locate'), findsNothing);
      library.jumpTo(0);
      await finishTransitions(tester);
      expect(button('library-locate'), findsOneWidget);
      await tester.tap(button('library-folders-tab'));
      await finishTransitions(tester);
      expect(button('library-locate'), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets('dragging either scrollbar skips offscreen tracks', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final playback = await pumpPlayer(
      tester,
      FakePlaybackBackend(),
      trackCount: 500,
    );
    await tester.tap(find.byKey(const ValueKey('track-0')));
    await finishPlayback(tester, playback);
    await tester.tap(find.byKey(const ValueKey('play-pause')));
    await tester.tap(find.byKey(const ValueKey('open-queue')));
    await tester.pumpAndSettle();

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer();
    addTearDown(mouse.removePointer);
    for (final name in ['library-songs', 'queue-list']) {
      final list = find.byKey(PageStorageKey(name));
      final scroll = tester
          .state<ScrollableState>(
            find.descendant(of: list, matching: find.byType(Scrollable)).first,
          )
          .position;
      final rect = tester.getRect(list);
      final thumb = rect.topRight + const Offset(-6, 32);
      scroll.jumpTo(1);
      await tester.pump();
      await mouse.moveTo(thumb);
      await tester.pumpAndSettle();

      // Count new rows, including rows discarded before the frame is painted.
      var rows = 0;
      final previous = debugOnRebuildDirtyWidget;
      debugOnRebuildDirtyWidget = (element, builtOnce) {
        previous?.call(element, builtOnce);
        if (!builtOnce && element.widget is ListTile) rows++;
      };
      try {
        await mouse.down(thumb);
        await mouse.moveTo(rect.bottomRight - const Offset(3, 4));
        await tester.pump();
        expect(scroll.extentAfter, closeTo(0, .01), reason: name);
        await mouse.moveTo(thumb - const Offset(0, 8));
        await tester.pump();
        expect(scroll.extentBefore, closeTo(0, .01), reason: name);
      } finally {
        debugOnRebuildDirtyWidget = previous;
        await mouse.up();
      }
      expect(rows, lessThan(50), reason: name);
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}
