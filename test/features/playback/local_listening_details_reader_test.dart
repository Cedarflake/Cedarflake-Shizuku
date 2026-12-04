import 'dart:convert';
import 'dart:io';

import 'package:cedarflake_shizuku/features/playback/adapters/local_listening_details_reader.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory directory;
  late File audio;
  const reader = LocalListeningDetailsReader();
  setUp(() {
    directory = Directory.systemTemp.createTempSync('shizuku_listening_');
    audio = File('test/fixtures/audio_metadata/tagged.flac')
        .copySync(p.join(directory.path, '音楽.flac'));
  });
  tearDown(() => directory.deleteSync(recursive: true));
  PlaybackTrack track() => PlaybackTrack(path: audio.path, title: 'Filename');

  test('reads real embedded lyrics and prioritizes local LRC without source writes', () async {
    final before = audio.readAsBytesSync();
    final embedded = await reader.read(track());
    expect(embedded.lyrics, '[00:00.00]First line\n[00:01.50]Second line');
    expect(embedded.artwork, isNotEmpty);
    final lrc = File(p.setExtension(audio.path, '.lrc'));
    lrc.writeAsStringSync('[00:02.00]Local words', encoding: utf8);
    final local = await reader.read(track());
    expect(local.lyrics, '[00:02.00]Local words');
    expect(local.title, '星の航路');
    expect(audio.readAsBytesSync(), before);
    expect(lrc.readAsStringSync(), '[00:02.00]Local words');
  });

  test(
    'bounds sidecar reads and distinguishes missing from unreadable lyrics',
    () async {
      audio = File('test/fixtures/audio_metadata/raw.aac')
          .copySync(p.join(directory.path, 'plain.aac'));
      final absent = await reader.read(track());
      expect(absent.lyrics, isNull);
      expect(absent.lyricsUnavailable, isFalse);
      File(p.setExtension(audio.path, '.lrc'))
          .writeAsStringSync('x' * (256 * 1024 + 1));
      final oversized = await reader.read(track());
      expect(oversized.lyrics, isNull);
      expect(oversized.lyricsUnavailable, isTrue);
      expect(oversized.title, 'plain.aac');
    },
  );
}
