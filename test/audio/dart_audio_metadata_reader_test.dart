import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cedarflake_shizuku/audio/dart_audio_metadata_reader.dart';
import 'package:cedarflake_shizuku/audio/inspected_audio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as paths;

import '../support/silent_wav.dart';
import '../support/metadata_fixture.dart';

void main() {
  const reader = DartAudioMetadataReader();
  late MetadataFixture fixture;
  setUp(() {
    fixture = MetadataFixture();
  });

  for (final extension in ['mp3', 'flac', 'm4a', 'ogg', 'opus']) {
    test(
      'reads $extension tags and timing without modifying Unicode paths',
      () {
        final file = fixture.copy('tagged.$extension');
        final original = file.readAsBytesSync();

        final inspected = reader.read(file.path);

        expect(inspected.title, '星の航路');
        expect(inspected.artist, 'Shizuku Fixture');
        expect(inspected.album, 'Fixture Album');
        expect(inspected.genre, 'Test');
        expect(inspected.durationMs, inInclusiveRange(2800, 3300));
        expect(inspected.warnings, isEmpty);
        expect(file.readAsBytesSync(), original);
      },
    );
  }

  test('IMA uses decoded frames and honors a partially filled final block', () {
    final file = File(paths.join(fixture.directory.path, 'recording.wav'));
    final original = silentImaWave();
    file.writeAsBytesSync(original);
    final info = reader.read(file.path);
    expect(info.durationFromSamples, isTrue);
    expect(info.durationMs, 4082);
    final trimmed = Uint8List(original.length + 12)
      ..setRange(0, 40, original)
      ..setRange(40, 44, 'fact'.codeUnits)
      ..setRange(52, original.length + 12, original, 40);
    ByteData.sublistView(trimmed)
      ..setUint32(4, trimmed.length - 8, Endian.little)
      ..setUint32(44, 4, Endian.little)
      ..setUint32(48, 130048, Endian.little);
    file.writeAsBytesSync(trimmed);
    expect(reader.read(file.path).durationMs, 4064);
  });

  test('uses the original filename and unknown fields for untagged WAV', () {
    final file = File(paths.join(fixture.directory.path, '名前のない曲.wav'));
    final original = silentWav(seconds: 1, sampleRate: 8000);
    file.writeAsBytesSync(original);

    final inspected = reader.read(file.path);

    expect(inspected.title, '名前のない曲.wav');
    expect(inspected.artist, isNull);
    expect(inspected.album, isNull);
    expect(inspected.genre, isNull);
    expect(inspected.durationMs, 1000);
    expect(inspected.artworkData, isNull);
    expect(file.readAsBytesSync(), original);
  });

  test('preserves title text and uses track artist ahead of album artist', () {
    final file = fixture.copy('tagged.mp3');
    final bytes = file.readAsBytesSync();
    final oldTagSize =
        (bytes[6] << 21) | (bytes[7] << 14) | (bytes[8] << 7) | bytes[9];
    final frames = BytesBuilder(copy: false)
      ..add(_id3TextFrame('TIT2', '  星の航路  '))
      ..add(_id3TextFrame('TPE1', '曲の歌手'))
      ..add(_id3TextFrame('TPE2', 'Various Artists'));
    final tag = frames.takeBytes();
    file.writeAsBytesSync([
      ...ascii.encode('ID3'),
      4,
      0,
      0,
      ..._synchsafe(tag.length),
      ...tag,
      ...bytes.sublist(10 + oldTagSize),
    ]);
    final original = file.readAsBytesSync();

    final inspected = reader.read(file.path);

    expect(inspected.title, '  星の航路  ');
    expect(inspected.artist, '曲の歌手');
    expect(file.readAsBytesSync(), original);
  });

  test('skips a bounded sequence of replacement ID3 tags', () {
    final file = fixture.copy('tagged.mp3');
    final bytes = file.readAsBytesSync();
    final firstTagEnd =
        10 + (bytes[6] << 21) + (bytes[7] << 14) + (bytes[8] << 7) + bytes[9];
    final original = Uint8List.fromList([
      ...bytes.sublist(0, firstTagEnd),
      ..._emptyId3Header,
      ..._emptyId3Header,
      ...bytes.sublist(firstTagEnd),
    ]);
    file.writeAsBytesSync(original);

    final inspected = reader.read(file.path);

    expect(inspected.title, '星の航路');
    expect(inspected.artist, 'Shizuku Fixture');
    expect(inspected.durationMs, inInclusiveRange(2800, 3300));
    expect(file.readAsBytesSync(), original);
  });

  test('rejects a repeated ID3 header stream and releases the file', () {
    final file = File(
      paths.join(fixture.directory.path, 'repeated_headers.mp3'),
    );
    final original = Uint8List(_emptyId3Header.length * 129);
    for (var offset = 0; offset < original.length; offset += 10) {
      original.setRange(offset, offset + 10, _emptyId3Header);
    }
    file.writeAsBytesSync(original);

    expect(
      () => reader.read(file.path),
      throwsA(
        isA<AudioInspectionException>()
            .having(
              (error) => error.reason,
              'reason',
              AudioInspectionFailure.invalidData,
            )
            .having(
              (error) => error.details,
              'details',
              contains('leading ID3 tag limit'),
            ),
      ),
    );
    expect(file.readAsBytesSync(), original);
    file.deleteSync();
  });

  test('bounds MPEG resynchronization after a valid ID3 header', () {
    final file = File(
      paths.join(fixture.directory.path, 'invalid_frame_prefix.mp3'),
    );
    final original =
        (BytesBuilder(copy: false)
              ..add(_emptyId3Header)
              ..add(Uint8List(2 * 1024 * 1024))
              ..add(fixture.copy('tagged.mp3').readAsBytesSync()))
            .takeBytes();
    file.writeAsBytesSync(original);

    expect(
      () => reader.read(file.path),
      throwsA(
        isA<AudioInspectionException>()
            .having(
              (error) => error.reason,
              'reason',
              AudioInspectionFailure.invalidData,
            )
            .having((error) => error.details, 'details', contains('limit')),
      ),
    );
    expect(file.readAsBytesSync(), original);
    file.deleteSync();
  });

  for (final name in ['declared_4gib_picture.flac', 'declared_2gib_id3.mp3']) {
    test('rejects $name before allocating its declared payload', () {
      final file = fixture.copy(name);

      expect(
        () => reader.read(file.path),
        throwsA(
          isA<AudioInspectionException>()
              .having(
                (error) => error.reason,
                'reason',
                AudioInspectionFailure.invalidData,
              )
              .having(
                (error) => error.details,
                'details',
                contains('remaining file'),
              ),
        ),
      );
    });
  }

  test('retains raw AAC with an explicit unsupported metadata warning', () {
    final file = fixture.copy('raw.aac');
    final original = file.readAsBytesSync();

    final inspected = reader.read(file.path);

    expect(inspected.title, paths.basename(file.path));
    expect(inspected.artist, isNull);
    expect(inspected.album, isNull);
    expect(inspected.genre, isNull);
    expect(inspected.durationMs, isNull);
    expect(inspected.artworkData, isNull);
    expect(inspected.warnings, [AudioInspectionWarning.unsupportedMetadata]);
    expect(file.readAsBytesSync(), original);
  });

  test('reports corrupt files through the product-owned failure type', () {
    final file = File(paths.join(fixture.directory.path, 'broken.mp3'));
    final original = Uint8List.fromList([0x49, 0x44, 0x33, 0xff, 0, 0xff]);
    file.writeAsBytesSync(original);

    expect(
      () => reader.read(file.path),
      throwsA(
        isA<AudioInspectionException>()
            .having((error) => error.path, 'path', file.path)
            .having(
              (error) => error.reason,
              'reason',
              AudioInspectionFailure.invalidData,
            ),
      ),
    );
    expect(file.readAsBytesSync(), original);
  });

  test(
    'does not retain an empty AAC file as an unsupported valid candidate',
    () {
      final file = File(paths.join(fixture.directory.path, 'empty.aac'))
        ..createSync();

      expect(
        () => reader.read(file.path),
        throwsA(
          isA<AudioInspectionException>().having(
            (error) => error.reason,
            'reason',
            AudioInspectionFailure.invalidData,
          ),
        ),
      );
    },
  );

  test('distinguishes unavailable files from malformed audio', () {
    final path = paths.join(fixture.directory.path, 'missing.mp3');

    expect(
      () => reader.read(path),
      throwsA(
        isA<AudioInspectionException>().having(
          (error) => error.reason,
          'reason',
          AudioInspectionFailure.unavailable,
        ),
      ),
    );
  });
}

const _emptyId3Header = [0x49, 0x44, 0x33, 4, 0, 0, 0, 0, 0, 0];

List<int> _synchsafe(int value) => [
  (value >> 21) & 0x7f,
  (value >> 14) & 0x7f,
  (value >> 7) & 0x7f,
  value & 0x7f,
];

List<int> _id3TextFrame(String name, String text) {
  final payload = [3, ...utf8.encode(text)];
  return [
    ...ascii.encode(name),
    ..._synchsafe(payload.length),
    0,
    0,
    ...payload,
  ];
}
