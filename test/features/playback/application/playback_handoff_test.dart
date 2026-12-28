import 'dart:async';

import 'package:cedarflake_shizuku/features/playback/application/audio/playback_audio.dart';
import 'package:cedarflake_shizuku/features/playback/application/ports/playback_backend.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_controller.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_session.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_queue.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_playback_backend.dart';

void main() {
  const a = PlaybackTrack(
    path: 'disc/a.wav',
    title: 'A',
    album: 'Disc',
    trackNumber: 1,
  );
  const b = PlaybackTrack(
    path: 'disc/b.wav',
    title: 'B',
    album: 'Disc',
    trackNumber: 2,
  );

  group('changing crossfade during playback', () {
    const c = PlaybackTrack(path: 'other.wav', title: 'C');
    late List<FakeMixedBackend> outputs;
    late PlaybackController player;
    late PlaybackSession session;

    setUp(() {
      outputs = [];
      player = PlaybackController(() async {
        final backend = FakeMixedBackend();
        outputs.add(backend);
        return backend;
      });
      session = PlaybackSession(player);
    });

    tearDown(() async {
      await session.retire();
      session.dispose();
      player.dispose();
    });

    test(
      'native playback waits for pause and retains the latest seek',
      () async {
        await session.playCollection(() async => [a, c], selected: a);
        final native = outputs.single;
        final changes = <bool>[];
        final pending = player.audio.crossfadePending;
        pending.addListener(() => changes.add(pending.value));
        player.audio.setCrossfade(enabled: true);
        await player.setVolume(.4);
        expect(native.pending, isNull);
        player.audio.setCrossfade(enabled: false);
        await player.setVolume(.4);
        expect(native.pending?.track, c);
        expect(changes, [true, false]);

        player.audio.setCrossfade(enabled: true);
        player.audio.setRate(1.5);
        native.events.add(
          const PlaybackUpdate(playing: false, buffering: true),
        );
        const position = Duration(milliseconds: 12345);
        await player.seek(position);
        expect(outputs, hasLength(1));
        expect(native.playing, [true]);
        expect(native.seeks, [position]);
        expect(native.closed, isFalse);
        expect(pending.value, isTrue);
        native.events.add(
          const PlaybackUpdate(playing: true, buffering: false),
        );
        await session.togglePlaying();
        expect(native.playing, [true, false]);
        expect(native.closed, isTrue);
        expect(outputs, hasLength(2));
        final mixed = outputs.last;
        expect(mixed.mixing, isTrue);
        expect(mixed.configurations.last.rate, 1.5);
        expect(mixed.volumes, [.4]);
        expect(mixed.playing, isEmpty);
        expect(mixed.seeks, [position]);
        expect(mixed.pending?.track, c);
        expect(player.snapshot.position, position);
        expect(player.snapshot.completedSeeks, 1);
        expect(player.snapshot.phase, PlaybackPhase.paused);
        expect(changes, [true, false, true, false]);

        await session.togglePlaying();
        for (final enabled in [false, true, false]) {
          player.audio.setCrossfade(enabled: enabled);
          await player.setVolume(.4);
          expect(mixed.configurations.last.crossfade.enabled, enabled);
          expect(player.canTransition, enabled);
          expect(outputs, hasLength(2));
          expect(mixed.playing, [true]);
          expect(mixed.seeks, [position]);
          expect(pending.value, isFalse);
        }
        await session.togglePlaying();
        expect(outputs, hasLength(3));
        expect(outputs.last.mixing, isFalse);
        expect(outputs.last.seeks, [position]);
        expect(outputs.last.playing, isEmpty);
        expect(player.snapshot.completedSeeks, 1);
      },
    );

    test(
      'a paused seek lets a new mixing choice apply before resume',
      () async {
        await session.playCollection(() async => [a, c], selected: a);
        await session.togglePlaying();
        final native = outputs.single;
        final seeking = Completer<void>();
        final gate = Completer<void>();
        native.onSeek = () {
          seeking.complete();
          return gate.future;
        };
        const target = Duration(seconds: 35);
        final seek = player.seek(target);
        await seeking.future;
        player.audio.setCrossfade(enabled: true);
        final play = session.togglePlaying();
        gate.complete();
        await Future.wait([seek, play]);
        expect(native.playing, [true, false]);
        expect(native.closed, isTrue);
        expect(outputs, hasLength(2));
        expect(outputs.last.mixing, isTrue);
        expect(outputs.last.seeks, [target]);
        expect(outputs.last.playing, [true]);
        expect(player.snapshot.completedSeeks, 1);
      },
    );

    test(
      'a quick resume uses the pause already sent to the native player',
      () async {
        await session.playTrack(a);
        final native = outputs.single;
        final paused = Completer<void>();
        final release = Completer<void>();
        addTearDown(() {
          if (!release.isCompleted) release.complete();
        });
        native.onPlaying = () {
          paused.complete();
          return release.future;
        };
        const position = Duration(milliseconds: 7123);
        native.events.add(const PlaybackUpdate(position: position));
        player.audio.setCrossfade(enabled: true);
        final pause = session.togglePlaying();
        await paused.future.timeout(const Duration(seconds: 2));
        expect(native.closed, isFalse);
        final resume = session.togglePlaying();
        release.complete();
        await Future.wait([pause, resume]);
        expect(native.playing, [true, false]);
        expect(outputs, hasLength(2));
        expect(outputs.last.mixing, isTrue);
        expect(outputs.last.seeks, [position]);
        expect(outputs.last.playing, [true]);
        expect(player.snapshot.phase, PlaybackPhase.playing);
        expect(player.snapshot.completedSeeks, 0);
        expect(player.audio.crossfadePending.value, isFalse);
      },
    );

    test(
      'album and repeat handoffs stay gapless until the next ordinary EOF',
      () async {
        await session.playCollection(() async => [a, b, c], selected: a);
        final native = outputs.single;
        player.audio.setCrossfade(enabled: true);
        await player.setVolume(.6);
        expect(native.pending?.track, b);
        native.advance();
        expect(session.currentIndex, 1);
        expect(native.pending, isNull);
        session.cycleRepeat();
        session.cycleRepeat();
        expect(native.pending?.track, b);
        native.advance();
        session.cycleRepeat();
        expect(session.currentIndex, 1);
        expect(native.pending, isNull);
        expect(player.audio.crossfadePending.value, isTrue);
        expect(outputs, hasLength(1));
        final advanced = Completer<void>();
        player.addListener(() {
          if (!advanced.isCompleted &&
              player.snapshot.track == c &&
              player.snapshot.phase == PlaybackPhase.playing) {
            advanced.complete();
          }
        });
        native.events.add(const PlaybackUpdate(completed: true));
        await advanced.future.timeout(const Duration(seconds: 2));
        expect(outputs, hasLength(2));
        expect(outputs.last.opened, [c.path]);
        expect(outputs.last.mixing, isTrue);
        expect(session.currentIndex, 2);
        expect(player.audio.crossfadePending.value, isFalse);
      },
    );

    test(
      'a manual selection uses the saved mode without reopening the old song',
      () async {
        await session.playCollection(() async => [a, b, c], selected: a);
        player.audio.setCrossfade(enabled: true);
        await session.next();
        expect(outputs, hasLength(2));
        expect(outputs.first.opened, [a.path]);
        final mixed = outputs.last;
        expect(mixed.opened, [b.path]);
        expect(mixed.mixing, isTrue);
        expect(player.audio.crossfadePending.value, isFalse);
        await session.next();
        expect(mixed.pending?.manual, isTrue);
        player.audio.setCrossfade(enabled: false);
        await player.setVolume(.6);
        expect(mixed.pending?.manual, isTrue);
        mixed.transitioning = true;
        mixed.advance(position: const Duration(milliseconds: 150));
        await session.togglePlaying();
        expect(outputs, hasLength(2));
        expect(player.snapshot.track, c);
        expect(session.currentIndex, 2);
        expect(player.snapshot.position, const Duration(milliseconds: 150));
        await session.togglePlaying();
        mixed.transitioning = false;
        await session.previous();
        expect(outputs, hasLength(3));
        expect(outputs.last.opened, [b.path]);
        expect(outputs.last.mixing, isFalse);
      },
    );
  });

  test(
    'native handoff respects edited queue occurrences and previous history',
    () async {
      final backend = FakePreparedBackend();
      final player = PlaybackController(() async => backend);
      final session = PlaybackSession(player);
      addTearDown(() async {
        await session.retire();
        session.dispose();
        player.dispose();
      });
      player.audio.setLoudness(LoudnessMode.automatic);
      await session.playCollection(() async => [a, b, b], selected: a);
      expect(backend.configurations.last.loudness, LoudnessMode.album);
      final stale = backend.pending!;
      session.remove(stale.entryId);
      final next = backend.pending!;
      expect(stale.entryId, isNot(next.entryId));
      backend.events.add(PlaybackUpdate(advanced: stale, playing: true));
      expect(player.snapshot.track, a);
      backend.advance();
      expect(session.snapshot.currentId, next.entryId);
      expect(player.snapshot.track, b);
      expect(session.canPrevious, isTrue);
      expect(backend.opened, [a.path]);
      expect(backend.pending, isNull);
      session.cycleRepeat();
      expect(backend.pending?.track, a);
      session.cycleRepeat();
      expect(backend.pending, next);
      session.clear();
      expect(backend.pending, isNull);
      expect(player.snapshot.track, b);
    },
  );

  for (final mode in [
    'mixing',
    'disabled before reroute',
    'disabled during setup',
  ]) {
    test(
      'rerouting keeps the latest manual destination with crossfade $mode',
      () async {
        const c = PlaybackTrack(path: 'other.wav', title: 'C');
        const one = (id: 'one', name: 'First', isBluetoothHeadset: false);
        const two = (id: 'two', name: 'Second', isBluetoothHeadset: false);
        final source = FakeOutputDevices();
        final devices = [
          FakeMixedBackend(),
          FakeMixedBackend(),
          if (mode == 'disabled during setup') FakeMixedBackend(),
        ];
        var opened = 0;
        final player = PlaybackController(
          () async => devices[opened++],
          devices: source,
        );
        final session = PlaybackSession(player);
        addTearDown(() async {
          await session.retire();
          session.dispose();
          player.dispose();
          await source.events.close();
        });
        source.events.add((defaultId: one.id, devices: [one]));
        player.audio.setCrossfade(enabled: true);
        await session.playCollection(() async => [a, b, c], selected: a);
        await player.seek(const Duration(seconds: 10));
        await session.next();
        await session.next();
        expect(devices.first.pending?.track, c);
        devices.first.events.add(
          const PlaybackUpdate(failure: PlaybackFailure.output),
        );
        if (mode == 'disabled before reroute') {
          player.audio.setCrossfade(enabled: false);
        }
        if (mode == 'disabled during setup') {
          devices[1].onVolume = () async =>
              player.audio.setCrossfade(enabled: false);
        }
        source.events.add((defaultId: two.id, devices: [two]));
        await player.setVolume(.6);
        if (mode == 'disabled during setup') {
          expect(devices[1].opened, isEmpty);
          expect(devices[1].closeCalls, 1);
        }
        if (mode == 'mixing') {
          expect(devices.last.seeks, [const Duration(seconds: 10)]);
          expect(devices.last.pending?.track, c);
          devices.last.advance();
        } else {
          expect(devices.last.opened, [c.path]);
          expect(devices.last.seeks, isEmpty);
          expect(devices.last.mixing, isFalse);
        }
        expect(session.currentIndex, 2);
        expect(player.snapshot.track, c);
      },
    );
  }

  group('mixed handoff', () {
    const c = PlaybackTrack(path: 'other.wav', title: 'C');
    late FakeMixedBackend output;
    late PlaybackController player;
    late PlaybackSession session;

    setUp(() {
      output = FakeMixedBackend();
      player = PlaybackController(() async => output);
      player.audio.setCrossfade(enabled: true);
      session = PlaybackSession(player);
    });

    tearDown(() async {
      await session.retire();
      session.dispose();
      player.dispose();
    });

    test(
      'a queued duplicate consumes its priority and visit only at the pivot',
      () async {
        await session.playCollection(() async => [a, b, c], selected: a);
        final original = session.snapshot.entries;
        session.playNext(b);
        final inserted = session.snapshot.entries[1];
        session.toggleShuffle();
        session.toggleShuffle();
        expect(session.snapshot.entries, [
          original.first,
          inserted,
          ...original.skip(1),
        ]);

        await session.next();
        expect(output.pending?.entryId, inserted.id);
        final before = session.checkpoint()!.cursor;
        expect(before.active?.id, original.first.id);
        expect(before.priority, [inserted.id]);
        expect(before.history, isEmpty);

        output.advance();
        final after = session.checkpoint()!.cursor;
        expect(after.active?.id, inserted.id);
        expect(after.priority, isEmpty);
        expect(after.history, [original.first.id]);
        expect(output.pending?.entryId, original[1].id);
        output.advance();
        expect(session.snapshot.currentId, original[1].id);
        await session.previous();
        expect(output.pending?.entryId, inserted.id);
        expect(session.checkpoint()!.cursor.history, [
          original.first.id,
          inserted.id,
        ]);
        output.advance();
        expect(session.snapshot.currentId, inserted.id);
        expect(session.checkpoint()!.cursor.history, [original.first.id]);
      },
    );

    test('an interrupted Previous keeps the actual visit history', () async {
      await session.playCollection(() async => [a, b, c], selected: a);
      expect(output.pending?.continuous, isTrue);
      await session.playEntry(session.snapshot.entries.last.id);
      expect(output.pending?.manual, isTrue);
      expect(player.snapshot.track, a);
      output.advance();
      await session.previous();
      expect(output.pending?.track, a);
      final stale = output.pending;
      await player.seek(const Duration(seconds: 2));
      output.events.add(PlaybackUpdate(advanced: stale));
      expect(player.snapshot.track, c);
      await session.previous();
      expect(output.pending?.track, a);
      output.advance();
      expect(player.snapshot.track, a);
      expect(session.canPrevious, isFalse);
    });

    test(
      'clearing a replacement preserves the detached audible song',
      () async {
        await session.playCollection(
          () async => [a, b, c],
          selected: a,
          origin: 'First',
        );
        await session.playCollection(
          () async => [b, c],
          selected: b,
          origin: 'Second',
        );
        final stale = output.pending!;
        expect(session.checkpoint(), isNull);
        session.clear();
        output.events.add(PlaybackUpdate(advanced: stale));
        final saved = session.checkpoint()!;
        expect(saved.order.entries, isEmpty);
        expect(saved.cursor.active?.track, a);
        expect(saved.cursor.origin, 'First');
        expect(session.canNext, isFalse);
        await session.playTrack(b);
        output.advance();
        session.clear();
        expect(session.checkpoint()!.cursor.active?.track, b);
      },
    );

    for (final seek in [true, false]) {
      test(
        'cancelling replacement by ${seek ? 'seeking' : 'removing'} saves the remaining order',
        () async {
          await session.playTrack(a);
          const source = QueueSource('new');
          await session.playCollection(
            () async => [b, c],
            selected: c,
            source: source,
            origin: 'New',
          );
          final stale = output.pending!;
          expect(session.checkpoint(), isNull);
          if (seek) {
            await player.seek(const Duration(seconds: 48));
            session.playNext(a);
          } else {
            session.remove(stale.entryId);
          }
          output.events.add(PlaybackUpdate(advanced: stale));
          await session.togglePlaying();
          expect(session.checkpoint(), isNotNull);
          final saved = session.checkpoint()!;
          expect(saved.cursor.active?.track, a);
          expect(saved.cursor.position.inSeconds, seek ? 48 : 0);
          expect(saved.cursor.source, source);
          expect(saved.cursor.origin, 'New');
          expect(saved.cursor.detachedNext, 0);
          expect(
            saved.order.entries.map((e) => e.track),
            seek ? [a, b, c] : [b],
          );
          expect(
            saved.order.entries.map((e) => e.id),
            isNot(contains(saved.cursor.active!.id)),
          );
          expect(output.pending?.entryId, saved.order.entries.first.id);
        },
      );
    }

    test(
      'cancelling a replacement cannot persist the outgoing external track',
      () async {
        await session.playTrack(c, temporary: true);
        await session.playCollection(() async => [a, b], selected: b);
        await player.seek(const Duration(seconds: 27));
        expect(session.checkpoint(), isNull);
        output.advance();
        expect(session.checkpoint()!.cursor.active?.track, a);
      },
    );

    test(
      'clearing after cancelling a replacement keeps the audible origin',
      () async {
        await session.playCollection(
          () async => [a],
          selected: a,
          origin: 'First',
        );
        await session.playCollection(
          () async => [b, c],
          selected: c,
          origin: 'Second',
        );
        await player.seek(const Duration(seconds: 48));
        expect(session.checkpoint()!.cursor.origin, 'Second');
        session.clear();
        final saved = session.checkpoint()!;
        expect(saved.cursor.origin, 'First');
        expect(saved.cursor.active?.track, a);
        expect(saved.cursor.position.inSeconds, 48);
        expect(saved.order.entries, isEmpty);
      },
    );

    test('a cleared replacement never saves an external audition', () async {
      await session.playTrack(c, temporary: true);
      await session.playCollection(() async => [a, b], selected: a);
      await session.playTrack(b);
      session.remove(session.snapshot.entries.single.id);
      expect(player.snapshot.track, c);
      expect(session.checkpoint(), isNull);
    });

    test('only the audible queue position is eligible for recovery', () async {
      await session.playTrack(c, temporary: true);
      session.toggleShuffle();
      await session.playCollection(() async => [a, b, c, a, c], selected: b);
      expect(session.snapshot.entries[1].track, b);
      expect(session.checkpoint(), isNull);
      await session.togglePlaying();
      expect(session.checkpoint(), isNull);
      await session.togglePlaying();
      output.advance(position: const Duration(milliseconds: 175));
      final saved = session.checkpoint()!;
      expect(saved.cursor.active?.track, b);
      expect(saved.cursor.position, const Duration(milliseconds: 175));
      expect(session.currentIndex, 1);
      expect(saved.cursor.history, isEmpty);
    });

    test('Next targets the incoming occurrence before the pivot and the following one after it', () async {
      await session.playCollection(() async => [a, c, c, b], selected: a);
      final first = output.pending!;
      await session.next();
      expect(output.pending?.entryId, first.entryId);
      expect(output.pending?.manual, isTrue);
      output.advance(position: const Duration(seconds: 2));
      expect(session.currentIndex, 1);
      expect(player.snapshot.position, const Duration(seconds: 2));
      await session.next();
      expect(output.pending?.entryId, session.snapshot.entries[2].id);
      await session.next();
      expect(output.pending?.track, b);
      output.advance();
      expect(session.currentIndex, 3);
      await session.previous();
      expect(output.pending?.entryId, first.entryId);
    });
  });
}
