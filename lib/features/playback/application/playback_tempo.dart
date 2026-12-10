import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/playback_state.dart';
import 'playback_controller.dart';

abstract interface class TempoAnalysis {
  Future<double?> get result;
  void cancel();
}

abstract interface class TempoAnalyzer {
  TempoAnalysis analyze(String path);
}

class PlaybackTempo extends ChangeNotifier {
  PlaybackTempo(this._playback, this._analyzer) {
    _playback.addListener(_trackChanged);
    _trackChanged();
  }

  final PlaybackController _playback;
  final TempoAnalyzer _analyzer;
  PlaybackTrack? _track;
  double? _bpm;
  int _revision = 0;
  bool _pending = false;
  bool _closed = false;
  TempoAnalysis? _analysis;
  Future<void>? _work;

  double? get bpm => _bpm;

  void _trackChanged() {
    final track = _playback.snapshot.track;
    if (_closed || identical(track, _track)) return;
    _track = track;
    _revision++;
    _bpm = null;
    _pending = track != null;
    notifyListeners();
    final analysis = _analysis;
    analysis?.cancel();
    _schedule();
  }

  void _schedule() {
    if (_closed || !_pending || _work != null) return;
    _work = _load().whenComplete(() {
      _work = null;
      _schedule();
    });
  }

  Future<void> _load() async {
    final revision = _revision;
    final path = _track?.path;
    _pending = false;
    if (path == null) return;
    double? result;
    try {
      final analysis = _analyzer.analyze(path);
      _analysis = analysis;
      result = await analysis.result;
    } catch (_) {
      result = null;
    } finally {
      _analysis = null;
    }
    if (_closed || revision != _revision) return;
    _bpm = result != null && result.isFinite && result > 0 ? result : null;
    notifyListeners();
  }

  Future<void> retire() async {
    if (!_closed) {
      _closed = true;
      _revision++;
      _playback.removeListener(_trackChanged);
    }
    _analysis?.cancel();
    await _work;
  }

  @override
  void dispose() {
    unawaited(retire());
    super.dispose();
  }
}
