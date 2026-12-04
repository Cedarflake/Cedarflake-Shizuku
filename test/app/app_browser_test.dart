import 'dart:async';

import 'package:cedarflake_shizuku/app/presentation/shizuku_app.dart';
import 'package:cedarflake_shizuku/app/window/window_controller.dart';
import 'package:cedarflake_shizuku/features/library/application/library_controller.dart';
import 'package:cedarflake_shizuku/features/library/application/library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_navigation/material_navigation.dart' as nav;
import 'package:material_ui/material_ui.dart';

import '../support/fake_window_backend.dart';

void main() {
  testWidgets('scaled library tabs own sources while settings retains About', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(720, 560);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _pumpLibrary(tester, _Gateway(_library(SourceScanState.complete)));

    expect(find.text('星の航路').hitTestable(), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('library-folders-tab')));
    await tester.pumpAndSettle();
    expect(find.text(_sourcePath).hitTestable(), findsOneWidget);
    expect(
      tester
          .widget<nav.NavigationRail>(find.byType(nav.NavigationRail))
          .selectedIndex,
      0,
    );
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('settings')));
    await tester.pumpAndSettle();
    expect(find.text(_sourcePath), findsNothing);
    expect(find.byType(TabBar), findsNothing);
    expect(
      tester
          .widget<nav.NavigationRail>(find.byType(nav.NavigationRail))
          .selectedIndex,
      isNull,
    );
    final about = find.byKey(const ValueKey('about'));
    await tester.ensureVisible(about);
    var aboutFocused = false;
    for (var attempt = 0; attempt < 12 && !aboutFocused; attempt++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      FocusManager.instance.primaryFocus?.context?.visitAncestorElements((
        element,
      ) {
        aboutFocused = element == tester.element(about);
        return !aboutFocused;
      });
    }
    expect(aboutFocused, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(AboutDialog), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(AboutDialog), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(AboutDialog), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('library-destination')));
    await tester.pumpAndSettle();
    expect(find.text(_sourcePath).hitTestable(), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('library-songs-tab')));
    await tester.pumpAndSettle();
    expect(find.text('星の航路').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancelled folder picker can reopen and submit a later choice', (
    tester,
  ) async {
    final gateway = _Gateway(const LibrarySnapshot());
    final firstChoice = Completer<String?>();
    var pickerCalls = 0;
    await _pumpLibrary(
      tester,
      gateway,
      selectFolder: () async {
        pickerCalls++;
        return pickerCalls == 1 ? firstChoice.future : _sourcePath;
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
    expect(gateway.importedPaths, [_sourcePath]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow navigation closes by Escape, selection and scrim', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(720, 560);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _pumpLibrary(tester, _Gateway(_library(SourceScanState.complete)));
    final menu = find.byKey(const ValueKey('navigation-menu'));
    final rail = find.byType(nav.NavigationRail);
    final navigation = nav.NavigationRail.of(tester.element(menu));
    final strings = AppLocalizations.of(tester.element(menu));
    expect(tester.widget<IconButton>(menu).tooltip, strings.navigation);
    final trackPosition = tester.getTopLeft(find.text('星の航路'));

    await tester.tap(menu, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(navigation.isOpen, isTrue);
    expect(tester.widget<IconButton>(menu).tooltip, strings.collapseNavigation);
    expect(navigation.isModal, isTrue);
    expect(FocusManager.instance.highlightMode, FocusHighlightMode.touch);
    expect(menu.hitTestable(), findsOneWidget);
    expect(tester.widget<nav.NavigationRail>(rail).selectedIndex, 0);
    expect(tester.getTopLeft(find.text('星の航路')), trackPosition);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.highlightMode, FocusHighlightMode.traditional);
    expect(navigation.isOpen, isFalse);
    expect(tester.widget<IconButton>(menu).tooltip, strings.navigation);
    expect(navigation.isModal, isFalse);
    expect(tester.widget<IconButton>(menu).focusNode?.hasFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(navigation.isModal, isTrue);
    final settings = find.byKey(const ValueKey('settings'));
    await tester.ensureVisible(settings);
    await tester.pumpAndSettle();
    expect(settings.hitTestable(), findsOneWidget);
    await tester.tap(settings);
    await tester.pumpAndSettle();
    expect(navigation.isOpen, isFalse);
    expect(tester.widget<IconButton>(menu).tooltip, strings.navigation);
    expect(navigation.isModal, isFalse);
    expect(find.byKey(const ValueKey('about')), findsOneWidget);
    expect(tester.widget<IconButton>(menu).focusNode?.hasFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(navigation.isModal, isTrue);
    final bounds = tester.getRect(find.byType(Scaffold).last);
    await tester.tapAt(Offset(bounds.right - 16, bounds.center.dy));
    await tester.pumpAndSettle();
    expect(navigation.isOpen, isFalse);
    expect(tester.widget<IconButton>(menu).tooltip, strings.navigation);
    expect(navigation.isModal, isFalse);
    expect(tester.widget<IconButton>(menu).focusNode?.hasFocus, isTrue);
    expect(find.byKey(const ValueKey('about')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide navigation stays inline and retires a resized overlay', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await _pumpLibrary(tester, _Gateway(_library(SourceScanState.complete)));
    final menu = find.byKey(const ValueKey('navigation-menu'));
    final rail = find.byType(nav.NavigationRail);
    final navigation = nav.NavigationRail.of(tester.element(menu));
    final strings = AppLocalizations.of(tester.element(menu));
    expect(tester.widget<IconButton>(menu).tooltip, strings.navigation);

    await tester.tap(menu, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(rail, findsOneWidget);
    expect(navigation.isOpen, isTrue);
    expect(tester.widget<IconButton>(menu).tooltip, strings.collapseNavigation);
    expect(navigation.isModal, isFalse);
    expect(FocusManager.instance.highlightMode, FocusHighlightMode.touch);
    expect(tester.widget<IconButton>(menu).focusNode?.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(FocusManager.instance.highlightMode, FocusHighlightMode.traditional);
    expect(
      tester
          .widget<FloatingActionButton>(
            find.byKey(const ValueKey('import-folder')),
          )
          .focusNode
          ?.hasFocus,
      isTrue,
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.moveTo(tester.getCenter(menu));
    await tester.pump();
    expect(FocusManager.instance.highlightMode, FocusHighlightMode.traditional);
    await mouse.removePointer();
    await tester.tap(
      find.byKey(const ValueKey('settings')),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(tester.widget<nav.NavigationRail>(rail).selectedIndex, isNull);
    expect(navigation.isOpen, isTrue);
    expect(tester.widget<IconButton>(menu).tooltip, strings.collapseNavigation);
    expect(find.byKey(const ValueKey('about')), findsOneWidget);

    tester.view.physicalSize = const Size(720, 560);
    await tester.pumpAndSettle();
    expect(rail, findsOneWidget);
    expect(navigation.isOpen, isFalse);
    expect(tester.widget<IconButton>(menu).tooltip, strings.navigation);
    expect(navigation.isModal, isFalse);
    expect(tester.widget<IconButton>(menu).focusNode?.hasFocus, isTrue);
    await tester.tap(menu, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(navigation.isOpen, isTrue);
    expect(tester.widget<IconButton>(menu).tooltip, strings.collapseNavigation);
    expect(navigation.isModal, isTrue);

    tester.view.physicalSize = const Size(1100, 760);
    await tester.pumpAndSettle();
    expect(rail, findsOneWidget);
    expect(navigation.isOpen, isFalse);
    expect(tester.widget<IconButton>(menu).tooltip, strings.navigation);
    expect(navigation.isModal, isFalse);
    expect(tester.widget<IconButton>(menu).focusNode?.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(navigation.isOpen, isTrue);
    expect(tester.widget<IconButton>(menu).tooltip, strings.collapseNavigation);
    expect(navigation.isModal, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('scan issues can expand, collapse and return to the library', (
    tester,
  ) async {
    const issuePath = r'C:\Music\原版专辑\unreadable.flac';
    final gateway = _Gateway(
      _library(
        SourceScanState.complete,
        issues: const [
          ScanIssue(
            sourceId: 1,
            path: issuePath,
            kind: ScanIssueKind.inspection,
          ),
        ],
      ),
    );
    await _pumpLibrary(tester, gateway);

    await tester.tap(find.byKey(const ValueKey('library-folders-tab')));
    await tester.pumpAndSettle();
    final issues = find.byType(ExpansionTile);
    final issueToggle = find
        .descendant(of: issues, matching: find.byType(ListTile))
        .first;
    await tester.ensureVisible(issues);
    expect(find.text(issuePath), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(issueToggle);
    await tester.pumpAndSettle();
    expect(find.text(issuePath), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(issueToggle);
    await tester.pumpAndSettle();
    expect(find.text(issuePath), findsNothing);
    await tester.tap(find.byKey(const ValueKey('library-songs-tab')));
    await tester.pumpAndSettle();
    expect(find.text('星の航路'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'stop stays pending until the scan retires and then permits resume',
    (tester) async {
      final gateway = _Gateway(_library(SourceScanState.scanning));
      final stopCompletion = Completer<void>();
      gateway.stopCompletion = stopCompletion;
      final controller = await _pumpLibrary(tester, gateway, settle: false);
      await tester.pump();
      expect(find.byKey(const ValueKey('scan-progress')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('stop-scan')));
      await tester.pump();
      expect(gateway.stopCalls, 1);
      expect(controller.stopping, isTrue);
      expect(
        tester
            .widget<TextButton>(find.byKey(const ValueKey('stop-scan')))
            .onPressed,
        isNull,
      );
      expect(find.byKey(const ValueKey('scan-progress')), findsOneWidget);

      stopCompletion.complete();
      await tester.pumpAndSettle();
      expect(controller.stopping, isFalse);
      expect(controller.snapshot.scanning, isFalse);
      expect(find.byKey(const ValueKey('scan-progress')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('library-folders-tab')));
      await tester.pumpAndSettle();
      final resume = find.descendant(
        of: find.byType(Card),
        matching: find.byType(TextButton),
      );
      await tester.ensureVisible(resume);
      await tester.tap(resume);
      await tester.pumpAndSettle();
      expect(gateway.importedPaths, [_sourcePath]);
    },
  );
}

const _sourcePath = r'C:\Music\原版专辑';

LibrarySnapshot _library(
  SourceScanState state, {
  List<ScanIssue> issues = const [],
}) => LibrarySnapshot(
  sources: [SourceSummary(id: 1, path: _sourcePath, state: state, visited: 12)],
  tracks: const [
    TrackSummary(
      id: 2,
      sourceId: 1,
      path: r'C:\Music\原版专辑\星の航路.flac',
      title: '星の航路',
      artist: 'Original Artist',
      album: 'Original Album',
      durationMs: 125000,
    ),
  ],
  issues: issues,
  total: 1,
);

Future<LibraryController> _pumpLibrary(
  WidgetTester tester,
  _Gateway gateway, {
  Future<String?> Function()? selectFolder,
  bool settle = true,
}) async {
  final controller = LibraryController(() async => gateway);
  final window = WindowController(FakeWindowBackend());
  addTearDown(() async {
    await controller.retire();
    controller.dispose();
    await window.retire();
    window.dispose();
  });
  await controller.initialize();
  await tester.pumpWidget(
    ShizukuApp(
      window: window,
      library: controller,
      nativeRegions: false,
      selectFolder: selectFolder ?? () async => null,
    ),
  );
  if (settle) await tester.pumpAndSettle();
  return controller;
}

class _Gateway implements LibraryGateway {
  @override
  Future<List<TrackSummary>> playbackTracks() async =>
      (await snapshot(0)).tracks;

  _Gateway(this.value);
  LibrarySnapshot value;
  final _changes = StreamController<void>.broadcast();
  final importedPaths = <String>[];
  Completer<void>? stopCompletion;
  int stopCalls = 0;

  @override
  Stream<void> get changes => _changes.stream;
  @override
  Future<LibrarySnapshot> snapshot(int page) async => value;
  @override
  Future<void> importFolder(String path) async {
    importedPaths.add(path);
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    await stopCompletion?.future;
    value = _library(SourceScanState.stopped);
    _changes.add(null);
  }

  @override
  Future<void> close() => _changes.close();
}
