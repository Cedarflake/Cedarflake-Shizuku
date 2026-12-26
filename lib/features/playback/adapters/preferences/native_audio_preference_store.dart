import 'dart:convert';

import 'package:nativeapi/nativeapi.dart' show Preferences;

import '../../application/audio/playback_audio.dart';
import '../../domain/crossfade.dart';
import '../../domain/equalizer.dart';

class NativeAudioPreferenceStore implements AudioPreferenceStore {
  const NativeAudioPreferenceStore({this.scope = 'Cedarflake.Shizuku'});
  final String scope;
  static const _key = 'playbackAudio';

  @override
  AudioPreferences? load() {
    try {
      final prefs = Preferences.createWithScope(scope);
      if (prefs == null) return null;
      try {
        final text = prefs.get(_key, '');
        if (text == null || text.isEmpty) return null;
        final data = jsonDecode(text);
        if (data is! Map<String, dynamic>) return null;
        final rate = data['rate'];
        return (
          rate:
              rate is num &&
                  rate >= PlaybackAudio.minRate &&
                  rate <= PlaybackAudio.maxRate
              ? rate.toDouble()
              : 1.0,
          preservePitch: data['preservePitch'] != false,
          loudness:
              LoudnessMode.values
                  .where((mode) => mode.name == data['loudness'])
                  .firstOrNull ??
              LoudnessMode.off,
          crossfade: Crossfade.fromJson(data['crossfade']),
          equalizer: EqualizerSettings.fromJson(data['equalizer']),
          preferredId: data['output'] is String
              ? data['output'] as String
              : null,
        );
      } finally {
        prefs.dispose();
      }
    } catch (_) {
      return null;
    }
  }

  @override
  bool save(AudioPreferences value) {
    final prefs = Preferences.createWithScope(scope);
    if (prefs == null) return false;
    try {
      return prefs.set(
        _key,
        jsonEncode({
          'rate': value.rate,
          'preservePitch': value.preservePitch,
          'loudness': value.loudness.name,
          'crossfade': value.crossfade.toJson(),
          'equalizer': value.equalizer.toJson(),
          'output': value.preferredId,
        }),
      );
    } finally {
      prefs.dispose();
    }
  }
}
