// Copyright © 2026 Cedarflake contributors. BSD-3-Clause; see LICENSE.

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart';

void main() {
  test(
    'per-hop spectra retain timing, deduplication and snapshot compatibility',
    () {
      const rate = 48000;
      const settings = SpectrumSettings(fftSize: 2048, overlapFactor: 4);
      final withHops = BandProcessor(settings);
      final snapshots = BandProcessor(settings);
      final random = math.Random(29);
      final pcm = Float32List.fromList(
        List.generate(5632, (_) => random.nextDouble() * 0.8 - 0.4),
      );
      final spectra = <FftFrame>[];
      for (final end in [4096, 5632]) {
        final frame = PcmFrame(
          samples: Float32List.sublistView(pcm, end - 4096, end),
          sampleRate: rate,
          channels: 1,
          timestamp: Duration(microseconds: (end / rate * 1e6).round()),
        );
        final result = withHops.process(frame, onSpectrum: spectra.add)!;
        final reference = snapshots.process(frame)!;
        expect(result.timestamp, frame.timestamp);
        expect(result.bins, orderedEquals(reference.bins));
        expect(result.bands, orderedEquals(reference.bands));
        expect(result.bins, orderedEquals(spectra.last.bins));
      }
      expect(spectra.length, 8);
      for (var i = 0; i < spectra.length; i++) {
        final expectedUs = (2048 + i * 512) / rate * 1e6;
        expect(spectra[i].timestamp.inMicroseconds, closeTo(expectedUs, 1));
      }
      // Each callback retains its own bins after later FFTs mutate the scratch data.
      expect(spectra.first.bins, isNot(orderedEquals(spectra.last.bins)));
    },
  );
}
