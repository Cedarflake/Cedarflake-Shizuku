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

  AppLanguage get language => _preferences.language;
  InterfaceFont get font => _preferences.font;
  String get fontFamily => switch (font) {
    InterfaceFont.system => 'Segoe UI Variable',
    InterfaceFont.yahei => 'Microsoft YaHei',
    InterfaceFont.dengxian => 'DengXian',
    InterfaceFont.simsun => 'SimSun',
  };
  bool get coverColor => _preferences.coverColor;
  AppAccent get accent => _preferences.accent;
  bool get reduceMotion => _preferences.reduceMotion;
  LyricStyle get lyrics => _preferences.lyrics;

  bool setLanguage(AppLanguage value) => _update(language: value);
  bool setFont(InterfaceFont value) => _update(font: value);
  bool setCoverColor(bool value) => _update(coverColor: value);
  bool setAccent(AppAccent value) => _update(accent: value);
  bool setReduceMotion(bool value) => _update(reduceMotion: value);
  bool setLyrics(LyricStyle value) => _update(lyrics: value);

  bool save() => _store.save(_preferences);

  bool _update({
    AppLanguage? language,
    InterfaceFont? font,
    bool? coverColor,
    AppAccent? accent,
    bool? reduceMotion,
    LyricStyle? lyrics,
  }) {
    final next = (
      language: language ?? this.language,
      font: font ?? this.font,
      coverColor: coverColor ?? this.coverColor,
      accent: accent ?? this.accent,
      reduceMotion: reduceMotion ?? this.reduceMotion,
      lyrics: lyrics ?? this.lyrics,
    );
    final changed = next != _preferences;
    _preferences = next;
    final saved = save();
    if (changed) notifyListeners();
    return saved;
  }
}
