import 'dart:async';

import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:cedarflake_shizuku/features/settings/application/theme_controller.dart';
import 'package:cedarflake_shizuku/features/settings/presentation/settings_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/browser_fixture.dart';

void main() {
  testWidgets(
    'stop stays pending until the scan retires and then permits resume',
    (tester) async {
      final gateway = BrowserGateway(browserSnapshot(SourceScanState.scanning));
      final stopCompletion = Completer<void>();
      gateway.stopCompletion = stopCompletion;
      final controller = await pumpLibrary(tester, gateway, settle: false);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('library-scan-notice')), findsOneWidget);

      gateway.value = LibrarySnapshot(
        sources: const [
          SourceSummary(
            id: 1,
            path: browserSourcePath,
            state: SourceScanState.scanning,
            visited: 12,
            checkedOnResume: 4,
          ),
        ],
        tracks: controller.snapshot.tracks,
      );
      await controller.refresh();
      await tester.pumpAndSettle();
      final strings = AppLocalizations.of(
        tester.element(find.byKey(const ValueKey('stop-scan'))),
      );
      expect(find.text(strings.checkingFolder(4)), findsOneWidget);
      expect(find.byKey(const ValueKey('library-scan-result')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('stop-scan')));
      await tester.pump();
      expect(gateway.stopCalls, 1);
      expect(controller.stopping, isTrue);
      expect(find.text(strings.stoppingScan), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(find.byKey(const ValueKey('stop-scan')))
            .onPressed,
        isNull,
      );
      expect(find.byKey(const ValueKey('library-scan-notice')), findsOneWidget);

      stopCompletion.complete();
      await tester.pumpAndSettle();
      expect(controller.stopping, isFalse);
      expect(controller.snapshot.scanning, isFalse);
      expect(find.byKey(const ValueKey('library-scan-notice')), findsNothing);
      expect(find.byKey(const ValueKey('library-scan-result')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('library-folders-tab')));
      await tester.pumpAndSettle();
      final menu = find.byKey(const ValueKey('source-menu-1'));
      await tester.ensureVisible(menu);
      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('source-rescan-1')));
      await tester.pumpAndSettle();
      expect(gateway.importedPaths, [browserSourcePath]);
    },
  );

  testWidgets('scan notifications survive navigation and complete only once', (
    tester,
  ) async {
    final gateway = BrowserGateway(browserSnapshot(SourceScanState.complete));
    final store = BrowserThemeStore()..canSave = false;
    final theme = ThemeController(store);
    addTearDown(theme.dispose);
    final controller = await pumpLibrary(tester, gateway, theme: theme);
    expect(find.byType(SnackBar), findsNothing);
    gateway.value = browserSnapshot(SourceScanState.scanning);
    await controller.refresh();
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('library-scan-notice')).hitTestable(),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('settings')));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(
      find.byKey(const ValueKey('stop-scan')).hitTestable(),
      findsOneWidget,
    );
    final strings = AppLocalizations.of(
      tester.element(find.byType(SettingsPage)),
    );
    await chooseTheme(tester, strings.themeLight);
    expect(
      find.widgetWithText(SnackBarAction, strings.retry).hitTestable(),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('library-scan-notice')), findsNothing);
    store.canSave = true;
    await tester.tap(find.widgetWithText(SnackBarAction, strings.retry));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('stop-scan')).hitTestable(),
      findsOneWidget,
    );
    tester.view.physicalSize = const Size(720, 560);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('stop-scan')).hitTestable(),
      findsOneWidget,
    );
    gateway.value = browserSnapshot(SourceScanState.complete);
    await controller.refresh();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('library-scan-notice')), findsNothing);
    expect(find.byKey(const ValueKey('library-scan-result')), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await controller.refresh();
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'an immediately unavailable source does not announce scan completion',
    (tester) async {
      final gateway = BrowserGateway(browserSnapshot(SourceScanState.complete));
      gateway.onImport = () =>
          gateway.value = browserSnapshot(SourceScanState.unavailable);
      final controller = await pumpLibrary(tester, gateway);
      await controller.importFolder(browserSourcePath);
      await tester.pumpAndSettle();
      final notice = find.byKey(const ValueKey('library-scan-result'));
      final strings = AppLocalizations.of(tester.element(notice));
      expect(
        find.descendant(
          of: notice,
          matching: find.text(strings.sourceUnavailable),
        ),
        findsOneWidget,
      );
      expect(find.text(strings.scanComplete), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
