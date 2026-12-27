import 'package:cedarflake_shizuku/app/presentation/shizuku_theme.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:cedarflake_shizuku/features/playback/presentation/widgets/playback_progress.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _track = PlaybackTrack(path: 'test.wav', title: 'Test');
const _other = PlaybackTrack(path: 'other.wav', title: 'Other');

PlaybackSnapshot _snapshot(
  int milliseconds, {
  PlaybackPhase phase = PlaybackPhase.playing,
  bool buffering = false,
  Duration? pendingSeek,
  PlaybackTrack track = _track,
  int duration = 60000,
  double volume = 0.7,
}) => PlaybackSnapshot(
  track: track,
  phase: phase,
  position: Duration(milliseconds: milliseconds),
  duration: Duration(milliseconds: duration),
  seekable: true,
  buffering: buffering,
  pendingSeek: pendingSeek,
  volume: volume,
);

Widget _scene(
  ValueNotifier<PlaybackSnapshot> state, {
  bool reduced = false,
  bool ticking = true,
  Brightness brightness = Brightness.light,
  ValueChanged<Duration>? onSeek,
}) => MaterialApp(
  theme: shizukuTheme(brightness),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: MediaQuery(
    data: MediaQueryData(
      size: const Size(800, 600),
      disableAnimations: reduced,
    ),
    child: TickerMode(
      enabled: ticking,
      child: Scaffold(
        body: Center(
          child: ValueListenableBuilder<PlaybackSnapshot>(
            valueListenable: state,
            builder: (context, value, _) =>
                PlaybackProgress(state: value, onSeek: onSeek ?? (_) {}),
          ),
        ),
      ),
    ),
  ),
);

double _value(WidgetTester tester) =>
    tester.widget<Slider>(find.byKey(const ValueKey('playback-seek'))).value;

void main() {
  testWidgets(
    'a pointer can preview the seek destination without moving playback',
    (tester) async {
      final state = ValueNotifier(_snapshot(5000, phase: PlaybackPhase.paused));
      addTearDown(state.dispose);
      final seeks = <Duration>[];
      await tester.pumpWidget(_scene(state, onSeek: seeks.add));
      await tester.pumpAndSettle();
      final slider = find.byKey(const ValueKey('playback-seek'));
      final bounds = tester.getRect(slider);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(bounds.center);
      await tester.pumpAndSettle();
      expect(find.text('0:30 / 1:00'), findsOneWidget);
      await mouse.moveTo(bounds.centerRight - const Offset(1, 0));
      await tester.pump();
      expect(
        tester.getRect(find.text('1:00 / 1:00')).right,
        lessThanOrEqualTo(bounds.right),
      );
      expect(_value(tester), 5000);
      expect(seeks, isEmpty);
      await mouse.down(bounds.centerRight - const Offset(1, 0));
      await tester.pump();
      expect(find.text('1:00 / 1:00'), findsNothing);
      await mouse.moveTo(bounds.center);
      await tester.pump();
      await mouse.up();
      await mouse.removePointer();
      await tester.pumpAndSettle();
      expect(seeks.single.inMilliseconds, closeTo(30000, 1));
    },
  );

  testWidgets(
    'progress advances between samples without jumps or volume resets',
    (tester) async {
      final state = ValueNotifier(_snapshot(1000));
      addTearDown(state.dispose);
      await tester.pumpWidget(_scene(state));
      await tester.pump();
      var previous = _value(tester);
      for (var sample = 0; sample < 2; sample++) {
        await tester.pump(const Duration(milliseconds: 64));
        final current = _value(tester);
        expect(current - previous, closeTo(64, 0.1));
        previous = current;
      }
      state.value = _snapshot(1100);
      await tester.pump();
      expect(_value(tester), closeTo(previous, 0.1));
      await tester.pump(const Duration(milliseconds: 16));
      expect(_value(tester), greaterThan(previous));
      previous = _value(tester);
      state.value = _snapshot(1100, volume: 0.2);
      await tester.pump();
      expect(_value(tester), closeTo(previous, 0.1));
      await tester.pump(const Duration(milliseconds: 16));
      expect(_value(tester), greaterThan(previous));
      previous = _value(tester);
      await tester.pumpWidget(_scene(state, brightness: Brightness.dark));
      expect(_value(tester), closeTo(previous, 0.1));
      for (var frame = 0; frame < 12; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(_value(tester), greaterThan(previous));
        previous = _value(tester);
      }
      await tester.pump(const Duration(seconds: 2));
      final stalled = _value(tester);
      expect(stalled, lessThanOrEqualTo(1600));
      await tester.pump(const Duration(seconds: 2));
      expect(_value(tester), stalled);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'long tracks coalesce predicted movement but publish seconds and pause immediately',
    (tester) async {
      const duration = 480000;
      final state = ValueNotifier(_snapshot(950, duration: duration));
      addTearDown(state.dispose);
      await tester.pumpWidget(_scene(state));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(_value(tester), 950);
      await tester.pump(const Duration(milliseconds: 34));
      expect(_value(tester), 1000);
      expect(find.text('0:01'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 80));
      expect(_value(tester), closeTo(1080, 0.1));
      state.value = _snapshot(
        1085,
        phase: PlaybackPhase.paused,
        duration: duration,
      );
      await tester.pump();
      expect(_value(tester), 1085);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.binding.transientCallbackCount, 0);
    },
  );

  testWidgets(
    'pause buffering seek replay and replacement keep authoritative boundaries',
    (tester) async {
      final state = ValueNotifier(_snapshot(1000));
      addTearDown(state.dispose);
      Future<void> update(PlaybackSnapshot value) async {
        state.value = value;
        await tester.pump();
      }

      await tester.pumpWidget(_scene(state));
      await tester.pump(const Duration(milliseconds: 100));
      await update(_snapshot(1100, phase: PlaybackPhase.paused));
      await tester.pump(const Duration(seconds: 1));
      expect(_value(tester), 1100);
      await update(_snapshot(1100));
      await tester.pump(const Duration(milliseconds: 100));
      expect(_value(tester), greaterThan(1100));
      await update(_snapshot(1200, buffering: true));
      await tester.pump(const Duration(seconds: 1));
      expect(_value(tester), 1200);
      await update(_snapshot(1200, pendingSeek: const Duration(seconds: 30)));
      expect(_value(tester), 30000);
      await tester.pump(const Duration(seconds: 1));
      expect(_value(tester), 30000);
      await update(_snapshot(30000));
      await tester.pump(const Duration(milliseconds: 100));
      expect(_value(tester), greaterThan(30000));
      await update(_snapshot(0, pendingSeek: Duration.zero));
      expect(_value(tester), 0);
      await update(_snapshot(0, track: _other));
      expect(_value(tester), 0);
      await update(_snapshot(59800, track: _other));
      await tester.pump(const Duration(seconds: 1));
      expect(_value(tester), 60000);
      await update(
        _snapshot(60000, phase: PlaybackPhase.completed, track: _other),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(_value(tester), 60000);
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'drag stays in control and reduced motion or hidden views do not predict',
    (tester) async {
      final state = ValueNotifier(_snapshot(1000));
      addTearDown(state.dispose);
      final seeks = <Duration>[];
      await tester.pumpWidget(_scene(state, onSeek: seeks.add));
      final slider = find.byKey(const ValueKey('playback-seek'));
      final gesture = await tester.startGesture(tester.getCenter(slider));
      await gesture.moveBy(const Offset(50, 0));
      await tester.pump();
      final preview = _value(tester);
      state.value = _snapshot(1200);
      await tester.pump(const Duration(milliseconds: 100));
      expect(_value(tester), preview);
      await gesture.up();
      await tester.pump();
      expect(seeks.single.inMilliseconds, closeTo(preview, 1));
      final staleGesture = await tester.startGesture(tester.getCenter(slider));
      await staleGesture.moveBy(const Offset(30, 0));
      await tester.pump();
      state.value = _snapshot(0, track: _other);
      await tester.pump();
      await staleGesture.moveBy(const Offset(30, 0));
      await staleGesture.up();
      await tester.pump();
      expect(seeks, hasLength(1));
      expect(_value(tester), lessThan(500));
      state.value = _snapshot(1200);
      await tester.pumpWidget(_scene(state, reduced: true));
      await tester.pump(const Duration(seconds: 1));
      expect(_value(tester), 1200);
      state.value = _snapshot(1400);
      await tester.pump();
      expect(_value(tester), 1400);
      await tester.pumpWidget(_scene(state, ticking: false));
      state.value = _snapshot(5000);
      await tester.pump(const Duration(seconds: 5));
      expect(_value(tester), 5000);
      await tester.pumpWidget(_scene(state));
      expect(_value(tester), 5000);
      await tester.pump(const Duration(milliseconds: 100));
      expect(_value(tester), greaterThan(5000));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    },
  );
}
