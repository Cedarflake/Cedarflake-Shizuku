import 'dart:async';

/// Retry a transient catalog failure even when playback stays paused.
/// After the last delay, only new work, reconnection or shutdown can retry.
final class ListeningWriteRetry {
  static const _delays = [
    Duration(seconds: 1),
    Duration(seconds: 5),
    Duration(seconds: 30),
  ];

  int _attempt = 0;
  Timer? _timer;

  bool get waiting => _timer != null;

  void schedule(void Function() write) {
    if (waiting || _attempt == _delays.length) return;
    _timer = Timer(_delays[_attempt++], () {
      _timer = null;
      write();
    });
  }

  void reset() {
    _timer?.cancel();
    _timer = null;
    _attempt = 0;
  }
}
