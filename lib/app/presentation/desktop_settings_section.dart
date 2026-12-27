import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/settings/presentation/settings_choice_button.dart';
import '../../features/settings/presentation/settings_page.dart';
import '../../features/settings/presentation/settings_section.dart';
import '../../l10n/app_localizations.dart';
import '../desktop/desktop_settings.dart';
import 'afterglow.dart';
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
      section: (open, focus) => _BehaviorSection(controller, open, focus),
      shortcuts: (back) => ShortcutPage(settings: controller, onBack: back),
    );
  }
}

class _BehaviorSection extends StatefulWidget {
  const _BehaviorSection(
    this.controller,
    this.openShortcuts,
    this.shortcutFocus,
  );
  final DesktopSettings controller;
  final VoidCallback openShortcuts;
  final FocusNode shortcutFocus;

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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 9,
      children: [
        SettingsInstrument(
          key: const ValueKey('open-shortcuts'),
          tone: AfterglowTone.berry,
          title: s.globalShortcuts,
          focusNode: widget.shortcutFocus,
          onTap: widget.openShortcuts,
          builder: (hovered) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                DesktopCommand.values.any(controller.unavailable)
                    ? s.keyOccupied
                    : controller.hasBindings
                    ? s.globalShortcutHelp
                    : s.keyUnset,
              ),
              _ShortcutKeys(hovered),
            ],
          ),
        ),
        SettingsSection(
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
          ],
        ),
      ],
    );
  }
}

class _ShortcutKeys extends StatelessWidget {
  const _ShortcutKeys(this.hovered);
  final bool hovered;

  @override
  Widget build(BuildContext context) {
    const tone = AfterglowTone.berry;
    final reduced =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.reduceMotionOf(context);
    Widget keyCap(IconData symbol, {bool wide = false}) {
      final pressed = wide && hovered;
      return AnimatedContainer(
        duration: reduced ? Duration.zero : Durations.short4,
        curve: Easing.standard,
        transform: Matrix4.translationValues(0, pressed ? 5 : 0, 0),
        width: wide ? 115 : 70,
        height: 63,
        decoration: BoxDecoration(
          color: tone.ink,
          borderRadius: BorderRadius.circular(wide ? 28 : 14),
          boxShadow: [
            BoxShadow(color: tone.accent, offset: Offset(0, pressed ? 2 : 7)),
          ],
        ),
        child: Icon(symbol, fill: 1, size: 31, color: tone.surface(context)),
      );
    }

    return ExcludeSemantics(
      child: SizedBox(
        height: 112,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Transform.rotate(
            angle: -.087,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                keyCap(Symbols.skip_previous_rounded),
                keyCap(Symbols.play_arrow_rounded, wide: true),
                keyCap(Symbols.skip_next_rounded),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
