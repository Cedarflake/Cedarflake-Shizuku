import 'package:flutter/services.dart';

import '../application/wave_output.dart';

/// Mirrors the WASAPI multimedia endpoint while mpv uses automatic selection.
class WindowsWaveOutput implements WaveOutputSource {
  const WindowsWaveOutput();

  static const _channel = EventChannel('cedarflake_shizuku/wave_output');

  @override
  Stream<WaveOutput?> watch() =>
      _channel.receiveBroadcastStream().map<WaveOutput?>((Object? event) {
        if (event case {'id': String id, 'name': String name}
            when id.isNotEmpty && name.isNotEmpty) {
          return (
            id: id,
            name: name,
            isBluetoothHeadset: event['isBluetoothHeadset'] == true,
          );
        }
        return null;
      }).distinct();
}
