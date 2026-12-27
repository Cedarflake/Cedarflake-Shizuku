import 'dart:async';

import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../support/desktop_semantics_binding.dart';
import '../../../support/browser_fixture.dart';

void main() {
  DesktopSemanticsBinding();

  testWidgets('cancelled folder picker can reopen and submit a later choice', (
    tester,
  ) async {
    final gateway = BrowserGateway(const LibrarySnapshot());
    final firstChoice = Completer<String?>();
    var pickerCalls = 0;
    await pumpLibrary(
      tester,
      gateway,
      selectFolder: () async {
        pickerCalls++;
        return pickerCalls == 1 ? firstChoice.future : browserSourcePath;
      },
    );

    final importButton = find.byKey(const ValueKey('import-folder'));
    await tester.tap(importButton, kind: PointerDeviceKind.mouse);
    await tester.pump();
    expect(tester.widget<FloatingActionButton>(importButton).onPressed, isNull);
    firstChoice.complete(null);
    await tester.pumpAndSettle();
    expect(gateway.importedPaths, isEmpty);
    expect(FocusManager.instance.highlightMode, FocusHighlightMode.touch);
    expect(
      tester.widget<FloatingActionButton>(importButton).focusNode?.hasFocus,
      isTrue,
    );
    expect(
      tester.widget<FloatingActionButton>(importButton).onPressed,
      isNotNull,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(pickerCalls, 2);
    expect(FocusManager.instance.highlightMode, FocusHighlightMode.traditional);
    expect(gateway.importedPaths, [browserSourcePath]);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'the complete collection is scrollable immediately without reloading',
    (tester) async {
      final gateway = BrowserGateway(
        LibrarySnapshot(
          tracks: List.generate(
            201,
            (index) => TrackSummary(
              id: index,
              sourceId: 1,
              path: 'C:/Music/$index.flac',
              title: 'Track $index',
            ),
          ),
        ),
      );
      final controller = await pumpLibrary(tester, gateway);
      expect(controller.snapshot.tracks, hasLength(201));
      final reads = gateway.reads;
      final list = find.descendant(
        of: find.byKey(const PageStorageKey('library-songs')),
        matching: find.byType(Scrollable),
      );
      final position = tester.state<ScrollableState>(list).position;
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(gateway.reads, reads);
      expect(
        find.byKey(const ValueKey('track-200')).hitTestable(),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('folder menu restores focus and removes the selected source', (
    tester,
  ) async {
    final gateway = BrowserGateway(browserSnapshot(SourceScanState.complete));
    final controller = await pumpLibrary(tester, gateway);
    await tester.tap(find.byKey(const ValueKey('library-folders-tab')));
    await tester.pumpAndSettle();
    final menu = find.byKey(const ValueKey('source-menu-1'));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(menu));
    addTearDown(mouse.removePointer);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 650));
    await tester.pumpAndSettle();
    final trigger = find.descendant(
      of: menu,
      matching: find.byType(IconButton),
    );
    final name = tester.getSemantics(trigger).getSemanticsData().tooltip;
    expect(name, isNotEmpty);
    await mouse.down(tester.getCenter(menu));
    await mouse.up();
    await tester.pumpAndSettle();
    expect(tester.getSemantics(trigger).getSemanticsData().tooltip, name);
    expect(find.byKey(const ValueKey('source-rescan-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('source-issues-1')), findsNothing);
    expect(find.byKey(const ValueKey('source-remove-1')), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('source-remove-1')), findsNothing);
    final button = tester.widget<IconButton>(trigger);
    expect(button.focusNode?.hasFocus, isTrue);
    expect(gateway.removedSourceIds, isEmpty);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('source-remove-1')));
    await tester.pumpAndSettle();
    expect(gateway.removedSourceIds, [1]);
    expect(gateway.importedPaths, isEmpty);
    expect(controller.snapshot.sources, isEmpty);
    expect(controller.snapshot.tracks, isEmpty);
    expect(menu, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'keyboard opens the focused subfolder in Explorer without entering it',
    (tester) async {
      final root = p.absolute('Music');
      final catalog = LibrarySnapshot(
        sources: [
          SourceSummary(id: 1, path: root, state: SourceScanState.complete),
        ],
        tracks: [
          TrackSummary(
            id: 1,
            sourceId: 1,
            path: p.join(root, 'song.wav'),
            title: 'Song',
          ),
          for (var index = 0; index < 60; index++)
            TrackSummary(
              id: index + 2,
              sourceId: 1,
              path: p.join(root, 'Disc $index', 'song.wav'),
              title: 'Track $index',
            ),
        ],
      );
      final opened = <String>[];
      await pumpLibrary(
        tester,
        BrowserGateway(catalog),
        explorer: (path, {required select}) async {
          expect(select, isFalse);
          opened.add(path);
          return true;
        },
      );
      for (final key in [
        'library-folders-tab',
        'source-1',
        'collection-subfolders',
      ]) {
        await tester.tap(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
      }
      for (final key in [
        LogicalKeyboardKey.arrowDown,
        LogicalKeyboardKey.tab,
        LogicalKeyboardKey.enter,
      ]) {
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
      }
      expect(opened, [p.join(root, 'Disc 0')]);
      expect(find.text('Disc 0'), findsNothing);
      expect(
        find.byKey(const ValueKey('track-1')).hitTestable(),
        findsOneWidget,
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
