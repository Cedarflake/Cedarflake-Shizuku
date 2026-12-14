typedef WaveOutput = ({String id, String name, bool isBluetoothHeadset});

abstract interface class WaveOutputSource {
  /// The current output and subsequent changes. Null means no usable endpoint.
  Stream<WaveOutput?> watch();
}
