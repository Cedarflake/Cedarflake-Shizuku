import 'dart:io';

import 'package:cedarflake_shizuku/features/settings/adapters/native_theme_preference_store.dart';
import 'package:cedarflake_shizuku/features/settings/domain/app_theme_mode.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nativeapi/nativeapi.dart' show Preferences;

void main() {
  test('isolated native preferences restore modes and default unknown values', () {
    final scope =
        'Cedarflake.Shizuku.Tests.Theme.$pid.${DateTime.now().microsecondsSinceEpoch}';
    final preferences = Preferences.createWithScope(scope);
    if (preferences == null) fail('Could not open the test preferences.');
    try {
      final store = NativeThemePreferenceStore(scope: scope);
      expect(store.load(), AppThemeMode.system);

      for (final mode in AppThemeMode.values) {
        expect(store.save(mode), isTrue);
        expect(NativeThemePreferenceStore(scope: scope).load(), mode);
      }

      expect(preferences.set('themeMode', 'unknown'), isTrue);
      expect(store.load(), AppThemeMode.system);
    } finally {
      try {
        expect(preferences.clear(), isTrue);
      } finally {
        preferences.dispose();
      }
    }
  }, skip: !Platform.isWindows);
}
