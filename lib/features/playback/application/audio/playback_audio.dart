import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../domain/crossfade.dart';
import '../../domain/equalizer.dart';
import 'playback_output.dart';
import '../ports/wave_output.dart';

enum LoudnessMode { off, automatic, track, album }

typedef AudioPreferences = ({
  double rate,
  bool preservePitch,
  LoudnessMode loudness,
  Crossfade crossfade,
  EqualizerSettings equalizer,
  String? preferredId,
});

typedef PlaybackOptions = ({
  int sampleRate,
  bool automaticGain,
  double rate,
  bool preservePitch,
  LoudnessMode loudness,
  Crossfade crossfade,
  EqualizerProfile equalizer,
  String? selectedId,
  String? effectiveId,
});

abstract interface class AudioPreferenceStore {
  AudioPreferences? load();
  bool save(AudioPreferences value);
}

/// Global choices outlive the native player. A device fallback changes only
/// the effective processing, never the user's preferred device.
class PlaybackAudio extends ChangeNotifier {
  PlaybackAudio({AudioPreferenceStore? store, OutputDeviceSource? devices})
    : _store = store {
    final saved = store?.load();
    _rate = _snapRate(saved?.rate ?? 1);
    _preservePitch = saved?.preservePitch ?? true;
    _loudness = saved?.loudness ?? LoudnessMode.off;
    _crossfade = saved?.crossfade ?? const Crossfade();
    _equalizer.value = saved?.equalizer ?? const EqualizerSettings();
    output = devices == null
        ? null
        : PlaybackOutput(devices, preferredId: saved?.preferredId);
    output?.addListener(_outputChanged);
    _outputId.value = output?.current?.id;
  }

  final AudioPreferenceStore? _store;
  late final PlaybackOutput? output;
  final _outputId = ValueNotifier<String?>(null);
  final _sampleRate = ValueNotifier(48000);
  ValueListenable<int> get sampleRate => _sampleRate;
  final _equalizer = ValueNotifier(const EqualizerSettings());
  ValueListenable<String?> get outputId => _outputId;
  ValueListenable<EqualizerSettings> get equalizer => _equalizer;
  late double _rate;
  late bool _preservePitch;
  late LoudnessMode _loudness;
  late Crossfade _crossfade;
  Crossfade get crossfade => _crossfade;
  final _crossfadePending = ValueNotifier(false);
  ValueListenable<bool> get crossfadePending => _crossfadePending;

  void setCrossfadePending(bool pending) {
    if (!_retired) _crossfadePending.value = pending;
  }

  double get rate => _rate;
  bool get preservePitch => _preservePitch;
  LoudnessMode get loudness => _loudness;
  bool _album = false;
  bool _retired = false;
  Timer? _write;
  bool _dirty = false;

  PlaybackOptions get options => (
    sampleRate: _sampleRate.value,
    automaticGain: _loudness == LoudnessMode.automatic,
    crossfade: _crossfade,
    rate: rate,
    preservePitch: preservePitch,
    loudness: loudness == LoudnessMode.automatic
        ? (_album ? LoudnessMode.album : LoudnessMode.track)
        : loudness,
    equalizer: _equalizer.value.profileFor(_outputId.value),
    selectedId: output?.selectedId,
    effectiveId: _outputId.value,
  );

  static const _minTenths = 5;
  static const _maxTenths = 20;
  static const minRate = _minTenths / 10;
  static const maxRate = _maxTenths / 10;
  static const rateDivisions = _maxTenths - _minTenths;

  static double _snapRate(double value) =>
      (value.clamp(minRate, maxRate) * 10).round() / 10;

  void setSourceRate(int hz) {
    if (_retired || hz <= 0 || hz == _sampleRate.value) return;
    _sampleRate.value = hz;
    notifyListeners();
  }

  void setRate(double value) {
    if (_retired || !value.isFinite) return;
    final bounded = _snapRate(value);
    if (bounded == _rate) return;
    _rate = bounded;
    _changed();
  }

  void setPreservePitch(bool value) {
    if (_retired || value == _preservePitch) return;
    _preservePitch = value;
    _changed();
  }

  void setLoudness(LoudnessMode value) {
    if (_retired || value == _loudness) return;
    _loudness = value;
    _changed();
  }

  void setCrossfade({bool? enabled, int? seconds}) {
    if (_retired) return;
    final next = Crossfade(
      enabled: enabled ?? crossfade.enabled,
      seconds: (seconds ?? crossfade.seconds).clamp(
        Crossfade.minSeconds,
        Crossfade.maxSeconds,
      ),
    );
    if (next == _crossfade) return;
    final switched = next.enabled != _crossfade.enabled;
    _crossfade = next;
    if (switched) {
      _dirty = _store != null;
      _flush();
      notifyListeners();
    } else {
      _changed();
    }
  }

  void setAlbumPlayback(bool value) {
    if (_retired || value == _album) return;
    _album = value;
    if (_loudness == LoudnessMode.automatic) notifyListeners();
  }

  void setEqualizer(EqualizerSettings value) {
    if (_retired || value == _equalizer.value) return;
    _equalizer.value = value;
    _changed();
  }

  void selectOutput(String? id) {
    if (_retired || output == null || id == output!.preferredId) return;
    output!.select(id);
    _scheduleWrite();
  }

  void _outputChanged() {
    if (_retired) return;
    _outputId.value = output?.current?.id;
    notifyListeners();
  }

  void _changed() {
    _scheduleWrite();
    notifyListeners();
  }

  void _scheduleWrite() {
    if (_store == null) return;
    _dirty = true;
    _write?.cancel();
    _write = Timer(const Duration(milliseconds: 250), _flush);
  }

  void _flush() {
    _write?.cancel();
    if (!_dirty) return;
    try {
      _dirty = !_store!.save((
        rate: _rate,
        preservePitch: _preservePitch,
        loudness: _loudness,
        crossfade: _crossfade,
        equalizer: _equalizer.value,
        preferredId: output?.preferredId,
      ));
    } catch (error) {
      debugPrint('Audio preference write failed: $error');
    }
    if (_dirty) debugPrint('Audio preferences pending retry');
  }

  Future<void> retire() {
    _retired = true;
    output?.removeListener(_outputChanged);
    _flush();
    return output?.retire() ?? Future.value();
  }

  @override
  void dispose() {
    _flush();
    _crossfadePending.dispose();
    _outputId.dispose();
    _sampleRate.dispose();
    _equalizer.dispose();
    output?.dispose();
    super.dispose();
  }
}
