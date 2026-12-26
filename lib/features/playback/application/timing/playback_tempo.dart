import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../domain/playback_dynamics.dart';
import '../../domain/playback_phrasing.dart';
import '../../domain/playback_state.dart';
import '../playback_controller.dart';

class TempoEstimate {
  const TempoEstimate(this.bpm, {this.kicks = const [], this.phrasing});

  final double? bpm;
  final List<PlaybackKick> kicks;
  final PlaybackPhrasing? phrasing;
}

abstract interface class TempoAnalysis {
  Future<TempoEstimate?> get result;
  void cancel();
}

abstract interface class TempoAnalyzer {
  TempoAnalysis analyze(
    String path, {
    required Duration start,
    required Duration length,
  });
}

class PlaybackTempo extends ChangeNotifier {
  PlaybackTempo(this._playback, this._analyzer) {
    _playback.addListener(_playbackChanged);
    _playbackChanged();
  }

  final PlaybackController _playback;
  final TempoAnalyzer _analyzer;
  static const _window = Duration(seconds: 12);
  static const _step = Duration(seconds: 2);
  PlaybackTrack? _track;
  PlaybackPhase _phase = PlaybackPhase.idle;
  Duration? _start;
  Duration? _sampledStart;
  final _estimates = <double>[];
  int _misses = 0;
  double? _bpm;
  List<PlaybackKick> _kicks = const [];
  PlaybackPhrasing? _phrasing;
  int _revision = 0;
  bool _pending = false;
  bool _closed = false;
  TempoAnalysis? _analysis;
  Future<void>? _work;

  PlaybackPhrasing? get phrasing => _phrasing;
  double? get bpm => _bpm;
  List<PlaybackKick> get kicks => _kicks;

  void _playbackChanged() {
    if (_closed) return;
    final snapshot = _playback.snapshot;
    final trackChanged = !identical(snapshot.track, _track);
    final reopened =
        snapshot.phase == PlaybackPhase.loading &&
        _phase != PlaybackPhase.loading;
    _phase = snapshot.phase;
    if (trackChanged || reopened) {
      _track = snapshot.track;
      _start = null;
      _resetEstimate();
    }
    final active =
        snapshot.phase == PlaybackPhase.playing &&
        snapshot.playWhenReady &&
        !snapshot.buffering &&
        snapshot.pendingSeek == null;
    Duration? start;
    if (_track != null && active) {
      final elapsed = snapshot.position - _window ~/ 2;
      final lastStart = snapshot.duration - _window;
      // The final window must reach the actual end, even between step boundaries.
      if (elapsed.isNegative ||
          snapshot.duration > Duration.zero && lastStart.isNegative) {
        start = Duration.zero;
      } else if (snapshot.duration > Duration.zero && elapsed >= lastStart) {
        start = lastStart;
      } else {
        start = _step * (elapsed.inMicroseconds ~/ _step.inMicroseconds);
      }
    }
    final jumped =
        start != null && _start != null && (start - _start!).abs() > _step;
    if (snapshot.pendingSeek != null || jumped) {
      _resetEstimate();
    }
    if (!trackChanged && !reopened && start == _start) return;
    _start = start;
    _pending = start != null;
    if (trackChanged || reopened || !active || jumped) {
      _revision++;
      _analysis?.cancel();
    }
    _schedule();
  }

  void _resetEstimate() {
    _estimates.clear();
    _sampledStart = null;
    _misses = 0;
    if (_bpm == null && _kicks.isEmpty && _phrasing == null) return;
    _phrasing = null;
    _kicks = const [];
    _bpm = null;
    notifyListeners();
  }

  void _accept(Duration start, TempoEstimate? estimate) {
    // Resuming the same cached segment must not give it extra voting weight.
    if (start == _sampledStart) return;
    _sampledStart = start;
    final origin = start.inMicroseconds / Duration.microsecondsPerSecond;
    final previous = _bpm;
    final hadSchedule = _kicks.isNotEmpty || _phrasing != null;
    final phrasing = estimate?.phrasing;
    _phrasing = phrasing == null
        ? null
        : PlaybackPhrasing(phrasing.frames, start: origin);
    _kicks = [
      for (final kick in estimate?.kicks ?? const <PlaybackKick>[])
        PlaybackKick(origin + kick.time, kick.period, kick.weight),
    ];
    _acceptBpm(estimate?.bpm);
    if (_bpm != previous ||
        hadSchedule ||
        _kicks.isNotEmpty ||
        _phrasing != null) {
      notifyListeners();
    }
  }

  void _acceptBpm(double? result) {
    if (result == null || !result.isFinite || result <= 0) {
      if (++_misses >= 2) {
        _estimates.clear();
        _bpm = null;
      }
      return;
    }
    _misses = 0;
    _estimates.add(result);
    if (_estimates.length > 3) _estimates.removeAt(0);
    if (_estimates.length == 1) {
      _bpm = result;
    } else if (_estimates.length == 3) {
      final ordered = _estimates.toList()..sort();
      _bpm = ordered[1];
    }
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
    final start = _start;
    _pending = false;
    if (path == null || start == null) return;
    TempoEstimate? result;
    try {
      final analysis = _analyzer.analyze(path, start: start, length: _window);
      _analysis = analysis;
      result = await analysis.result;
    } catch (_) {
      result = null;
    } finally {
      _analysis = null;
    }
    if (_closed || revision != _revision) return;
    _accept(start, result);
  }

  Future<void> retire() async {
    if (!_closed) {
      _closed = true;
      _revision++;
      _playback.removeListener(_playbackChanged);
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
