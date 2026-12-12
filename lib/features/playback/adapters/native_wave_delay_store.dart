import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:nativeapi/nativeapi.dart' show Preferences;

import '../application/wave_sync_controller.dart';

class NativeWaveDelayStore implements WaveDelayStore {
  const NativeWaveDelayStore({this.scope = 'Cedarflake.Shizuku'});

  final String scope;

  String _key(String endpoint) =>
      'waveDelayMs.${sha256.convert(utf8.encode(endpoint))}';

  @override
  int read(String endpoint) {
    final preferences = Preferences.createWithScope(scope);
    try {
      return int.tryParse(preferences?.get(_key(endpoint), '0') ?? '') ?? 0;
    } finally {
      preferences?.dispose();
    }
  }

  @override
  bool save(String endpoint, int delayMs) {
    final preferences = Preferences.createWithScope(scope);
    try {
      return preferences?.set(_key(endpoint), delayMs.toString()) ?? false;
    } finally {
      preferences?.dispose();
    }
  }
}
