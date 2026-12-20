import 'package:cedarflake_shizuku/features/playback/domain/wave_calibration.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('one sample per beat, large delays, outliers and inconsistent taps', () {
    final beats = BeatSamples();
    void play(List<int> offsets) {
      for (final (i, ms) in offsets.indexed) {
        final time = Duration(milliseconds: 180 + 800 * i + ms);
        beats.add(time);
        beats.add(time + const Duration(milliseconds: 10));
      }
    }

    play([451, 449, 80, 455, 444, 450, 451, 10]);
    expect(beats.suggestedMs, 450);
    beats.reset();
    play([0, 90, 180, 270, 360, 450, 540, 620]);
    expect(beats.suggestedMs, isNull);
  });
}
