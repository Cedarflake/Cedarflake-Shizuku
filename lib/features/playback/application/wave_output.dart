typedef WaveOutput = ({String id, String name});

abstract interface class WaveOutputSource {
  /// The current output and subsequent changes. Null means no usable endpoint.
  Stream<WaveOutput?> watch();
}
