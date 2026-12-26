import 'dart:io';

import 'package:cedarflake_shizuku/audio/local_file_key.dart';
import 'package:cedarflake_shizuku/audio/song_identity.dart';
import 'package:cedarflake_shizuku/features/playback/adapters/files/local_listening_details_reader.dart';
import 'package:cedarflake_shizuku/features/playback/adapters/mpv/mpv_playback_backend.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_controller.dart';
import 'package:cedarflake_shizuku/features/playback/application/playback_session.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../../support/silent_wav.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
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
