import 'package:material_ui/material_ui.dart';

ThemeData shizukuTheme(Brightness brightness, {Color? seedColor}) {
  final colors = ColorScheme.fromSeed(
    seedColor: seedColor ?? const Color(0xFF0B57D0),
    brightness: brightness,
    dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
  );
  final theme = ThemeData(
    colorScheme: colors,
    useMaterial3: true,
    fontFamily: 'Segoe UI Variable',
    fontFamilyFallback: const ['Microsoft YaHei UI', 'Segoe UI'],
    scaffoldBackgroundColor: colors.surfaceDim,
  );
  return theme.copyWith(
    iconTheme: theme.iconTheme.copyWith(weight: 300, opticalSize: 24),
    sliderTheme: const SliderThemeData(
      // material_ui 1.12 still requires this opt-in for the current appearance.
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
