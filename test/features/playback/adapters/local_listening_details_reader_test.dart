import 'dart:convert';
import 'dart:io';

import 'package:cedarflake_shizuku/features/playback/adapters/files/local_listening_details_reader.dart';
import 'package:cedarflake_shizuku/features/playback/domain/playback_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory directory;
  late File audio;
  const reader = LocalListeningDetailsReader();
  setUp(() {
    final temp = Directory.systemTemp.createTempSync('shizuku_listening_');
    directory = Directory(temp.resolveSymbolicLinksSync());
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
    final withPreview = await reader.read(
      PlaybackTrack(
        path: audio.path,
        title: 'Filename',
        artworkPath: p.join(directory.path, 'preview.cover'),
      ),
    );
    expect(withPreview.artwork, embedded.artwork);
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

  test(
    'rejects oversized lyric lines and timestamp expansion before rendering',
    () async {
      audio = File('test/fixtures/audio_metadata/raw.aac')
          .copySync(p.join(directory.path, 'plain.aac'));
      final lrc = File(p.setExtension(audio.path, '.lrc'));
      final inputs = {
        'long source line': 'x' * 4097,
        'expanded line count': List.filled(13, '[00:00.00]' * 400).join('\n'),
        'expanded text': List.filled(
          70,
          '${'[00:00.00]' * 10}${'x' * 400}',
        ).join('\n'),
      };
      for (final input in inputs.entries) {
        lrc.writeAsStringSync(input.value, encoding: utf8);
        final result = await reader.read(track());
        expect(result.lyrics, isNull, reason: input.key);
        expect(result.lyricsUnavailable, isTrue, reason: input.key);
        expect(result.title, 'plain.aac');
      }
    },
  );

  test(
    'keeps ordinary text and repeated chorus timestamps unchanged',
    () async {
      final lrc = File(p.setExtension(audio.path, '.lrc'));
      for (final text in [
        'First plain line\nSecond plain line',
        '[00:02.00][00:04.00]Chorus\n[00:06.00]Ending',
      ]) {
        lrc.writeAsStringSync(text, encoding: utf8);
        final result = await reader.read(track());
        expect(result.lyrics, text);
        expect(result.lyricsUnavailable, isFalse);
      }
    },
  );
}
