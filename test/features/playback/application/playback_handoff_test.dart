import 'package:cedarflake_shizuku/features/playback/application/playback_audio.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_backend.dart';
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
