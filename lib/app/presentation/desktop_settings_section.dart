import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/settings/presentation/settings_choice_button.dart';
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

  static Widget? section(BuildContext context) {
    final controller = context
        .dependOnInheritedWidgetOfExactType<DesktopSettingsScope>()
        ?.notifier;
    return controller == null ? null : _BehaviorSection(controller);
  }
}

class _BehaviorSection extends StatefulWidget {
  const _BehaviorSection(this.controller);
  final DesktopSettings controller;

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
      title: s.windowBehavior,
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
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              allowSnapshotting: false,
              builder: (_) => ShortcutPage(settings: controller),
            ),
          ),
        ),
      ],
    );
  }
}
