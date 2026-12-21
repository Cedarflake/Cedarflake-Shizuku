import 'package:cedarflake_shizuku/app/presentation/app_notifications.dart';
import 'package:cedarflake_shizuku/features/settings/presentation/settings_section.dart';
import 'package:cedarflake_shizuku/features/settings/presentation/update_settings.dart';
import 'package:cedarflake_shizuku/features/updates/application/app_updates.dart';
import 'package:cedarflake_shizuku/features/updates/domain/windows_release.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pub_semver/pub_semver.dart';

class _Source implements UpdateHost {
  int downloads = 0;
  int handoffs = 0;

  @override
  Future<UpdateStartup> start() async => (
    build: WindowsBuild(
      Version(1, 0, 0),
      1,
      'a' * 40,
      1,
      Distribution.installed,
    ),
    automatic: true,
    checked: null,
    lastSuccess: null,
    lastVersion: null,
  );
  @override
  Future<WindowsUpdate?> check(WindowsBuild build) async => WindowsUpdate(
    WindowsBuild(Version(1, 0, 1), 2, 'b' * 40, 2, Distribution.installed),
    UpdateAsset('file', 1, 'a' * 64),
  );
  @override
  bool save(bool automatic, DateTime? checked) => true;
  @override
  Future<void> download(
    WindowsUpdate update,
    void Function(double) progress,
  ) async {
    downloads++;
  }

  @override
  Future<void> prepare(WindowsUpdate update) async {
    handoffs++;
  }

  @override
  Future<void> commit() async {}
  @override
  void cancel() {}
  @override
  Future<void> dispose() async {}
}

void main() {
  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets(
      'the ${locale.languageCode} notice requests download and restart separately',
      (tester) async {
        final host = _Source();
        final flow = AppUpdates(host, exit: () async {}, canExit: () => true);
        addTearDown(flow.dispose);
        await flow.initialize();
        await tester.pumpWidget(
          MaterialApp(
            locale: locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: UpdateScope(
                notifier: flow,
                child: AppNotifications(
                  child: UpdateReminder(
                    child: Builder(
                      builder: (context) => SizedBox(
                        width: 420,
                        child: SettingsSection(
                          title: 'Shizuku',
                          children: updateSettings(context),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final strings = AppLocalizations.of(
          tester.element(find.byType(UpdateReminder)),
        );
        expect(find.text(strings.updateAutomatic), findsOneWidget);
        await tester.pump(const Duration(seconds: 9));
        await tester.pumpAndSettle();
        expect(host.downloads, 0);
        await tester.tap(
          find.widgetWithText(SnackBarAction, strings.updateDownload),
        );
        await tester.pumpAndSettle();
        expect(host.downloads, 1);
        expect(host.handoffs, 0);
        await tester.tap(
          find.widgetWithText(TextButton, strings.updateRestart).first,
        );
        await tester.pumpAndSettle();
        expect(host.handoffs, 1);
      },
    );
  }
}
