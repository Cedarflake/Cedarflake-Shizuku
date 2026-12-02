import 'package:cedarflake_shizuku/app/presentation/shizuku_app.dart';
import 'package:cedarflake_shizuku/app/window/window_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_window_backend.dart';

void main() {
  testWidgets(
    'window actions and about return remain reachable at 200% text scale',
    (tester) async {
      tester.view.physicalSize = const Size(720, 560);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final backend = FakeWindowBackend();
      final controller = WindowController(backend);
      addTearDown(() async {
        await controller.retire();
        controller.dispose();
      });
      await tester.pumpWidget(
        ShizukuApp(window: controller, nativeRegions: false),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('window-maximize')));
      await tester.pump();
      expect(controller.isMaximized, isTrue);
      await tester.tap(find.byKey(const ValueKey('window-maximize')));
      await tester.pump();
      expect(controller.isMaximized, isFalse);
      await tester.tap(find.byKey(const ValueKey('about')));
      await tester.pumpAndSettle();
      expect(find.byType(AboutDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(AboutDialog), findsNothing);
      await tester.tap(find.byKey(const ValueKey('window-minimize')));
      expect(backend.operations.last, 'minimize');
    },
  );

  testWidgets('keyboard activation returns focus from about to its entry', (
    tester,
  ) async {
    final backend = FakeWindowBackend();
    final controller = WindowController(backend);
    addTearDown(() async {
      await controller.retire();
      controller.dispose();
    });
    await tester.pumpWidget(
      ShizukuApp(window: controller, nativeRegions: false),
    );
    await tester.pumpAndSettle();
    for (var index = 0; index < 4; index++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(AboutDialog), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(AboutDialog), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
