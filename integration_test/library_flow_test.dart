import 'dart:io';

import 'package:cedarflake_shizuku/app/presentation/shizuku_app.dart';
import 'package:cedarflake_shizuku/app/window/native_window_backend.dart';
import 'package:cedarflake_shizuku/app/window/window_controller.dart';
import 'package:cedarflake_shizuku/features/library/adapters/sqlite_library_gateway.dart';
import 'package:cedarflake_shizuku/features/library/application/library_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:window_manager/window_manager.dart' as desktop;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('scaled native library import, issues, rescan and persistence', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(
          reduceMotion: true,
          disableAnimations: true,
        );
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final scratch = await Directory.systemTemp.createTemp(
      'shizuku-integration-',
    );
    final data = p.join(scratch.path, 'catalog');
    final music = await Directory(p.join(scratch.path, 'music')).create();
    final fixtures = Directory(p.absolute('test/fixtures/audio_metadata'));
    for (final name in [
      'tagged.mp3',
      'tagged.flac',
      'tagged.m4a',
      'tagged.ogg',
      'tagged.opus',
      'raw.aac',
    ]) {
      await File(p.join(fixtures.path, name)).copy(p.join(music.path, name));
    }
    final backend = NativeWindowBackend.create();
    final library = LibraryController(() => SqliteLibraryGateway.open(data));
    final window = WindowController(backend, beforeClose: library.retire);
    addTearDown(() async {
      await library.retire();
      library.dispose();
      await window.retire();
      window.dispose();
      await scratch.delete(recursive: true);
    });
    await library.initialize();
    await tester.pumpWidget(
      ShizukuApp(
        window: window,
        library: library,
        selectFolder: () async => music.path,
      ),
    );
    backend.show();
    final nativeWindow = desktop.WindowManager.instance.getCurrent();
    if (nativeWindow == null) throw StateError('The native window is missing.');
    const targetSize = Size(720, 560);
    nativeWindow.setSize(targetSize.toNative(), false);
    await waitForWindowSize(tester, nativeWindow, targetSize);
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(Scaffold).last);
    expect(MediaQuery.textScalerOf(context).scale(14), 28);
    expect(MediaQuery.reduceMotionOf(context), isTrue);
    expect(MediaQuery.disableAnimationsOf(context), isTrue);
    expect(tester.takeException(), isNull);
    final importFolder = find.byKey(const ValueKey('import-folder'));
    await tester.ensureVisible(importFolder);
    await tester.pumpAndSettle();
    expect(importFolder.hitTestable(), findsOneWidget);
    await tester.tap(importFolder);
    await settledScan(tester, library);
    expect(library.snapshot.total, 6);
    expect(find.text('星の航路'), findsWidgets);
    expect(tester.takeException(), isNull);
    final ids = library.snapshot.tracks.map((t) => t.id).toSet();
    final menu = find.byKey(const ValueKey('navigation-menu'));
    await tester.ensureVisible(menu);
    await tester.pumpAndSettle();
    await tester.tap(menu);
    await tester.pumpAndSettle();
    final sources = find.byKey(const ValueKey('drawer-sources-destination'));
    await tester.ensureVisible(sources);
    await tester.pumpAndSettle();
    expect(sources.hitTestable(), findsOneWidget);
    await tester.tap(sources);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('navigation-drawer')), findsNothing);
    expect(tester.widget<IconButton>(menu).focusNode?.hasFocus, isTrue);
    expect(find.text(music.path), findsOneWidget);
    expect(library.snapshot.issues, isNotEmpty);
    final issuePath = library.snapshot.issues.first.path;
    final issueDetails = find.text(issuePath);
    final issueToggle = find
        .descendant(
          of: find.byType(ExpansionTile),
          matching: find.byType(ListTile),
        )
        .first;
    await tester.ensureVisible(issueToggle);
    await tester.pumpAndSettle();
    expect(issueToggle.hitTestable(), findsOneWidget);
    expect(issueDetails, findsNothing);
    await tester.tap(issueToggle);
    await tester.pumpAndSettle();
    await tester.ensureVisible(issueDetails);
    await tester.pumpAndSettle();
    expect(issueDetails.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(issueToggle);
    await tester.pumpAndSettle();
    await tester.tap(issueToggle);
    await tester.pumpAndSettle();
    expect(issueDetails, findsNothing);
    final rescan = find.text('重新扫描');
    await tester.ensureVisible(rescan);
    await tester.pumpAndSettle();
    expect(rescan.hitTestable(), findsOneWidget);
    await tester.tap(rescan);
    await settledScan(tester, library);
    expect(library.snapshot.tracks.map((t) => t.id).toSet(), ids);
    final libraryDestination = find.byKey(
      const ValueKey('library-destination'),
    );
    await tester.ensureVisible(libraryDestination);
    await tester.pumpAndSettle();
    expect(libraryDestination.hitTestable(), findsOneWidget);
    await tester.tap(libraryDestination);
    await tester.pumpAndSettle();
    expect(find.text('星の航路'), findsWidgets);
    expect(tester.takeException(), isNull);
    await library.retire();
    final reopened = await SqliteLibraryGateway.open(data);
    try {
      expect((await reopened.snapshot(0)).total, 6);
    } finally {
      await reopened.close();
    }
    expect(tester.takeException(), isNull);
  });
}

Future<void> waitForWindowSize(
  WidgetTester tester,
  desktop.Window window,
  Size target,
) async {
  bool matches() {
    final actual = window.size.toSize();
    return (actual.width - target.width).abs() <= 1 &&
        (actual.height - target.height).abs() <= 1;
  }

  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!matches() && DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 20));
  }
  expect(
    matches(),
    isTrue,
    reason: 'The native window did not resize to $target.',
  );
}

Future<void> settledScan(WidgetTester tester, LibraryController library) async {
  final deadline = DateTime.now().add(const Duration(seconds: 20));
  while (library.importing || library.snapshot.scanning) {
    if (DateTime.now().isAfter(deadline)) {
      throw StateError('Library import did not finish');
    }
    await tester.pump(const Duration(milliseconds: 30));
  }
  await tester.pumpAndSettle();
}
