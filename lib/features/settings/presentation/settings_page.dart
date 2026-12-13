import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/app_notifications.dart';
import '../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../l10n/app_localizations.dart';
import '../../playback/presentation/wave_sync_scope.dart';
import 'wave_sync_setting.dart';
import '../application/theme_controller.dart';
import '../domain/app_theme_mode.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({this.theme, super.key});

  final ThemeController? theme;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final theme = Theme.of(context);
    const version = '0.1.0';
    return CustomScrollView(
      key: const PageStorageKey('settings'),
      slivers: [
        SliverPadding(
          padding: ShizukuScrollBehavior.contentPadding(
            horizontal: 32,
            top: 24,
            bottom: 64,
          ),
          sliver: SliverToBoxAdapter(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 980),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(Symbols.settings_rounded, size: 30),
                        const SizedBox(width: 12),
                        Text(
                          strings.settings,
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 36),
                    if (this.theme case final controller?) ...[
                      _ThemeSetting(controller: controller),
                      const SizedBox(height: 16),
                    ],
                    if (WaveSyncScope.of(context) case final sync?) ...[
                      WaveSyncSetting(sync: sync),
                      const SizedBox(height: 16),
                    ],
                    Card.filled(
                      margin: EdgeInsets.zero,
                      elevation: 0,
                      color: theme.colorScheme.surfaceContainerLow,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        key: const ValueKey('about'),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 8,
                        ),
                        minLeadingWidth: 24,
                        horizontalTitleGap: 20,
                        leading: const Icon(Symbols.info_rounded),
                        title: Text(
                          strings.aboutApp,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            version,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        trailing: const Icon(Symbols.chevron_right_rounded),
                        onTap: () => showAboutDialog(
                          context: context,
                          applicationName: strings.appName,
                          applicationVersion: version,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ThemeSetting extends StatelessWidget {
  const _ThemeSetting({required this.controller});

  final ThemeController controller;

  void _select(BuildContext context, AppThemeMode mode) {
    final notifications = AppNotifications.of(context);
    final strings = AppLocalizations.of(context);
    void save(AppThemeMode selection) {
      if (!notifications.mounted || controller.selectMode(selection)) return;
      notifications.show(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          hitTestBehavior: HitTestBehavior.deferToChild,
          content: Text(strings.themeSaveFailed),
          persist: false,
          action: SnackBarAction(
            label: strings.retry,
            onPressed: () => save(controller.mode),
          ),
        ),
      );
    }

    save(mode);
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Card.filled(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: theme.colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        minLeadingWidth: 24,
        horizontalTitleGap: 20,
        leading: const Icon(Symbols.palette_rounded),
        title: Text(
          strings.theme,
          style: theme.textTheme.bodyLarge?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        trailing: _ThemeChoice(
          value: controller.mode,
          onSelected: (mode) => _select(context, mode),
        ),
      ),
    );
  }
}

class _ThemeChoice extends StatefulWidget {
  const _ThemeChoice({required this.value, required this.onSelected});

  final AppThemeMode value;
  final ValueChanged<AppThemeMode> onSelected;

  @override
  State<_ThemeChoice> createState() => _ThemeChoiceState();
}

class _ThemeChoiceState extends State<_ThemeChoice> {
  final _buttonFocus = FocusNode();
  bool _open = false;

  @override
  void dispose() {
    _buttonFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final labels = {
      AppThemeMode.system: strings.themeSystem,
      AppThemeMode.light: strings.themeLight,
      AppThemeMode.dark: strings.themeDark,
    };
    return MenuAnchor(
      crossAxisUnconstrained: false,
      style: const MenuStyle(
        visualDensity: VisualDensity.standard,
        padding: WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 8)),
        minimumSize: WidgetStatePropertyAll(Size(112, 0)),
        maximumSize: WidgetStatePropertyAll(Size(280, double.infinity)),
      ),
      childFocusNode: _buttonFocus,
      animated:
          !(MediaQuery.disableAnimationsOf(context) ||
              MediaQuery.reduceMotionOf(context)),
      semanticLabel: strings.theme,
      onOpen: () => setState(() => _open = true),
      onClose: () => setState(() => _open = false),
      menuChildren: [
        for (final entry in labels.entries)
          Semantics(
            checked: entry.key == widget.value,
            inMutuallyExclusiveGroup: true,
            child: MenuItemButton(
              style: const ButtonStyle(
                padding: WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 12),
                ),
                minimumSize: WidgetStatePropertyAll(Size(112, 48)),
                maximumSize: WidgetStatePropertyAll(Size(280, double.infinity)),
              ),
              onPressed: () => widget.onSelected(entry.key),
              leadingIcon: SizedBox(
                width: 8,
                child: entry.key == widget.value
                    ? const Icon(Symbols.circle_rounded, size: 6, fill: 1)
                    : null,
              ),
              child: Text(entry.value),
            ),
          ),
      ],
      builder: (context, menu, child) => Semantics(
        label: strings.theme,
        child: TextButton.icon(
          key: const ValueKey('theme-mode'),
          focusNode: _buttonFocus,
          onPressed: () => menu.isOpen ? menu.close() : menu.open(),
          iconAlignment: IconAlignment.end,
          icon: Icon(
            _open ? Symbols.expand_less_rounded : Symbols.expand_more_rounded,
          ),
          label: Text(labels[widget.value]!),
        ),
      ),
    );
  }
}
