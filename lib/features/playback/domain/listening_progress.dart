import 'playback_state.dart';

/// A pass survives a pause or restart, but not replaying the song.
class ListeningProgress {
  const ListeningProgress({
    required this.pass,
    required this.elapsed,
    required this.recent,
    required this.counted,
    required this.skipped,
  });

  final int pass;
  final Duration elapsed;
  final bool recent;
  final bool counted;
  final bool skipped;
}

typedef ListeningEvent = ({
  String? token,
  String path,
  int pass,
  int? recentAt,
  bool increment,
});

/// The output clock advances only while the backend reports actual playback.
/// The seek destination and the restored media position never add credit.
class ListeningMeter {
  ListeningMeter({Duration Function()? now}) : _now = now ?? _clock();

  static Duration Function() _clock() {
    final clock = Stopwatch()..start();
    return () => clock.elapsed;
  }

  final Duration Function() _now;
  Duration? _lastTick;
  Duration _elapsed = Duration.zero;
  bool _recent = false;
  bool _counted = false;
  bool _skipped = false;
  bool _ended = false;
  int _pass = 0;
  int _lastPass = 0;

  ListeningProgress? get progress => _pass == 0
      ? null
      : ListeningProgress(
          pass: _pass,
          elapsed: _elapsed,
          recent: _recent,
          counted: _counted,
          skipped: _skipped,
        );

  void start([ListeningProgress? saved]) {
    _pass = saved?.pass ?? 0;
    if (_pass > _lastPass) _lastPass = _pass;
    _elapsed = saved?.elapsed ?? Duration.zero;
    _recent = saved?.recent ?? false;
    _counted = saved?.counted ?? false;
    _skipped = saved?.skipped ?? false;
    _lastTick = null;
    _ended = false;
  }

  ListeningEvent? observe(PlaybackSnapshot state) {
    final track = state.track;
    if (track == null) return null;
    if (_ended &&
        (state.pendingSeek != null || state.phase == PlaybackPhase.playing)) {
      start();
    }
    final playing =
        state.phase == PlaybackPhase.playing &&
        state.playWhenReady &&
        state.pendingSeek == null &&
        !state.buffering;
    final tick = _now();
    if (_lastTick case final previous?) {
      _elapsed += tick - previous;
    }
    _lastTick = playing ? tick : null;
    if (playing && _pass == 0) {
      final timestamp = DateTime.now().microsecondsSinceEpoch;
      _pass = timestamp > _lastPass ? timestamp : _lastPass + 1;
      _lastPass = _pass;
    }
    if (state.pendingSeek != null && state.pendingSeek != Duration.zero) {
      _skipped = true;
    }
    _ended =
        state.phase == PlaybackPhase.completed && state.pendingSeek == null;
    if (_pass == 0 || (_recent && _counted)) return null;
    final recent = !_recent && _elapsed >= const Duration(seconds: 5);
    final duration = state.duration;
    final increment =
        !_counted &&
        (_elapsed >= const Duration(minutes: 4) ||
            duration > Duration.zero && _elapsed * 2 >= duration ||
            _ended && !_skipped && duration < const Duration(seconds: 5));
    if (!recent && !increment) return null;
    _recent |= recent;
    _counted |= increment;
    return (
      token: track.identity?.key,
      path: track.path,
      pass: _pass,
      recentAt: recent ? DateTime.now().microsecondsSinceEpoch : null,
      increment: increment,
    );
  }
}
