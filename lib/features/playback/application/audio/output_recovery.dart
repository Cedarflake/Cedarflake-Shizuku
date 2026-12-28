import 'dart:async';

enum RouteOutcome { replaced, cancelled, expired }

/// Endpoint notifications and an output failure arrive on different channels.
/// Correlate them only for the current backend, in either order.
final class OutputRecovery {
  static const _window = Duration(seconds: 2);
  String? _endpoint;
  bool _hadEndpoint = false;
  Stopwatch? _changed;
  Timer? _expiry;
  Completer<RouteOutcome>? _pending;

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
      _finish(RouteOutcome.replaced);
    }
    _hadEndpoint = true;
  }

  Future<RouteOutcome>? waitForReplacement({required bool playing}) {
    if (!_hadEndpoint) return null;
    if (!playing) return Future.value(RouteOutcome.cancelled);
    if (_changed case final change? when change.elapsed < _window) {
      return Future.value(RouteOutcome.replaced);
    }
    _expiry = Timer(_window, () => _finish(RouteOutcome.expired));
    _pending = Completer<RouteOutcome>();
    return _pending!.future;
  }

  void cancel() => _finish(RouteOutcome.cancelled);

  void _finish(RouteOutcome result) {
    _expiry?.cancel();
    _expiry = null;
    _pending?.complete(result);
    _pending = null;
  }
}
