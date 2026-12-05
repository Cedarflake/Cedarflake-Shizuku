import 'dart:async';

import 'package:flutter/foundation.dart';

typedef SavedPlaybackVolume = ({double level, double unmutedLevel});

abstract interface class VolumePreferenceStore {
  SavedPlaybackVolume? load();
  bool save(SavedPlaybackVolume value);
}

class PlaybackVolume {
  PlaybackVolume({double initialLevel = 0.7, VolumePreferenceStore? store})
    : _store = store {
    final fallback = initialLevel.isFinite ? initialLevel.clamp(0.0, 1.0) : 0.7;
    _value =
        store?.load() ??
        (level: fallback, unmutedLevel: fallback > 0 ? fallback : 0.7);
  }

  final VolumePreferenceStore? _store;
  late SavedPlaybackVolume _value;
  Timer? _saveTimer;
  bool _pending = false;

  double get level => _value.level;
  double get unmutedLevel => _value.unmutedLevel;

  void setLevel(double value) {
    final level = value.clamp(0.0, 1.0);
    final next = (level: level, unmutedLevel: level > 0 ? level : unmutedLevel);
    if (next == _value && !_pending) return;
    _value = next;
    if (_store == null) return;
    _pending = true;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 250), flush);
  }

  void flush() {
    _saveTimer?.cancel();
    _saveTimer = null;
    if (!_pending) return;
    try {
      if (_store!.save(_value)) {
        _pending = false;
        return;
      }
      throw StateError('Could not save playback volume.');
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'playback preferences',
        ),
      );
    }
  }
}
