import 'dart:convert';

import 'package:cedarflake_shizuku/features/playback/domain/equalizer.dart';
import 'package:flutter_test/flutter_test.dart';

EqualizerSettings reload(EqualizerSettings settings) =>
    EqualizerSettings.fromJson(jsonDecode(jsonEncode(settings.toJson())));

void main() {
  test(
    'manual changes survive preset switches without overwriting a preset',
    () {
      var eq = const EqualizerSettings().select(null, EqualizerPreset.pop.name);
      final original = eq.global.gains;
      eq = eq.saveAs(null, 'Desk');
      eq = eq.update(null, eq.global.adjust(0, -8));
      expect(eq.global.selection, EqualizerPreset.custom.name);
      expect(eq.saveAs(null, ' desk '), same(eq));
      eq = reload(eq.select(null, EqualizerSettings.savedId('Desk')));
      expect(eq.global.gains, original);
      eq = eq.select(null, EqualizerPreset.custom.name);
      expect(eq.global.gains.first, -8);
      eq = eq.overwrite('Desk', eq.global.gains);
      expect(eq.presets['Desk']!.first, -8);
      expect(eq.select(null, EqualizerPreset.pop.name).global.gains, original);
    },
  );

  test(
    'named presets follow outputs, including inactive ones after restart',
    () {
      var eq = const EqualizerSettings().remember(true);
      eq = eq.update(
        'headset',
        eq.global.adjust(1, 4).copyWith(preamp: -3, clippingProtection: false),
      );
      eq = eq.saveAs('headset', 'Custom 1');
      eq = eq.select('speaker', EqualizerSettings.savedId('Custom 1'));
      eq = reload(eq.remember(false).rename('Custom 1', 'Bass'));
      expect(eq.profileFor('headset').enabled, isFalse);
      eq = eq.remember(true);
      expect(
        eq.profileFor('headset').selection,
        EqualizerSettings.savedId('Bass'),
      );
      expect(eq.profileFor('speaker').preamp, 0);
      final replacement = eq.global.adjust(1, -5).gains;
      eq = reload(eq.overwrite('Bass', replacement).delete('Bass'));
      expect(eq.presets, isEmpty);
      expect(eq.profileFor('headset').preamp, -3);
      expect(eq.profileFor('headset').clippingProtection, isFalse);
      expect(eq.profileFor('speaker').clippingProtection, isTrue);
      for (final output in ['headset', 'speaker']) {
        expect(eq.profileFor(output).selection, EqualizerPreset.custom.name);
        expect(eq.profileFor(output).gains, replacement);
      }
    },
  );

  test('invalid saved gains cannot enable a damaged preset', () {
    final eq = EqualizerSettings.fromJson({
      'presets': {'bad': List.filled(10, 24), 'ok': List.filled(10, -2)},
      'global': {'selection': 'saved/bad', 'enabled': true},
    });
    expect(eq.global.enabled, isFalse);
    expect(eq.presets.keys, ['ok']);
    expect(() => eq.presets['ok']![0] = 8, throwsUnsupportedError);
  });
}
