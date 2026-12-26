import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cedarflake_shizuku/audio/dart_audio_metadata_reader.dart';
import 'package:cedarflake_shizuku/audio/local_file_key.dart';
import 'package:cedarflake_shizuku/features/tags/adapters/local_tag_editor.dart';
import 'package:cedarflake_shizuku/features/tags/adapters/tag_file.dart';
import 'package:cedarflake_shizuku/features/tags/domain/song_tags.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  const editor = LocalTagEditor();
  late Directory folder;
  setUp(() async {
    final temporary = await Directory.systemTemp.createTemp('shizuku-tags-');
    folder = Directory(await temporary.resolveSymbolicLinks());
    addTearDown(() => folder.delete(recursive: true));
  });

  group('Local MP3 and FLAC tag updates', () {
    test(
      'lyrics retain their first character, language and descriptor',
      () async {
        final file = File(p.join(folder.path, 'lyrics.mp3'));
        const line = '[00:01]x';
        for (final (encoding, descriptor, text, name) in [
          (0, [0xe9, 0], latin1.encode(line), 'é'),
          (
            1,
            [0xfe, 0xff, 0, 65, 0, 0],
            [
              0xfe,
              0xff,
              for (final c in line.codeUnits) ...[0, c],
            ],
            'A',
          ),
          (
            2,
            [0, 65, 0, 0],
            [
              for (final c in line.codeUnits) ...[0, c],
            ],
            'A',
          ),
          (3, [...utf8.encode('Main'), 0], utf8.encode(line), 'Main'),
        ]) {
          final version = encoding == 1 ? 3 : 4;
          await file.writeAsBytes(
            _lyricsMp3(version, [
              encoding,
              ...ascii.encode('eng'),
              ...descriptor,
              ...text,
            ]),
          );
          final draft = await editor.read(file.path);
          expect(draft[TagField.lyrics], line);
          const edited = '$line\n[00:02]雪';
          await editor.save(
            draft,
            const TagPatch(values: {TagField.lyrics: edited}),
          );
          expect(
            const DartAudioMetadataReader().read(file.path).lyrics,
            edited,
          );
          final bytes = await file.readAsBytes();
          final prefix = [
            ...ascii.encode('eng'),
            if (version == 3) ...[
              255,
              254,
              65,
              0,
              0,
              0,
            ] else ...[
              ...utf8.encode(name),
              0,
            ],
          ];
          expect(bytes.sublist(21, 21 + prefix.length), prefix);
          expect(bytes.sublist(bytes.length - _mp3.length), _mp3);
        }
      },
    );

    test('an ambiguous lyric frame cannot be silently replaced', () async {
      final file = File(p.join(folder.path, 'broken.mp3'));
      for (final payload in [
        [3, ...ascii.encode('engunterminated')],
        [1, ...ascii.encode('eng'), 0, 0, 0xfe, 0xff, 0],
        [3, ...ascii.encode('eng'), 0xff, 0, 65],
      ]) {
        final original = _lyricsMp3(4, payload);
        await file.writeAsBytes(original);
        final draft = await editor.read(file.path);
        await expectLater(
          editor.save(draft, const TagPatch(values: {TagField.lyrics: 'new'})),
          throwsA(TagFailure.unsupported),
        );
        expect(await file.readAsBytes(), original);
      }
    });

    for (final format in ['ID3v2.3', 'ID3v2.4', 'FLAC']) {
      test(
        '$format preserves audio, private fields and omitted edits across saves',
        () async {
          final flac = format == 'FLAC';
          final file = File(p.join(folder.path, flac ? '歌曲.flac' : '歌曲.mp3'));
          final source = flac
              ? _flac
              : _taggedMp3(format.endsWith('3') ? 3 : 4);
          final audio = flac ? _flac.sublist(90) : _mp3;
          final opaque = flac ? 'encoder=Lavf61.9.100' : 'private-data';
          await file.writeAsBytes(source);
          final cover = await File('test/fixtures/audio_metadata/cover.png')
              .readAsBytes();
          final first = await editor.read(file.path);
          const fields = {
            TagField.title: '第 1 章',
            TagField.artist: 'テスト',
            TagField.albumArtist: '一人',
            TagField.album: '複数',
            TagField.year: '2026',
            TagField.track: '3',
            TagField.disc: '2',
            TagField.genre: 'Test',
            TagField.lyrics: '[00:01]行一\n[00:02]行二',
          };
          final saved = await editor.save(
            first,
            TagPatch(values: fields, artwork: cover),
          );
          expect(saved.fileKey, localFileKey(file.path));
          expect(saved.values, fields);
          expect(saved.artwork, cover);
          final light = await editor.read(file.path, includeArtwork: false);
          expect(light.artwork, isNull);
          expect(light.artworkKey, saved.artworkKey);
          expect(light.revision, saved.revision);
          await editor.save(
            light,
            const TagPatch(values: {TagField.track: '4'}),
          );
          final updated = await editor.read(file.path);
          expect(updated.values, {...fields, TagField.track: '4'});
          expect(updated.artwork, cover);
          final catalog = const DartAudioMetadataReader().read(file.path);
          expect(catalog.title, fields[TagField.title]);
          expect(catalog.lyrics, fields[TagField.lyrics]);
          expect(catalog.artworkData, cover);
          expect(catalog.trackNumber, 4);
          final bytes = await file.readAsBytes();
          expect(bytes.sublist(bytes.length - audio.length), audio);
          expect(latin1.decode(bytes), contains(opaque));
          if (!flac) {
            expect(
              latin1.decode(bytes).replaceAll('\x00', ''),
              contains('4/9'),
            );
          }
          final jpeg = await File('test/fixtures/audio_metadata/cover.jpg')
              .readAsBytes();
          final replaced = await editor.save(updated, TagPatch(artwork: jpeg));
          expect(replaced.artwork, jpeg);
          expect(replaced.artworkMimeType, 'image/jpeg');
          final cleared = await editor.save(
            replaced,
            const TagPatch(
              values: {TagField.lyrics: null, TagField.album: null},
              removeArtwork: true,
            ),
          );
          expect(cleared.artworkKey, isNull);
          expect(cleared[TagField.lyrics], isNull);
          expect(cleared[TagField.album], isNull);
          expect(cleared[TagField.albumArtist], '一人');
          expect(folder.listSync().map((entry) => entry.path), [file.path]);
        },
      );
    }

    test('stale drafts and another writer cannot overwrite a file', () async {
      final file = File(p.join(folder.path, 'sample.mp3'));
      await file.writeAsBytes(_mp3);
      final original = await editor.read(file.path);
      const patch = TagPatch(values: {TagField.title: 'test'});
      if (Platform.isWindows) {
        final lock = file.openSync(mode: FileMode.writeOnlyAppend);
        try {
          await expectLater(
            editor.save(original, patch),
            throwsA(TagFailure.busy),
          );
        } finally {
          lock.closeSync();
        }
      } else {
        withTagFile(
          file.path,
          writing: true,
          run: (_) {
            expect(
              () => editor.saveSync(original, patch),
              throwsA(TagFailure.busy),
            );
          },
        );
      }
      expect(await file.readAsBytes(), _mp3);
      await editor.save(original, patch);
      final edited = await file.readAsBytes();
      await expectLater(
        editor.save(original, patch),
        throwsA(TagFailure.changed),
      );
      expect(await file.readAsBytes(), edited);
      expect(folder.listSync().map((entry) => entry.path), [file.path]);
    });

    test(
      'read-only and concurrent changes retain the most recent file',
      () async {
        final file = File(p.join(folder.path, 'original.flac'));
        await file.writeAsBytes(_flac);
        const patch = TagPatch(values: {TagField.genre: 'now'});
        final draft = await editor.read(file.path);
        int writable(bool write) => Platform.isWindows
            ? Process.runSync('attrib.exe', [
                write ? '-R' : '+R',
                file.path,
              ]).exitCode
            : Process.runSync('chmod', [
                write ? '600' : '400',
                file.path,
              ]).exitCode;
        expect(writable(false), 0);
        try {
          await expectLater(
            editor.save(draft, patch),
            throwsA(TagFailure.readOnly),
          );
          expect(await file.readAsBytes(), _flac);
        } finally {
          expect(writable(true), 0);
        }
        final fresh = await editor.read(file.path);
        final modified = file.lastModifiedSync();
        final bytes = Uint8List.fromList(_flac)..[83] = 65;
        await file.writeAsBytes(bytes);
        await file.setLastModified(modified);
        await expectLater(
          editor.save(fresh, patch),
          throwsA(TagFailure.changed),
        );
        expect(await file.readAsBytes(), bytes);
      },
    );

    test('only one competing draft can commit', () async {
      final file = File(p.join(folder.path, 'race.flac'));
      await file.writeAsBytes(_flac);
      final draft = await editor.read(file.path);
      Future<TagDocument?> update(String name) async {
        try {
          return await editor.save(
            draft,
            TagPatch(values: {TagField.album: name}),
          );
        } on TagFailure catch (failure) {
          expect(failure, anyOf(TagFailure.busy, TagFailure.changed));
          return null;
        }
      }

      final results = await Future.wait([update('A'), update('B')]);
      final winner = results.whereType<TagDocument>().single;
      final current = await editor.read(file.path);
      expect(current.revision, winner.revision);
      expect(current[TagField.album], winner[TagField.album]);
      expect(folder.listSync().map((entry) => entry.path), [file.path]);
    });

    test('staging pins the source, then retires the lock on failure', () {
      final file = File(p.join(folder.path, 'replacement.mp3'))
        ..writeAsBytesSync(_mp3);
      final moved = p.join(folder.path, 'moved.mp3');
      expect(
        () => withTagFile(
          file.path,
          writing: true,
          run: (stamp) {
            replaceTagFile(file.path, stamp, (staged) {
              staged.writeAsBytesSync(_taggedMp3(4));
              file.renameSync(moved);
            });
          },
        ),
        throwsA(
          Platform.isWindows ? isA<FileSystemException>() : TagFailure.changed,
        ),
      );
      if (Platform.isWindows) {
        expect(file.readAsBytesSync(), _mp3);
        expect(file.renameSync(moved).readAsBytesSync(), _mp3);
      } else {
        expect(File(moved).readAsBytesSync(), _mp3);
        expect(file.existsSync(), isFalse);
      }
      expect(folder.listSync().map((entry) => entry.path), [moved]);
    });

    test(
      'bad artwork and oversized or unsupported tags leave originals intact',
      () async {
        final file = File(p.join(folder.path, 'draft.mp3'));
        await file.writeAsBytes(_mp3);
        final snapshot = await editor.read(file.path);
        await expectLater(
          editor.save(snapshot, TagPatch(artwork: Uint8List(64))),
          throwsA(TagFailure.invalid),
        );
        expect(await file.readAsBytes(), _mp3);
        for (final (size, reason) in [
          ([127, 127, 127, 127], TagFailure.tooLarge),
          ([0, 0, 0, 80], TagFailure.invalid),
        ]) {
          final bytes = [73, 68, 51, 4, 0, 0, ...size, 0];
          await file.writeAsBytes(bytes);
          await expectLater(editor.read(file.path), throwsA(reason));
          expect(await file.readAsBytes(), bytes);
        }
      },
    );
  });
}

// 30 ms of 44.1 kHz mono digital silence encoded with FFmpeg's anullsrc.
// The MP3 carries no ID3 tags. FLAC retains the encoder comment.
final _mp3 = base64Decode(
  '//sQxAADwAABpAAAACAAADSAAAAETEFNRTMuMTAwVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVV'
  'VVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVX/+xLEKYPAAAGk'
  'AAAAIAAANIAAAARVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVV'
  'VVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVX/+xDEU4PAAAGkAAAAIAAANIAA'
  'AARVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVV'
  'VVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVQ==',
);
final _flac = base64Decode(
  'ZkxhQwAAACISABIAAAAAACQVCsRA8AAAAAAAAAAAAAAAAAAAAAAAAAAAhAAALAwAAABMYXZmNjEu'
  'OS4xMDABAAAAFAAAAGVuY29kZXI9TGF2ZjYxLjkuMTAw//h5CAAFKvYAAADrBQ==',
);

List<int> _lyricsMp3(int version, List<int> payload) => [
  ...ascii.encode('ID3'),
  version,
  0,
  0,
  0,
  0,
  0,
  10 + payload.length,
  ...ascii.encode('USLT'),
  0,
  0,
  0,
  payload.length,
  0,
  0,
  ...payload,
  ..._mp3,
];

Uint8List _taggedMp3(int version) {
  final frames = [
    ...ascii.encode('PRIV'),
    0,
    0,
    0,
    14,
    0,
    0,
    ...ascii.encode('x\x00private-data'),
    ...ascii.encode('TRCK'),
    0,
    0,
    0,
    4,
    0,
    0,
    0,
    ...ascii.encode('2/9'),
  ];
  return Uint8List.fromList([
    73,
    68,
    51,
    version,
    0,
    0,
    0,
    0,
    0,
    frames.length,
    ...frames,
    ..._mp3,
  ]);
}
