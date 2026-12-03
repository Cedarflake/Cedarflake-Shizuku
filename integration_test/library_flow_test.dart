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

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('real library import, sources, rescan and persistence', (
    tester,
  ) async {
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
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('import-folder')));
    await settledScan(tester, library);
    expect(library.snapshot.total, 6);
    expect(find.text('星の航路'), findsWidgets);
    expect(tester.takeException(), isNull);
    final ids = library.snapshot.tracks.map((t) => t.id).toSet();
    await tester.tap(find.text('音乐来源'));
    await tester.pumpAndSettle();
    expect(find.text(music.path), findsOneWidget);
    await tester.tap(find.text('重新扫描'));
    await settledScan(tester, library);
    expect(library.snapshot.tracks.map((t) => t.id).toSet(), ids);
    await tester.tap(find.text('音乐库'));
    await tester.pumpAndSettle();
    expect(find.text('星の航路'), findsWidgets);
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
