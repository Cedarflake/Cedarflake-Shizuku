import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cedarflake_shizuku/features/playback/adapters/mpv_tempo_analyzer.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:soundtouch_bpm/soundtouch_bpm.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'native decoding detects tempo and invalidates replaced-file estimates',
    () async {
      final root = await Directory.systemTemp.createTemp('shizuku-tempo-test-');
      final scratch = await Directory('${root.path}/analysis').create();
      final source = File('${root.path}/pulse.wav');
      final analyzer = MpvTempoAnalyzer(temporaryDirectory: scratch);
      try {
        await source.writeAsBytes(_wave(90));
        final original = sha256.convert(await source.readAsBytes());
        final first = await analyzer.analyze(source.path).result;
        expect(first, closeTo(90, 2));
        expect(await analyzer.analyze(source.path).result, first);
        expect(sha256.convert(await source.readAsBytes()), original);
        await source.writeAsBytes(_wave(120));
        await source.setLastModified(
          DateTime.now().add(const Duration(seconds: 1)),
        );
        expect(await analyzer.analyze(source.path).result, closeTo(120, 3));
        expect(await scratch.list().toList(), isEmpty);
      } finally {
        await root.delete(recursive: true);
      }
    },
  );

  test(
    'silence, unreadable input and cancellation recover without artifacts',
    () async {
      final root = await Directory.systemTemp.createTemp('shizuku-tempo-test-');
      final scratch = await Directory('${root.path}/analysis').create();
      final source = File('${root.path}/silent.wav');
      final analyzer = MpvTempoAnalyzer(temporaryDirectory: scratch);
      try {
        await source.writeAsBytes(_wave(null));
        final cancelled = analyzer.analyze(source.path);
        cancelled.cancel();
        expect(await cancelled.result, isNull);
        expect(await analyzer.analyze(source.path).result, isNull);
        expect(
          await analyzer.analyze('${root.path}/missing.wav').result,
          isNull,
        );
        final invalid = await File('${root.path}/invalid.flac')
            .writeAsString('invalid');
        expect(await analyzer.analyze(invalid.path).result, isNull);
        expect(await scratch.list().toList(), isEmpty);

        final detector = SoundTouchBpmDetector();
        try {
          expect(
            () => detector.addSamples(Float32List.fromList([double.nan])),
            throwsA(isA<SoundTouchBpmException>()),
          );
          expect(detector.finish(), isNull);
          expect(detector.finish, throwsStateError);
        } finally {
          detector.dispose();
          detector.dispose();
        }
      } finally {
        await root.delete(recursive: true);
      }
    },
  );
}

Uint8List _wave(double? bpm) {
  const rate = 22050;
  const frames = rate * 20;
  final bytes = ByteData(44 + frames * 2);
  void text(int offset, String value) {
    for (var i = 0; i < value.length; i++) {
      bytes.setUint8(offset + i, value.codeUnitAt(i));
    }
  }

  text(0, 'RIFF');
  bytes.setUint32(4, bytes.lengthInBytes - 8, Endian.little);
  text(8, 'WAVEfmt ');
  bytes.setUint32(16, 16, Endian.little);
  bytes.setUint16(20, 1, Endian.little);
  bytes.setUint16(22, 1, Endian.little);
  bytes.setUint32(24, rate, Endian.little);
  bytes.setUint32(28, rate * 2, Endian.little);
  bytes.setUint16(32, 2, Endian.little);
  bytes.setUint16(34, 16, Endian.little);
  text(36, 'data');
  bytes.setUint32(40, frames * 2, Endian.little);
  if (bpm != null) {
    for (var i = 0; i < frames; i++) {
      final beat = (i / rate) % (60 / bpm);
      final sample = math.sin(2 * math.pi * 160 * beat) * math.exp(-beat * 45);
      bytes.setInt16(44 + i * 2, (sample * 24000).round(), Endian.little);
    }
  }
  return bytes.buffer.asUint8List();
}
