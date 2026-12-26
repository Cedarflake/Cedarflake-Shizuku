import 'package:cedarflake_shizuku/features/playback/application/audio/playback_audio.dart';
import 'package:cedarflake_shizuku/features/playback/application/ports/playback_backend.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_controller.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_session.dart';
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

  test(
    'native handoff respects edited queue occurrences and previous history',
    () async {
      final backend = _Prepared();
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

  test(
    'rerouting the output keeps the latest manual crossfade destination',
    () async {
      const c = PlaybackTrack(path: 'other.wav', title: 'C');
      const one = (id: 'one', name: 'First', isBluetoothHeadset: false);
      const two = (id: 'two', name: 'Second', isBluetoothHeadset: false);
      final source = FakeOutputDevices();
      final devices = [_Mixed(), _Mixed()];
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
      source.events.add((defaultId: two.id, devices: [two]));
      await Future<void>.delayed(Duration.zero);
      expect(devices.last.seeks, [const Duration(seconds: 10)]);
      expect(devices.last.pending?.track, c);
      devices.last.advance();
      expect(session.currentIndex, 2);
      expect(player.snapshot.track, c);
    },
  );

  group('mixed handoff', () {
    const c = PlaybackTrack(path: 'other.wav', title: 'C');
    late _Mixed output;
    late PlaybackController player;
    late PlaybackSession session;

    setUp(() {
      output = _Mixed();
      player = PlaybackController(() async => output);
      player.audio.setCrossfade(enabled: true);
      session = PlaybackSession(player);
    });

    tearDown(() async {
      await session.retire();
      session.dispose();
      player.dispose();
    });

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

class _Mixed extends _Prepared implements MixedPlaybackBackend {
  @override
  bool get mixing => true;
  @override
  bool get canTransition => true;
}

class _Prepared extends FakePlaybackBackend implements PreparedPlaybackBackend {
  PlaybackSuccessor? pending;
  void advance({Duration position = Duration.zero}) {
    final next = pending!;
    pending = null;
    events.add(
      PlaybackUpdate(
        advanced: next,
        position: position,
        seekable: true,
        playing: true,
        duration: const Duration(minutes: 3),
      ),
    );
  }

  @override
  Future<void> prepare(
    PlaybackSuccessor? successor, {
    SuccessorLookup? following,
  }) async {
    pending = successor;
  }
}
