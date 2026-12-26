import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/app_notifications.dart';
import '../../../app/presentation/shizuku_licenses.dart';
import '../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../l10n/app_localizations.dart';
import '../../playback/presentation/widgets/wave_sync_scope.dart';
import '../../playback/application/audio/playback_audio.dart';
import '../application/appearance_controller.dart';
import '../application/theme_controller.dart';
import '../domain/app_theme_mode.dart';
import '../domain/appearance_preferences.dart';
import 'appearance_scope.dart';
import 'equalizer.dart';
import 'lyric_style_dialog.dart';
import 'output_device_setting.dart';
import 'playback_preferences.dart';
import 'settings_choice_button.dart';
import 'settings_section.dart';
import 'update_settings.dart';
import 'wave_sync_setting.dart';

typedef SettingsBehavior = ({
  Widget Function(VoidCallback openShortcuts) section,
  Widget Function(VoidCallback onBack) shortcuts,
});

enum _SettingsView { main, equalizer, shortcuts }

class SettingsPage extends StatefulWidget {
  const SettingsPage({this.theme, this.behavior, this.audio, super.key});

  final ThemeController? theme;
  final SettingsBehavior? behavior;
  final PlaybackAudio? audio;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _contentFocus = FocusNode(skipTraversal: true);
  _SettingsView _view = _SettingsView.main;

  void _selectPage(_SettingsView view) {
    _contentFocus.requestFocus();
    setState(() => _view = view);
  }

  @override
  void dispose() {
    _contentFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final audio = widget.audio;
    final behavior = widget.behavior;
    void back() => _selectPage(_SettingsView.main);
    final page = switch (_view) {
      _SettingsView.shortcuts when behavior != null => behavior.shortcuts(back),
      _SettingsView.equalizer when audio != null => EqualizerPage(
        sampleRate: audio.sampleRate,
        settings: audio.equalizer,
        onChanged: audio.setEqualizer,
        outputId: audio.outputId,
        onBack: back,
      ),
      _ => _settings(context),
    };
    final reduced =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.reduceMotionOf(context);
    return CallbackShortcuts(
      bindings: {
        if (_view != _SettingsView.main)
          const SingleActivator(LogicalKeyboardKey.escape): back,
      },
      child: Focus(
        focusNode: _contentFocus,
        child: AnimatedSwitcher(
          duration: reduced ? Duration.zero : Durations.medium1,
          switchInCurve: Easing.standardDecelerate,
          switchOutCurve: Easing.standardAccelerate,
          layoutBuilder: (current, outgoing) => Stack(
            fit: StackFit.expand,
            children: [
              if (outgoing.lastOrNull case final previous?)
                ExcludeSemantics(
                  child: ExcludeFocus(child: IgnorePointer(child: previous)),
                ),
              ?current,
            ],
          ),
          child: page,
        ),
      ),
    );
  }

  Widget _sections(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final appearance = AppearanceScope.of(context);
    final audio = widget.audio;
    final build = UpdateScope.of(context)?.build;
    final outputRows = <Widget>[
      if (audio != null)
        if (audio.output case final output?)
          OutputDeviceSetting(output: output, onChanged: audio.selectOutput),
      if (WaveSyncScope.of(context) case final sync?)
        WaveSyncSetting(sync: sync, showDeviceName: audio?.output == null),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 28,
      children: [
        if (audio != null)
          PlaybackPreferences(
            audio: audio,
            openEqualizer: () => _selectPage(_SettingsView.equalizer),
          ),
        if (outputRows.isNotEmpty)
          SettingsSection(
            title: strings.settingsOutputAndSync,
            children: outputRows,
          ),
        if (widget.theme != null || appearance != null)
          SettingsSection(
            title: strings.settingsAppearance,
            children: [
              if (widget.theme case final controller?)
                _ThemeSetting(controller: controller),
              if (appearance != null)
                ..._appearanceSettings(context, appearance),
            ],
          ),
        if (widget.behavior case final behavior?)
          behavior.section(() => _selectPage(_SettingsView.shortcuts)),
        SettingsSection(
          title: strings.settingsAbout,
          children: [
            SettingsRow(
              icon: Symbols.info_rounded,
              title: strings.settingsVersion,
              subtitle: Text(
                build == null
                    ? '${strings.appName} $shizukuVersion'
                    : '${strings.appName} $shizukuVersion · ${build.distribution.label} · ${build.commit.substring(0, 8)}',
              ),
            ),
            ...updateSettings(context),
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
    );
  }

  Widget _settings(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final theme = Theme.of(context);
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
                    _sections(context),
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
  String Function(AppLocalizations) error,
) {
  if (change()) return;
  final notifications = AppNotifications.of(context);
  void showError() {
    if (!notifications.mounted) return;
    final strings = AppLocalizations.of(notifications.context);
    notifications.show(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        hitTestBehavior: HitTestBehavior.deferToChild,
        content: Text(error(strings)),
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

  // A rejected language save still changes the active locale on the next build.
  WidgetsBinding.instance.addPostFrameCallback((_) => showError());
  WidgetsBinding.instance.ensureVisualUpdate();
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
          (s) => s.themeSaveFailed,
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
    (s) => s.r7AppearanceSaveFailed,
  );

  return [
    SettingsRow(
      icon: Symbols.language_rounded,
      title: strings.settingsLanguage,
      subtitle: Text(strings.settingsLanguageHelp),
      trailing: SettingsChoiceButton<AppLanguage>(
        buttonKey: const ValueKey('app-language'),
        label: strings.settingsLanguage,
        value: appearance.language,
        labels: {
          AppLanguage.system: strings.languageSystem,
          AppLanguage.zh: strings.languageChinese,
          AppLanguage.en: strings.languageEnglish,
          AppLanguage.ja: strings.languageJapanese,
        },
        onSelected: (value) => save(() => appearance.setLanguage(value)),
      ),
    ),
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
