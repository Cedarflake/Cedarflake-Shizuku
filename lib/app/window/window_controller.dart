import 'dart:async';

import 'package:flutter/foundation.dart';

abstract interface class WindowBackend {
  bool get isMaximized;
  Stream<bool> get maximizedChanges;
  Stream<void> get closeRequests;
  void minimize();
  void maximize();
  void restore();
  void close();
  Future<void> dispose();
}

class WindowController extends ChangeNotifier {
  WindowController(this._backend, {this.beforeClose, this.shouldExit})
    : _isMaximized = _backend.isMaximized {
    _maximizedSubscription = _backend.maximizedChanges.listen((value) {
      if (_disposed) return;
      _isMaximized = value;
      notifyListeners();
    });
    _closeSubscription = _backend.closeRequests.listen((_) {
      unawaited(requestClose());
    });
  }

  final WindowBackend _backend;
  final Future<void> Function()? beforeClose;
  final Future<bool> Function()? shouldExit;
  late final StreamSubscription<bool> _maximizedSubscription;
  late final StreamSubscription<void> _closeSubscription;
  Future<void>? _closing;
  Future<void>? _retirement;
  bool _isMaximized;
  bool _disposed = false;
  bool _closeFailed = false;
  bool _closeSubmitted = false;

  bool get isMaximized => _isMaximized;
  bool get isClosing => _closing != null || _closeSubmitted;
  bool get closeFailed => _closeFailed;
  bool get _inactive => _disposed || _retirement != null || _closeSubmitted;

  void minimize() {
    if (!_inactive && !isClosing) _backend.minimize();
  }

  void toggleMaximized() {
    if (_inactive || isClosing) return;
    if (_isMaximized) {
      _backend.restore();
    } else {
      _backend.maximize();
    }
  }

  Future<void> requestClose() => _requestExit(ask: true);

  Future<void> exit() => _requestExit(ask: false);

  Future<void> _requestExit({required bool ask}) {
    if (_closing case final operation?) return operation;
    if (_inactive) return Future<void>.value();
    final completion = Completer<void>();
    _closing = completion.future;
    _closeFailed = false;
    notifyListeners();
    unawaited(_close(completion, ask: ask));
    return completion.future;
  }

  Future<void> _close(Completer<void> completion, {required bool ask}) async {
    try {
      if (ask && shouldExit != null && !await shouldExit!()) return;
      if (_inactive) return;
      await beforeClose?.call();
      if (_inactive) return;
      _backend.close();
      _closeSubmitted = true;
      await retire();
    } catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack, library: 'window'),
      );
      _closeFailed = !_closeSubmitted;
    } finally {
      _closing = null;
      if (!_disposed) notifyListeners();
      completion.complete();
    }
  }

  Future<void> retire() => _retirement ??= _retire();

  Future<void> _retire() async {
    await _maximizedSubscription.cancel();
    await _closeSubscription.cancel();
    await _backend.dispose();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(retire());
    super.dispose();
  }
}
