import 'dart:ui' as ui;

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/afterglow.dart';
import '../../../app/presentation/app_notifications.dart';
import '../../../l10n/app_localizations.dart';
import '../application/appearance_controller.dart';
import '../application/theme_controller.dart';
import '../domain/app_theme_mode.dart';
import '../domain/appearance_preferences.dart';
import 'appearance_scope.dart';
import 'lyric_style_dialog.dart';
import 'settings_choice_button.dart';
import 'settings_section.dart';

class AppearanceSettings extends StatelessWidget {
  const AppearanceSettings({
    required this.theme,
    required this.appearance,
    super.key,
  });

  final ThemeController? theme;
  final AppearanceController? appearance;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      if (theme case final controller?) _ThemeChoices(controller),
      if (appearance case final preferences?)
        SettingsSection(children: _options(context, preferences)),
    ],
  );

  List<Widget> _options(BuildContext context, AppearanceController appearance) {
    final strings = AppLocalizations.of(context);
    final lyrics = appearance.lyrics;
    final lyricFont = lyricFontLabels(strings)[lyrics.font]!;
    void save(bool Function() change) => _saveSetting(
      context,
      change,
      appearance.save,
      (s) => s.r7AppearanceSaveFailed,
    );

    return [
      SettingsRow(
        icon: Symbols.palette_rounded,
        title: strings.settingsAccent,
        stackBelow: 460,
        trailing: _AccentChoices(
          accent: appearance.accent,
          onSelected: (value) => save(() => appearance.setAccent(value)),
        ),
      ),
      SettingsToggle(
        icon: Symbols.colors_rounded,
        title: strings.r7CoverColor,
        subtitle: Text(strings.r7CoverColorHelp),
        value: appearance.coverColor,
        onChanged: (value) => save(() => appearance.setCoverColor(value)),
      ),
      SettingsRow(
        icon: Symbols.lyrics_rounded,
        title: strings.r7LyricStyle,
        subtitle: Text('$lyricFont · ${lyrics.size}'),
        trailing: const Icon(Symbols.chevron_right_rounded),
        onTap: () => showLyricStyleDialog(context),
      ),
      SettingsRow(
        icon: Symbols.text_fields_rounded,
        title: strings.r7InterfaceFont,
        trailing: SettingsChoiceButton<InterfaceFont>(
          buttonKey: const ValueKey('interface-font'),
          label: strings.r7InterfaceFont,
          value: appearance.font,
          labels: {
            InterfaceFont.system: strings.r7FontDefault,
            InterfaceFont.yahei: strings.r7FontYahei,
            InterfaceFont.dengxian: strings.r7FontDengxian,
            InterfaceFont.simsun: strings.r7FontSimsun,
          },
          onSelected: (value) => save(() => appearance.setFont(value)),
        ),
      ),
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
      SettingsToggle(
        key: const ValueKey('reduce-motion'),
        icon: Symbols.motion_photos_off_rounded,
        title: strings.settingsReduceMotion,
        value: appearance.reduceMotion,
        onChanged: (value) => save(() => appearance.setReduceMotion(value)),
      ),
    ];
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

class _ThemeChoices extends StatelessWidget {
  const _ThemeChoices(this.controller);
  final ThemeController controller;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final labels = {
      AppThemeMode.system: strings.themeSystem,
      AppThemeMode.light: strings.themeLight,
      AppThemeMode.dark: strings.themeDark,
    };
    return Semantics(
      label: strings.theme,
      container: true,
      explicitChildNodes: true,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final compact = bounds.maxWidth < 400;
          final padding = compact ? 5.0 : 9.0;
          Widget choice(AppThemeMode mode) {
            final selected = controller.mode == mode;
            return Semantics(
              selected: selected,
              inMutuallyExclusiveGroup: true,
              child: FilledButton(
                key: ValueKey('theme-${mode.name}'),
                style: FilledButton.styleFrom(
                  alignment: Alignment.topCenter,
                  // Desktop density otherwise subtracts 8 dp vertically only.
                  visualDensity: VisualDensity.standard,
                  backgroundColor: selected
                      ? colors.primary
                      : colors.surfaceContainerLow,
                  foregroundColor: selected
                      ? colors.onPrimary
                      : colors.onSurface,
                  padding: EdgeInsets.fromLTRB(padding, padding, padding, 11),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(compact ? 15 : 21),
                  ),
                ),
                onPressed: () => _saveSetting(
                  context,
                  () => controller.selectMode(mode),
                  () => controller.selectMode(controller.mode),
                  (s) => s.themeSaveFailed,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  spacing: compact ? 8 : 12,
                  children: [
                    AspectRatio(
                      aspectRatio: 1.85,
                      child: CustomPaint(
                        painter: _ThemePreview(mode, colors.primary),
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      spacing: 4,
                      children: [
                        if (selected)
                          const Icon(Symbols.check_rounded, size: 16),
                        Flexible(
                          child: Text(
                            labels[mode]!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: compact ? 13 : 14,
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }

          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: compact ? 4 : 7,
              children: [
                for (final mode in AppThemeMode.values)
                  Expanded(child: choice(mode)),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _AccentChoices extends StatelessWidget {
  const _AccentChoices({required this.accent, required this.onSelected});
  final AppAccent accent;
  final ValueChanged<AppAccent> onSelected;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final labels = {
      AppAccent.lilac: s.settingsAccentLilac,
      AppAccent.rose: s.settingsAccentRose,
      AppAccent.sea: s.settingsAccentSea,
      AppAccent.amber: s.settingsAccentAmber,
      AppAccent.system: s.themeSystem,
    };
    return Wrap(
      children: [
        for (final value in AppAccent.values)
          Semantics(
            inMutuallyExclusiveGroup: true,
            child: IconButton.filled(
              key: ValueKey('accent-${value.name}'),
              isSelected: value == accent,
              tooltip: labels[value],
              iconSize: 20,
              style: IconButton.styleFrom(
                backgroundColor:
                    value.seedColor ?? colors.surfaceContainerHighest,
                foregroundColor: value.seedColor == null
                    ? colors.onSurface
                    : Colors.white,
                fixedSize: const Size.square(42),
                visualDensity: VisualDensity.standard,
                tapTargetSize: MaterialTapTargetSize.padded,
                shape: MaterialShapeBorder(
                  shape: value == accent
                      ? switch (value) {
                          AppAccent.lilac => MaterialShapes.cookie9Sided,
                          AppAccent.rose => MaterialShapes.flower,
                          AppAccent.sea => MaterialShapes.clover8Leaf,
                          AppAccent.amber => MaterialShapes.cookie4Sided,
                          AppAccent.system => MaterialShapes.cookie12Sided,
                        }
                      : MaterialShapes.circle,
                ),
              ),
              selectedIcon: const Icon(Symbols.check_rounded, weight: 600),
              icon: value == AppAccent.system
                  ? const Icon(Symbols.desktop_windows_rounded)
                  : const SizedBox.square(dimension: 20),
              onPressed: () => onSelected(value),
            ),
          ),
      ],
    );
  }
}

class _ThemePreview extends CustomPainter {
  const _ThemePreview(this.mode, this.primary);

  final AppThemeMode mode;
  final Color primary;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.save();
    canvas.scale(size.width / 185, size.height / 100);
    // The split goes from (107, 0) to (72, 100). Give each shape one
    // outline, switching its fill across the same narrow diagonal.
    const middle = Offset(89.5, 50);
    final normal = const Offset(1, .35) * (92.5 / size.width);
    Paint shade(Color light, Color dark) => switch (mode) {
      AppThemeMode.light => Paint()..color = light,
      AppThemeMode.dark => Paint()..color = dark,
      AppThemeMode.system =>
        Paint()
          ..shader = ui.Gradient.linear(middle - normal, middle + normal, [
            light,
            dark,
          ]),
    };

    void block(
      double x,
      double y,
      double w,
      double h,
      Paint paint,
      double radius,
    ) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, w, h),
          Radius.circular(radius),
        ),
        paint,
      );
    }

    const darkInk = Color(0xff252333);
    final paper = shade(
      Color.lerp(Colors.white, primary, .17)!,
      Color.lerp(const Color(0xff17141b), primary, .05)!,
    );
    final surface = shade(
      Colors.white,
      Color.lerp(const Color(0xff241f29), primary, .16)!,
    );
    final accent = shade(
      Color.lerp(primary, darkInk, .35)!,
      Color.lerp(primary, Colors.white, .35)!,
    );
    block(0, 0, 185, 100, paper, 14);
    block(9, 23, 167, 67, surface, 17);
    block(17, 10, 61, 5, accent, 3);
    block(76, 45, 41, 6, shade(darkInk, Colors.white), 3);
    block(
      76,
      59,
      29,
      5,
      shade(
        darkInk.withValues(alpha: .48),
        Colors.white.withValues(alpha: .48),
      ),
      3,
    );
    final paint = Paint()..color = AfterglowTone.berry.accent;
    block(19, 33, 48, 48, paint, 9);
    canvas.drawCircle(
      const Offset(43, 57),
      19,
      paint..color = AfterglowTone.berry.ink,
    );
    canvas.drawCircle(const Offset(43, 57), 7, paint..color = Colors.white);
    canvas.drawCircle(
      const Offset(43, 57),
      2,
      paint..color = AfterglowTone.berry.accent,
    );
    canvas.drawCircle(const Offset(150, 56), 17, accent);
    canvas.drawPath(
      Path()
        ..moveTo(145, 48)
        ..lineTo(158, 56)
        ..lineTo(145, 64)
        ..close(),
      surface,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ThemePreview oldDelegate) =>
      mode != oldDelegate.mode || primary != oldDelegate.primary;
}
