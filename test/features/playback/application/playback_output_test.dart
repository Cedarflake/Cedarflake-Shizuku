import 'dart:async';

import 'package:cedarflake_shizuku/features/playback/adapters/desktop/windows_wave_output.dart';
import 'package:cedarflake_shizuku/features/playback/application/audio/playback_output.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_controller.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_session.dart';
import 'package:cedarflake_shizuku/features/playback/application/ports/playback_backend.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_playback_backend.dart';

void main() {
  const local = (id: 'local', name: 'Output', isBluetoothHeadset: false);
  const remote = (
    id: '{0.0.0.00000000}.{headset}',
    name: 'Output',
    isBluetoothHeadset: true,
  );
  const speakers = (defaultId: 'local', devices: [local]);
  const both = (defaultId: 'local', devices: [local, remote]);

  group('output interruption', () {
    late FakeOutputDevices source;
    late bool reportPlaying;
    late List<FakePlaybackBackend> players;
    late PlaybackController playback;
    const song = PlaybackTrack(path: 'a.wav', title: 'A');
    const position = Duration(seconds: 12);
    const failure = PlaybackUpdate(failure: PlaybackFailure.output);

    void interruption(
      String label,
      Future<void> Function() exercise, {
      Future<void> Function()? firstOpen,
      Future<void> Function()? replacementOpen,
    }) {
      test(label, () async {
        source = FakeOutputDevices();
        reportPlaying = true;
        players = [];
        playback = PlaybackController(() async {
          final backend = FakePlaybackBackend()
            ..autoReportPlaying = reportPlaying;
          if (players.isEmpty) backend.onOpen = firstOpen;
          if (players.length == 1) backend.onOpen = replacementOpen;
          players.add(backend);
          return backend;
        }, devices: source);
        source.events.add(both);
        playback.audio.selectOutput(remote.id);
        try {
          await exercise();
        } finally {
          await playback.retire();
          playback.dispose();
          await source.events.close();
        }
      });
    }

    Future<void> waitForFailure() async {
      final failed = Completer<void>();
      void check() {
        if (!failed.isCompleted && playback.snapshot.failure != null) {
          failed.complete();
        }
      }

      playback.addListener(check);
      try {
        check();
        await failed.future.timeout(const Duration(seconds: 5));
      } finally {
        playback.removeListener(check);
      }
    }

    for (final deviceFirst in [false, true]) {
      interruption(
        'opening on a disappearing device recovers when ${deviceFirst ? 'the speaker' : 'the error'} arrives first',
        () async {
          playback.restorePaused(song, position, const Duration(minutes: 3));
          await playback.togglePlaying();
          expect(playback.snapshot.failure, isNull);
          expect(players, hasLength(2));
          expect(players.first.closed, isTrue);
          expect(players.first.playing, isEmpty);
          expect(players.last.configurations.single.effectiveId, local.id);
          expect(players.last.seeks, [position]);
          expect(players.last.playing, [true]);
          expect(playback.snapshot.position, position);
          expect(playback.audio.output!.preferredId, remote.id);
        },
        firstOpen: () async {
          if (deviceFirst) {
            source.events.add(speakers);
            throw const PlaybackBackendException(PlaybackFailure.output);
          }
          players.single.events.add(failure);
          players.single.onClose = () async => source.events.add(speakers);
        },
      );

      interruption(
        'fallback preserves position when ${deviceFirst ? 'the speaker' : 'the error'} arrives first',
        () async {
          await playback.playTrack(song);
          await playback.seek(position);
          final first = players.single;
          if (deviceFirst) {
            source.events.add(speakers);
            await Future<void>.delayed(Duration.zero);
          }
          expect(playback.snapshot.buffering, isFalse);
          first.events.add(failure);
          expect(playback.snapshot.buffering, isTrue);
          await Future<void>.delayed(Duration.zero);
          if (!deviceFirst) {
            source.events.add((defaultId: null, devices: []));
            await Future<void>.delayed(Duration.zero);
            expect(players, hasLength(1));
            source.events.add(speakers);
            await Future<void>.delayed(Duration.zero);
          }
          expect(first.closed, isTrue);
          expect(players, hasLength(2));
          expect(playback.snapshot.buffering, isFalse);
          final replacement = players.last;
          expect(replacement.configurations.single.selectedId, isNull);
          expect(replacement.configurations.single.effectiveId, local.id);
          expect(replacement.seeks, [position]);
          expect(replacement.playing, [true]);
          expect(playback.snapshot.phase, PlaybackPhase.playing);
          expect(playback.audio.output!.preferredId, remote.id);
          if (deviceFirst) {
            replacement.events.add(failure);
            await waitForFailure();
            expect(players, hasLength(2));
            expect(playback.snapshot.failure, PlaybackFailure.output);
          }
        },
      );
    }

    interruption(
      'a failed replacement retains a seek and does not reopen in a loop',
      () async {
        await playback.playTrack(song);
        await playback.seek(position);
        players.single.events.add(failure);
        const target = Duration(seconds: 49);
        final seek = playback.seek(target);
        source.events.add(speakers);
        await seek;
        expect(players, hasLength(2));
        expect(players.every((p) => p.closed), isTrue);
        expect(playback.snapshot.failure, PlaybackFailure.output);
        expect(playback.snapshot.position, target);
        await playback.retry();
        expect(players.last.seeks, [target]);
        expect(players.last.playing, [true]);
      },
      replacementOpen: () async {
        source.events.add(both);
        throw const PlaybackBackendException(PlaybackFailure.output);
      },
    );

    for (final target in [position, const Duration(seconds: 49)]) {
      interruption(
        'pausing a replacement before a failed read keeps the song at ${target.inSeconds}s',
        () async {
          final session = PlaybackSession(playback);
          try {
            const next = PlaybackTrack(path: 'b.wav', title: 'B');
            await session.playCollection(
              () async => [song, next],
              selected: song,
            );
            await playback.seek(position);
            players.single.events.add(failure);
            if (target != position) unawaited(playback.seek(target));
            source.events.add(speakers);
            await waitForFailure();
            await Future<void>.delayed(Duration.zero);
            expect(playback.snapshot.playWhenReady, isFalse);
            expect(playback.snapshot.track, song);
            expect(playback.snapshot.failure, PlaybackFailure.missingFile);
            expect(players, hasLength(2));
            expect(session.checkpoint()!.cursor.position, target);
            await session.retry();
            expect(players.last.opened, [song.path]);
            expect(players.last.seeks, [target]);
            expect(players.last.playing, [true]);
          } finally {
            await session.retire();
            session.dispose();
          }
        },
        replacementOpen: () async {
          unawaited(playback.togglePlaying());
          throw const PlaybackBackendException(PlaybackFailure.missingFile);
        },
      );
    }

    interruption(
      'pause while waiting for a device cancels audible recovery',
      () async {
        await playback.playTrack(song);
        await playback.seek(position);
        players.single.events.add(failure);
        final paused = playback.togglePlaying();
        source.events.add(speakers);
        await Future<void>.delayed(Duration.zero);
        await paused;
        expect(playback.snapshot.phase, PlaybackPhase.paused);
        expect(playback.snapshot.position, position);
        expect(playback.snapshot.playWhenReady, isFalse);
        expect(players, hasLength(1));
        await playback.togglePlaying();
        expect(players.last.seeks, [position]);
        expect(players.last.playing, [true]);
      },
    );

    interruption('a rapid resume while the old output closes uses the new device and latest seek', () async {
      await playback.playTrack(song);
      await playback.seek(position);
      final closing = Completer<void>();
      final gate = Completer<void>();
      players.single.onClose = () {
        closing.complete();
        return gate.future;
      };
      players.single.events.add(failure);
      await closing.future;
      const target = Duration(seconds: 57);
      final pause = playback.togglePlaying();
      source.events.add(speakers);
      final seek = playback.seek(target);
      final resume = playback.togglePlaying();
      gate.complete();
      await Future.wait([pause, seek, resume]);
      expect(playback.snapshot.failure, isNull);
      expect(players, hasLength(2));
      expect(players.last.configurations.single.effectiveId, local.id);
      expect(players.last.seeks, [target]);
      expect(players.last.playing, [true]);
    });

    interruption(
      'a paused song remains parked until the user resumes on the new output',
      () async {
        await playback.playTrack(song);
        await playback.seek(position);
        await playback.togglePlaying();
        players.single.events.add(failure);
        source.events.add(speakers);
        await Future<void>.delayed(Duration.zero);
        expect(playback.snapshot.phase, PlaybackPhase.paused);
        expect(playback.snapshot.failure, isNull);
        expect(playback.snapshot.position, position);
        expect(players, hasLength(1));
        await playback.togglePlaying();
        expect(players.last.seeks, [position]);
        expect(players.last.playing, [true]);
      },
    );

    interruption('pausing a restored track before the first audible event cancels output recovery', () async {
      final original = PlaybackController(() async => FakePlaybackBackend());
      final previous = PlaybackSession(original);
      final session = PlaybackSession(playback);
      try {
        await previous.playTrack(song);
        await original.seek(position);
        expect(session.restore(previous.checkpoint()!), isTrue);
        reportPlaying = false;
        await session.togglePlaying();
        expect(playback.snapshot.playWhenReady, isTrue);
        players.single.events.add(failure);
        final paused = session.togglePlaying();
        source.events.add(speakers);
        await paused;
        expect(playback.snapshot.playWhenReady, isFalse);
        expect(playback.snapshot.position, position);
        expect(players, hasLength(1));
      } finally {
        await previous.retire();
        previous.dispose();
        original.dispose();
        await session.retire();
        session.dispose();
      }
    });

    interruption(
      'an unrelated output error expires before later device changes',
      () async {
        final session = PlaybackSession(playback);
        try {
          await session.playTrack(song);
          await playback.seek(position);
          players.single.events.add(failure);
          const step = Duration(seconds: 15);
          final failed = waitForFailure();
          await Future.wait([
            playback.seekBy(step),
            playback.seekBy(step),
            failed,
          ]);
          expect(playback.snapshot.failure, PlaybackFailure.output);
          source.events.add(speakers);
          await Future<void>.delayed(Duration.zero);
          expect(players, hasLength(1));
          expect(playback.snapshot.playWhenReady, isFalse);
          expect(session.checkpoint()!.cursor.position, position + step * 2);
          await session.retry();
          expect(players.last.seeks, [position + step * 2]);
        } finally {
          await session.retire();
          session.dispose();
        }
      },
    );

    interruption('a new selection supersedes an interrupted output', () async {
      await playback.playTrack(song);
      players.single.events.add(failure);
      const next = PlaybackTrack(path: 'b.wav', title: 'B');
      await playback.playTrack(next);
      source.events.add(speakers);
      expect(playback.snapshot.track, next);
      expect(players, hasLength(2));
      expect(players.last.opened, [next.path]);
    });

    interruption(
      'automatic routing never borrows a listed device profile',
      () async {
        final audio = playback.audio;
        final settings = audio.equalizer.value
            .remember(true)
            .select(local.id, 'pop');
        audio.setEqualizer(settings);
        audio.selectOutput(null);
        expect(audio.options.equalizer.selection, 'pop');
        source.events.add((defaultId: null, devices: [local]));
        expect(audio.options.effectiveId, isNull);
        expect(audio.options.equalizer, settings.global);
        expect(await audio.output!.watch().first, isNull);
        audio.selectOutput(local.id);
        expect(audio.options.equalizer.selection, 'pop');
        expect(await audio.output!.watch().first, local);
      },
    );
  });

  test(
    'saved output returns after fallback without moving calibration',
    () async {
      final source = FakeOutputDevices();
      final output = PlaybackOutput(source, preferredId: remote.id);
      addTearDown(source.events.close);
      addTearDown(output.dispose);

      source.events.add(speakers);
      await output.ready;
      expect(output.selectedId, isNull);
      expect(output.preferredId, remote.id);
      final changes = output.watch().toList();

      source.events.add(both);
      expect(output.current, remote);
      expect(
        WindowsWaveOutput.audioDeviceName(output.selectedId),
        'wasapi/{headset}',
      );
      source.events.add((defaultId: remote.id, devices: [local, remote]));
      source.events.add(speakers);
      expect(output.preferredId, remote.id);
      expect(WindowsWaveOutput.audioDeviceName(output.selectedId), 'auto');
      source.events.add(both);
      expect(output.selectedId, remote.id);
      output.select(null);
      source.events.add(speakers);
      source.events.add(both);
      expect(output.selectedId, isNull);
      expect(output.current, local);
      await output.retire();
      expect(source.events.hasListener, isFalse);
      expect(await changes, [local, remote, local, remote, local]);
    },
  );

  test(
    'a failed first reading does not block playback or later discovery',
    () async {
      final source = FakeOutputDevices();
      final output = PlaybackOutput(source);
      addTearDown(source.events.close);
      addTearDown(output.dispose);
      source.events.addError(StateError('unavailable'));
      await output.ready;
      expect(output.current, isNull);
      source.events.add(both);
      expect(output.current, local);
      output.select(remote.id);
      expect(await output.watch().first, remote);
      await output.retire();
    },
  );
}
