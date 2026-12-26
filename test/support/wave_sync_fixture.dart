import 'dart:async';

import 'package:cedarflake_shizuku/features/playback/application/playback_controller.dart';
import 'package:cedarflake_shizuku/features/playback/application/timing/wave_calibration_session.dart';
import 'package:cedarflake_shizuku/features/playback/application/ports/wave_output.dart';
import 'package:cedarflake_shizuku/features/playback/application/timing/wave_sync_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_playback_backend.dart';

const wired = (id: 'a', name: 'Headphones', isBluetoothHeadset: false);
const wireless = (id: 'b', name: 'Headphones', isBluetoothHeadset: true);

class WaveSyncFixture {
  WaveSyncFixture() {
    playback = PlaybackController(
      () async => backend.closed ? FakePlaybackBackend() : backend,
    );
    sync = WaveSyncController(playback, ports, () => ports, ports);
    ports.outputs.add(wired);
    addTearDown(_close);
  }

  final ports = FakeWaveDevice();
  final backend = FakePlaybackBackend();
  late final PlaybackController playback;
  late final WaveSyncController sync;

  Future<void> _close() async {
    await sync.retire();
    sync.dispose();
    await playback.retire();
    playback.dispose();
    await ports.outputs.close();
    await ports.frames.close();
  }
}

class FakeWaveDevice
    implements WaveDelayStore, WaveOutputSource, CalibrationAudio {
  final outputs = StreamController<WaveOutput?>.broadcast(sync: true);
  final frames = StreamController<Duration>.broadcast(sync: true);
  final saved = <String, int>{};
  bool reject = false;
  bool closed = false;
  @override
  Stream<WaveOutput?> watch() => outputs.stream;
  @override
  int? read(String endpoint) => saved[endpoint];
  @override
  bool save(String endpoint, int delayMs) {
    if (reject) return false;
    saved[endpoint] = delayMs;
    return true;
  }

  @override
  Stream<Duration> get positions => frames.stream;
  double? previewLevel;
  @override
  Future<void> start(double volume) async {
    previewLevel = volume;
  }

  @override
  void cancelStart() {}
  @override
  Future<void> close() async {
    closed = true;
  }
}
