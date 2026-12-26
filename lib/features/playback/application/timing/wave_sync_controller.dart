import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../domain/wave_calibration.dart';
import '../playback_controller.dart';
import 'wave_calibration_session.dart';
import '../ports/wave_output.dart';

abstract interface class WaveDelayStore {
  /// Null means no saved calibration. Zero is a valid user choice.
  int? read(String endpoint);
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
  bool _canSuggest = false;
  String? get calibrationTarget =>
      _canSuggest && _current == null && _output?.isBluetoothHeadset == true
      ? _output?.id
      : null;
  WaveCalibrationSession? _current;
  Future<void>? _retirement;

  void _change(WaveOutput? value) {
    if (_retirement != null || _output == value) return;
    if (_output?.id != value?.id) {
      final current = _current;
      if (current != null) unawaited(current.finish());
      _delayMs = 0;
      _canSuggest = false;
      if (value != null) {
        try {
          final saved = _store.read(value.id);
          _delayMs = (saved ?? 0).clamp(0, maxWaveDelayMs);
          _canSuggest = saved == null;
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
    final session = _current = WaveCalibrationSession(
      _playback,
      _audio,
      device,
      _delayMs,
    );
    if (_canSuggest) {
      _canSuggest = false;
      notifyListeners();
    }
    return session;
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
    if (_current != session) return;
    _current = null;
    // A newly selected headset must wait until the old preview has released audio.
    if (_retirement == null && calibrationTarget != null) notifyListeners();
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
