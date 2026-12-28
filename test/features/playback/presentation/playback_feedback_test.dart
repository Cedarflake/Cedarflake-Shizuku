import 'package:cedarflake_shizuku/app/presentation/shizuku_app.dart';
import 'package:cedarflake_shizuku/features/library/domain/library_snapshot.dart';
import 'package:cedarflake_shizuku/features/playback/application/ports/playback_backend.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_queue.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:cedarflake_shizuku/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/fake_playback_backend.dart';
import '../../../support/player_fixture.dart';

void main() {
  testWidgets(
    'losing the last output shows one notice until recovery or retry',
    (tester) async {
      const speaker = (
        id: 'speaker',
        name: 'Speaker',
        isBluetoothHeadset: false,
      );
      const phones = (
        id: 'phones',
        name: 'Headphones',
        isBluetoothHeadset: true,
      );
      const local = (defaultId: 'speaker', devices: [speaker]);
      const disconnected = PlaybackUpdate(failure: PlaybackFailure.output);
      final devices = FakeOutputDevices();
      addTearDown(devices.events.close);
      late FakePlaybackBackend backend;
      final playback = await pumpPlayer(
        tester,
        null,
        devices: devices,
        factory: () async => backend = FakePlaybackBackend(),
      );
      devices.events.add((defaultId: 'phones', devices: [speaker, phones]));
      await tester.tap(find.byKey(const ValueKey('track-0')));
      await finishPlayback(tester, playback);
      final seek = find.byKey(const ValueKey('playback-seek'));
      final strings = AppLocalizations.of(tester.element(seek));
      final notice = find.byType(SnackBar);
      final retry = find.widgetWithText(SnackBarAction, strings.retry);
      const position = Duration(seconds: 42);
      backend.events.add(const PlaybackUpdate(position: position));
      devices.events.add(local);
      await finishTransitions(tester);
      expect(notice, findsNothing);
      expect(seek.hitTestable(), findsOneWidget);

      Future<void> loseOutput() async {
        devices.events.add((defaultId: null, devices: []));
        backend.events.add(disconnected);
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(notice, findsOneWidget);
        expect(find.text(strings.waitingForAudioOutput), findsOneWidget);
        expect(retry, findsNothing);
        expect(seek, findsNothing);
      }

      await loseOutput();
      devices.events.add(local);
      await finishPlayback(tester, playback);
      expect(notice, findsNothing);
      expect(seek.hitTestable(), findsOneWidget);
      expect(backend.seeks.single, position);
      expect(playback.snapshot.phase, PlaybackPhase.playing);

      await loseOutput();
      await tester.pump(const Duration(seconds: 2));
      await finishPlayback(tester, playback);
      expect(notice, findsOneWidget);
      expect(find.text(strings.waitingForAudioOutput), findsNothing);
      expect(find.text(strings.noAudioOutput), findsOneWidget);
      final retryButton = tester.state(retry.hitTestable());
      devices.events.add(local);
      await finishTransitions(tester);
      expect(tester.state(retry.hitTestable()), same(retryButton));
      await tester.tap(retry);
      await finishPlayback(tester, playback);
      expect(backend.seeks.single, position);
      expect(playback.snapshot.phase, PlaybackPhase.playing);
      expect(notice, findsNothing);
    },
  );

  testWidgets('a failed library retry leaves the seek bar accessible', (
    tester,
  ) async {
    final backend = FakePlaybackBackend();
    final player = await pumpPlayer(
      tester,
      backend,
      catalog: const LibrarySnapshot(
        tracks: [
          TrackSummary(id: 1, sourceId: 1, path: 'a.flac', title: 'A'),
          TrackSummary(
            id: 2,
            sourceId: 1,
            path: 'b.flac',
            title: 'B',
            unplayable: true,
          ),
        ],
      ),
    );
    await tester.tap(find.byKey(const ValueKey('track-1')));
    await finishPlayback(tester, player);
    final row = find.byKey(const ValueKey('track-2'));
    final s = AppLocalizations.of(tester.element(row));
    await tester.tap(find.descendant(of: row, matching: find.text(s.retry)));
    await finishTransitions(tester);
    final message = find.descendant(
      of: find.byType(SnackBar),
      matching: find.text(s.audioPlaybackFailed),
    );
    expect(message, findsOneWidget);
    final play = find.byKey(const ValueKey('play-pause'));
    expect(
      tester.getBottomLeft(message).dy,
      lessThan(tester.getTopLeft(play).dy),
    );
    await tester.tap(find.byKey(const ValueKey('playback-seek')));
    await finishPlayback(tester, player);
    expect(backend.seeks, isNotEmpty);
    await tester.tap(find.byKey(const ValueKey('home-destination')));
    await finishTransitions(tester);
    expect(row, findsNothing);
    final retry = find.widgetWithText(SnackBarAction, s.retry);
    await tester.tap(retry);
    await finishTransitions(tester);
    expect(message, findsOneWidget);
    expect(retry.hitTestable(), findsOneWidget);
    expect(player.snapshot.track?.id, 1);
  });

  testWidgets('output error replaces a skip notice and retries immediately', (
    tester,
  ) async {
    var attempts = 0;
    final playback = await pumpPlayer(
      tester,
      null,
      factory: () async {
        final attempt = attempts++;
        return FakePlaybackBackend()
          ..onOpen = () async {
            if (attempt == 0) {
              throw const PlaybackBackendException(PlaybackFailure.missingFile);
            }
            if (attempt == 1) {
              throw const PlaybackBackendException(PlaybackFailure.output);
            }
          };
      },
    );
    await tester.tap(find.byKey(const ValueKey('track-0')));
    for (
      var step = 0;
      step < 40 && playback.snapshot.failure != PlaybackFailure.output;
      step++
    ) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 25));
    }
    await finishTransitions(tester);
    expect(playback.snapshot.failure, PlaybackFailure.output);
    final strings = AppLocalizations.of(
      tester.element(find.byKey(const ValueKey('play-pause'))),
    );
    final notice = find.byType(SnackBar);
    expect(
      find.descendant(
        of: notice,
        matching: find.text(strings.audioOutputFailed),
      ),
      findsOneWidget,
    );
    await tester.tap(
      find.descendant(of: notice, matching: find.byType(SnackBarAction)),
    );
    await finishPlayback(tester, playback);
    expect(playback.snapshot.phase, PlaybackPhase.playing);
    expect(playback.snapshot.track?.id, 1);
    expect(attempts, 3);
  });

  for (final problem in QueueFailure.values) {
    testWidgets(
      'output retry after ${problem.name} keeps the audible song and position',
      (tester) async {
        final outputs = <FakePlaybackBackend>[];
        final player = await pumpPlayer(
          tester,
          null,
          trackCount: 2,
          factory: () async {
            final backend = FakePlaybackBackend();
            outputs.add(backend);
            return backend;
          },
        );
        await tester.tap(find.byKey(const ValueKey('track-0')));
        await finishPlayback(tester, player);
        final session = tester
            .widget<ShizukuApp>(find.byType(ShizukuApp))
            .session!;
        final original = session.snapshot.currentId;
        final other = session.snapshot.entries.last.track;
        const position = Duration(seconds: 27);
        outputs.single.events.add(const PlaybackUpdate(position: position));
        var attempts = 0;
        if (problem == QueueFailure.limit) {
          session.enqueue(
            List.filled(QueueSnapshot.maxEntries, other),
            next: false,
          );
        } else {
          await session.playCollection(() async {
            if (++attempts == 1) throw StateError('Unavailable');
            return [other];
          }, selected: other);
        }
        expect(session.snapshot.failure, problem);
        final order = session.snapshot.entries;
        await finishTransitions(tester);
        if (problem == QueueFailure.load) {
          await tester.pump(const Duration(seconds: 6));
          await finishTransitions(tester);
        }
        outputs.single.events.add(
          const PlaybackUpdate(failure: PlaybackFailure.output),
        );
        await finishTransitions(tester);
        final button = find.byKey(const ValueKey('play-pause'));
        final strings = AppLocalizations.of(tester.element(button));
        final notices = find.text(strings.audioOutputFailed).evaluate().length;
        await tester.tap(button);
        await finishPlayback(tester, player);
        expect(notices, 1);
        expect(session.snapshot.entries, same(order));
        expect(session.snapshot.currentId, original);
        expect(player.snapshot.position, position);
        expect(player.snapshot.phase, PlaybackPhase.playing);
        expect(outputs.last.opened.single, outputs.first.opened.single);
        expect(attempts, problem == QueueFailure.limit ? 0 : 1);
      },
    );
  }

  testWidgets('a later collection failure still offers its own retry', (
    tester,
  ) async {
    late FakePlaybackBackend backend;
    final player = await pumpPlayer(
      tester,
      null,
      trackCount: 2,
      factory: () async => backend = FakePlaybackBackend(),
    );
    await tester.tap(find.byKey(const ValueKey('track-0')));
    await finishPlayback(tester, player);
    final session = tester.widget<ShizukuApp>(find.byType(ShizukuApp)).session!;
    final other = session.snapshot.entries.last.track;
    backend.events.add(const PlaybackUpdate(failure: PlaybackFailure.output));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await finishTransitions(tester);
    final strings = AppLocalizations.of(
      tester.element(find.byKey(const ValueKey('play-pause'))),
    );
    expect(find.text(strings.audioOutputFailed), findsOneWidget);

    var attempts = 0;
    await session.playCollection(() async {
      if (++attempts == 1) throw StateError('Unavailable');
      return [other];
    }, selected: other);
    await tester.pumpAndSettle();
    expect(find.text(strings.queueUnavailable), findsOneWidget);
    await tester.tap(
      find.widgetWithText(SnackBarAction, strings.retry).hitTestable(),
    );
    await finishPlayback(tester, player);
    expect(attempts, 2);
    expect(player.snapshot.track, other);
  });

  testWidgets('a repeated collection error keeps retry reachable', (
    tester,
  ) async {
    final playback = await pumpPlayer(tester, FakePlaybackBackend());
    final session = tester.widget<ShizukuApp>(find.byType(ShizukuApp)).session!;
    const track = PlaybackTrack(id: 0, path: 'track.wav', title: 'Track');
    var attempts = 0;
    await session.playCollection(() async {
      if (++attempts < 3) throw StateError('catalog unavailable');
      return [track];
    }, selected: track);
    await tester.pumpAndSettle();
    final action = find.descendant(
      of: find.byType(SnackBar),
      matching: find.byType(SnackBarAction),
    );
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(action.hitTestable(), findsOneWidget);
    await tester.tap(action);
    await finishPlayback(tester, playback);
    expect(attempts, 3);
    expect(playback.snapshot.phase, PlaybackPhase.playing);
  });

  testWidgets('failure action reopens the selected source', (tester) async {
    var failed = true;
    final backends = <FakePlaybackBackend>[];
    final playback = await pumpPlayer(
      tester,
      null,
      factory: () async {
        final backend = FakePlaybackBackend()
          ..onOpen = () async {
            if (failed) {
              throw const PlaybackBackendException(PlaybackFailure.missingFile);
            }
          };
        backends.add(backend);
        return backend;
      },
    );
    await tester.tap(find.byKey(const ValueKey('track-0')));
    final session = tester.widget<ShizukuApp>(find.byType(ShizukuApp)).session!;
    for (var step = 0; step < 80 && !session.snapshot.exhausted; step++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 25));
    }
    expect(session.snapshot.exhausted, isTrue);
    expect(playback.snapshot.phase, PlaybackPhase.failed);
    expect(
      find.byKey(const ValueKey('play-pause')).hitTestable(),
      findsOneWidget,
    );
    failed = false;
    await tester.tap(find.byKey(const ValueKey('play-pause')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    for (
      var step = 0;
      step < 40 && playback.snapshot.phase != PlaybackPhase.playing;
      step++
    ) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(playback.snapshot.phase, PlaybackPhase.playing);
    expect(backends.last.opened, backends.first.opened);
  });
}
