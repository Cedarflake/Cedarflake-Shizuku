import 'dart:convert';

import 'package:nativeapi/nativeapi.dart' show Preferences;

import '../application/appearance_controller.dart';
import '../domain/appearance_preferences.dart';

class NativeAppearancePreferenceStore implements AppearancePreferenceStore {
  const NativeAppearancePreferenceStore({this.scope = 'Cedarflake.Shizuku'});

  final String scope;
  static const _key = 'appearance';

  @override
  AppearancePreferences load() {
    try {
      final preferences = Preferences.createWithScope(scope);
      if (preferences == null) return defaultAppearance;
      try {
        return decode(preferences.get(_key, '') ?? '');
      } finally {
        preferences.dispose();
      }
    } catch (_) {
      return defaultAppearance;
    }
  }

  @override
  bool save(AppearancePreferences preferences) {
    try {
      final storage = Preferences.createWithScope(scope);
      if (storage == null) return false;
      try {
        return storage.set(_key, encode(preferences));
      } finally {
        storage.dispose();
      }
    } catch (_) {
      return false;
    }
  }

  static String encode(AppearancePreferences value) => jsonEncode({
    'language': value.language.name,
    'font': value.font.name,
    'coverColor': value.coverColor,
    'accent': value.accent.name,
    'reduceMotion': value.reduceMotion,
    'lyricFont': value.lyrics.font.name,
    'size': value.lyrics.size,
    'weight': value.lyrics.weight,
    'spacingTenths': value.lyrics.spacingTenths,
    'alignment': value.lyrics.alignment.name,
  });

  static AppearancePreferences decode(String value) {
    if (value.isEmpty || value.length > 1024) return defaultAppearance;
    final Object? data;
    try {
      data = jsonDecode(value);
    } on FormatException {
      return defaultAppearance;
    }
    if (data is! Map<String, dynamic>) return defaultAppearance;
    T choice<T extends Enum>(Object? name, List<T> options, T fallback) =>
        options.firstWhere(
          (entry) => entry.name == name,
          orElse: () => fallback,
        );
    final style = defaultAppearance.lyrics;
    return (
      language: choice(
        data['language'],
        AppLanguage.values,
        defaultAppearance.language,
      ),
      font: choice(data['font'], InterfaceFont.values, defaultAppearance.font),
      accent: choice(
        data['accent'],
        AppAccent.values,
        defaultAppearance.accent,
      ),
      reduceMotion: data['reduceMotion'] == true,
      coverColor: switch (data['coverColor']) {
        final bool enabled => enabled,
        _ => defaultAppearance.coverColor,
      },
      lyrics: LyricStyle(
        font: choice(data['lyricFont'], LyricFont.values, style.font),
        size: switch (data['size']) {
          final int size when size >= 18 && size <= 40 => size,
          _ => style.size,
        },
        weight: switch (data['weight']) {
          final int weight
              when weight >= 400 && weight <= 800 && weight % 100 == 0 =>
            weight,
          _ => style.weight,
        },
        spacingTenths: switch (data['spacingTenths']) {
          final int gap when gap >= 12 && gap <= 24 => gap,
          _ => style.spacingTenths,
        },
        alignment: choice(
          data['alignment'],
          LyricAlignment.values,
          style.alignment,
        ),
      ),
    );
  }
}
