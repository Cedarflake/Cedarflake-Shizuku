typedef WaveOutput = ({String id, String name, bool isBluetoothHeadset});

typedef OutputDevices = ({String? defaultId, List<WaveOutput> devices});

extension OutputDeviceLookup on OutputDevices {
  WaveOutput? find(String? id) {
    if (id == null) return null;
    for (final device in devices) {
      if (device.id == id) return device;
    }
    return null;
  }
}

abstract interface class OutputDeviceSource {
  Stream<OutputDevices> watchDevices();
}

abstract interface class WaveOutputSource {
  /// The current output and subsequent changes. Null means no usable endpoint.
  Stream<WaveOutput?> watch();
}
