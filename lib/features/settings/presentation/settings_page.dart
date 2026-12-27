import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/shizuku_licenses.dart';
import '../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../l10n/app_localizations.dart';
import '../../playback/application/audio/playback_audio.dart';
import '../../playback/presentation/widgets/wave_sync_scope.dart';
import '../application/theme_controller.dart';
import 'appearance_scope.dart';
import 'appearance_settings.dart';
import 'equalizer.dart';
import 'output_device_setting.dart';
import 'playback_preferences.dart';
import 'settings_navigation.dart';
import 'settings_section.dart';
import 'update_settings.dart';
import 'wave_sync_setting.dart';

typedef SettingsBehavior = ({
  Widget Function(VoidCallback openShortcuts, FocusNode shortcutFocus) section,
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
  static const _categoryKey = ValueKey('settings-category');
  final _contentFocus = FocusNode(skipTraversal: true);
  final _opener = FocusNode();
  _SettingsView _view = _SettingsView.main;
  SettingsCategory? _category;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _category ??= PageStorage.maybeOf(
      context,
    )?.readState(context, identifier: _categoryKey) as SettingsCategory?;
  }

  void _selectCategory(SettingsCategory category) {
    PageStorage.maybeOf(context)
        ?.writeState(context, category, identifier: _categoryKey);
    setState(() => _category = category);
  }

  void _selectPage(_SettingsView view) {
    _contentFocus.requestFocus();
    setState(() => _view = view);
    if (view == _SettingsView.main) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _view == view && _opener.context != null) {
          _opener.requestFocus();
        }
      });
    }
  }

  @override
  void dispose() {
    _opener.dispose();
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

  Widget _settings(BuildContext context) {
    final s = AppLocalizations.of(context);
    final appearance = AppearanceScope.of(context);
    final audio = widget.audio;
    final sync = WaveSyncScope.of(context);
    final behavior = widget.behavior;
    final categories = <SettingsCategory, SettingsLabels>{
      if (audio != null)
        SettingsCategory.audio: (
          title: s.settingsPlaybackAndEffects,
          short: s.settingsAudioShort,
        ),
      if (widget.theme != null || appearance != null)
        SettingsCategory.appearance: (
          title: appearance == null
              ? s.settingsAppearance
              : s.settingsAppearanceAndLyrics,
          short: s.settingsAppearance,
        ),
      if (audio?.output != null || sync != null)
        SettingsCategory.sync: (
          title: s.settingsOutputAndSync,
          short: s.settingsSyncShort,
        ),
      SettingsCategory.window: behavior == null
          ? (title: s.settingsAbout, short: s.settingsAbout)
          : (title: s.settingsWindowAndShortcuts, short: s.settingsWindowShort),
    };
    final selected = categories.containsKey(_category)
        ? _category!
        : categories.keys.first;
    final panel = switch (selected) {
      SettingsCategory.audio => PlaybackPreferences(
        audio: audio!,
        equalizerFocus: _opener,
        openEqualizer: () => _selectPage(_SettingsView.equalizer),
      ),
      SettingsCategory.appearance => AppearanceSettings(
        theme: widget.theme,
        appearance: appearance,
      ),
      SettingsCategory.sync => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 9,
        children: [
          if (sync != null)
            WaveSyncSetting(sync: sync, showDeviceName: audio?.output == null),
          if (audio?.output case final output?)
            SettingsSection(
              children: [
                OutputDeviceSetting(
                  output: output,
                  onChanged: audio!.selectOutput,
                ),
              ],
            ),
        ],
      ),
      SettingsCategory.window => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 24,
        children: [
          if (behavior != null)
            behavior.section(
              () => _selectPage(_SettingsView.shortcuts),
              _opener,
            ),
          _about(context, showHeading: behavior != null),
        ],
      ),
    };
    return LayoutBuilder(
      builder: (context, bounds) {
        final reduced =
            MediaQuery.disableAnimationsOf(context) ||
            MediaQuery.reduceMotionOf(context);
        final compact =
            bounds.maxWidth <= 618 ||
            MediaQuery.textScalerOf(context).scale(14) > 20;
        final dense = bounds.maxWidth <= 770;
        final gutter = compact
            ? 12.0
            : dense
            ? 16.0
            : 24.0;
        final showNavigation = categories.length > 1;
        return Flex(
          direction: compact ? Axis.vertical : Axis.horizontal,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showNavigation)
              Padding(
                padding: compact
                    ? const EdgeInsets.fromLTRB(12, 14, 12, 5)
                    : EdgeInsetsDirectional.fromSTEB(
                        gutter,
                        21,
                        dense ? 12 : 22,
                        19,
                      ),
                child: SizedBox(
                  width: compact
                      ? null
                      : dense
                      ? 156
                      : (bounds.maxWidth * .24).clamp(179.0, 232.0),
                  child: SettingsNavigation(
                    categories: categories,
                    selected: selected,
                    compact: compact,
                    dense: dense,
                    onSelected: _selectCategory,
                  ),
                ),
              ),
            Expanded(
              child: TweenAnimationBuilder<double>(
                key: ValueKey(selected),
                tween: Tween(begin: .45, end: 1),
                duration: reduced ? Duration.zero : Durations.short4,
                curve: Easing.standardDecelerate,
                builder: (_, opacity, child) =>
                    Opacity(opacity: opacity, child: child),
                child: SingleChildScrollView(
                  key: PageStorageKey(selected),
                  padding: ShizukuScrollBehavior.contentPadding(
                    horizontal: gutter,
                    top: compact ? 8 : 21,
                    bottom: 24,
                  ).copyWith(start: compact || !showNavigation ? gutter : 0),
                  child: Align(
                    alignment: showNavigation
                        ? AlignmentDirectional.topStart
                        : AlignmentDirectional.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 980),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: EdgeInsetsDirectional.fromSTEB(
                              2,
                              3,
                              0,
                              compact ? 10 : 20,
                            ),
                            child: Semantics(
                              header: true,
                              child: Text(
                                categories[selected]!.title,
                                style: Theme.of(context).textTheme.titleLarge
                                    ?.copyWith(
                                      fontSize: compact ? 20 : 23,
                                      height: 1.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ),
                          ),
                          panel,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _about(BuildContext context, {required bool showHeading}) {
    final strings = AppLocalizations.of(context);
    final build = UpdateScope.of(context)?.build;
    return SettingsSection(
      title: showHeading ? strings.settingsAbout : null,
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
    );
  }
}
