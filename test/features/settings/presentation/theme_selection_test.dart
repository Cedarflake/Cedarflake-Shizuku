import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:cedarflake_shizuku/features/settings/application/theme_controller.dart';
import 'package:cedarflake_shizuku/features/settings/domain/app_theme_mode.dart';
import 'package:cedarflake_shizuku/features/settings/presentation/settings_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/browser_fixture.dart';

void main() {
  testWidgets(
    'theme choices apply immediately and system mode tracks brightness',
    (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      final store = BrowserThemeStore();
      final theme = ThemeController(store);
      addTearDown(theme.dispose);
      await pumpLibrary(
        tester,
        BrowserGateway(browserSnapshot(SourceScanState.complete)),
        theme: theme,
      );
      await tester.tap(find.byKey(const ValueKey('library-folders-tab')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('settings')));
      await tester.pumpAndSettle();
      final strings = AppLocalizations.of(
        tester.element(find.byType(SettingsPage)),
      );
      Brightness brightness() =>
          Theme.of(tester.element(find.byType(SettingsPage))).brightness;
      expect(brightness(), Brightness.light);
      await chooseTheme(tester, strings.themeDark);
      expect(brightness(), Brightness.dark);
      expect(store.saved, AppThemeMode.dark);
      await chooseTheme(tester, strings.themeLight);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpAndSettle();
      expect(brightness(), Brightness.light);
      await chooseTheme(tester, strings.themeSystem);
      expect(brightness(), Brightness.dark);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      await tester.pumpAndSettle();
      expect(brightness(), Brightness.light);
      await tester.tap(find.byKey(const ValueKey('library-destination')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('source-1')).hitTestable(),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('scaled theme selector can recover a rejected save', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(720, 560);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final store = BrowserThemeStore()..canSave = false;
    final theme = ThemeController(store);
    addTearDown(theme.dispose);
    await pumpLibrary(
      tester,
      BrowserGateway(const LibrarySnapshot()),
      theme: theme,
    );
    await tester.tap(find.byKey(const ValueKey('settings')));
    await tester.pumpAndSettle();
    final strings = AppLocalizations.of(
      tester.element(find.byType(SettingsPage)),
    );
    await chooseTheme(tester, strings.themeDark);
    expect(theme.mode, AppThemeMode.dark);
    expect(store.saved, AppThemeMode.system);
    expect(find.byType(SnackBar), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('library-destination')));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPage), findsNothing);
    store.canSave = true;
    await tester.tap(find.widgetWithText(SnackBarAction, strings.retry));
    await tester.pumpAndSettle();
    expect(store.saved, AppThemeMode.dark);
    expect(find.byType(SnackBar), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
