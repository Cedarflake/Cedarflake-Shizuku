import 'dart:io';

import 'package:cedarflake_shizuku/features/settings/adapters/native_appearance_preference_store.dart';
import 'package:cedarflake_shizuku/features/settings/domain/appearance_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nativeapi/nativeapi.dart' show Preferences;

void main() {
  test('native appearance settings survive reopening alongside the theme', () {
    final scope =
        'Cedarflake.Shizuku.Tests.Appearance.$pid.${DateTime.now().microsecondsSinceEpoch}';
    final preferences = Preferences.createWithScope(scope);
    if (preferences == null) fail('Could not open the test preferences.');
    addTearDown(() {
      try {
        expect(preferences.clear(), isTrue);
      } finally {
        preferences.dispose();
      }
    });
    expect(preferences.set('themeMode', 'dark'), isTrue);
    final store = NativeAppearancePreferenceStore(scope: scope);
    expect(
      store.save((
        language: AppLanguage.ja,
        font: InterfaceFont.yahei,
        coverColor: false,
        accent: AppAccent.sea,
        reduceMotion: true,
        lyrics: const LyricStyle(
          font: LyricFont.simsun,
          size: 40,
          weight: 800,
          spacingTenths: 24,
          alignment: LyricAlignment.center,
        ),
      )),
      isTrue,
    );
    final restored = NativeAppearancePreferenceStore(scope: scope).load();
    expect(restored.language, AppLanguage.ja);
    expect(restored.font, InterfaceFont.yahei);
    expect(restored.coverColor, isFalse);
    expect(restored.accent, AppAccent.sea);
    expect(restored.reduceMotion, isTrue);
    expect(restored.lyrics.font, LyricFont.simsun);
    expect(restored.lyrics.size, 40);
    expect(restored.lyrics.weight, 800);
    expect(restored.lyrics.spacingTenths, 24);
    expect(restored.lyrics.alignment, LyricAlignment.center);
    expect(preferences.get('themeMode', ''), 'dark');
  }, skip: !Platform.isWindows);
}
