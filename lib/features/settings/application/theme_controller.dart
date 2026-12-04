import 'package:flutter/foundation.dart';

import '../domain/app_theme_mode.dart';

abstract interface class ThemePreferenceStore {
  AppThemeMode load();
  bool save(AppThemeMode mode);
}

class ThemeController extends ChangeNotifier {
  ThemeController(this._store) : _mode = _store.load();

  final ThemePreferenceStore _store;
  AppThemeMode _mode;

  AppThemeMode get mode => _mode;

  bool selectMode(AppThemeMode mode) {
    final changed = _mode != mode;
    _mode = mode;
    final saved = _store.save(mode);
    if (changed) notifyListeners();
    return saved;
  }
}
