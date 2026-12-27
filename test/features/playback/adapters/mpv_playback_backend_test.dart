import 'dart:async';
import 'dart:io';

import 'package:cedarflake_shizuku/audio/local_file_key.dart';
import 'package:cedarflake_shizuku/audio/song_identity.dart';
import 'package:cedarflake_shizuku/features/playback/adapters/files/local_listening_details_reader.dart';
import 'package:cedarflake_shizuku/features/playback/adapters/mpv/mpv_playback_backend.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_controller.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_session.dart';
import 'package:cedarflake_shizuku/features/playback/application/ports/playback_backend.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../../support/silent_wav.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'a prefetched native song yields to mixed playback only at ordinary EOF',
    () async {
      final temporary = await Directory.systemTemp.createTemp('shizuku-mode-');
      final root = Directory(await temporary.resolveSymbolicLinks());
      addTearDown(() => root.delete(recursive: true));
      Future<PlaybackTrack> song(String name) async {
        final file = await File(p.join(root.path, '$name.wav'))
            .writeAsBytes(silentWav(seconds: 3, sampleRate: 44100));
        return PlaybackTrack(path: file.path, title: name);
      }

      final a = await song('A');
      final b = await song('B');
      final outputs = <PlaybackBackend>[];
      final player = PlaybackController(() async {
        final backend = await MpvPlaybackBackend.create(audioDriver: 'null');
        outputs.add(backend);
        return backend;
      }, initialVolume: 0);
      final session = PlaybackSession(player);
      addTearDown(() async {
        await session.retire();
        session.dispose();
        player.dispose();
      });

      Future<void> waitUntil(bool Function(PlaybackSnapshot) matches) async {
        final reached = Completer<void>();
        void check() {
          if (reached.isCompleted) return;
          final state = player.snapshot;
          if (state.failure != null) {
            reached.completeError(
              StateError('Playback failed: ${state.failure}'),
            );
          } else if (matches(state)) {
            reached.complete();
          }
        }

        player.addListener(check);
        try {
          check();
          await reached.future.timeout(const Duration(seconds: 8));
        } finally {
          player.removeListener(check);
        }
      }

      await session.playCollection(() async => [a, b], selected: a);
      final native = outputs.single;
      // Join the existing append before asking to withdraw it.
      await (native as PreparedPlaybackBackend).prepare((
        entryId: session.snapshot.entries.last.id,
        track: b,
        continuous: false,
        manual: false,
        album: false,
      ));
      await waitUntil(
        (state) => state.track == a && state.position > Duration.zero,
      );
      player.audio.setCrossfade(enabled: true);
      final before = player.snapshot.position;
      await waitUntil((state) => state.track == a && state.position > before);
      expect(outputs, hasLength(1));
      expect((native as MixedPlaybackBackend).mixing, isFalse);
      expect(player.audio.crossfadePending.value, isTrue);
      await waitUntil(
        (state) => state.track == b && state.position > Duration.zero,
      );
      expect(outputs, hasLength(2));
      expect((outputs.last as MixedPlaybackBackend).mixing, isTrue);
      expect(player.audio.crossfadePending.value, isFalse);
      expect(session.currentIndex, 1);
    },
  );

  for (final link in [false, true]) {
    test(
      'automatic advance rejects a substituted ${link ? 'directory link' : 'file'}',
      () async {
        final temp = await Directory.systemTemp.createTemp('shizuku-advance-');
        final root = Directory(await temp.resolveSymbolicLinks());
        addTearDown(() => root.delete(recursive: true));
        final album = await Directory(p.join(root.path, 'album')).create();
        final path = p.join(album.path, 'b.wav');
        final a = await File(p.join(root.path, 'a.wav'))
            .writeAsBytes(silentWav(seconds: 2));
        await File(path).writeAsBytes(silentWav(seconds: 4));
        final key = localFileKey(path);
        expect(key, isNotNull);
        final b = PlaybackTrack(
          path: path,
          title: 'B',
          identity: link ? null : SongIdentity('b', fileKey: key),
        );
        final player = PlaybackController(
          () => MpvPlaybackBackend.create(audioDriver: 'null'),
          initialVolume: 0,
        );
        final session = PlaybackSession(player);
        addTearDown(() async {
          await session.retire();
          session.dispose();
          player.dispose();
        });
        await session.playTrack(PlaybackTrack(path: a.path, title: 'A'));
        await album.rename(p.join(root.path, 'old'));
        final target = link
            ? await Directory(p.join(root.path, 'other')).create()
            : await album.create();
        await File(p.join(target.path, 'b.wav'))
            .writeAsBytes(silentWav(seconds: 7));
        await File(p.join(target.path, 'b.lrc')).writeAsString('unrelated');
        if (link) {
          await Link(album.path).create(target.path);
        }
        session.append(b);
        final details = await const LocalListeningDetailsReader().read(b);
        expect(details.lyrics, isNull);
        expect(details.lyricsUnavailable, isTrue);
        final clock = Stopwatch()..start();
        while (clock.elapsed.inSeconds < 8 && !session.snapshot.exhausted) {
          await Future<void>.delayed(const Duration(milliseconds: 25));
        }
        expect(player.snapshot.track, b);
        expect(player.snapshot.phase, PlaybackPhase.failed);
        expect(session.snapshot.exhausted, isTrue);
      },
      skip: link && Platform.isWindows,
    );
  }
}
