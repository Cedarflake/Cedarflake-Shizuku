import 'package:cedarflake_shizuku/app/desktop/desktop_settings.dart';
import 'package:cedarflake_shizuku/app/presentation/close_prompt.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

class MemoryDesktopStore implements DesktopStore {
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

class FakeShortcutRegistry implements GlobalShortcutRegistry {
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

Widget desktopTestApp(ClosePrompt prompt, Widget child) => MaterialApp(
  navigatorKey: prompt.navigator,
  locale: const Locale('zh'),
  localizationsDelegates: const [
    AppLocalizations.delegate,
    ...GlobalMaterialLocalizations.delegates,
  ],
  supportedLocales: AppLocalizations.supportedLocales,
  home: child,
);
