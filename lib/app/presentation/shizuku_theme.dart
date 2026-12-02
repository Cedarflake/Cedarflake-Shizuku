import 'package:material_ui/material_ui.dart';

ThemeData shizukuTheme(Brightness brightness) {
  final colors = ColorScheme.fromSeed(
    seedColor: const Color(0xFF49678E),
    brightness: brightness,
  );
  return ThemeData(
    colorScheme: colors,
    useMaterial3: true,
    fontFamily: 'Segoe UI Variable',
    fontFamilyFallback: const ['Microsoft YaHei UI', 'Segoe UI'],
    iconTheme: IconThemeData(
      color: colors.onSurfaceVariant,
      weight: 300,
      opticalSize: 24,
    ),
    scaffoldBackgroundColor: colors.surface,
  );
}
