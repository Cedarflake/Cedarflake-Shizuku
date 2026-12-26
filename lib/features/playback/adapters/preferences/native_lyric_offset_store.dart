import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:nativeapi/nativeapi.dart' show Preferences;

import '../../application/listening/listening_controller.dart';

class NativeLyricOffsetStore implements LyricOffsetStore {
  const NativeLyricOffsetStore({this.scope = 'Cedarflake.Shizuku'});
  final String scope;

  String _key(String key) => 'lyricOffset.${sha256.convert(utf8.encode(key))}';

  @override
  Duration? read(String key) {
    try {
      final preferences = Preferences.createWithScope(scope);
      if (preferences == null) return null;
      try {
        final value = int.tryParse(preferences.get(_key(key), '') ?? '');
        return value == null
            ? null
            : Duration(milliseconds: value.clamp(-60000, 60000));
      } finally {
        preferences.dispose();
      }
    } catch (_) {
      return Duration.zero;
    }
  }

  @override
  bool save(String key, Duration offset) {
    try {
      final preferences = Preferences.createWithScope(scope);
      if (preferences == null) return false;
      try {
        return preferences.set(_key(key), offset.inMilliseconds.toString());
      } finally {
        preferences.dispose();
      }
    } catch (_) {
      return false;
    }
  }
}
