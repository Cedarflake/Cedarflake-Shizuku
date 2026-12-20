import 'package:cedarflake_shizuku/features/playback/domain/crossfade.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const fade = Crossfade(enabled: true);
  const song = Duration(minutes: 3);
  const short = Duration(seconds: 8);
  test(
    'elapsed fade time survives rate changes and either short input caps it',
    () {
      for (final rate in [.5, 1.0, 1.5, 2.0]) {
        final overlap = fade.overlap(
          outgoing: song,
          incoming: song,
          rate: rate,
          continuous: false,
        );
        expect(overlap.inMicroseconds / rate, 5000000);
      }
      for (final (a, b) in [(short, song), (song, short)]) {
        expect(
          fade.overlap(outgoing: a, incoming: b, rate: 2, continuous: false),
          const Duration(seconds: 2),
        );
      }
    },
  );

  test(
    'continuous playback is gapless and manual fades also protect short clips',
    () {
      Duration length(
        Crossfade settings, {
        bool manual = false,
        Duration next = song,
      }) => settings.overlap(
        outgoing: song,
        incoming: next,
        rate: 1,
        continuous: true,
        manual: manual,
      );
      expect(length(fade), Duration.zero);
      expect(length(fade, manual: true), const Duration(milliseconds: 300));
      expect(
        length(fade, manual: true, next: const Duration(milliseconds: 200)),
        const Duration(milliseconds: 50),
      );
      expect(length(fade, manual: true, next: Duration.zero), Duration.zero);
      expect(length(const Crossfade(), manual: true), Duration.zero);
    },
  );
}
