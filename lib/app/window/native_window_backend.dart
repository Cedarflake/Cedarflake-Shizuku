import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:nativeapi/nativeapi.dart' show DisplayManager;
import 'package:window_manager/window_manager.dart' as desktop;

import 'native_window_placement_store.dart';
import 'player_window.dart';
import 'window_controller.dart';
import 'window_placement.dart';

class NativeWindowBackend implements WindowBackend, PlayerWindowHost {
  NativeWindowBackend._(this._window, this._store, this._placement) {
    _normalMinimum = _window.minimumSize.toSize();
    if (_store != null) {
      _miniStore = NativeWindowPlacementStore(
        scope: _store.scope,
        key: 'miniPlacement',
      );
      _miniPlacement = _miniStore!.load();
    }
    _attachListener();
  }

  static NativeWindowBackend create({NativeWindowPlacementStore? store}) {
    final window = desktop.WindowManager.instance.getCurrent();
    if (window == null) throw StateError('The Windows runner has no window.');
    window.title = 'Shizuku';
    window.titleBarStyle = desktop.TitleBarStyle.hidden;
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
  late final Size _normalMinimum;
  NativeWindowPlacementStore? _miniStore;
  WindowPlacement? _miniPlacement;
  PlayerForm _form = PlayerForm.regular;
  bool _changingForm = false;
  final foreground = ValueNotifier(true);
  static const _miniMinimum = Size(304, 158);
  static const _miniMaximum = Size(620, 200);
  Timer? _saveTimer;
  desktop.ListenerId? _listener;
  final _maximized = StreamController<bool>.broadcast(sync: true);
  final _closeRequests = StreamController<void>.broadcast(sync: true);
  bool _disposed = false;

  void _attachListener() {
    _listener = _window.addListener((event) {
      if (_disposed) return;
      switch (event) {
        case desktop.WindowMinimizedEvent():
        case desktop.WindowFocusedEvent():
          foreground.value = _window.isVisible && !_window.isMinimized;
        case desktop.WindowMaximizedEvent():
        case desktop.WindowRestoredEvent():
          foreground.value = _window.isVisible && !_window.isMinimized;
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
    if (_changingForm ||
        !_window.isVisible ||
        _window.isMinimized ||
        _form == PlayerForm.fullscreen) {
      return;
    }
    if (_form == PlayerForm.mini) {
      final bounds = _window.bounds.toRect();
      if (_window.isMaximized ||
          bounds.isEmpty ||
          bounds == _miniPlacement?.normalBounds) {
        return;
      }
      _miniPlacement = WindowPlacement(bounds, maximized: false);
      _scheduleSave();
      return;
    }
    final next = _placement.capture(
      _window.bounds.toRect(),
      minimized: _window.isMinimized,
      maximized: _window.isMaximized,
    );
    if (identical(next, _placement)) return;
    _placement = next;
    _scheduleSave();
  }

  void _scheduleSave() {
    if (_store == null) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 400), _savePlacement);
  }

  void _savePlacement() {
    _saveTimer?.cancel();
    _saveTimer = null;
    if (_miniPlacement case final mini?) _miniStore?.save(mini);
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
    if (_disposed || (!restoreMinimized && !_window.isVisible)) return;
    if (restoreMinimized && _window.isMinimized) _window.restore();
    if (!_window.isVisible &&
        _form == PlayerForm.regular &&
        _placement.maximized) {
      _window.maximize();
    }
    _window.show();
    _window.focus();
    foreground.value = !_window.isMinimized;
  }

  void hide() {
    if (_disposed) return;
    _capturePlacement();
    _window.hide();
    foreground.value = _window.isVisible && !_window.isMinimized;
  }

  @override
  void pinMini(bool pinned) {
    if (!_disposed && _form == PlayerForm.mini) _window.isAlwaysOnTop = pinned;
  }

  @override
  void changeForm(PlayerForm form, {required bool pinned}) {
    if (_disposed || _form == form) return;
    _capturePlacement();
    _changingForm = true;
    try {
      if (_form == PlayerForm.fullscreen) _window.isFullScreen = false;
      if (_form == PlayerForm.mini) {
        _window.isAlwaysOnTop = false;
        _window.maximumSize = Size.zero.toNative();
        _window.minimumSize = _normalMinimum.toNative();
        _window.isMaximizable = true;
        _window.bounds =
            (WindowPlacement.restoreBounds(
                      _workAreas(),
                      _placement.normalBounds,
                    ) ??
                    _placement.normalBounds)
                .toNative();
        if (_placement.maximized) _window.maximize();
      }
      if (form == PlayerForm.mini) {
        final saved =
            _miniPlacement?.normalBounds ??
            Rect.fromCenter(
              center: _window.bounds.toRect().center,
              width: 436,
              height: 192,
            );
        if (_window.isMaximized) _window.unmaximize();
        _window.isMaximizable = false;
        _window.minimumSize = _miniMinimum.toNative();
        _window.maximumSize = _miniMaximum.toNative();
        _window.bounds =
            (WindowPlacement.restoreBounds(
                      _workAreas(),
                      saved,
                      minimum: _miniMinimum,
                      maximum: _miniMaximum,
                    ) ??
                    saved)
                .toNative();
        _window.isAlwaysOnTop = pinned;
      } else if (form == PlayerForm.fullscreen) {
        _window.isFullScreen = true;
      }
      _form = form;
    } finally {
      _changingForm = false;
    }
    _maximized.add(_window.isMaximized);
    _capturePlacement();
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
    foreground.dispose();
    await _maximized.close();
    await _closeRequests.close();
  }
}
