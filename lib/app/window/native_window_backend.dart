import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:nativeapi/nativeapi.dart' show DisplayManager;
import 'package:window_manager/window_manager.dart' as desktop;

import 'native_window_placement_store.dart';
import 'window_controller.dart';
import 'window_placement.dart';

class NativeWindowBackend implements WindowBackend {
  NativeWindowBackend._(this._window, this._store, this._placement) {
    _attachListener();
  }

  static NativeWindowBackend create() {
    final window = desktop.WindowManager.instance.getCurrent();
    if (window == null) throw StateError('The Windows runner has no window.');
    window.title = 'Shizuku';
    window.titleBarStyle = desktop.TitleBarStyle.hidden;
    final isolated =
        Platform.environment['SHIZUKU_DATA_DIRECTORY']?.isNotEmpty ?? false;
    final store = isolated ? null : const NativeWindowPlacementStore();
    final saved = store?.load();
    final frame = WindowPlacement.restoreBounds(
      _workAreas(),
      saved?.normalBounds,
    );
    const minimum = WindowPlacement.minimumSize;
    if (frame == null) {
      window.minimumSize = minimum.toNative();
      window.setSize(WindowPlacement.defaultSize.toNative(), false);
      window.center();
    } else {
      window.minimumSize = Size(
        math.min(minimum.width, frame.width),
        math.min(minimum.height, frame.height),
      ).toNative();
      window.bounds = frame.toNative();
    }
    final placement = WindowPlacement(
      window.bounds.toRect(),
      maximized: saved?.maximized ?? false,
    );
    if (placement.maximized) window.maximize();
    return NativeWindowBackend._(window, store, placement);
  }

  static List<Rect> _workAreas() {
    final displays = DisplayManager.instance.getAll();
    try {
      final areas = <Rect>[];
      for (final display in displays) {
        final area = display.workArea.toRect();
        if (!area.isFinite || area.isEmpty) continue;
        if (display.isPrimary) {
          areas.insert(0, area);
        } else {
          areas.add(area);
        }
      }
      return areas;
    } finally {
      for (final display in displays) {
        display.dispose();
      }
    }
  }

  final desktop.Window _window;
  final NativeWindowPlacementStore? _store;
  WindowPlacement _placement;
  Timer? _saveTimer;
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
          _capturePlacement();
        case desktop.WindowMovedEvent():
        case desktop.WindowResizedEvent():
          _capturePlacement();
        case desktop.WindowCloseRequestedEvent():
          event.request.cancel();
          _closeRequests.add(null);
        default:
          break;
      }
    });
  }

  void _capturePlacement() {
    if (!_window.isVisible) return;
    final next = _placement.capture(
      _window.bounds.toRect(),
      minimized: _window.isMinimized,
      maximized: _window.isMaximized,
    );
    if (identical(next, _placement)) return;
    _placement = next;
    if (_store == null) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 400), _savePlacement);
  }

  void _savePlacement() {
    _saveTimer?.cancel();
    _saveTimer = null;
    if (_store?.save(_placement) == false) {
      debugPrint('Could not save window placement.');
    }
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
    // The runner shows its first frame. Calling show earlier can turn a
    // deferred maximize into a second, normal-sized show from the runner.
    if (_disposed || !_window.isVisible) return;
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
    _capturePlacement();
    _savePlacement();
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
    if (_saveTimer != null) _savePlacement();
    _detachListener();
    await _maximized.close();
    await _closeRequests.close();
  }
}
