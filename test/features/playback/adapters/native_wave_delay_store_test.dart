import 'dart:io';

import 'package:cedarflake_shizuku/features/playback/adapters/preferences/native_wave_delay_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nativeapi/nativeapi.dart' show Preferences;

void main() {
  test('native preferences distinguish missing and saved zero delays', () {
    final scope =
        'Cedarflake.Shizuku.Tests.Wave.$pid.${DateTime.now().microsecondsSinceEpoch}';
    final store = NativeWaveDelayStore(scope: scope);
    addTearDown(() {
      final preferences = Preferences.createWithScope(scope);
      try {
        preferences?.clear();
      } finally {
        preferences?.dispose();
      }
    });
    expect(store.read('headset'), isNull);
    expect(store.save('headset', 0), isTrue);
    expect(NativeWaveDelayStore(scope: scope).read('headset'), 0);
    expect(store.read('other'), isNull);
  }, skip: !Platform.isWindows);
}
