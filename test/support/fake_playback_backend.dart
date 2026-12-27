import 'dart:async';

import 'package:cedarflake_shizuku/features/playback/application/ports/playback_backend.dart';
import 'package:cedarflake_shizuku/features/playback/application/ports/wave_output.dart';
import 'package:cedarflake_shizuku/features/playback/application/audio/playback_audio.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';

class FakeOutputDevices implements OutputDeviceSource {
  final events = StreamController<OutputDevices>(sync: true);

  @override
  Stream<OutputDevices> watchDevices() => events.stream;
}

class FakePlaybackBackend implements PlaybackBackend {
  final events = StreamController<PlaybackUpdate>.broadcast(sync: true);
  final opened = <String>[];
  final seeks = <Duration>[];
  final volumes = <double>[];
  final playing = <bool>[];
  final configurations = <PlaybackOptions>[];
  Future<void> Function()? onConfigure;

  @override
  Future<void> configure(PlaybackOptions options) async {
    configurations.add(options);
    await onConfigure?.call();
  }

  Future<void> Function()? onOpen;
  Future<void> Function()? onSeek;
  Future<void> Function()? onPlaying;
  Future<void> Function()? onVolume;
  Future<void> Function()? onClose;
  bool autoReportPlaying = true;
  int closeCalls = 0;
  bool closed = false;

  @override
  Stream<PlaybackUpdate> get updates => events.stream;
  @override
  Future<void> open(
    PlaybackTrack track, {
    Duration start = Duration.zero,
  }) async {
    opened.add(track.path);
    await onOpen?.call();
    events.add(
      const PlaybackUpdate(
        duration: Duration(minutes: 3),
        seekable: true,
        playing: false,
      ),
    );
    if (start > Duration.zero) await seek(start);
  }

  @override
  Future<void> setPlaying(bool value) async {
    playing.add(value);
    await onPlaying?.call();
    if (autoReportPlaying) events.add(PlaybackUpdate(playing: value));
  }

  @override
  Future<void> seek(Duration position) async {
    seeks.add(position);
    await onSeek?.call();
  }

  @override
  Future<void> setVolume(double volume) async {
    volumes.add(volume);
    await onVolume?.call();
  }

  @override
  Future<void> close() async {
    if (closed) return;
    closeCalls++;
    await onClose?.call();
    closed = true;
    await events.close();
  }
}

class FakeMixedBackend extends FakePreparedBackend
    implements MixedPlaybackBackend {
  @override
  bool get mixing => configurations.firstOrNull?.crossfade.enabled ?? false;
  @override
  bool get canTransition => mixing;
  @override
  bool transitioning = false;
}

class FakePreparedBackend extends FakePlaybackBackend
    implements PreparedPlaybackBackend {
  PlaybackSuccessor? pending;
  void advance({Duration position = Duration.zero}) {
    final next = pending!;
    pending = null;
    events.add(
      PlaybackUpdate(
        advanced: next,
        position: position,
        seekable: true,
        playing: true,
        duration: const Duration(minutes: 3),
      ),
    );
  }

  @override
  Future<void> prepare(
    PlaybackSuccessor? successor, {
    SuccessorLookup? following,
    bool defer = false,
  }) async {
    pending = defer ? null : successor;
  }
}
