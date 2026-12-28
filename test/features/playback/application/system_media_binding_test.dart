import 'dart:async';

import 'package:cedarflake_shizuku/features/playback/adapters/desktop/desktop_system_media.dart';
import 'package:cedarflake_shizuku/features/playback/application/listening/listening_controller.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_controller.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_session.dart';
import 'package:cedarflake_shizuku/features/playback/application/system_media_binding.dart';
import 'package:cedarflake_shizuku/features/playback/domain/listening_details.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_checkpoint.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_queue.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_playback_backend.dart';

class _Reader implements ListeningDetailsReader {
  final first = Completer<ListeningDetails>();

  @override
  Future<ListeningDetails> read(PlaybackTrack track) =>
      track.id == 1 ? first.future : Future.value(const ListeningDetails());
}

class _Offsets implements LyricOffsetStore {
  @override
  Duration? read(String key) => null;

  @override
  bool save(String key, Duration offset) => true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('mpv_audio_kit/media_session');
  const commands = EventChannel('mpv_audio_kit/media_session/commands');

  test('one system session follows paused restore and queue changes', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    late MockStreamHandlerEventSink events;
    var listens = 0;
    var cancels = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    messenger.setMockStreamHandler(
      commands,
      MockStreamHandler.inline(
        onListen: (_, sink) {
          events = sink;
          listens++;
        },
        onCancel: (_) => cancels++,
      ),
    );
    final backends = <FakePlaybackBackend>[];
    final playback = PlaybackController(() async {
      final backend = FakePlaybackBackend();
      backends.add(backend);
      return backend;
    });
    final session = PlaybackSession(playback);
    final reader = _Reader();
    final listening = ListeningController(playback, reader, _Offsets());
    final binding = SystemMediaBinding(
      session,
      listening,
      DesktopSystemMedia(hotRestartCleanup: false),
    );
    addTearDown(() async {
      if (!reader.first.isCompleted) {
        reader.first.complete(const ListeningDetails());
      }
      await binding.retire();
      await listening.retire();
      listening.dispose();
      await session.retire();
      session.dispose();
      playback.dispose();
    });
    await Future<void>.delayed(Duration.zero);
    expect(calls, isEmpty);

    const first = QueueEntry(
      id: 1,
      track: PlaybackTrack(id: 1, path: 'a', title: 'A'),
    );
    const second = QueueEntry(
      id: 2,
      track: PlaybackTrack(id: 2, path: 'b', title: 'B'),
    );
    const third = QueueEntry(
      id: 3,
      track: PlaybackTrack(id: 3, path: 'c', title: 'C'),
    );
    session.restore(const (
      order: PlaybackOrder([first, second, third], [1, 2, 3]),
      cursor: PlaybackCursor(
        active: first,
        position: Duration(seconds: 12),
        duration: Duration(minutes: 3),
        detachedNext: 1,
        shuffle: false,
        repeat: PlaybackRepeatMode.off,
        history: [],
        lastVisited: null,
        priority: [],
      ),
    ));
    await Future<void>.delayed(Duration.zero);
    expect(calls.first.method, 'enable');
    final enabled = calls.first.arguments as Map<Object?, Object?>;
    final initial = enabled['playback'] as Map<Object?, Object?>;
    expect(initial['playing'], isFalse);
    expect(initial['positionMs'], 12000);
    expect(initial['hasPrevious'], isFalse);
    expect(initial['hasNext'], isTrue);
    expect((enabled['metadata'] as Map<Object?, Object?>)['title'], 'A');
    reader.first.complete(
      ListeningDetails(artist: 'Artist', artwork: Uint8List.fromList([0x89])),
    );
    await Future<void>.delayed(Duration.zero);
    Map<Object?, Object?> metadata() =>
        calls.lastWhere((c) => c.method == 'updateMetadata').arguments
            as Map<Object?, Object?>;
    expect(metadata()['artworkBytes'], [0x89]);
    expect(metadata()['artist'], 'Artist');
    Map<Object?, Object?> transport() =>
        calls.lastWhere((call) => call.method == 'updatePlayback').arguments
            as Map<Object?, Object?>;
    Future<void> send(String type, {int? positionMs, int? offsetMs}) async {
      events.success({
        'type': type,
        'positionMs': ?positionMs,
        'offsetMs': ?offsetMs,
      });
      await Future<void>.delayed(Duration.zero);
    }

    // Selection is synchronous, but opening the new file must wait for the
    // previous backend and its stream subscriptions to finish closing.
    Future<void> start(String command, int expectedIndex) async {
      await send(command);
      for (
        var i = 0;
        i < 30 && playback.snapshot.phase == PlaybackPhase.loading;
        i++
      ) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(session.currentIndex, expectedIndex);
      expect(playback.snapshot.phase, PlaybackPhase.playing);
    }

    await send('seekTo', positionMs: 21500);
    expect(playback.snapshot.position.inMilliseconds, 21500);
    expect(transport()['actualPlaying'], isFalse);
    expect(transport()['seek'], isTrue);
    await send('seekBy', offsetMs: 15000);
    expect(transport()['positionMs'], 36500);
    await send('seekBy', offsetMs: -15000);
    expect(transport()['positionMs'], 21500);
    expect(backends, isEmpty);

    playback.audio.setRate(1.5);
    await Future<void>.delayed(Duration.zero);
    final changed = calls.lastWhere((c) => c.method == 'updatePlayback');
    expect((changed.arguments as Map)['rate'], 1.5);
    expect(transport()['seek'], isFalse);
    expect(backends, isEmpty);

    await start('play', 0);
    expect(transport()['actualPlaying'], isTrue);
    await send('play');
    expect(backends.single.playing, [true]);
    expect(backends.single.seeks, [const Duration(milliseconds: 21500)]);
    await start('next', 1);
    expect(backends.first.closed, isTrue);
    expect(backends.expand((backend) => backend.opened), ['a', 'b']);
    expect(metadata()['title'], 'B');
    expect(metadata()['artworkBytes'], isNull);
    await send('pause');
    expect(backends.last.playing, [true, false]);
    await start('previous', 0);
    expect(backends.expand((backend) => backend.opened), ['a', 'b', 'a']);
    expect(listens, 1);
    expect(calls.where((c) => c.method == 'enable'), hasLength(1));

    await binding.retire();
    await binding.retire();
    await Future<void>.delayed(Duration.zero);
    expect(cancels, 1);
    expect(calls.where((c) => c.method == 'disable'), hasLength(1));
  });

  for (final playAgain in [false, true]) {
    test(
      'system pause while opening waits for an explicit play (resume: $playAgain)',
      () async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        final listeningStarted = Completer<MockStreamHandlerEventSink>();
        messenger.setMockMethodCallHandler(channel, (_) async => null);
        messenger.setMockStreamHandler(
          commands,
          MockStreamHandler.inline(
            onListen: (_, sink) => listeningStarted.complete(sink),
          ),
        );
        final started = Completer<void>();
        final release = Completer<void>();
        final backend = FakePlaybackBackend()
          ..onOpen = () {
            started.complete();
            return release.future;
          };
        final playback = PlaybackController(() async => backend);
        final session = PlaybackSession(playback);
        final listening = ListeningController(playback, _Reader(), _Offsets());
        final binding = SystemMediaBinding(
          session,
          listening,
          DesktopSystemMedia(hotRestartCleanup: false),
        );
        try {
          final opening = session.playTrack(
            const PlaybackTrack(id: 2, path: 'b', title: 'B'),
          );
          await started.future;
          final events = await listeningStarted.future;
          events.success({'type': 'pause'});
          events.success({'type': 'pause'});
          if (playAgain) events.success({'type': 'play'});
          await Future<void>.delayed(Duration.zero);
          release.complete();
          await opening;
          expect(backend.playing, playAgain ? [true] : isEmpty);
          expect(
            playback.snapshot.phase,
            playAgain ? PlaybackPhase.playing : PlaybackPhase.paused,
          );
          if (!playAgain) {
            await session.togglePlaying();
            expect(backend.playing, [true]);
          }
        } finally {
          if (!release.isCompleted) release.complete();
          await binding.retire();
          await listening.retire();
          listening.dispose();
          await session.retire();
          session.dispose();
          playback.dispose();
          messenger.setMockMethodCallHandler(channel, null);
          messenger.setMockStreamHandler(commands, null);
        }
      },
    );
  }

  test(
    'an unsupported platform does not repeatedly enable system controls',
    () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final methods = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        methods.add(call.method);
        throw MissingPluginException();
      });
      final playback = PlaybackController(() async => FakePlaybackBackend());
      final session = PlaybackSession(playback);
      final listening = ListeningController(playback, _Reader(), _Offsets());
      final binding = SystemMediaBinding(
        session,
        listening,
        DesktopSystemMedia(hotRestartCleanup: false),
      );
      try {
        await session.playTrack(
          const PlaybackTrack(id: 2, path: 'b', title: 'B'),
        );
        await Future<void>.delayed(Duration.zero);
        await session.playTrack(
          const PlaybackTrack(id: 3, path: 'c', title: 'C'),
        );
        await Future<void>.delayed(Duration.zero);
        expect(methods, ['enable']);
      } finally {
        await binding.retire();
        await listening.retire();
        listening.dispose();
        await session.retire();
        session.dispose();
        playback.dispose();
        messenger.setMockMethodCallHandler(channel, null);
      }
    },
  );

  test(
    'a paused session recovers from a transient shell failure and can exit',
    () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final methods = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        methods.add(call.method);
        if (methods.length == 1 || call.method == 'disable') {
          throw PlatformException(code: 'smtc_error');
        }
        return null;
      });
      final subscribed = Completer<void>();
      messenger.setMockStreamHandler(
        commands,
        MockStreamHandler.inline(onListen: (_, _) => subscribed.complete()),
      );
      final playback = PlaybackController(() async => FakePlaybackBackend());
      final session = PlaybackSession(playback);
      final listening = ListeningController(playback, _Reader(), _Offsets());
      final binding = SystemMediaBinding(
        session,
        listening,
        DesktopSystemMedia(hotRestartCleanup: false),
      );
      try {
        playback.restorePaused(
          const PlaybackTrack(id: 2, path: 'b', title: 'B'),
          Duration.zero,
          const Duration(minutes: 3),
        );
        await Future<void>.delayed(Duration.zero);
        expect(methods, ['enable']);
        expect(subscribed.isCompleted, isFalse);
        await subscribed.future.timeout(const Duration(seconds: 10));
        expect(methods, ['enable', 'enable']);
        await binding.retire();
        expect(methods.last, 'disable');
      } finally {
        await binding.retire();
        await listening.retire();
        listening.dispose();
        await session.retire();
        session.dispose();
        playback.dispose();
      }
    },
  );
}
