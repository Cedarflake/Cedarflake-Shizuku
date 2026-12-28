import 'package:material_ui/material_ui.dart';

import '../../features/settings/domain/appearance_preferences.dart';
import '../../features/settings/presentation/appearance_scope.dart';

ThemeData shizukuTheme(
  Brightness brightness, {
  Color? seedColor,
  AppAccent? accent,
  Locale? locale,
  String? fontFamily,
}) {
  final choice =
      accent ?? (seedColor == null ? AppAccent.lilac : AppAccent.system);
  final seed = choice.seedColor ?? seedColor ?? AppAccent.lilac.seedColor!;
  final generated = ColorScheme.fromSeed(
    seedColor: seed,
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
  );
  final colors = _palette(generated, choice);
  final theme = ThemeData(
    colorScheme: colors,
    useMaterial3: true,
    fontFamily: fontFamily ?? 'Segoe UI Variable',
    fontFamilyFallback: locale?.languageCode == 'ja'
        ? const [
            'Yu Gothic UI',
            'Meiryo',
            'Hiragino Sans',
            'Noto Sans CJK JP',
            'Microsoft YaHei UI',
            'Segoe UI',
          ]
        : const ['Microsoft YaHei UI', 'Segoe UI'],
    scaffoldBackgroundColor: colors.surfaceDim,
    searchBarTheme: SearchBarThemeData(
      backgroundColor: WidgetStatePropertyAll(
        brightness == Brightness.light
            ? colors.surfaceContainerLowest
            : colors.surfaceContainerHigh,
      ),
    ),
  );
  return theme.copyWith(
    iconTheme: theme.iconTheme.copyWith(weight: 300, opticalSize: 24),
    sliderTheme: const SliderThemeData(
      // Keep the gapped track and handle while Slider defaults to its 2023 appearance.
      // ignore: deprecated_member_use
      year2023: false,
      trackHeight: 4,
      thumbSize: WidgetStateProperty<Size?>.fromMap({
        WidgetState.pressed: Size(2, 20),
        WidgetState.any: Size(4, 20),
      }),
      showValueIndicator: ShowValueIndicator.onDrag,
    ),
  );
}

// Use the same semantic roles for every print. Derived Material roles (error,
// outlines, disabled controls) retain the tonal palette from the seed.
ColorScheme _palette(ColorScheme generated, AppAccent accent) {
  final dark = generated.brightness == Brightness.dark;
  Color pair(int light, int night) => Color(dark ? night : light);
  return switch (accent) {
    AppAccent.lilac => generated.copyWith(
      surfaceDim: pair(0xffeeeaf6, 0xff14131b),
      surfaceBright: pair(0xfffdfaff, 0xff22212b),
      surfaceContainer: pair(0xffeeebfb, 0xff2c2b38),
      surfaceContainerLow: pair(0xfff5f0fb, 0xff1d1c24),
      primary: pair(0xff685096, 0xffcfb5ff),
      onPrimary: pair(0xffffffff, 0xff37215f),
      onSurface: pair(0xff24212d, 0xfff5f1fa),
      onSurfaceVariant: pair(0xff645e70, 0xffc4bdcf),
    ),
    AppAccent.rose => generated.copyWith(
      surfaceDim: pair(0xfff8ecf1, 0xff191419),
      surfaceBright: pair(0xfffff9fb, 0xff30262f),
      surfaceContainer: pair(0xfff6e8ef, 0xff2a202f),
      surfaceContainerLow: pair(0xfff8f0f4, 0xff251c23),
      primary: pair(0xff903758, 0xffffb0cd),
      onPrimary: pair(0xffffffff, 0xff4e142e),
      onSurface: pair(0xff2c1824, 0xfffff4fa),
      onSurfaceVariant: pair(0xff725863, 0xffb6aabd),
    ),
    AppAccent.sea => generated.copyWith(
      surfaceDim: pair(0xffe5f1ee, 0xff101a19),
      surfaceBright: pair(0xfff8fdfa, 0xff202d2c),
      surfaceContainer: pair(0xffdfefeb, 0xff182f34),
      surfaceContainerLow: pair(0xffeef6f3, 0xff182120),
      primary: pair(0xff006963, 0xff84dfd2),
      onPrimary: pair(0xffffffff, 0xff003632),
      onSurface: pair(0xff102927, 0xffe4f6f1),
      onSurfaceVariant: pair(0xff456360, 0xffb1c9c4),
    ),
    AppAccent.amber => generated.copyWith(
      surfaceDim: pair(0xfff8eee5, 0xff211a15),
      surfaceBright: pair(0xfffffbf6, 0xff312821),
      surfaceContainer: pair(0xfffaeddf, 0xff2e251f),
      surfaceContainerLow: pair(0xfff8f2eb, 0xff251e18),
      primary: pair(0xff85511e, 0xffffc381),
      onPrimary: pair(0xffffffff, 0xff492907),
      onSurface: pair(0xff321f0f, 0xfffff6ed),
      onSurfaceVariant: pair(0xff625447, 0xffd8c4b4),
    ),
    AppAccent.system => generated.copyWith(
      surfaceDim: dark ? generated.surface : generated.surfaceContainer,
      surfaceBright: dark
          ? generated.surfaceContainer
          : generated.surfaceBright,
      surfaceContainer: generated.surfaceContainerHigh,
    ),
  };
}
