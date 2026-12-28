import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/wave_sync_fixture.dart';

void main() {
  test(
    'output switch expires a draft and never overwrites the other device',
    () async {
      final fixture = WaveSyncFixture();
      final session = fixture.sync.begin()!..adjust(160);
      expect(fixture.sync.delayMs, 0);
      expect(fixture.sync.save(session), isTrue);
      session.adjust(235);
      fixture.ports.outputs.add(wireless);
      expect(fixture.sync.delayMs, 0);
      expect(fixture.sync.save(session), isFalse);
      await fixture.sync.end(session);
      session.dispose();
      fixture.ports.outputs.add((
        id: 'a',
        name: 'Renamed',
        isBluetoothHeadset: false,
      ));
      expect(fixture.sync.delayMs, 160);
    },
  );

  test(
    'an external open supersedes the suspended song and stops calibration',
    () async {
      final fixture = WaveSyncFixture();
      await fixture.playback.playTrack(
        const PlaybackTrack(path: 'a', title: 'A'),
      );
      final session = fixture.sync.begin()!..togglePreview();
      await Future<void>.delayed(Duration.zero);
      await fixture.playback.playTrack(
        const PlaybackTrack(path: 'b', title: 'B'),
      );
      expect(session.closed, isTrue);
      await fixture.sync.end(session);
      session.dispose();
      expect(fixture.ports.closed, isTrue);
      expect(fixture.playback.snapshot.track?.path, 'b');
      expect(fixture.playback.snapshot.playWhenReady, isTrue);
    },
  );

  for (final action in ['finish', 'pause', 'exit']) {
    test(
      'calibration teardown respects the latest playback intent on $action',
      () async {
        final fixture = WaveSyncFixture();
        await fixture.playback.playTrack(
          const PlaybackTrack(path: 'a', title: 'A'),
        );
        final session = fixture.sync.begin()!..togglePreview();
        try {
          await Future<void>.delayed(Duration.zero);
          expect(session.playing, isTrue);
          expect(fixture.playback.snapshot.playWhenReady, isFalse);
          final closing = fixture.sync.end(session);
          final commands = [
            closing,
            if (action == 'pause') ...[
              fixture.playback.togglePlaying(),
              fixture.playback.togglePlaying(),
            ],
            if (action == 'exit') fixture.sync.retire(),
          ];
          await Future.wait(commands);
          expect(fixture.ports.closed, isTrue);
          expect(fixture.playback.snapshot.playWhenReady, action == 'finish');
          expect(fixture.backend.playing.last, action == 'finish');
        } finally {
          await fixture.sync.end(session);
          session.dispose();
        }
      },
    );
  }

  test(
    'muted preview requires explicit opt-in and never changes the song volume',
    () async {
      final fixture = WaveSyncFixture();
      await fixture.playback.setVolume(0.22);
      await fixture.playback.setVolume(0);
      final session = fixture.sync.begin()!..followBeat();
      await Future<void>.delayed(Duration.zero);
      expect(fixture.ports.previewLevel, isNull);
      expect(session.tapping, isFalse);
      session.previewWhenMuted();
      await Future<void>.delayed(Duration.zero);
      expect(fixture.ports.previewLevel, 0.22);
      expect(session.tapping, isTrue);
      expect(fixture.playback.snapshot.volume, 0);
      await fixture.sync.end(session);
      session.dispose();
      expect(fixture.playback.snapshot.volume, 0);
      final next = fixture.sync.begin()!..togglePreview();
      await Future<void>.delayed(Duration.zero);
      expect(next.playing, isFalse);
      await fixture.sync.end(next);
      next.dispose();
    },
  );
}
