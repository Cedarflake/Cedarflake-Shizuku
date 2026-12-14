import 'dart:async';
import 'dart:io';

import 'package:cedarflake_shizuku/app/presentation/app_notifications.dart';
import 'package:cedarflake_shizuku/app/presentation/shizuku_theme.dart';
import 'package:cedarflake_shizuku/features/playback/adapters/native_wave_delay_store.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_controller.dart';
import 'package:cedarflake_shizuku/features/playback/application/wave_calibration_session.dart';
import 'package:cedarflake_shizuku/features/playback/application/wave_output.dart';
import 'package:cedarflake_shizuku/features/playback/application/wave_sync_controller.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:cedarflake_shizuku/features/playback/domain/wave_calibration.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/wave_sync_scope.dart';
import 'package:cedarflake_shizuku/features/settings/presentation/settings_page.dart';
import 'package:cedarflake_shizuku/features/settings/presentation/wave_sync_dialog.dart';
import 'package:cedarflake_shizuku/features/settings/presentation/wave_sync_reminder.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nativeapi/nativeapi.dart' show Preferences;

import '../../support/fake_playback_backend.dart';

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

  test('one sample per beat, large delays, outliers and inconsistent taps', () {
    final beats = BeatSamples();
    void play(List<int> offsets) {
      for (final (i, ms) in offsets.indexed) {
        final time = Duration(milliseconds: 180 + 800 * i + ms);
        beats.add(time);
        beats.add(time + const Duration(milliseconds: 10));
      }
    }

    play([451, 449, 80, 455, 444, 450, 451, 10]);
    expect(beats.suggestedMs, 450);
    beats.reset();
    play([0, 90, 180, 270, 360, 450, 540, 620]);
    expect(beats.suggestedMs, isNull);
  });

  late _Ports ports;
  late FakePlaybackBackend backend;
  late PlaybackController playback;
  late WaveSyncController sync;
  const wired = (id: 'a', name: 'Headphones', isBluetoothHeadset: false);
  const wireless = (id: 'b', name: 'Headphones', isBluetoothHeadset: true);
  void initialize() {
    backend = FakePlaybackBackend();
    playback = PlaybackController(
      () async => backend.closed ? FakePlaybackBackend() : backend,
    );
    ports = _Ports();
    sync = WaveSyncController(playback, ports, () => ports, ports);
    ports.outputs.add(wired);
  }

  Future<void> shutdown() async {
    await sync.retire();
    sync.dispose();
    await playback.retire();
    playback.dispose();
    await ports.outputs.close();
    await ports.frames.close();
  }

  test(
    'output switch expires a draft and never overwrites the other device',
    () async {
      initialize();
      addTearDown(shutdown);
      final session = sync.begin()!..adjust(160);
      expect(sync.delayMs, 0);
      expect(sync.save(session), isTrue);
      session.adjust(235);
      ports.outputs.add(wireless);
      expect(sync.delayMs, 0);
      expect(sync.save(session), isFalse);
      await sync.end(session);
      session.dispose();
      ports.outputs.add((id: 'a', name: 'Renamed', isBluetoothHeadset: false));
      expect(sync.delayMs, 160);
    },
  );

  test(
    'an external open supersedes the suspended song and stops calibration',
    () async {
      initialize();
      addTearDown(shutdown);
      await playback.playTrack(const PlaybackTrack(path: 'a', title: 'A'));
      final session = sync.begin()!..togglePreview();
      await Future<void>.delayed(Duration.zero);
      await playback.playTrack(const PlaybackTrack(path: 'b', title: 'B'));
      expect(session.closed, isTrue);
      await sync.end(session);
      session.dispose();
      expect(ports.closed, isTrue);
      expect(playback.snapshot.track?.path, 'b');
      expect(playback.snapshot.playWhenReady, isTrue);
    },
  );

  test(
    'muted preview requires explicit opt-in and never changes the song volume',
    () async {
      initialize();
      addTearDown(shutdown);
      await playback.setVolume(0.22);
      await playback.setVolume(0);
      final session = sync.begin()!..followBeat();
      await Future<void>.delayed(Duration.zero);
      expect(ports.previewLevel, isNull);
      expect(session.tapping, isFalse);
      session.previewWhenMuted();
      await Future<void>.delayed(Duration.zero);
      expect(ports.previewLevel, 0.22);
      expect(session.tapping, isTrue);
      expect(playback.snapshot.volume, 0);
      await sync.end(session);
      session.dispose();
      expect(playback.snapshot.volume, 0);
      final next = sync.begin()!..togglePreview();
      await Future<void>.delayed(Duration.zero);
      expect(next.playing, isFalse);
      await sync.end(next);
      next.dispose();
    },
  );
  Future<AppLocalizations> pumpSettings(WidgetTester tester) async {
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
      initialize();
      addTearDown(shutdown);
      ports.outputs.add(wireless);
      final strings = await pumpSettings(tester);
      final action = find.widgetWithText(SnackBarAction, strings.waveCalibrate);
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(find.byType(WaveSyncDialog), findsOneWidget);
      expect(ports.previewLevel, isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(ports.saved, isEmpty);
      ports.outputs.add((id: 'b', name: 'Renamed', isBluetoothHeadset: true));
      await tester.pumpAndSettle();
      expect(action, findsNothing);
      ports.outputs.add(wired);
      await tester.pumpAndSettle();
      expect(action, findsNothing);
      ports.outputs.add(wireless);
      await tester.pumpAndSettle();
      await tester.tap(action);
      await tester.pumpAndSettle();
      await tester.tap(find.text(strings.waveSave));
      await tester.pumpAndSettle();
      expect(ports.saved, {'b': 0});
      ports.outputs.add(null);
      await tester.pumpAndSettle();
      ports.outputs.add(wireless);
      await tester.pumpAndSettle();
      expect(action, findsNothing);
    },
  );

  testWidgets(
    'calibration waits for existing notices and drops stale outputs',
    (tester) async {
      initialize();
      addTearDown(shutdown);
      final strings = await pumpSettings(tester);
      final action = find.widgetWithText(SnackBarAction, strings.waveCalibrate);
      expect(action, findsNothing);
      final notifications = AppNotifications.of(
        tester.element(find.byType(SettingsPage)),
      );
      final scan = notifications.show(
        const SnackBar(content: Text('Scanning'), persist: true),
        kind: AppNoticeKind.ongoing,
      );
      ports.outputs.add(wireless);
      await tester.pumpAndSettle();
      expect(action, findsNothing);
      scan.close();
      await tester.pumpAndSettle();
      expect(action.hitTestable(), findsOneWidget);
      ports.outputs.add(wired);
      await tester.pumpAndSettle();
      expect(action, findsNothing);
      ports.outputs.add(wireless);
      await tester.pumpAndSettle();
      await tester.tap(action);
      await tester.pumpAndSettle();
      ports.outputs.add((id: 'c', name: 'Other', isBluetoothHeadset: true));
      await tester.pumpAndSettle();
      expect(find.byType(WaveSyncDialog), findsNothing);
      await tester.tap(action);
      await tester.pumpAndSettle();
      final dialog = tester.widget<WaveSyncDialog>(find.byType(WaveSyncDialog));
      expect(dialog.session.device.id, 'c');
      await tester.tap(find.text(strings.waveCancel));
      await tester.pumpAndSettle();
      expect(ports.saved, isEmpty);
    },
  );

  testWidgets(
    'settings accepts keyboard and pointer beats together, saves and restores the track',
    (tester) async {
      initialize();
      addTearDown(shutdown);
      await playback.playTrack(const PlaybackTrack(path: 'a', title: 'A'));
      final s = await pumpSettings(tester);
      await tester.tap(find.text(s.waveSync));
      await tester.pumpAndSettle();
      await tester.tap(find.text(s.waveFollow));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pump();
      expect(backend.playing, [true, false]);
      for (var i = 0; i < 8; i++) {
        ports.frames.add(Duration(milliseconds: 315 + 800 * i));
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
      ports.reject = true;
      await tester.tap(find.text(s.waveSave));
      await tester.pump();
      expect(sync.delayMs, 0);
      expect(find.byType(WaveSyncDialog), findsOneWidget);
      ports.reject = false;
      await tester.tap(find.text(s.waveSave));
      await tester.pumpAndSettle();
      // The broadcast stream's cancellation future can complete outside the
      // widget test clock. Drain that turn before checking playback recovery.
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(sync.delayMs, chosen);
      expect(draft.closed, isTrue);
      expect(ports.closed, isTrue);
      expect(backend.playing, [true, false, true]);
      expect(backend.seeks, isEmpty);
      await tester.tap(find.text(s.waveSync));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(s.waveReset));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(sync.delayMs, chosen);
    },
  );
}

class _Ports implements WaveDelayStore, WaveOutputSource, CalibrationAudio {
  final outputs = StreamController<WaveOutput?>.broadcast(sync: true);
  final frames = StreamController<Duration>.broadcast(sync: true);
  final saved = <String, int>{};
  bool reject = false;
  bool closed = false;
  @override
  Stream<WaveOutput?> watch() => outputs.stream;
  @override
  int? read(String endpoint) => saved[endpoint];
  @override
  bool save(String endpoint, int delayMs) {
    if (reject) return false;
    saved[endpoint] = delayMs;
    return true;
  }

  @override
  Stream<Duration> get positions => frames.stream;
  double? previewLevel;
  @override
  Future<void> start(double volume) async {
    previewLevel = volume;
  }

  @override
  void cancelStart() {}
  @override
  Future<void> close() async {
    closed = true;
  }
}
