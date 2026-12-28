import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

typedef TaskbarButton = (Uint8List, String, bool, Future<void> Function());

/// Explorer can re-publish the last batch on its own after a shell restart.
/// Retain its actions independently of whether the first submission succeeded.
final class TaskbarButtons {
  TaskbarButtons(this._canDispatch) {
    _channel.setMethodCallHandler(_onEvent);
    update(const [], force: true);
  }

  static const _channel = MethodChannel('cedarflake_shizuku/taskbar');
  final bool Function() _canDispatch;
  List<TaskbarButton> _buttons = const [];
  int _revision = 0;
  bool _retry = false;
  bool _closed = false;

  void update(List<TaskbarButton> buttons, {bool force = false}) {
    if (_closed || (!force && !_retry && listEquals(_buttons, buttons))) return;
    _buttons = buttons;
    _retry = false;
    _revision = (_revision + 1) & 0x7fffffff;
    unawaited(_publish(_revision, buttons));
  }

  Future<void> _publish(int revision, List<TaskbarButton> buttons) async {
    try {
      await _channel.invokeMethod<void>('setButtons', [
        revision,
        [
          for (final (icon, text, enabled, _) in buttons) [icon, text, enabled],
        ],
      ]);
    } on PlatformException catch (error) {
      if (!_closed && revision == _revision) _retry = true;
      debugPrint('Taskbar buttons unavailable: $error');
    }
  }

  Future<void> _onEvent(MethodCall call) async {
    if (_closed || call.method != 'click') return;
    if (call.arguments case [final int revision, final int index]) {
      if (revision != _revision ||
          index < 0 ||
          index >= _buttons.length ||
          !_canDispatch()) {
        return;
      }
      final (_, _, enabled, action) = _buttons[index];
      if (enabled) await action();
    }
  }

  void dispose() {
    if (_closed) return;
    _channel.setMethodCallHandler(null);
    update(const [], force: true);
    _closed = true;
  }
}
