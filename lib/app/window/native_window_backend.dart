import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:window_manager/window_manager.dart' as desktop;

import 'window_controller.dart';

class NativeWindowBackend implements WindowBackend {
  NativeWindowBackend._(this._window) {
    _attachListener();
  }

  static NativeWindowBackend create() {
    final window = desktop.WindowManager.instance.getCurrent();
    if (window == null) throw StateError('The Windows runner has no window.');
    window.title = 'Shizuku';
    window.titleBarStyle = desktop.TitleBarStyle.hidden;
    window.minimumSize = const Size(720, 560).toNative();
    window.setSize(const Size(1100, 760).toNative(), false);
    window.center();
    return NativeWindowBackend._(window);
  }

  final desktop.Window _window;
  desktop.ListenerId? _listener;
  final _maximized = StreamController<bool>.broadcast(sync: true);
  final _closeRequests = StreamController<void>.broadcast(sync: true);
  bool _disposed = false;

  void _attachListener() {
    _listener = _window.addListener((event) {
      if (_disposed) return;
      switch (event) {
        case desktop.WindowMaximizedEvent():
        case desktop.WindowRestoredEvent():
          _maximized.add(_window.isMaximized);
        case desktop.WindowCloseRequestedEvent():
          event.request.cancel();
          _closeRequests.add(null);
        default:
          break;
      }
    });
  }

  void _detachListener() {
    if (_listener case final listener?) {
      _window.removeListener(listener);
      _listener = null;
    }
  }

  @override
  bool get isMaximized => _window.isMaximized;
  @override
  Stream<bool> get maximizedChanges => _maximized.stream;
  @override
  Stream<void> get closeRequests => _closeRequests.stream;

  void show({bool restoreMinimized = false}) {
    if (_disposed) return;
    if (restoreMinimized && _window.isMinimized) _window.restore();
    _window.show();
    _window.focus();
  }

  @override
  void minimize() => _window.minimize();
  @override
  void maximize() => _window.maximize();
  @override
  void restore() => _window.unmaximize();

  @override
  void close() {
    // Removing an already queued close callback would cancel its native deferral.
    _detachListener();
    try {
      if (!_window.close()) {
        throw StateError('Windows rejected the close request.');
      }
    } catch (_) {
      _attachListener();
      _maximized.add(_window.isMaximized);
      rethrow;
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _detachListener();
    await _maximized.close();
    await _closeRequests.close();
  }
}
