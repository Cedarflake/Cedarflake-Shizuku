import 'dart:convert';
import 'dart:io';

import 'package:nativeapi/nativeapi.dart' show Preferences;

import '../../application/audio/playback_audio.dart';
import '../../domain/crossfade.dart';
import '../../domain/equalizer.dart';
import 'windows_audio_value.dart';

class NativeAudioPreferenceStore implements AudioPreferenceStore {
  NativeAudioPreferenceStore({this.scope = 'Cedarflake.Shizuku'});
  final String scope;
  static const _key = 'playbackAudio';
  bool _readFailed = false;

  String? _read() {
    if (Platform.isWindows) return readWindowsAudioValue(scope, _key);
    final prefs = Preferences.createWithScope(scope);
    if (prefs == null) throw StateError('Audio preferences unavailable');
    try {
      return prefs.get(_key, '');
    } finally {
      prefs.dispose();
    }
  }

  @override
  AudioPreferences? load() {
    try {
      final text = _read();
      _readFailed = false;
      if (text == null || text.isEmpty) return null;
      final data = jsonDecode(text);
      if (data is! Map<String, dynamic>) throw const FormatException();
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
        preferredId: data['output'] is String ? data['output'] as String : null,
      );
    } catch (_) {
      // A failed read must not turn a later speed change into a reset.
      _readFailed = true;
      return null;
    }
  }

  @override
  bool save(AudioPreferences value) {
    if (_readFailed) return false;
    final prefs = Preferences.createWithScope(scope);
    if (prefs == null) return false;
    try {
      final json = jsonEncode({
        'rate': value.rate,
        'preservePitch': value.preservePitch,
        'loudness': value.loudness.name,
        'crossfade': value.crossfade.toJson(),
        'equalizer': value.equalizer.toJson(),
        'output': value.preferredId,
      });
      final text = Platform.isWindows ? windowsAudioJson(json) : json;
      if (Platform.isWindows && text.length >= maxWindowsAudioBytes) {
        return false;
      }
      return prefs.set(_key, text);
    } finally {
      prefs.dispose();
    }
  }
}
