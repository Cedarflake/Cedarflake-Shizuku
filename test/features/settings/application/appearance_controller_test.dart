import 'package:cedarflake_shizuku/features/settings/application/appearance_controller.dart';
import 'package:cedarflake_shizuku/features/settings/domain/appearance_preferences.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/appearance_store.dart';

void main() {
  test('unsafe slider inputs default individually without discarding the remaining choices', () {
    final store = MemoryAppearanceStore()
      ..encoded =
          '{"font":"dengxian","coverColor":false,"lyricFont":"kaiti",'
          '"size":0,"weight":450,"spacingTenths":99,"alignment":"right"}';
    final appearance = AppearanceController(store);
    addTearDown(appearance.dispose);
    expect(appearance.language, AppLanguage.system);
    expect(appearance.accent, AppAccent.lilac);
    expect(appearance.reduceMotion, isFalse);
    final restored = appearance.lyrics;
    expect(restored.size, defaultAppearance.lyrics.size);
    expect(restored.weight, defaultAppearance.lyrics.weight);
    expect(restored.spacingTenths, defaultAppearance.lyrics.spacingTenths);
    expect(restored.font, LyricFont.kaiti);
    expect(restored.alignment, LyricAlignment.right);

    expect(appearance.setAccent(AppAccent.amber), isTrue);
    expect(appearance.setReduceMotion(true), isTrue);
    expect(appearance.setLanguage(AppLanguage.en), isTrue);
    store.acceptWrites = false;
    expect(appearance.setLyrics(restored.copyWith(size: 38)), isFalse);
    expect(appearance.lyrics.size, 38);
    store.acceptWrites = true;
    expect(appearance.save(), isTrue);
    final reopened = AppearanceController(store);
    addTearDown(reopened.dispose);
    expect(reopened.language, AppLanguage.en);
    expect(reopened.accent, AppAccent.amber);
    expect(reopened.reduceMotion, isTrue);
    expect(reopened.coverColor, isFalse);
    expect(reopened.font, InterfaceFont.dengxian);
    expect(reopened.lyrics.size, 38);
    expect(reopened.lyrics.alignment, LyricAlignment.right);
  });
}
