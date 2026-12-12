import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/wave_calibration.dart';
import 'playback_controller.dart';
import 'wave_calibration_session.dart';
import 'wave_output.dart';

abstract interface class WaveDelayStore {
  int read(String endpoint);
  bool save(String endpoint, int delayMs);
}

/// One saved correction per render endpoint. A preview belongs exclusively to
/// the endpoint it opened on, even if the default changes while it is playing.
class WaveSyncController extends ChangeNotifier {
  WaveSyncController(
    this._playback,
    this._store,
    this._audio,
    WaveOutputSource source,
  ) {
    _devices = source.watch().listen(
      _change,
      onError: (Object _) => _change(null),
    );
  }

  final PlaybackController _playback;
  final WaveDelayStore _store;
  final CalibrationAudio Function() _audio;
  late final StreamSubscription<WaveOutput?> _devices;
  WaveOutput? _output;
  WaveOutput? get output => _output;
  int _delayMs = 0;
  int get delayMs => _delayMs;
  WaveCalibrationSession? _current;
  Future<void>? _retirement;

  void _change(WaveOutput? value) {
    if (_retirement != null || _output == value) return;
    if (_output?.id != value?.id) {
      final current = _current;
      if (current != null) unawaited(current.finish());
      _delayMs = 0;
      if (value != null) {
        try {
          _delayMs = _store.read(value.id).clamp(0, maxWaveDelayMs);
        } catch (_) {
          // Unavailable preferences must not affect audio output.
        }
      }
    }
    _output = value;
    notifyListeners();
  }

  WaveCalibrationSession? begin() {
    final device = _output;
    if (device == null || _retirement != null || _current != null) return null;
    return _current = WaveCalibrationSession(
      _playback,
      _audio,
      device,
      _delayMs,
    );
  }

  bool save(WaveCalibrationSession session) {
    if (session.closed ||
        _current != session ||
        session.device.id != _output?.id) {
      return false;
    }
    try {
      if (!_store.save(session.device.id, session.delayMs)) return false;
    } catch (_) {
      return false;
    }
    _delayMs = session.delayMs;
    notifyListeners();
    return true;
  }

  Future<void> end(WaveCalibrationSession session) async {
    await session.finish();
    if (_current == session) _current = null;
  }

  Future<void> retire() => _retirement ??= _close();

  Future<void> _close() async {
    final closing = _current?.finish(resume: false);
    await _devices.cancel();
    await closing;
  }

  @override
  void dispose() {
    unawaited(retire());
    super.dispose();
  }
}
