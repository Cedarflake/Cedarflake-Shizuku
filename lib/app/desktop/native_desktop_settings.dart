import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:nativeapi/nativeapi.dart' as native;

import 'desktop_settings.dart';

final class NativeDesktopStore implements DesktopStore {
  const NativeDesktopStore();
  static const _key = 'windowsBehavior';

  T? _use<T>(T? Function(native.Preferences) use) {
    try {
      final store = native.Preferences.createWithScope('Cedarflake.Shizuku');
      if (store == null) return null;
      try {
        return use(store);
      } finally {
        store.dispose();
      }
    } catch (_) {
      return null;
    }
  }

  @override
  DesktopPreferences? read() => _use<DesktopPreferences>((store) {
    final raw = store.get(_key, '');
    if (raw == null || raw.isEmpty) return null;
    final map = jsonDecode(raw) as Map<String, dynamic>;
    final close =
        CloseAction.values.asNameMap()[map['close']] ?? CloseAction.ask;
    final bindings = <DesktopCommand, String>{};
    for (final command in DesktopCommand.values) {
      if (map[command.name] case final String value
          when value.length <= 48 &&
              (value.startsWith('Ctrl+') || value.startsWith('Alt+'))) {
        bindings[command] = value;
      }
    }
    return (close: close, bindings: bindings);
  });

  @override
  bool save(DesktopPreferences value) =>
      _use(
        (store) => store.set(
          _key,
          jsonEncode({
            'close': value.close.name,
            for (final entry in value.bindings.entries)
              entry.key.name: entry.value,
          }),
        ),
      ) ??
      false;
}

final class NativeShortcuts implements GlobalShortcutRegistry {
  final _manager = native.ShortcutManager.instance;
  final _handles = <String, native.Shortcut>{};
  final _actions = <int, VoidCallback>{};
  int? _listener;

  @override
  bool register(String accelerator, VoidCallback action) {
    if (!_manager.isSupported() || _handles.containsKey(accelerator)) {
      return false;
    }
    _listener ??= _manager.addListener((event) {
      if (event is native.ShortcutActivatedEvent) {
        _actions[event.shortcutId]?.call();
      }
    });
    final shortcut = _manager.registerWithOptions(
      native.ShortcutOptions(
        accelerator: accelerator,
        description: 'Shizuku',
        scope: native.ShortcutScope.global,
        enabled: true,
      ),
    );
    if (shortcut == null) return false;
    _handles[accelerator] = shortcut;
    _actions[shortcut.id] = action;
    return true;
  }

  @override
  void unregister(String accelerator) {
    final handle = _handles.remove(accelerator);
    if (handle == null) return;
    _actions.remove(handle.id);
    _manager.unregisterWithId(handle.id);
    handle.dispose();
  }

  @override
  void dispose() {
    if (_listener case final id?) _manager.removeListener(id);
    _listener = null;
    for (final value in _handles.keys.toList()) {
      unregister(value);
    }
  }
}
