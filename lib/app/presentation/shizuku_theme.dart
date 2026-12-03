import 'package:material_ui/material_ui.dart';

ThemeData shizukuTheme(Brightness brightness) {
  final colors = ColorScheme.fromSeed(
    seedColor: const Color(0xFF49678E),
    brightness: brightness,
  );
  final theme = ThemeData(
    colorScheme: colors,
    useMaterial3: true,
    fontFamily: 'Segoe UI Variable',
    fontFamilyFallback: const ['Microsoft YaHei UI', 'Segoe UI'],
    scaffoldBackgroundColor: colors.surface,
  );
  return theme.copyWith(
    iconTheme: theme.iconTheme.copyWith(weight: 300, opticalSize: 24),
  );
}
