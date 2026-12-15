import 'package:flutter/foundation.dart';

enum CloseAction { ask, tray, exit }

enum DesktopCommand {
  togglePlay,
  previous,
  next,
  volumeUp,
  volumeDown,
  toggleWindow,
}

enum BindingError { duplicate, unavailable, save }

typedef DesktopPreferences = ({
  CloseAction close,
  Map<DesktopCommand, String> bindings,
});

abstract interface class DesktopStore {
  DesktopPreferences? read();
  bool save(DesktopPreferences value);
}

abstract interface class GlobalShortcutRegistry {
  bool register(String accelerator, VoidCallback action);
  void unregister(String accelerator);
  void dispose();
}

class DesktopSettings extends ChangeNotifier {
  DesktopSettings(this._store, this._registry, this._invoke) {
    final saved = _store?.read();
    if (saved == null) return;
    _close = saved.close;
    for (final entry in saved.bindings.entries) {
      _bindings[entry.key] = entry.value;
      if (!_register(entry.key, entry.value)) _conflicts.add(entry.key);
    }
  }

  final DesktopStore? _store;
  final GlobalShortcutRegistry _registry;
  final ValueChanged<DesktopCommand> _invoke;
  final _bindings = <DesktopCommand, String>{};
  final _conflicts = <DesktopCommand>{};
  CloseAction _close = CloseAction.ask;
  bool _retired = false;
  ValueChanged<String>? onRecorded;

  CloseAction get close => _close;
  String? binding(DesktopCommand command) => _bindings[command];
  bool unavailable(DesktopCommand command) => _conflicts.contains(command);
  bool get hasBindings => _bindings.isNotEmpty;

  bool select(CloseAction action) {
    if (_retired) return false;
    if (_close == action) return true;
    if (_store?.save((close: action, bindings: Map.unmodifiable(_bindings))) ==
        false) {
      return false;
    }
    _close = action;
    notifyListeners();
    return true;
  }

  bool _register(DesktopCommand command, String value) =>
      _registry.register(value, () {
        if (_retired || _bindings[command] != value) return;
        if (onRecorded case final record?) {
          record(value);
        } else {
          _invoke(command);
        }
      });

  BindingError? assign(DesktopCommand command, String? value) {
    if (_retired) return BindingError.unavailable;
    final old = _bindings[command];
    final active = !_conflicts.contains(command);
    if (value == old && active) return null;
    if (value != null) {
      if (value != old && _bindings.containsValue(value)) {
        return BindingError.duplicate;
      }
      if (!_register(command, value)) return BindingError.unavailable;
    }
    final next = {..._bindings};
    if (value == null) {
      next.remove(command);
    } else {
      next[command] = value;
    }
    // Reserve the replacement before releasing a working system registration.
    if (_store?.save((close: _close, bindings: next)) == false) {
      if (value != null) _registry.unregister(value);
      return BindingError.save;
    }
    if (active && old != null) _registry.unregister(old);
    _conflicts.remove(command);
    _bindings
      ..clear()
      ..addAll(next);
    notifyListeners();
    return null;
  }

  bool clear() {
    if (_retired ||
        _store?.save((close: _close, bindings: const {})) == false) {
      return false;
    }
    for (final entry in _bindings.entries) {
      if (!_conflicts.contains(entry.key)) _registry.unregister(entry.value);
    }
    _bindings.clear();
    _conflicts.clear();
    notifyListeners();
    return true;
  }

  void retire() {
    if (_retired) return;
    _retired = true;
    onRecorded = null;
    _registry.dispose();
  }

  @override
  void dispose() {
    retire();
    super.dispose();
  }
}
