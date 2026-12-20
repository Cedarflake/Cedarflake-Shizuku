import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/settings/presentation/settings_choice_button.dart';
import '../../features/settings/presentation/settings_page.dart';
import '../../features/settings/presentation/settings_section.dart';
import '../../l10n/app_localizations.dart';
import '../desktop/desktop_settings.dart';
import 'shortcut_page.dart';

class DesktopSettingsScope extends InheritedNotifier<DesktopSettings> {
  const DesktopSettingsScope({
    required super.notifier,
    required super.child,
    super.key,
  });

  static SettingsBehavior? behavior(BuildContext context) {
    final controller = context
        .dependOnInheritedWidgetOfExactType<DesktopSettingsScope>()
        ?.notifier;
    if (controller == null) return null;
    return (
      section: (open) => _BehaviorSection(controller, open),
      shortcuts: (back) => ShortcutPage(settings: controller, onBack: back),
    );
  }
}

class _BehaviorSection extends StatefulWidget {
  const _BehaviorSection(this.controller, this.openShortcuts);
  final DesktopSettings controller;
  final VoidCallback openShortcuts;

  @override
  State<_BehaviorSection> createState() => _BehaviorSectionState();
}

class _BehaviorSectionState extends State<_BehaviorSection> {
  bool failed = false;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final controller = widget.controller;
    final choices = {
      CloseAction.ask: s.closeAlwaysAsk,
      CloseAction.tray: s.closeToTray,
      CloseAction.exit: s.exitApplication,
    };
    return SettingsSection(
      title: s.settingsWindowAndShortcuts,
      children: [
        SettingsRow(
          icon: Symbols.desktop_windows_rounded,
          title: s.onWindowClose,
          subtitle: Text(
            failed ? s.behaviorSaveError : s.closeHelp,
            style: failed
                ? TextStyle(color: Theme.of(context).colorScheme.error)
                : null,
          ),
          trailing: SettingsChoiceButton<CloseAction>(
            buttonKey: const ValueKey('close-action'),
            label: s.onWindowClose,
            value: controller.close,
            labels: choices,
            onSelected: (value) {
              final saved = controller.select(value);
              setState(() => failed = !saved);
            },
          ),
        ),
        SettingsRow(
          key: const ValueKey('open-shortcuts'),
          icon: Symbols.keyboard_rounded,
          title: s.globalShortcuts,
          subtitle: Text(
            DesktopCommand.values.any(controller.unavailable)
                ? s.keyOccupied
                : controller.hasBindings
                ? s.globalShortcutHelp
                : s.keyUnset,
          ),
          trailing: const Icon(Symbols.chevron_right_rounded),
          onTap: widget.openShortcuts,
        ),
      ],
    );
  }
}
