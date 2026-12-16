import 'package:cedarflake_shizuku/features/playback/domain/equalizer_response.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only net boosts require headroom', () {
    expect(equalizerHeadroom(List.filled(10, 0)), 0);
    expect(equalizerHeadroom(List.filled(10, -3)), 0);
    expect(equalizerHeadroom([0, 0, 0, 0, -12, 3, -12, 0, 0, 0]), 0);
    expect(equalizerHeadroom([2.5, 0, 0, 0, 0, 0, 0, 0, 0, 0]), 2.5);
  });

  // Reference gains from FFmpeg equalizer (width_type=o, precision=f32)
  // with a -40 dBFS sine at each off-center peak, measured using astats.
  test('overlapping boosts can exceed the highest slider setting', () {
    const gains = <double>[0, 0, 0, 0, 0, 12, 12, 0, 0, 0];
    expect(equalizerHeadroom(gains), closeTo(14.6099, .001)); // 1025.85 Hz
  });

  test('the same high bands have different peaks at different rates', () {
    const gains = <double>[0, 0, 0, 0, 0, 0, 0, -4, 9, 7];
    expect(equalizerHeadroom(gains), closeTo(10.8487, .001)); // 8328.55 Hz
    expect(
      equalizerHeadroom(gains, sampleRate: 44100),
      closeTo(11.2635, .001), // 8337.72 Hz
    );
  });

  test('bands at or above Nyquist are inactive', () {
    const gains = <double>[0, 0, 0, 0, 0, 0, 0, 0, 3, 9];
    expect(equalizerHeadroom(gains, sampleRate: 32000), 3);
    expect(equalizerHeadroom(gains, sampleRate: 16000), 0);
  });
}
