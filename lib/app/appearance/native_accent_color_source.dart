import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class NativeAccentColorSource extends ValueNotifier<Color> {
  NativeAccentColorSource({
    this.channel = const MethodChannel('cedarflake_shizuku/system_theme'),
  }) : super(const Color(0xFF0B57D0));

  final MethodChannel channel;
  Future<void>? _initialization;
  int _revision = 0;
  bool _disposed = false;

  Future<void> initialize() => _initialization ??= _initialize();

  Future<void> _initialize() async {
    if (_disposed) return;
    channel.setMethodCallHandler(_handleMethodCall);
    final requestedRevision = _revision;
    try {
      final packedColor = await channel.invokeMethod<Object?>('getAccentColor');
      if (!_disposed && requestedRevision == _revision) {
        _updateColor(packedColor);
      }
    } on PlatformException {
      // Keep the fallback when Windows cannot provide the color.
    } on MissingPluginException {
      // The native runner may be absent in an isolated Flutter host.
    }
  }

  Future<Object?> _handleMethodCall(MethodCall call) async {
    if (_disposed || call.method != 'accentColorChanged') return null;
    _revision += 1;
    _updateColor(call.arguments);
    return null;
  }

  void _updateColor(Object? packedColor) {
    if (packedColor is! int || packedColor < 0 || packedColor > 0xFFFFFFFF) {
      return;
    }
    value = Color(0xFF000000 | (packedColor & 0xFFFFFF));
  }

  @override
  void dispose() {
    _disposed = true;
    if (_initialization != null) channel.setMethodCallHandler(null);
    super.dispose();
  }
}
