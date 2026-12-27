import 'dart:async';

import 'package:cedarflake_shizuku/features/playback/application/audio/playback_audio.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_controller.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_playback_backend.dart';

void main() {
  const a = PlaybackTrack(path: 'a.wav', title: 'A');
  const b = PlaybackTrack(path: 'b.wav', title: 'B');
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
    player.audio.setCrossfade(enabled: true, seconds: 8);
    expect(prefs.saved?.crossfade, player.audio.crossfade);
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
    expect(restored.audio.crossfade, second.configurations.single.crossfade);
    expect(restored.audio.crossfade.enabled, isTrue);
    expect(restored.audio.crossfade.seconds, 8);
  });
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
