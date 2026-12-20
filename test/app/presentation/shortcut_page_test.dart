import 'package:cedarflake_shizuku/app/desktop/desktop_settings.dart';
import 'package:cedarflake_shizuku/app/presentation/close_prompt.dart';
import 'package:cedarflake_shizuku/app/presentation/desktop_settings_section.dart';
import 'package:cedarflake_shizuku/features/settings/presentation/settings_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/desktop_fixture.dart';

void main() {
  testWidgets('recording a registered combination cannot operate playback', (
    tester,
  ) async {
    final keys = FakeShortcutRegistry();
    final invoked = <DesktopCommand>[];
    final settings = DesktopSettings(null, keys, invoked.add);
    addTearDown(settings.dispose);
    final prompt = ClosePrompt();
    await tester.pumpWidget(
      desktopTestApp(
        prompt,
        Scaffold(
          body: DesktopSettingsScope(
            notifier: settings,
            child: Builder(
              builder: (context) => SettingsPage(
                behavior: DesktopSettingsScope.behavior(context),
              ),
            ),
          ),
        ),
      ),
    );
    final shortcuts = find.byKey(const ValueKey('open-shortcuts'));
    await tester.tap(shortcuts);
    await tester.pumpAndSettle();
    final play = find.byKey(const ValueKey('bind-togglePlay'));
    await tester.tap(play);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();
    expect(keys.active.keys, ['Ctrl+J']);
    await tester.tap(find.byKey(const ValueKey('bind-next')));
    await tester.pump();
    keys.active['Ctrl+J']!();
    await tester.pump();
    expect(invoked, isEmpty);
    expect(settings.binding(DesktopCommand.next), isNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    keys.active['Ctrl+J']!();
    expect(invoked, [DesktopCommand.togglePlay]);
    await tester.tap(find.byKey(const ValueKey('bind-next')));
    await tester.pump();
    final closing = prompt.shouldExit(
      settings,
      trayAvailable: true,
      hide: () {},
    );
    await tester.pumpAndSettle();
    expect(settings.onRecorded, isNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(await closing, isFalse);
    await tester.tap(play);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    expect(keys.active, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(shortcuts.hitTestable(), findsOneWidget);
  });
}
