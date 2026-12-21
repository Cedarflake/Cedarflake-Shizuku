import 'package:material_ui/material_ui.dart';

ThemeData shizukuTheme(
  Brightness brightness, {
  Color? seedColor,
  Locale? locale,
  String? fontFamily,
}) {
  final colors = ColorScheme.fromSeed(
    seedColor: seedColor ?? const Color(0xFF0B57D0),
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
  );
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
