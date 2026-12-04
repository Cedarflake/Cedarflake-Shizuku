import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:nativeapi/nativeapi.dart' show Preferences;
import 'package:path/path.dart' as p;

import '../application/listening_controller.dart';

class NativeLyricOffsetStore implements LyricOffsetStore {
  const NativeLyricOffsetStore({this.scope = 'Cedarflake.Shizuku'});
  final String scope;

  String _key(String path) =>
      'lyricOffset.${sha256.convert(utf8.encode(p.windows.normalize(path).toLowerCase()))}';

  @override
  Duration read(String path) {
    try {
      final preferences = Preferences.createWithScope(scope);
      if (preferences == null) return Duration.zero;
      try {
        final value =
            int.tryParse(preferences.get(_key(path), '0') ?? '0') ?? 0;
        return Duration(milliseconds: value.clamp(-60000, 60000));
      } finally {
        preferences.dispose();
      }
    } catch (_) {
      return Duration.zero;
    }
  }

  @override
  bool save(String path, Duration offset) {
    try {
      final preferences = Preferences.createWithScope(scope);
      if (preferences == null) return false;
      try {
        return preferences.set(_key(path), offset.inMilliseconds.toString());
      } finally {
        preferences.dispose();
      }
    } catch (_) {
      return false;
    }
  }
}
