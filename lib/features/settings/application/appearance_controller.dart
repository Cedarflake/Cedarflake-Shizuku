import 'package:flutter/foundation.dart';

import '../domain/appearance_preferences.dart';

abstract interface class AppearancePreferenceStore {
  AppearancePreferences load();
  bool save(AppearancePreferences preferences);
}

class AppearanceController extends ChangeNotifier {
  AppearanceController(this._store) : _preferences = _store.load();

  final AppearancePreferenceStore _store;
  AppearancePreferences _preferences;

  InterfaceFont get font => _preferences.font;
  String get fontFamily => switch (font) {
    InterfaceFont.system => 'Segoe UI Variable',
    InterfaceFont.yahei => 'Microsoft YaHei',
    InterfaceFont.dengxian => 'DengXian',
  };
  bool get coverColor => _preferences.coverColor;
  LyricStyle get lyrics => _preferences.lyrics;

  bool setFont(InterfaceFont value) =>
      _update((font: value, coverColor: coverColor, lyrics: lyrics));

  bool setCoverColor(bool value) =>
      _update((font: font, coverColor: value, lyrics: lyrics));

  bool setLyrics(LyricStyle value) =>
      _update((font: font, coverColor: coverColor, lyrics: value));

  bool save() => _store.save(_preferences);

  bool _update(AppearancePreferences next) {
    final changed = next != _preferences;
    _preferences = next;
    final saved = save();
    if (changed) notifyListeners();
    return saved;
  }
}
