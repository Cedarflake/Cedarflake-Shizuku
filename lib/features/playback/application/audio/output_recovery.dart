import 'dart:async';

/// Endpoint notifications and an output failure arrive on different channels.
/// Correlate them only for the current backend, in either order.
final class OutputRecovery {
  static const _window = Duration(seconds: 2);
  String? _endpoint;
  bool _hadEndpoint = false;
  Stopwatch? _changed;
  Timer? _expiry;
  Completer<bool>? _pending;

  void bind(String? endpoint) {
    cancel();
    _endpoint = endpoint;
    _hadEndpoint = endpoint != null;
    _changed = null;
  }

  void observe(String? endpoint) {
    if (endpoint == _endpoint) return;
    _endpoint = endpoint;
    if (endpoint == null) {
      _changed = null;
      return;
    }
    if (_hadEndpoint) {
      _changed = Stopwatch()..start();
      _finish(true);
    }
    _hadEndpoint = true;
  }

  Future<bool>? waitForReplacement({required bool playing}) {
    if (!_hadEndpoint) return null;
    if (!playing) return Future.value(false);
    if (_changed case final change? when change.elapsed < _window) {
      return Future.value(true);
    }
    _expiry = Timer(_window, cancel);
    _pending = Completer<bool>();
    return _pending!.future;
  }

  void cancel() => _finish(false);

  void _finish(bool replaced) {
    _expiry?.cancel();
    _expiry = null;
    _pending?.complete(replaced);
    _pending = null;
  }
}
