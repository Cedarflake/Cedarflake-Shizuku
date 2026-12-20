import 'package:cedarflake_shizuku/app/desktop/desktop_settings.dart';
import 'package:cedarflake_shizuku/app/presentation/close_prompt.dart';
import 'package:cedarflake_shizuku/app/window/window_controller.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_window_backend.dart';
import '../support/desktop_fixture.dart';

void main() {
  testWidgets(
    'close can cancel or hide without retiring and handles a missing tray',
    (tester) async {
      final prompt = ClosePrompt();
      final backend = FakeWindowBackend();
      final store = MemoryDesktopStore();
      final settings = DesktopSettings(store, FakeShortcutRegistry(), (_) {});
      addTearDown(settings.dispose);
      var hidden = 0;
      var retired = 0;
      bool tray = true;
      final window = WindowController(
        backend,
        shouldExit: () => prompt.shouldExit(
          settings,
          trayAvailable: tray,
          hide: () => hidden++,
        ),
        beforeClose: () async {
          retired++;
        },
      );
      addTearDown(window.dispose);
      await tester.pumpWidget(desktopTestApp(prompt, const Scaffold()));
      final s = lookupAppLocalizations(const Locale('zh'));
      backend.closes.add(null);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(window.isClosing, isFalse);
      expect(hidden, 0);
      backend.closes.add(null);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Checkbox));
      await tester.tap(find.text(s.closeToTray));
      await tester.pumpAndSettle();
      expect(store.saved!.close, CloseAction.tray);
      backend.closes.add(null);
      await tester.pumpAndSettle();
      expect(hidden, 2);
      expect(retired, 0);
      tray = false;
      backend.closes.add(null);
      await tester.pumpAndSettle();
      expect(find.text(s.closeToTray), findsNothing);
      await tester.tapAt(const Offset(8, 8));
      await tester.pumpAndSettle();
      expect(hidden, 2);
      expect(window.isClosing, isFalse);
      expect(window.closeFailed, isFalse);
    },
  );
}
