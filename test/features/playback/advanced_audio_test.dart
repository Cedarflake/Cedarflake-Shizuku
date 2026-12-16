import 'dart:async';

import 'package:cedarflake_shizuku/features/playback/application/playback_audio.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_backend.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_controller.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_session.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_playback_backend.dart';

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
    'relative seeks accumulate and a paused end never selects the next track',
    () async {
      final backend = FakePlaybackBackend();
      final player = PlaybackController(() async => backend);
      final session = PlaybackSession(player);
      addTearDown(() async {
        await session.retire();
        session.dispose();
        player.dispose();
      });
      await session.playCollection(() async => [a, b], selected: a);
      await session.togglePlaying();
      const step = Duration(seconds: 15);
      final gate = Completer<void>();
      backend.onSeek = () => gate.future;
      final work = player.seekBy(step);
      unawaited(player.seekBy(step));
      gate.complete();
      await work;
      expect(player.snapshot.position, step * 2);
      await player.seekBy(-step * 3);
      expect(player.snapshot.position, Duration.zero);
      await player.seekBy(const Duration(minutes: 3));
      backend.events.add(
        const PlaybackUpdate(completed: true, position: Duration(seconds: 1)),
      );
      await Future<void>.delayed(Duration.zero);
      expect(player.snapshot.position, player.snapshot.duration);
      expect(player.snapshot.phase, PlaybackPhase.paused);
      expect(session.currentIndex, 0);
      await session.togglePlaying();
      expect(backend.seeks.last, Duration.zero);
      expect(player.snapshot.track, a);
      expect(player.snapshot.phase, PlaybackPhase.playing);
    },
  );

  test('only the latest pending sound settings reach a replacement, then survive restart', () async {
    final prefs = _Prefs();
    final first = FakePlaybackBackend();
    final second = FakePlaybackBackend();
    final pool = [first, second].iterator;
    final player = PlaybackController(() async {
      pool.moveNext();
      return pool.current;
    }, audioStore: prefs);
    await player.playTrack(a);
    final gate = Completer<void>();
    first.onConfigure = () => gate.future;
    player.audio.setRate(.5);
    player.audio.setRate(1.25);
    expect(player.audio.rate, 1.3);
    player.audio.setRate(1.5);
    player.audio.setPreservePitch(false);
    final switched = player.playTrack(b);
    gate.complete();
    await switched;
    expect(second.configurations.single.rate, 1.5);
    expect(second.configurations.single.preservePitch, isFalse);
    await player.retire();
    player.dispose();
    final restored = PlaybackController(
      () async => fail('no decoder on restore'),
      audioStore: prefs,
    );
    addTearDown(restored.dispose);
    expect(restored.snapshot.rate, 1.5);
    expect(restored.audio.preservePitch, isFalse);
  });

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
}

class _Prepared extends FakePlaybackBackend implements PreparedPlaybackBackend {
  PlaybackSuccessor? pending;
  void advance() {
    final next = pending!;
    pending = null;
    events.add(
      PlaybackUpdate(
        advanced: next,
        playing: true,
        duration: const Duration(minutes: 3),
      ),
    );
  }

  @override
  Future<void> prepare(PlaybackSuccessor? successor) async {
    pending = successor;
  }
}

class _Prefs implements AudioPreferenceStore {
  AudioPreferences? saved;
  @override
  AudioPreferences? load() => saved;
  @override
  bool save(AudioPreferences value) {
    saved = value;
    return true;
  }
}
