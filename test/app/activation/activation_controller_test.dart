import 'dart:async';

import 'package:cedarflake_shizuku/app/activation/activation_controller.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_controller.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_session.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_playback_backend.dart';

void main() {
  test(
    'local launch paths preserve Unicode and resolve against sender directory',
    () {
      expect(
        const ActivationRequest([
          'albums\\星の航路 #1%.FLAC',
        ], workingDirectory: r'C:\Music').audioPath,
        r'C:\Music\albums\星の航路 #1%.FLAC',
      );
      expect(
        const ActivationRequest([
          'file:///C:/Music/track%20one.flac',
        ], workingDirectory: r'D:\Elsewhere').audioPath,
        r'C:\Music\track one.flac',
      );
      expect(
        const ActivationRequest([
          r'C:\Music\first.wav',
          r'C:\Music\last.opus',
          '--flag',
        ], workingDirectory: r'D:\Elsewhere').audioPath,
        r'C:\Music\last.opus',
      );
      expect(
        const ActivationRequest([
          'https://example.com/track.mp3',
          'unknown.txt',
          '-option.flac',
        ], workingDirectory: r'C:\Music').audioPath,
        isNull,
      );
    },
  );

  test(
    'each batch focuses once and only its latest audio replaces playback',
    () async {
      final engines = <FakePlaybackBackend>[];
      final playback = PlaybackController(() async {
        if (engines.isNotEmpty) expect(engines.last.closed, isTrue);
        final backend = FakePlaybackBackend();
        engines.add(backend);
        return backend;
      });
      final session = PlaybackSession(playback);
      addTearDown(session.dispose);
      var activations = 0;
      var captures = 0;
      final activation = ActivationController(
        session: session,
        activateWindow: () => activations++,
        beforeExternal: () => captures++,
      );
      addTearDown(() async {
        activation.dispose();
        await playback.retire();
        playback.dispose();
      });
      await activation.openBatch([
        request('first.flac'),
        request('second.ogg'),
        request(null),
        request('--unrelated-option'),
      ]);
      expect(activations, 1);
      expect(captures, 1);
      expect(engines.single.opened, [r'C:\Music\second.ogg']);
      final first = playback.snapshot.track;
      await activation.openBatch([request(null), request('unknown.txt')]);
      expect(activations, 2);
      expect(captures, 1);
      expect(playback.snapshot.track, same(first));
      expect(engines, hasLength(1));
      await activation.open(request('星の航路.wav'));
      expect(activations, 3);
      expect(captures, 2);
      expect(engines, hasLength(2));
      expect(engines.first.closed, isTrue);
      expect(engines.last.opened, [r'C:\Music\星の航路.wav']);
      expect(playback.snapshot.track?.title, '星の航路.wav');
      expect(playback.snapshot.track?.id, isNull);
      expect(playback.snapshot.phase, PlaybackPhase.playing);
    },
  );

  test(
    'rapid external requests keep the last file while old playback retires',
    () async {
      final retiring = Completer<void>();
      final release = Completer<void>();
      final first = FakePlaybackBackend()
        ..onClose = () {
          retiring.complete();
          return release.future;
        };
      final last = FakePlaybackBackend();
      var created = 0;
      final playback = PlaybackController(() async {
        if (created++ == 0) return first;
        expect(first.closed, isTrue);
        return last;
      });
      final session = PlaybackSession(playback);
      addTearDown(session.dispose);
      var activations = 0;
      final activation = ActivationController(
        session: session,
        activateWindow: () => activations++,
      );
      await activation.open(request('first.flac'));
      final next = activation.open(request('superseded.wav'));
      await retiring.future;
      final latest = activation.open(request('last.ogg'));
      expect(last.opened, isEmpty);
      release.complete();
      await Future.wait([next, latest]);
      expect(created, 2);
      expect(last.opened, [r'C:\Music\last.ogg']);
      activation.dispose();
      await activation.open(request('ignored.mp3'));
      expect(activations, 3);
      expect(last.opened, hasLength(1));
      await playback.retire();
      playback.dispose();
    },
  );
}

ActivationRequest request(String? filename) =>
    ActivationRequest([?filename], workingDirectory: r'C:\Music');
