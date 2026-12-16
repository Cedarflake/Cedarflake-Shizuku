import 'dart:convert';
import 'dart:ui';

import 'package:nativeapi/nativeapi.dart' show Preferences;

import 'window_placement.dart';

final class NativeWindowPlacementStore {
  const NativeWindowPlacementStore({
    this.scope = 'Cedarflake.Shizuku',
    this.key = 'windowPlacement',
  });

  final String scope;
  final String key;

  WindowPlacement? load() => _withPreferences((preferences) {
    final raw = preferences.get(key, '');
    if (raw == null || raw.isEmpty) return null;
    if (jsonDecode(raw) case {
      'x': num x,
      'y': num y,
      'width': num width,
      'height': num height,
      'maximized': bool maximized,
    }) {
      final bounds = Rect.fromLTWH(
        x.toDouble(),
        y.toDouble(),
        width.toDouble(),
        height.toDouble(),
      );
      if (bounds.isFinite && !bounds.isEmpty) {
        return WindowPlacement(bounds, maximized: maximized);
      }
    }
    return null;
  });

  bool save(WindowPlacement value) {
    final frame = value.normalBounds;
    return _withPreferences(
          (preferences) => preferences.set(
            key,
            jsonEncode({
              'x': frame.left,
              'y': frame.top,
              'width': frame.width,
              'height': frame.height,
              'maximized': value.maximized,
            }),
          ),
        ) ??
        false;
  }

  T? _withPreferences<T>(T? Function(Preferences) use) {
    try {
      final preferences = Preferences.createWithScope(scope);
      if (preferences == null) return null;
      try {
        return use(preferences);
      } finally {
        preferences.dispose();
      }
    } catch (_) {
      return null;
    }
  }
}
