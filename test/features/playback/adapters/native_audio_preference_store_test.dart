import 'dart:io';

import 'package:cedarflake_shizuku/features/playback/adapters/preferences/native_audio_preference_store.dart';
import 'package:cedarflake_shizuku/features/playback/application/audio/playback_audio.dart';
import 'package:cedarflake_shizuku/features/playback/domain/crossfade.dart';
import 'package:cedarflake_shizuku/features/playback/domain/equalizer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nativeapi/nativeapi.dart' show Preferences;

void main() {
  test('large audio preferences survive restart and unreadable values stay intact', () {
    final scope =
        'Cedarflake.Shizuku.Tests.Audio.$pid.${DateTime.now().microsecondsSinceEpoch}';
    final prefs = Preferences.createWithScope(scope)!;
    addTearDown(() {
      prefs.clear();
      prefs.dispose();
    });
    NativeAudioPreferenceStore open() =>
        NativeAudioPreferenceStore(scope: scope);
    const key = 'playbackAudio';
    expect(open().load(), isNull);
    for (final length in [4095, 4096, 4097, 8192]) {
      const prefix = '{"rate":1.5}';
      expect(prefs.set(key, prefix.padRight(length - 1)), isTrue);
      expect(open().load()?.rate, 1.5, reason: 'size including NUL: $length');
    }
    final name = '夜間 🎧 ${'演奏' * 400}';
    final audio = (
      rate: 1.7,
      preservePitch: false,
      loudness: LoudnessMode.album,
      crossfade: const Crossfade(enabled: true),
      equalizer: const EqualizerSettings().saveAs(null, name),
      preferredId: '出力',
    );
    expect(open().save(audio), isTrue);
    final result = open().load()!;
    expect(result.equalizer.presets.keys, [name]);
    expect(result.preferredId, audio.preferredId);
    expect(result.rate, audio.rate);
    expect(result.crossfade.enabled, isTrue);
    expect(prefs.set(key, '{broken'), isTrue);
    final failed = open();
    expect(failed.load(), isNull);
    expect(failed.save(audio), isFalse);
    expect(prefs.get(key, ''), '{broken');
  }, skip: !Platform.isWindows);
}
