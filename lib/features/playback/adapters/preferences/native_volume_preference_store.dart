import 'dart:convert';

import 'package:nativeapi/nativeapi.dart' show Preferences;

import '../../application/audio/playback_volume.dart';

class NativeVolumePreferenceStore implements VolumePreferenceStore {
  const NativeVolumePreferenceStore({this.scope = 'Cedarflake.Shizuku'});

  final String scope;
  static const _key = 'playbackVolume';

  @override
  SavedPlaybackVolume? load() {
    try {
      final preferences = Preferences.createWithScope(scope);
      if (preferences == null) return null;
      try {
        final value = jsonDecode(preferences.get(_key, '') ?? '');
        if (value case {'level': num level, 'unmutedLevel': num unmuted}) {
          if (level.isFinite &&
              level >= 0 &&
              level <= 1 &&
              unmuted.isFinite &&
              unmuted > 0 &&
              unmuted <= 1) {
            return (
              level: level.toDouble(),
              unmutedLevel: level > 0 ? level.toDouble() : unmuted.toDouble(),
            );
          }
        }
        return null;
      } finally {
        preferences.dispose();
      }
    } catch (_) {
      return null;
    }
  }

  @override
  bool save(SavedPlaybackVolume value) {
    try {
      final preferences = Preferences.createWithScope(scope);
      if (preferences == null) return false;
      try {
        return preferences.set(
          _key,
          jsonEncode({
            'level': value.level,
            'unmutedLevel': value.unmutedLevel,
          }),
        );
      } finally {
        preferences.dispose();
      }
    } catch (_) {
      return false;
    }
  }
}
