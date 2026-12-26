import 'dart:async';
import 'dart:io';

import 'package:cedarflake_shizuku/features/playback/adapters/files/local_audio_resources.dart';
import 'package:cedarflake_shizuku/features/playback/adapters/mix/mpv_mix_stream.dart';
import 'package:cedarflake_shizuku/features/playback/application/audio/playback_audio.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart' as mpv;
import 'package:path/path.dart' as p;

import '../../../support/silent_wav.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('sparse clocks and a blocked UI do not starve a crossfade', () async {
    final dir = await Directory.systemTemp.createTemp('shizuku-clock-');
    addTearDown(() => dir.delete(recursive: true));
    final file = await File(p.join(await dir.resolveSymbolicLinks(), 'a.wav'))
        .writeAsBytes(silentWav(seconds: 2));
    mpv.MpvAudioKit.ensureInitialized();
    final player = mpv.Player(
      configuration: const mpv.PlayerConfiguration(
        autoPlay: false,
        initialVolume: 0,
      ),
    );
    addTearDown(player.dispose);
    await player.initialized;
    await player.setAudioDriver('null');
    await useLocalAudio(player);
    await player.setRawProperty('cache', 'no');
    await player.setRawProperty('demuxer-readahead-secs', '0');
    final audio = PlaybackAudio()..setCrossfade(enabled: true);
    addTearDown(audio.dispose);
    final handoffs = <int>[];
    final mix = MpvMixStream(player, audio.options, (update) {
      if (update.advanced case final next?) handoffs.add(next.entryId);
    }, () {});
    addTearDown(mix.close);
    final track = PlaybackTrack(path: file.path, title: 'A');
    await mix.open(track);
    await mix.prepare((
      entryId: 2,
      track: track,
      continuous: false,
      manual: false,
      album: false,
    ));

    // Report less often than the steady-state buffer. The reader must be
    // supplied between reports, without advancing the public position.
    final advanced = Completer<void>();
    var reported = Duration.zero;
    final sub = player.stream.position.listen((pts) {
      if (pts - reported < const Duration(milliseconds: 200)) return;
      if (handoffs.isEmpty) {
        expect((mix.position - reported).abs().inMicroseconds, lessThan(22));
      }
      mix.onPosition(pts);
      reported = pts;
      if (pts >= const Duration(seconds: 1) && !advanced.isCompleted) {
        advanced.complete();
      }
    });
    addTearDown(sub.cancel);
    await mix.setPlaying(true);
    await advanced.future.timeout(const Duration(seconds: 5));

    // Leave the UI isolate unable to deliver timers, position reports or
    // block requests for longer than the native playback buffer.
    final before = reported;
    // Cross both the start of the fade (1.5 s) and its midpoint (1.75 s).
    sleep(const Duration(milliseconds: 1200));
    await player.stream.position
        .firstWhere((pts) => pts >= before + const Duration(milliseconds: 950))
        .timeout(const Duration(milliseconds: 350));
    expect(handoffs, [2]);
  });
}
