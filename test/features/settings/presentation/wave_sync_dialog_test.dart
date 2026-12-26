import 'package:cedarflake_shizuku/app/presentation/app_notifications.dart';
import 'package:cedarflake_shizuku/app/presentation/shizuku_theme.dart';
import 'package:cedarflake_shizuku/features/playback/application/timing/wave_sync_controller.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/widgets/wave_sync_scope.dart';
import 'package:cedarflake_shizuku/features/settings/presentation/settings_page.dart';
import 'package:cedarflake_shizuku/features/settings/presentation/wave_sync_dialog.dart';
import 'package:cedarflake_shizuku/features/settings/presentation/wave_sync_reminder.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/wave_sync_fixture.dart';

void main() {
  Future<AppLocalizations> pumpSettings(
    WidgetTester tester,
    WaveSyncController sync,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        theme: shizukuTheme(Brightness.dark),
        home: WaveSyncScope(
          notifier: sync,
          child: const AppNotifications(
            child: Scaffold(body: WaveSyncReminder(child: SettingsPage())),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return AppLocalizations.of(tester.element(find.byType(SettingsPage)));
  }

  testWidgets(
    'an active Bluetooth headset offers calibration until a correction, even zero, is saved',
    (tester) async {
      final fixture = WaveSyncFixture();
      fixture.ports.outputs.add(wireless);
      final strings = await pumpSettings(tester, fixture.sync);
      final action = find.widgetWithText(SnackBarAction, strings.waveCalibrate);
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(find.byType(WaveSyncDialog), findsOneWidget);
      expect(fixture.ports.previewLevel, isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(fixture.ports.saved, isEmpty);
      fixture.ports.outputs.add((
        id: 'b',
        name: 'Renamed',
        isBluetoothHeadset: true,
      ));
      await tester.pumpAndSettle();
      expect(action, findsNothing);
      fixture.ports.outputs.add(wired);
      await tester.pumpAndSettle();
      expect(action, findsNothing);
      fixture.ports.outputs.add(wireless);
      await tester.pumpAndSettle();
      await tester.tap(action);
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.waveSave));
      await tester.pumpAndSettle();
      expect(fixture.ports.saved, {'b': 0});
      fixture.ports.outputs.add(null);
      await tester.pumpAndSettle();
      fixture.ports.outputs.add(wireless);
      await tester.pumpAndSettle();
      expect(action, findsNothing);
    },
  );

  testWidgets(
    'calibration waits for existing notices and drops stale outputs',
    (tester) async {
      final fixture = WaveSyncFixture();
      final strings = await pumpSettings(tester, fixture.sync);
      final action = find.widgetWithText(SnackBarAction, strings.waveCalibrate);
      expect(action, findsNothing);
      final notifications = AppNotifications.of(
        tester.element(find.byType(SettingsPage)),
      );
      final scan = notifications.show(
        const SnackBar(content: Text('Scanning'), persist: true),
        kind: AppNoticeKind.ongoing,
      );
      fixture.ports.outputs.add(wireless);
      await tester.pumpAndSettle();
      expect(action, findsNothing);
      scan.close();
      await tester.pumpAndSettle();
      expect(action.hitTestable(), findsOneWidget);
      fixture.ports.outputs.add(wired);
      await tester.pumpAndSettle();
      expect(action, findsNothing);
      fixture.ports.outputs.add(wireless);
      await tester.pumpAndSettle();
      await tester.tap(action);
      await tester.pumpAndSettle();
      fixture.ports.outputs.add((
        id: 'c',
        name: 'Other',
        isBluetoothHeadset: true,
      ));
      await tester.pumpAndSettle();
      expect(find.byType(WaveSyncDialog), findsNothing);
      await tester.tap(action);
      await tester.pumpAndSettle();
      final dialog = tester.widget<WaveSyncDialog>(find.byType(WaveSyncDialog));
      expect(dialog.session.device.id, 'c');
      await tester.tap(find.text(strings.waveCancel));
      await tester.pumpAndSettle();
      expect(fixture.ports.saved, isEmpty);
    },
  );

  testWidgets('changing outputs retires only the covered calibration dialog', (
    tester,
  ) async {
    final fixture = WaveSyncFixture();
    final s = await pumpSettings(tester, fixture.sync);
    await tester.tap(find.text(s.waveSync));
    await tester.pumpAndSettle();
    final dialog = find.byType(WaveSyncDialog);
    final original = tester.widget<WaveSyncDialog>(dialog).session;
    final cover = showDialog<void>(
      context: tester.element(dialog),
      builder: (_) => const AlertDialog(title: Text('Confirm')),
    );
    await tester.pumpAndSettle();
    fixture.ports.outputs.add(wireless);
    await tester.pumpAndSettle();
    expect(original.closed, isTrue);
    expect(find.text('Confirm'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await cover;
    expect(dialog, findsNothing);
    await tester.tap(find.text(s.waveSync));
    await tester.pumpAndSettle();
    expect(tester.widget<WaveSyncDialog>(dialog).session.device, wireless);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
  });

  testWidgets(
    'settings accepts keyboard and pointer beats together, saves and restores the track',
    (tester) async {
      final fixture = WaveSyncFixture();
      await fixture.playback.playTrack(
        const PlaybackTrack(path: 'a', title: 'A'),
      );
      final s = await pumpSettings(tester, fixture.sync);
      await tester.tap(find.text(s.waveSync));
      await tester.pumpAndSettle();
      await tester.tap(find.text(s.waveFollow));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();
      expect(fixture.backend.playing, [true, false]);
      for (var i = 0; i < 8; i++) {
        fixture.ports.frames.add(Duration(milliseconds: 315 + 800 * i));
        if (i < 4) {
          await tester.sendKeyEvent(LogicalKeyboardKey.space);
        } else {
          await tester.tap(find.text(s.waveTap));
        }
        await tester.pump();
      }
      await tester.pump(const Duration(milliseconds: 350));
      final draft = tester
          .widget<WaveSyncDialog>(find.byType(WaveSyncDialog))
          .session;
      expect(draft.tapping, isFalse);
      expect(draft.delayMs, closeTo(135, 10));
      await tester.tap(find.byTooltip(s.waveLater));
      await tester.pump();
      final chosen = draft.delayMs;
      fixture.ports.reject = true;
      await tester.tap(find.text(s.waveSave));
      await tester.pump();
      expect(fixture.sync.delayMs, 0);
      expect(find.byType(WaveSyncDialog), findsOneWidget);
      fixture.ports.reject = false;
      await tester.tap(find.text(s.waveSave));
      await tester.pumpAndSettle();
      // The broadcast stream's cancellation future can complete outside the
      // widget test clock. Drain that turn before checking playback recovery.
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(fixture.sync.delayMs, chosen);
      expect(draft.closed, isTrue);
      expect(fixture.ports.closed, isTrue);
      expect(fixture.backend.playing, [true, false, true]);
      expect(fixture.backend.seeks, isEmpty);
      await tester.tap(find.text(s.waveSync));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(s.waveReset));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(fixture.sync.delayMs, chosen);
    },
  );
}
