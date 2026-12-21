import 'dart:async';
import 'dart:io';

import 'package:cedarflake_shizuku/features/playback/adapters/local_audio_resources.dart';
import 'package:cedarflake_shizuku/features/playback/adapters/mix/mpv_mix_stream.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_audio.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart' as mpv;
import 'package:path/path.dart' as p;

import '../../../support/silent_wav.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a slow output clock cannot starve the live PCM reader', () async {
    final dir = await Directory.systemTemp.createTemp('shizuku-clock-');
    addTearDown(() => dir.delete(recursive: true));
    final file = await File(p.join(await dir.resolveSymbolicLinks(), 'a.wav'))
        .writeAsBytes(silentWav(seconds: 3));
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
    final mix = MpvMixStream(player, audio.options, (_) {}, () {});
    addTearDown(mix.close);
    await mix.open(PlaybackTrack(path: file.path, title: 'A'));

    // Report less often than the steady-state buffer. The reader must be
    // supplied between reports, without advancing the public position.
    final advanced = Completer<void>();
    var reported = Duration.zero;
    final sub = player.stream.position.listen((pts) {
      if (pts - reported < const Duration(milliseconds: 200)) return;
      expect((mix.position - reported).abs().inMicroseconds, lessThan(22));
      mix.onPosition(pts);
      reported = pts;
      if (pts >= const Duration(seconds: 1) && !advanced.isCompleted) {
        advanced.complete();
      }
    });
    addTearDown(sub.cancel);
    await mix.setPlaying(true);
    await advanced.future.timeout(const Duration(seconds: 5));
  });
}
