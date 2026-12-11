import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cedarflake_shizuku/features/playback/adapters/mpv_playback_dynamics.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_dynamics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart' as mpv;

void main() {
  test('worker reports signal strength and activity, then closes', () async {
    final tap = _Tap();
    final analyzer = MpvPlaybackDynamics(tap.stream);
    addTearDown(() async {
      await analyzer.close().timeout(_timeout);
      await tap.close();
    });
    await tap.ready;

    final quietNext = _next(analyzer);
    tap.add(_tone(100, amplitude: 0.02));
    final quiet = await quietNext;
    final loudNext = _next(analyzer);
    tap.add(_tone(150, amplitude: 0.7));
    final loud = await loudNext;

    expect(quiet.levelDb.isFinite, isTrue);
    expect(loud.levelDb, greaterThan(quiet.levelDb + 20));
    expect(loud.levelDb, lessThan(0));
    expect(loud.activity.isFinite, isTrue);
    expect(loud.activity, greaterThan(0));
    expect(loud.position, const Duration(milliseconds: 150));

    final remaining = analyzer.stream.toList();
    await analyzer.close().timeout(_timeout);
    tap.add(_tone(180, amplitude: 1));
    expect(await remaining.timeout(_timeout), isEmpty);
  });

  test('reset retires old frames and clears short-seek history', () async {
    final tap = _Tap();
    final analyzer = MpvPlaybackDynamics(tap.stream);
    addTearDown(() async {
      await analyzer.close().timeout(_timeout);
      await tap.close();
    });
    await tap.ready;
    final initial = _next(analyzer);
    tap.add(_tone(100, amplitude: 0.02));
    await initial;

    final afterSeek = _next(analyzer);
    tap.add(_tone(150, amplitude: 0.02));
    tap.add(_tone(160, amplitude: 0.02));
    analyzer.reset();
    tap.add(_tone(175, amplitude: 0.7));
    final result = await afterSeek;

    expect(result.position, const Duration(milliseconds: 175));
    expect(result.levelDb, greaterThan(-10));
    expect(result.activity, 0);
  });

  test('input error ends analysis without forwarding the error', () async {
    final tap = _Tap();
    final analyzer = MpvPlaybackDynamics(tap.stream);
    addTearDown(() async {
      await analyzer.close().timeout(_timeout);
      await tap.close();
    });
    final results = analyzer.stream.toList();
    await tap.ready;
    tap.error();
    expect(await results.timeout(_timeout), isEmpty);
    await analyzer.close().timeout(_timeout);
    tap.add(_tone(100, amplitude: 1));
  });

  test('immediate close joins a worker that is still starting', () async {
    final tap = _Tap();
    final analyzer = MpvPlaybackDynamics(tap.stream);
    addTearDown(() async {
      await analyzer.close().timeout(_timeout);
      await tap.close();
    });
    final results = analyzer.stream.toList();
    await analyzer.close().timeout(_timeout);
    tap.add(_tone(100, amplitude: 1));
    expect(await results.timeout(_timeout), isEmpty);
  });
}

const _timeout = Duration(seconds: 5);

Future<PlaybackDynamics> _next(MpvPlaybackDynamics analyzer) =>
    analyzer.stream.first.timeout(_timeout);

class _Tap {
  final _listening = Completer<void>();
  late final _controller = StreamController<mpv.PcmFrame>.broadcast(
    sync: true,
    onListen: () {
      if (!_listening.isCompleted) _listening.complete();
    },
  );

  Stream<mpv.PcmFrame> get stream => _controller.stream;
  Future<void> get ready => _listening.future.timeout(_timeout);

  void add(mpv.PcmFrame frame) => _controller.add(frame);
  void error() => _controller.addError(StateError('tap unavailable'));
  Future<void> close() => _controller.close();
}

mpv.PcmFrame _tone(int milliseconds, {required double amplitude}) {
  const sampleRate = 48000;
  final samples = Float32List(4096);
  final first = milliseconds * sampleRate ~/ 1000 - samples.length;
  for (var i = 0; i < samples.length; i++) {
    samples[i] =
        amplitude * math.sin(2 * math.pi * 440 * (first + i) / sampleRate);
  }
  return mpv.PcmFrame(
    samples: samples,
    timestamp: Duration(milliseconds: milliseconds),
    sampleRate: sampleRate,
    channels: 1,
  );
}
