import 'dart:async';

import 'package:cedarflake_shizuku/features/playback/application/ports/playback_backend.dart';
import 'package:cedarflake_shizuku/features/playback/application/ports/wave_output.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_controller.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_dynamics.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_playback_backend.dart';

PlaybackTrack track(int id) =>
    PlaybackTrack(id: id, path: 'track-$id.flac', title: '曲目 $id');

void main() {
  test(
    'a measured end bounds seeking even when the stream header is longer',
    () async {
      final backend = FakePlaybackBackend();
      final controller = PlaybackController(() async => backend);
      addTearDown(() async {
        await controller.retire();
        controller.dispose();
      });
      const measured = Duration(seconds: 74);
      await controller.playTrack(
        const PlaybackTrack(
          path: 'short.mp3',
          title: 'Short',
          measuredDuration: measured,
        ),
      );
      backend.events.add(const PlaybackUpdate(duration: Duration(minutes: 4)));
      expect(controller.snapshot.duration, measured);
      await controller.seek(const Duration(minutes: 2));
      expect(backend.seeks.last, measured);
    },
  );

  test(
    'signal frames stay separate from transport and reject stale positions',
    () async {
      final backend = _DynamicsBackend();
      final controller = PlaybackController(() async => backend);
      addTearDown(() async {
        await controller.retire();
        controller.dispose();
      });
      await controller.playTrack(track(1));
      var notifications = 0;
      controller.addListener(() => notifications++);
      const signal = PlaybackDynamics(levelDb: -12, position: Duration.zero);
      backend.signals.add(signal);
      expect(controller.dynamics.value, same(signal));
      expect(notifications, 0);
      await controller.seek(const Duration(seconds: 30));
      expect(controller.dynamics.value, isNull);
      backend.signals.add(signal);
      expect(controller.dynamics.value, isNull);
      backend.signals.add(
        const PlaybackDynamics(levelDb: -8, position: Duration(seconds: 30)),
      );
      expect(controller.dynamics.value?.levelDb, -8);
      backend.autoReportPlaying = false;
      await controller.togglePlaying();
      expect(controller.dynamics.value, isNull);
      backend.signals.add(signal);
      expect(controller.dynamics.value, isNull);
    },
  );
  test(
    'command replies do not invent output state or repeat transport',
    () async {
      final backend = FakePlaybackBackend()..autoReportPlaying = false;
      final controller = PlaybackController(() async => backend);
      addTearDown(() async {
        await controller.retire();
        controller.dispose();
      });

      await controller.playTrack(track(1));
      expect(backend.playing, [true]);
      expect(controller.snapshot.playWhenReady, isTrue);
      expect(controller.snapshot.phase, PlaybackPhase.paused);
      await controller.setVolume(0.6);
      expect(backend.playing, [true]);

      backend.events.add(const PlaybackUpdate(playing: true));
      expect(controller.snapshot.phase, PlaybackPhase.playing);
      await controller.togglePlaying();
      expect(controller.snapshot.playWhenReady, isFalse);
      expect(controller.snapshot.phase, PlaybackPhase.playing);
      expect(backend.playing, [true, false]);

      backend.events.add(const PlaybackUpdate(playing: false));
      expect(controller.snapshot.phase, PlaybackPhase.paused);
      await controller.setVolume(0.5);
      expect(backend.playing, [true, false]);
    },
  );

  test(
    'buffering and seeking preserve intent without resending play',
    () async {
      final backend = FakePlaybackBackend();
      final controller = PlaybackController(() async => backend);
      final seeking = Completer<void>();
      final release = Completer<void>();
      addTearDown(() async {
        if (!release.isCompleted) release.complete();
        await controller.retire();
        controller.dispose();
      });
      await controller.playTrack(track(1));

      var controlsChanged = false;
      controller.controls.addListener(() => controlsChanged = true);
      const position = Duration(seconds: 4);
      backend.events.add(const PlaybackUpdate(position: position));
      expect(controller.snapshot.position, position);
      expect(controlsChanged, isFalse);

      backend.events.add(const PlaybackUpdate(playing: false, buffering: true));
      expect(controlsChanged, isTrue);
      expect(controller.snapshot.phase, PlaybackPhase.paused);
      expect(controller.snapshot.playWhenReady, isTrue);
      await controller.setVolume(0.6);
      expect(backend.playing, [true]);
      backend.events.add(const PlaybackUpdate(playing: true, buffering: false));
      expect(controller.snapshot.phase, PlaybackPhase.playing);

      backend.onSeek = () {
        backend.events.add(const PlaybackUpdate(playing: false));
        seeking.complete();
        return release.future;
      };
      final work = controller.seek(const Duration(seconds: 20));
      await seeking.future;
      expect(controller.snapshot.phase, PlaybackPhase.paused);
      expect(controller.snapshot.playWhenReady, isTrue);
      release.complete();
      await work;
      expect(controller.snapshot.pendingSeek, isNull);
      expect(controller.snapshot.phase, PlaybackPhase.paused);
      expect(backend.playing, [true]);
      backend.events.add(const PlaybackUpdate(playing: true));
      expect(controller.snapshot.phase, PlaybackPhase.playing);
    },
  );
  test(
    'replacement during initial volume does not open an obsolete source',
    () async {
      final blocked = Completer<void>();
      final started = Completer<void>();
      final old = FakePlaybackBackend()
        ..onVolume = () {
          started.complete();
          return blocked.future;
        };
      final current = FakePlaybackBackend();
      var calls = 0;
      final controller = PlaybackController(
        () async => calls++ == 0 ? old : current,
      );
      final loading = controller.playTrack(track(1));
      await started.future;
      final replacement = controller.playTrack(track(2));
      blocked.complete();
      await loading;
      await replacement;
      expect(old.opened, isEmpty);
      expect(old.closed, isTrue);
      expect(current.opened, ['track-2.flac']);
      await controller.retire();
      controller.dispose();
    },
  );

  test(
    'completion during seek is retained as a replayable terminal state',
    () async {
      final backend = FakePlaybackBackend();
      final controller = PlaybackController(() async => backend);
      await controller.playTrack(track(1));
      backend.onSeek = () async {
        backend.events.add(const PlaybackUpdate(completed: true));
      };
      await controller.seek(const Duration(minutes: 3));
      expect(controller.snapshot.phase, PlaybackPhase.completed);
      expect(controller.snapshot.pendingSeek, isNull);
      backend.onSeek = () async {
        backend.events.add(const PlaybackUpdate(completed: false));
      };
      await controller.togglePlaying();
      expect(controller.snapshot.phase, PlaybackPhase.playing);
      await controller.retire();
      controller.dispose();
    },
  );
  test(
    'output failure during a command cannot be overwritten by its completion',
    () async {
      final backend = FakePlaybackBackend();
      final controller = PlaybackController(() async => backend);
      await controller.playTrack(track(1));
      backend.onPlaying = () async {
        backend.events.add(
          const PlaybackUpdate(failure: PlaybackFailure.output),
        );
      };
      await controller.togglePlaying();
      expect(controller.snapshot.phase, PlaybackPhase.failed);
      expect(controller.snapshot.failure, PlaybackFailure.output);
      expect(backend.closed, isTrue);
      await controller.retire();
      controller.dispose();
    },
  );
  test(
    'retry arriving during failure cleanup resumes after that cleanup',
    () async {
      final closing = Completer<void>();
      final closeStarted = Completer<void>();
      final broken = FakePlaybackBackend()
        ..onOpen = () async {
          throw const PlaybackBackendException(PlaybackFailure.invalidMedia);
        }
        ..onClose = () {
          closeStarted.complete();
          return closing.future;
        };
      final repaired = FakePlaybackBackend();
      var calls = 0;
      final controller = PlaybackController(
        () async => calls++ == 0 ? broken : repaired,
      );
      final loading = controller.playTrack(track(1));
      await closeStarted.future;
      final retry = controller.retry();
      closing.complete();
      await loading;
      await retry;
      expect(repaired.opened, ['track-1.flac']);
      expect(controller.snapshot.phase, PlaybackPhase.playing);
      await controller.retire();
      controller.dispose();
    },
  );
  test(
    'replacement coalesces pending loads and closes old resources first',
    () async {
      final opening = Completer<void>();
      final started = Completer<void>();
      final first = FakePlaybackBackend()
        ..onOpen = () {
          started.complete();
          return opening.future;
        };
      final last = FakePlaybackBackend();
      var creates = 0;
      final controller = PlaybackController(() async {
        creates++;
        if (creates == 1) return first;
        expect(first.closed, isTrue);
        return last;
      });
      final work = controller.playTrack(track(1));
      await started.future;
      unawaited(controller.playTrack(track(2)));
      unawaited(controller.playTrack(track(3)));
      first.events.add(
        const PlaybackUpdate(
          position: Duration(seconds: 99),
          playing: true,
          completed: true,
        ),
      );
      expect(controller.snapshot.track?.id, 3);
      expect(controller.snapshot.position, Duration.zero);
      expect(controller.snapshot.phase, PlaybackPhase.loading);
      expect(controller.snapshot.playWhenReady, isTrue);
      opening.complete();
      await work;
      expect(creates, 2);
      expect(last.opened, ['track-3.flac']);
      expect(first.playing, isEmpty);
      expect(controller.snapshot.phase, PlaybackPhase.playing);
      await controller.retire();
      controller.dispose();
      expect(last.closed, isTrue);
    },
  );

  test('seek keeps the latest pending target and bounds queued work', () async {
    final backend = FakePlaybackBackend();
    final controller = PlaybackController(() async => backend);
    await controller.playTrack(track(1));
    final blocked = Completer<void>();
    final started = Completer<void>();
    backend.onSeek = () {
      if (!started.isCompleted) {
        started.complete();
        return blocked.future;
      }
      return Future<void>.value();
    };
    final work = controller.seek(const Duration(seconds: 10));
    await started.future;
    for (var i = 20; i <= 100; i++) {
      unawaited(controller.seek(Duration(seconds: i)));
    }
    backend.events.add(const PlaybackUpdate(position: Duration(seconds: 4)));
    expect(controller.snapshot.pendingSeek, const Duration(seconds: 100));
    blocked.complete();
    await work;
    expect(backend.seeks, [
      const Duration(seconds: 10),
      const Duration(seconds: 100),
    ]);
    expect(controller.snapshot.pendingSeek, isNull);
    expect(controller.snapshot.position, const Duration(seconds: 100));
    await controller.retire();
    controller.dispose();
  });

  test('play pause commands converge before output confirms them', () async {
    final backend = FakePlaybackBackend()..autoReportPlaying = false;
    final controller = PlaybackController(() async => backend);
    await controller.playTrack(track(1));
    backend.events.add(const PlaybackUpdate(playing: true));
    final paused = Completer<void>();
    final started = Completer<void>();
    backend.onPlaying = () {
      if (!started.isCompleted) {
        started.complete();
        return paused.future;
      }
      return Future<void>.value();
    };
    final work = controller.togglePlaying();
    await started.future;
    unawaited(controller.togglePlaying());
    paused.complete();
    await work;
    expect(backend.playing, [true, false, true]);
    expect(controller.snapshot.phase, PlaybackPhase.playing);
    expect(controller.snapshot.playWhenReady, isTrue);
    backend.events.add(const PlaybackUpdate(playing: false));
    expect(controller.snapshot.phase, PlaybackPhase.paused);
    expect(controller.snapshot.playWhenReady, isTrue);
    await controller.setVolume(0.6);
    expect(backend.playing, [true, false, true]);
    backend.events.add(const PlaybackUpdate(playing: true));
    expect(controller.snapshot.phase, PlaybackPhase.playing);
    await controller.retire();
    controller.dispose();
  });

  test(
    'a paused seek reports its position before the next volume write',
    () async {
      final backend = FakePlaybackBackend();
      final controller = PlaybackController(() async => backend);
      final seeking = Completer<void>();
      final gate = Completer<void>();
      addTearDown(() async {
        if (!gate.isCompleted) gate.complete();
        await controller.retire();
        controller.dispose();
      });
      await controller.playTrack(track(1));
      await controller.togglePlaying();
      const point = Duration(seconds: 27);
      Duration? reported;
      controller.addListener(() {
        final state = controller.snapshot;
        if (state.pendingSeek == null) reported = state.position;
      });
      backend.onSeek = () {
        seeking.complete();
        return gate.future;
      };
      final seek = controller.seek(point);
      await seeking.future;
      Duration? atVolume;
      backend.onVolume = () async {
        atVolume = reported;
      };
      final volume = controller.setVolume(.4);
      gate.complete();
      await Future.wait([seek, volume]);
      expect(atVolume, point);
      expect(controller.snapshot.playWhenReady, isFalse);
    },
  );

  test(
    'a volume drag yields to the latest seek before the next write',
    () async {
      final backend = FakePlaybackBackend();
      final controller = PlaybackController(() async => backend);
      final writing = Completer<void>();
      final gate = Completer<void>();
      addTearDown(() async {
        if (!gate.isCompleted) gate.complete();
        await controller.retire();
        controller.dispose();
      });
      await controller.playTrack(track(1));
      final order = <String>[];
      backend.onVolume = () async {
        order.add('volume');
        if (!writing.isCompleted) {
          writing.complete();
          await gate.future;
        }
      };
      backend.onSeek = () async => order.add('seek');
      final first = controller.setVolume(.4);
      await writing.future;
      final old = controller.seek(const Duration(seconds: 10));
      const latest = Duration(milliseconds: 1750);
      final seek = controller.seek(latest);
      final last = controller.setVolume(.6);
      gate.complete();
      await Future.wait([first, old, seek, last]);
      expect(order, ['volume', 'seek', 'volume']);
      expect(backend.seeks, [latest]);
      expect(backend.volumes.last, .6);
      expect(controller.snapshot.position, latest);
    },
  );

  test('a pending pause takes precedence over the next volume write', () async {
    final backend = FakePlaybackBackend();
    final controller = PlaybackController(() async => backend);
    final writing = Completer<void>();
    final gate = Completer<void>();
    addTearDown(() async {
      if (!gate.isCompleted) gate.complete();
      await controller.retire();
      controller.dispose();
    });
    await controller.playTrack(track(1));
    final playingAtWrite = <bool>[];
    backend.onVolume = () async {
      playingAtWrite.add(backend.playing.last);
      if (!writing.isCompleted) {
        writing.complete();
        await gate.future;
      }
    };
    final first = controller.setVolume(.4);
    await writing.future;
    final pause = controller.togglePlaying();
    final last = controller.setVolume(.8);
    gate.complete();
    await Future.wait([first, pause, last]);
    expect(playingAtWrite, [true, false]);
    expect(controller.snapshot.phase, PlaybackPhase.paused);
    expect(backend.volumes.last, .8);
  });

  test('mute and slider zero restore the last nonzero volume', () async {
    final backend = FakePlaybackBackend();
    final controller = PlaybackController(
      () async => backend,
      initialVolume: 0.35,
    );
    addTearDown(() async {
      await controller.retire();
      controller.dispose();
    });
    await controller.playTrack(track(1));

    var controls = 0;
    var timeline = 0;
    final levels = <double>[];
    controller.controls.addListener(() => controls++);
    controller.timeline.addListener(() => timeline++);
    controller.volumeControls.addListener(
      () => levels.add(controller.snapshot.volume),
    );
    await controller.toggleMute();
    expect(controller.snapshot.volume, 0);
    expect(controller.snapshot.phase, PlaybackPhase.playing);
    await controller.toggleMute();
    expect(controller.snapshot.volume, 0.35);

    await controller.setVolume(0.2);
    await controller.setVolume(0);
    await controller.setVolume(0);
    await controller.toggleMute();
    expect(controller.snapshot.volume, 0.2);
    expect(backend.volumes, [0.35, 0, 0.35, 0.2, 0, 0.2]);
    expect(backend.playing, [true]);
    expect(levels, [0, 0.35, 0.2, 0, 0.2]);
    expect(controls, 0);
    expect(timeline, 0);
    backend.events.add(const PlaybackUpdate(position: Duration(seconds: 1)));
    expect(timeline, 1);
    expect(controls, 0);
    expect(levels, hasLength(5));
    await controller.togglePlaying();
    expect(controls, greaterThan(0));
    expect(timeline, greaterThan(1));
  });

  test(
    'muted startup restores the default without creating a player',
    () async {
      var creates = 0;
      final controller = PlaybackController(() async {
        creates++;
        return FakePlaybackBackend();
      }, initialVolume: 0);
      addTearDown(() async {
        await controller.retire();
        controller.dispose();
      });

      await controller.toggleMute();
      expect(controller.snapshot.volume, 0.7);
      expect(controller.snapshot.phase, PlaybackPhase.idle);
      expect(creates, 0);
    },
  );

  test('mute requests converge and remain inert after retirement', () async {
    final backend = FakePlaybackBackend();
    final controller = PlaybackController(() async => backend);
    final blocked = Completer<void>();
    addTearDown(() async {
      if (!blocked.isCompleted) blocked.complete();
      await controller.retire();
      controller.dispose();
    });
    await controller.playTrack(track(1));
    final started = Completer<void>();
    backend.onVolume = () {
      if (!started.isCompleted) {
        started.complete();
        return blocked.future;
      }
      return Future<void>.value();
    };

    final muting = controller.toggleMute();
    await started.future;
    unawaited(controller.toggleMute());
    unawaited(controller.setVolume(0.45));
    unawaited(controller.toggleMute());
    unawaited(controller.toggleMute());
    blocked.complete();
    await muting;
    expect(controller.snapshot.volume, 0.45);
    expect(backend.volumes, [0.7, 0, 0.45]);

    await controller.retire();
    await controller.toggleMute();
    controller.dispose();
    await controller.toggleMute();
    expect(controller.snapshot.volume, 0.45);
    expect(backend.volumes, [0.7, 0, 0.45]);
  });

  test(
    'missing source exposes failure and retry reopens the same selection',
    () async {
      final broken = FakePlaybackBackend()
        ..onOpen = () async {
          throw const PlaybackBackendException(PlaybackFailure.missingFile);
        };
      final restored = FakePlaybackBackend();
      var calls = 0;
      final controller = PlaybackController(
        () async => calls++ == 0 ? broken : restored,
      );
      await controller.playTrack(track(7));
      expect(controller.snapshot.failure, PlaybackFailure.missingFile);
      expect(controller.snapshot.phase, PlaybackPhase.failed);
      expect(broken.closed, isTrue);
      await controller.setVolume(0.2);
      expect(calls, 1);
      await controller.retry();
      expect(controller.snapshot.failure, isNull);
      expect(controller.snapshot.phase, PlaybackPhase.playing);
      expect(restored.opened, ['track-7.flac']);
      expect(restored.volumes, [0.2]);
      await controller.retire();
      controller.dispose();
    },
  );

  test(
    'natural completion can replay without losing the selected track',
    () async {
      final backend = FakePlaybackBackend();
      final controller = PlaybackController(() async => backend);
      await controller.playTrack(track(1));
      backend.events.add(const PlaybackUpdate(completed: true));
      expect(controller.snapshot.phase, PlaybackPhase.completed);
      expect(controller.snapshot.playWhenReady, isFalse);
      backend.events.add(const PlaybackUpdate(playing: true, completed: false));
      expect(controller.snapshot.phase, PlaybackPhase.completed);
      expect(controller.snapshot.playWhenReady, isFalse);
      expect(backend.playing, [true]);
      await controller.togglePlaying();
      expect(backend.seeks, [Duration.zero]);
      expect(controller.snapshot.phase, PlaybackPhase.playing);
      await controller.retire();
      controller.dispose();
    },
  );

  test(
    'resume applies a mute requested during a paused seek before play',
    () async {
      final backend = FakePlaybackBackend();
      final controller = PlaybackController(() async => backend);
      final seekStarted = Completer<void>();
      final seekGate = Completer<void>();
      addTearDown(() async {
        if (!seekGate.isCompleted) seekGate.complete();
        await controller.retire();
        controller.dispose();
      });
      await controller.playTrack(track(1));
      await controller.togglePlaying();
      backend.onSeek = () {
        seekStarted.complete();
        return seekGate.future;
      };
      final atPlay = <double>[];
      backend.onPlaying = () async => atPlay.add(backend.volumes.last);
      final seek = controller.seek(const Duration(seconds: 4));
      await seekStarted.future;
      final mute = controller.toggleMute();
      final play = controller.togglePlaying();
      seekGate.complete();
      await Future.wait([seek, mute, play]);
      expect(atPlay, [0.0]);
      expect(controller.snapshot.phase, PlaybackPhase.playing);
    },
  );

  test('pause during replay seek cancels the pending play intent', () async {
    final backend = FakePlaybackBackend();
    final controller = PlaybackController(() async => backend);
    final started = Completer<void>();
    final release = Completer<void>();
    addTearDown(() async {
      if (!release.isCompleted) release.complete();
      await controller.retire();
      controller.dispose();
    });
    await controller.playTrack(track(1));
    backend.events.add(const PlaybackUpdate(completed: true));
    backend.onSeek = () {
      started.complete();
      return release.future;
    };

    final replay = controller.togglePlaying();
    await started.future;
    expect(controller.snapshot.playWhenReady, isTrue);
    final pause = controller.togglePlaying();
    expect(controller.snapshot.playWhenReady, isFalse);
    release.complete();
    await Future.wait([replay, pause]);

    expect(backend.seeks, [Duration.zero]);
    expect(backend.playing, [true]);
    expect(controller.snapshot.phase, PlaybackPhase.paused);
    expect(controller.snapshot.playWhenReady, isFalse);
  });

  test('shutdown during a load never starts audio and joins release', () async {
    final open = Completer<void>();
    final started = Completer<void>();
    final backend = FakePlaybackBackend()
      ..onOpen = () {
        started.complete();
        return open.future;
      };
    final controller = PlaybackController(() async => backend);
    final load = controller.playTrack(track(1));
    await started.future;
    var ended = false;
    final closing = controller.retire().then((_) => ended = true);
    expect(ended, isFalse);
    open.complete();
    await load;
    await closing;
    expect(backend.closed, isTrue);
    expect(backend.playing, isEmpty);
    expect(controller.snapshot.phase, PlaybackPhase.closing);
    controller.dispose();
  });

  test(
    'a closing listener joins the same retirement and backend close',
    () async {
      final backend = FakePlaybackBackend();
      final controller = PlaybackController(() async => backend);
      addTearDown(controller.dispose);
      await controller.playTrack(track(1));
      var joined = false;
      late Future<void> second;
      controller.addListener(() {
        if (joined || controller.snapshot.phase != PlaybackPhase.closing) {
          return;
        }
        joined = true;
        second = controller.retire();
      });
      final gate = Completer<void>();
      final started = Completer<void>();
      backend.onClose = () {
        if (!started.isCompleted) started.complete();
        return gate.future;
      };
      final first = controller.retire();
      await started.future;
      gate.complete();
      await Future.wait([first, second]);
      expect(backend.closeCalls, 1);
      expect(second, same(first));
    },
  );

  test('device cancellation failure still retires the player once', () async {
    final devices = _FailingDevices();
    final backend = FakePlaybackBackend();
    final controller = PlaybackController(
      () async => backend,
      devices: devices,
    );
    devices.events.add((defaultId: null, devices: []));
    await controller.playTrack(track(1));
    await expectLater(controller.retire(), throwsStateError);
    expect(backend.closed, isTrue);
    await controller.retire();
    expect(backend.closeCalls, 1);
    expect(devices.events.hasListener, isFalse);
    await devices.events.close();
    controller.dispose();
  });

  test('failed shutdown retains ownership and can retry', () async {
    final backend = FakePlaybackBackend()
      ..onClose = () async {
        throw StateError('device busy');
      };
    final controller = PlaybackController(() async => backend);
    await controller.playTrack(track(1));
    await expectLater(controller.retire(), throwsStateError);
    expect(backend.closed, isFalse);
    await controller.playTrack(track(2));
    expect(backend.opened, ['track-1.flac']);
    backend.onClose = null;
    await controller.retire();
    expect(backend.closed, isTrue);
    expect(backend.closeCalls, 2);
    controller.dispose();
  });

  test(
    'late output failure stops the session and retires the backend',
    () async {
      final backend = FakePlaybackBackend();
      final controller = PlaybackController(() async => backend);
      await controller.playTrack(track(1));
      backend.events.add(const PlaybackUpdate(failure: PlaybackFailure.output));
      await controller.setVolume(0.3);
      expect(controller.snapshot.phase, PlaybackPhase.failed);
      expect(controller.snapshot.failure, PlaybackFailure.output);
      expect(backend.closed, isTrue);
      await controller.retire();
      controller.dispose();
    },
  );
}

class _FailingDevices implements OutputDeviceSource {
  final events = StreamController<OutputDevices>(
    onCancel: () async => throw StateError('device watch stopped'),
  );

  @override
  Stream<OutputDevices> watchDevices() => events.stream;
}

class _DynamicsBackend extends FakePlaybackBackend
    implements PlaybackDynamicsSource {
  final signals = StreamController<PlaybackDynamics>.broadcast(sync: true);
  @override
  Stream<PlaybackDynamics> get dynamics => signals.stream;
  @override
  Future<void> close() async {
    await signals.close();
    await super.close();
  }
}
