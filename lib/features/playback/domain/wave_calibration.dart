import 'playback_dynamics.dart';

const maxWaveDelayMs = 500;

/// The last delayed beat must finish before the loop boundary.
abstract final class CalibrationRhythm {
  static const leadMs = 180;
  static const intervalMs = 800;
  static const beats = 32;
  static const durationMs = beats * intervalMs;
  static final kicks = List<PlaybackKick>.generate(
    beats,
    (i) => PlaybackKick((leadMs + intervalMs * i) / 1000, intervalMs / 1000, 1),
    growable: false,
  );
}

class BeatSamples {
  static const target = 8;
  final _offsets = <int>[];
  int? _lastBeat;

  int get count => _offsets.length;
  bool get complete => count == target;

  void reset() {
    _offsets.clear();
    _lastBeat = null;
  }

  // Allow slightly anticipated taps. Rounding to the nearest beat instead
  // would misinterpret Bluetooth delays above half the beat interval.
  void add(Duration position) {
    final t = position.inMilliseconds - CalibrationRhythm.leadMs;
    if (complete || t < -150) return;
    final beat = (t + 150) ~/ CalibrationRhythm.intervalMs;
    if (_lastBeat == beat) return;
    final offset = t - beat * CalibrationRhythm.intervalMs;
    _lastBeat = beat;
    _offsets.add(offset);
  }

  int? get suggestedMs {
    if (!complete) return null;
    final sorted = [..._offsets]..sort();
    final middle = (sorted[3] + sorted[4]) / 2;
    final consistent = sorted.where((ms) => (ms - middle).abs() <= 90).toList();
    if (consistent.length < 5) return null;
    final mean = consistent.reduce((a, b) => a + b) / consistent.length;
    return ((mean / 5).round() * 5).clamp(0, maxWaveDelayMs);
  }
}
