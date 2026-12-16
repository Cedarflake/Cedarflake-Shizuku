import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/app_notifications.dart';
import '../../../app/presentation/shizuku_licenses.dart';
import '../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../l10n/app_localizations.dart';
import '../../playback/presentation/wave_sync_scope.dart';
import '../../playback/application/playback_audio.dart';
import '../application/appearance_controller.dart';
import '../application/theme_controller.dart';
import '../domain/app_theme_mode.dart';
import '../domain/appearance_preferences.dart';
import 'appearance_scope.dart';
import 'lyric_style_dialog.dart';
import 'playback_preferences.dart';
import 'settings_choice_button.dart';
import 'settings_section.dart';
import 'wave_sync_setting.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({this.theme, this.behavior, this.audio, super.key});

  final ThemeController? theme;
  final Widget? behavior;
  final PlaybackAudio? audio;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final appearance = AppearanceScope.of(context);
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
                    if (behavior case final section?) ...[
                      section,
                      const SizedBox(height: 28),
                    ],
                    if (this.theme != null || appearance != null) ...[
                      SettingsSection(
                        title: strings.personalization,
                        children: [
                          if (this.theme case final controller?)
                            _ThemeSetting(controller: controller),
                          if (appearance != null)
                            ..._appearanceSettings(context, appearance),
                        ],
                      ),
                      const SizedBox(height: 28),
                    ],
                    if (audio case final preferences?) ...[
                      PlaybackPreferences(
                        audio: preferences,
                        sync: WaveSyncScope.of(context),
                      ),
                      const SizedBox(height: 28),
                    ] else if (WaveSyncScope.of(context) case final sync?) ...[
                      SettingsSection(
                        title: strings.playbackSettings,
                        children: [WaveSyncSetting(sync: sync)],
                      ),
                      const SizedBox(height: 28),
                    ],
                    SettingsSection(
                      title: strings.settingsAbout,
                      children: [
                        SettingsRow(
                          icon: Symbols.info_rounded,
                          title: strings.settingsVersion,
                          subtitle: Text('${strings.appName} $shizukuVersion'),
                        ),
                        SettingsRow(
                          key: const ValueKey('open-source-licenses'),
                          icon: Symbols.code_rounded,
                          title: strings.openSourceLicenses,
                          subtitle: Text(strings.openSourceLicensesHelp),
                          trailing: const Icon(Symbols.chevron_right_rounded),
                          onTap: () => showShizukuLicenses(context),
                        ),
                      ],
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

void _saveSetting(
  BuildContext context,
  bool Function() change,
  bool Function() retry,
  String error,
) {
  if (change()) return;
  final notifications = AppNotifications.of(context);
  final strings = AppLocalizations.of(context);
  void showError() {
    notifications.show(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        hitTestBehavior: HitTestBehavior.deferToChild,
        content: Text(error),
        persist: false,
        action: SnackBarAction(
          label: strings.retry,
          onPressed: () {
            if (notifications.mounted && !retry()) showError();
          },
        ),
      ),
    );
  }

  showError();
}

class _ThemeSetting extends StatelessWidget {
  const _ThemeSetting({required this.controller});

  final ThemeController controller;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    return SettingsRow(
      icon: Symbols.palette_rounded,
      title: strings.theme,
      subtitle: Text(strings.themeHelp),
      trailing: SettingsChoiceButton<AppThemeMode>(
        buttonKey: const ValueKey('theme-mode'),
        label: strings.theme,
        value: controller.mode,
        labels: {
          AppThemeMode.system: strings.themeSystem,
          AppThemeMode.light: strings.themeLight,
          AppThemeMode.dark: strings.themeDark,
        },
        onSelected: (mode) => _saveSetting(
          context,
          () => controller.selectMode(mode),
          () => controller.selectMode(controller.mode),
          strings.themeSaveFailed,
        ),
      ),
    );
  }
}

List<Widget> _appearanceSettings(
  BuildContext context,
  AppearanceController appearance,
) {
  final strings = AppLocalizations.of(context);
  final lyrics = appearance.lyrics;
  final lyricFont = lyricFontLabels(strings)[lyrics.font]!;
  final theme = Theme.of(context);
  final titleStyle = theme.textTheme.bodyLarge?.copyWith(
    fontWeight: FontWeight.w600,
  );
  const padding = EdgeInsets.symmetric(horizontal: 20, vertical: 8);
  void save(bool Function() change) => _saveSetting(
    context,
    change,
    appearance.save,
    strings.r7AppearanceSaveFailed,
  );

  return [
    SwitchListTile(
      contentPadding: padding,
      minLeadingWidth: 24,
      horizontalTitleGap: 20,
      secondary: const Icon(Symbols.colors_rounded),
      title: Text(strings.r7CoverColor, style: titleStyle),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          strings.r7CoverColorHelp,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
      value: appearance.coverColor,
      onChanged: (value) => save(() => appearance.setCoverColor(value)),
    ),
    ListTile(
      contentPadding: padding,
      minLeadingWidth: 24,
      horizontalTitleGap: 20,
      leading: const Icon(Symbols.text_fields_rounded),
      title: Text(strings.r7InterfaceFont, style: titleStyle),
      trailing: SettingsChoiceButton<InterfaceFont>(
        buttonKey: const ValueKey('interface-font'),
        label: strings.r7InterfaceFont,
        value: appearance.font,
        labels: {
          InterfaceFont.system: strings.r7FontDefault,
          InterfaceFont.yahei: strings.r7FontYahei,
          InterfaceFont.dengxian: strings.r7FontDengxian,
        },
        onSelected: (value) => save(() => appearance.setFont(value)),
      ),
    ),
    SettingsRow(
      icon: Symbols.lyrics_rounded,
      title: strings.r7LyricStyle,
      subtitle: Text('$lyricFont · ${lyrics.size}'),
      trailing: const Icon(Symbols.chevron_right_rounded),
      onTap: () => showLyricStyleDialog(context),
    ),
  ];
}
