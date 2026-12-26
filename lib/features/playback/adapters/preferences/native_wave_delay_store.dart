import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:nativeapi/nativeapi.dart' show Preferences;

import '../../application/timing/wave_sync_controller.dart';

class NativeWaveDelayStore implements WaveDelayStore {
  const NativeWaveDelayStore({this.scope = 'Cedarflake.Shizuku'});

  final String scope;

  String _key(String endpoint) =>
      'waveDelayMs.${sha256.convert(utf8.encode(endpoint))}';

  @override
  int? read(String endpoint) {
    final preferences = Preferences.createWithScope(scope);
    try {
      // nativeapi converts an empty C string to null, just like a failed read.
      final raw = preferences?.get(_key(endpoint), 'unset');
      if (raw == null) throw StateError('Wave preferences unavailable');
      return int.tryParse(raw);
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
