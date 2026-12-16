import 'package:cedarflake_shizuku/app/desktop/desktop_settings.dart';
import 'package:cedarflake_shizuku/app/presentation/close_prompt.dart';
import 'package:cedarflake_shizuku/app/presentation/desktop_settings_section.dart';
import 'package:cedarflake_shizuku/app/window/window_controller.dart';
import 'package:cedarflake_shizuku/features/settings/presentation/settings_page.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_window_backend.dart';

class _Store implements DesktopStore {
  DesktopPreferences? saved;
  bool writable = true;

  @override
  DesktopPreferences? read() => saved;

  @override
  bool save(DesktopPreferences value) {
    if (!writable) return false;
    saved = value;
    return true;
  }
}

class _Registry implements GlobalShortcutRegistry {
  final active = <String, VoidCallback>{};
  final unavailable = <String>{};

  @override
  bool register(String accelerator, VoidCallback action) {
    if (unavailable.contains(accelerator) || active.containsKey(accelerator)) {
      return false;
    }
    active[accelerator] = action;
    return true;
  }

  @override
  void unregister(String accelerator) => active.remove(accelerator);
  @override
  void dispose() => active.clear();
}

Widget _app(ClosePrompt prompt, Widget child) => MaterialApp(
  navigatorKey: prompt.navigator,
  locale: const Locale('zh'),
  localizationsDelegates: const [
    AppLocalizations.delegate,
    ...GlobalMaterialLocalizations.delegates,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  home: child,
);

void main() {
  test('shortcut replacement rolls back on conflict or failed save and recovers after restart', () {
    final store = _Store();
    final keys = _Registry();
    final invoked = <DesktopCommand>[];
    final settings = DesktopSettings(store, keys, invoked.add);
    const action = DesktopCommand.togglePlay;
    expect(settings.assign(action, 'Ctrl+P'), isNull);
    keys.unavailable.add('Ctrl+T');
    expect(settings.assign(action, 'Ctrl+T'), BindingError.unavailable);
    expect(
      settings.assign(DesktopCommand.next, 'Ctrl+P'),
      BindingError.duplicate,
    );
    store.writable = false;
    expect(settings.assign(action, 'Ctrl+J'), BindingError.save);
    expect(keys.active.keys, ['Ctrl+P']);
    keys.active['Ctrl+P']!();
    expect(invoked, [action]);
    settings.dispose();
    expect(keys.active, isEmpty);
    store.writable = true;
    keys.unavailable.add('Ctrl+P');
    final restored = DesktopSettings(store, keys, invoked.add);
    addTearDown(restored.dispose);
    expect(restored.unavailable(action), isTrue);
    keys.unavailable.clear();
    expect(restored.assign(action, 'Ctrl+P'), isNull);
    expect(restored.unavailable(action), isFalse);
    expect(restored.clear(), isTrue);
    expect(keys.active, isEmpty);
    expect(store.saved!.bindings, isEmpty);
  });

  testWidgets('recording a registered combination cannot operate playback', (
    tester,
  ) async {
    final keys = _Registry();
    final invoked = <DesktopCommand>[];
    final settings = DesktopSettings(null, keys, invoked.add);
    addTearDown(settings.dispose);
    final prompt = ClosePrompt();
    await tester.pumpWidget(
      _app(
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

  testWidgets(
    'close can cancel or hide without retiring and handles a missing tray',
    (tester) async {
      final prompt = ClosePrompt();
      final backend = FakeWindowBackend();
      final store = _Store();
      final settings = DesktopSettings(store, _Registry(), (_) {});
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
      await tester.pumpWidget(_app(prompt, const Scaffold()));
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

  test('direct exit skips the close preference and joins retirement', () async {
    final backend = FakeWindowBackend();
    var retired = 0;
    final window = WindowController(
      backend,
      shouldExit: () async => false,
      beforeClose: () async {
        retired++;
      },
    );
    addTearDown(window.dispose);
    await window.requestClose();
    expect(backend.disposalCount, 0);
    await window.exit();
    expect(retired, 1);
    expect(backend.disposalCount, 1);
  });
}
