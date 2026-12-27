import 'dart:ffi' as ffi;
import 'dart:ui' as ui;

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:window_manager/window_manager.dart' as desktop;

typedef _ReadTree = ffi.Int32 Function(
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<Utf16>,
  ffi.Int32,
  ffi.Int32,
);
typedef _DartReadTree = int Function(
  ffi.Pointer<ffi.Void>,
  ffi.Pointer<Utf16>,
  int,
  int,
);

/// Queries the actual Flutter child HWND, not the widget test semantics owner.
class WindowsAccessibility {
  WindowsAccessibility._(this._host);

  final ffi.Pointer<ffi.Void> _host;
  final _read = ffi.DynamicLibrary.executable()
      .lookupFunction<_ReadTree, _DartReadTree>('ShizukuReadTestAccessibility');

  static Future<WindowsAccessibility> connect() async {
    final window = desktop.WindowManager.instance.getCurrent();
    if (window == null) throw TestFailure('No integration test window');
    final native = WindowsAccessibility._(window.nativeObject);
    native._snapshot('activation', activate: true);
    for (var i = 0; i < 60; i++) {
      if (ui.PlatformDispatcher.instance.semanticsEnabled) return native;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    throw TestFailure('Windows did not enable Flutter semantics');
  }

  String _snapshot(String step, {bool activate = false}) {
    const capacity = 65536;
    final buffer = calloc<ffi.Uint16>(capacity).cast<Utf16>();
    try {
      final nodes = _read(_host, buffer, capacity, activate ? 0 : 1);
      if (nodes < 0 || (!activate && nodes < 2)) {
        throw TestFailure('Windows accessibility failed at $step ($nodes)');
      }
      return buffer.toDartString();
    } finally {
      calloc.free(buffer);
    }
  }

  void verify(String step, String expected, {String? absent}) {
    final text = _snapshot(step);
    if (!text.contains(expected)) {
      throw TestFailure('Windows cannot find "$expected" at $step');
    }
    if (absent != null && text.contains(absent)) {
      throw TestFailure('Windows still exposes "$absent" at $step');
    }
  }
}
