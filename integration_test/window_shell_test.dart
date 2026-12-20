import 'package:cedarflake_shizuku/app/presentation/shizuku_app.dart';
import 'package:cedarflake_shizuku/app/window/native_window_backend.dart';
import 'package:cedarflake_shizuku/app/window/window_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart' as desktop;

import 'support/window_waits.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Windows shell maximizes, restores, resizes and returns from open-source licenses',
    (tester) async {
      final backend = NativeWindowBackend.create();
      final controller = WindowController(backend);
      addTearDown(() async {
        await controller.retire();
        controller.dispose();
      });
      await tester.pumpWidget(
        ShizukuApp(
          window: controller,
          explorer: (_, {required select}) async => false,
          readSongFile: (_) async => null,
        ),
      );
      backend.show();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('window-maximize')));
      await waitForWindow(tester, () => controller.isMaximized);
      await tester.tap(find.byKey(const ValueKey('window-maximize')));
      await waitForWindow(tester, () => !controller.isMaximized);

      final window = desktop.WindowManager.instance.getCurrent()!;
      window.setSize(const Size(800, 600).toNative(), false);
      await waitForWindow(tester, () => window.size.toSize().width <= 810);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('open-source-licenses')));
      await tester.pumpAndSettle();
      expect(find.byType(LicensePage), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(LicensePage), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
