import 'dart:async';

import 'package:cedarflake_shizuku/app/presentation/shizuku_app.dart';
import 'package:cedarflake_shizuku/app/window/window_controller.dart';
import 'package:cedarflake_shizuku/features/library/application/library_controller.dart';
import 'package:cedarflake_shizuku/features/library/application/library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_window_backend.dart';

void main() {
  testWidgets('narrow scaled library can browse sources and return to tracks', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(720, 560);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final gateway = _Gateway(_library(SourceScanState.complete));
    await _pumpLibrary(tester, gateway);

    expect(find.text('星の航路'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('sources-destination')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex,
      1,
    );
    expect(find.text(_sourcePath), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const ValueKey('library-destination')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex,
      0,
    );
    expect(find.text('星の航路'), findsOneWidget);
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
    await tester.tap(importButton);
    await tester.pump();
    expect(tester.widget<FloatingActionButton>(importButton).onPressed, isNull);
    firstChoice.complete(null);
    await tester.pumpAndSettle();
    expect(gateway.importedPaths, isEmpty);
    expect(
      tester.widget<FloatingActionButton>(importButton).onPressed,
      isNotNull,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(pickerCalls, 2);
    expect(gateway.importedPaths, [_sourcePath]);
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

    await tester.tap(find.byKey(const ValueKey('sources-destination')));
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
    await tester.tap(find.byKey(const ValueKey('library-destination')));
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
      await tester.tap(find.byKey(const ValueKey('sources-destination')));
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
