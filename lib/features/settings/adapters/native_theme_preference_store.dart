import 'package:nativeapi/nativeapi.dart' show Preferences;

import '../application/theme_controller.dart';
import '../domain/app_theme_mode.dart';

class NativeThemePreferenceStore implements ThemePreferenceStore {
  const NativeThemePreferenceStore({this.scope = 'Cedarflake.Shizuku'});

  final String scope;
  static const _key = 'themeMode';

  @override
  AppThemeMode load() {
    try {
      final preferences = Preferences.createWithScope(scope);
      if (preferences == null) return AppThemeMode.system;
      try {
        return switch (preferences.get(_key, AppThemeMode.system.name)) {
          'light' => AppThemeMode.light,
          'dark' => AppThemeMode.dark,
          _ => AppThemeMode.system,
        };
      } finally {
        preferences.dispose();
      }
    } catch (_) {
      return AppThemeMode.system;
    }
  }

  @override
  bool save(AppThemeMode mode) {
    try {
      final preferences = Preferences.createWithScope(scope);
      if (preferences == null) return false;
      try {
        return preferences.set(_key, mode.name);
      } finally {
        preferences.dispose();
      }
    } catch (_) {
      return false;
    }
  }
}
