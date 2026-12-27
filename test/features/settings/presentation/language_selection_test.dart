import 'package:cedarflake_shizuku/features/settings/application/appearance_controller.dart';
import 'package:cedarflake_shizuku/features/settings/domain/appearance_preferences.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/fake_playback_backend.dart';
import '../../../support/player_fixture.dart';
import '../support/appearance_store.dart';

void main() {
  testWidgets(
    'language follows system preferences until overridden without restarting playback',
    (tester) async {
      final platform = tester.platformDispatcher;
      platform.localesTestValue = const [
        Locale('fr', 'FR'),
        Locale('ja', 'JP'),
      ];
      addTearDown(platform.clearLocalesTestValue);
      final store = MemoryAppearanceStore();
      final appearance = AppearanceController(store);
      addTearDown(appearance.dispose);
      final backend = FakePlaybackBackend();
      final playback = await pumpPlayer(
        tester,
        backend,
        appearance: appearance,
      );
      final settings = find.byKey(const ValueKey('settings'));
      AppLocalizations labels() =>
          AppLocalizations.of(tester.element(settings));
      expect(labels().localeName, 'ja');
      await tester.tap(find.byKey(const ValueKey('track-0')));
      await finishPlayback(tester, playback);
      final track = playback.snapshot.track!;
      await tester.tap(settings);
      await finishTransitions(tester);
      await tester.tap(find.byKey(const ValueKey('settings-appearance')));
      await finishTransitions(tester);

      Future<void> choose(String label) async {
        final button = find.byKey(const ValueKey('app-language'));
        await tester.ensureVisible(button);
        await finishTransitions(tester);
        await tester.tap(button);
        await finishTransitions(tester);
        await tester.tap(find.widgetWithText(MenuItemButton, label));
        await finishTransitions(tester);
      }

      store.acceptWrites = false;
      await choose(labels().languageEnglish);
      expect(labels().localeName, 'en');
      expect(store.load().language, AppLanguage.system);
      await finishTransitions(tester);
      expect(find.text(labels().r7AppearanceSaveFailed), findsOneWidget);
      store.acceptWrites = true;
      await tester.tap(find.widgetWithText(SnackBarAction, labels().retry));
      await finishTransitions(tester);
      expect(store.load().language, AppLanguage.en);
      platform.localesTestValue = const [Locale('zh', 'CN')];
      await finishTransitions(tester);
      expect(labels().localeName, 'en');

      await choose(labels().languageJapanese);
      expect(labels().localeName, 'ja');
      await choose(labels().languageChinese);
      expect(labels().localeName, 'zh');
      await choose(labels().languageSystem);
      expect(store.load().language, AppLanguage.system);
      platform.localesTestValue = const [Locale('ja', 'JP')];
      await finishTransitions(tester);
      expect(labels().localeName, 'ja');
      platform.localesTestValue = const [Locale('fr', 'FR')];
      await finishTransitions(tester);
      expect(labels().localeName, 'en');

      await tester.tap(find.byKey(const ValueKey('library-destination')));
      await finishTransitions(tester);
      expect(
        find.byKey(const ValueKey('track-0')).hitTestable(),
        findsOneWidget,
      );
      expect(playback.snapshot.track, same(track));
      expect(playback.snapshot.playWhenReady, isTrue);
      expect(backend.opened, [track.path]);
    },
  );
}
