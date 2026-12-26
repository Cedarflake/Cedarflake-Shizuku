import 'package:flutter/services.dart';

import '../../application/ports/wave_output.dart';

class WindowsWaveOutput implements WaveOutputSource, OutputDeviceSource {
  const WindowsWaveOutput();

  static const _channel = EventChannel('cedarflake_shizuku/wave_output');

  // Match mpv's ao_wasapi_utils.c get_device_desc. Keep the complete endpoint
  // ID everywhere else, including the user's existing calibration keys.
  static String audioDeviceName(String? id) {
    if (id == null || id.isEmpty) return 'auto';
    const prefix = '{0.0.0.00000000}.';
    return 'wasapi/${id.startsWith(prefix) ? id.substring(prefix.length) : id}';
  }

  @override
  Stream<WaveOutput?> watch() =>
      watchDevices().map((ports) => ports.find(ports.defaultId)).distinct();

  @override
  Stream<OutputDevices> watchDevices() =>
      _channel.receiveBroadcastStream().map(_decode);

  static OutputDevices _decode(Object? event) {
    if (event case {'devices': List<Object?> devices, 'defaultId': String id}) {
      return (
        defaultId: id.isEmpty ? null : id,
        devices: [
          for (final device in devices)
            if (device case {'id': String key, 'name': String name}
                when key.isNotEmpty && name.isNotEmpty)
              (
                id: key,
                name: name,
                isBluetoothHeadset: device['isBluetoothHeadset'] == true,
              ),
        ],
      );
    }
    return const (defaultId: null, devices: <WaveOutput>[]);
  }
}
