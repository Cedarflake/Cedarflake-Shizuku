import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cedarflake_shizuku/audio/dart_audio_metadata_reader.dart';
import 'package:cedarflake_shizuku/audio/inspected_audio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as paths;

import '../support/metadata_fixture.dart';

void main() {
  const reader = DartAudioMetadataReader();
  late MetadataFixture fixture;
  setUp(() {
    fixture = MetadataFixture();
  });

  test('selects the front cover instead of an earlier back cover', () {
    final file = fixture.copy('tagged.flac');
    final cover = File(
      paths.join('test', 'fixtures', 'audio_metadata', 'cover.png'),
    ).readAsBytesSync();
    final backCover = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jUioAAAAASUVORK5CYII=',
    );
    file.writeAsBytesSync(
      _prependFlacPicture(file.readAsBytesSync(), backCover),
    );
    final original = file.readAsBytesSync();

    final inspected = reader.read(file.path);

    expect(inspected.artworkData, cover);
    expect(inspected.artworkMimeType, 'image/png');
    expect(file.readAsBytesSync(), original);
  });

  test(
    'retains tags and warns when the selected artwork exceeds the limit',
    () {
      final file = fixture.copy('tagged.flac');
      const limitedReader = DartAudioMetadataReader(maxArtworkBytes: 100);

      final inspected = limitedReader.read(file.path);

      expect(inspected.title, '星の航路');
      expect(inspected.artworkData, isNull);
      expect(inspected.artworkMimeType, isNull);
      expect(inspected.warnings, [AudioInspectionWarning.artworkTooLarge]);
    },
  );

  test('can inspect tags without requesting artwork', () {
    final file = fixture.copy('tagged.flac');
    const textOnlyReader = DartAudioMetadataReader(maxArtworkBytes: 0);

    final inspected = textOnlyReader.read(file.path);

    expect(inspected.title, '星の航路');
    expect(inspected.artworkData, isNull);
    expect(inspected.warnings, isEmpty);
  });

  test('accepts a bounded JPEG cover from its image header', () {
    final file = fixture.copy('tagged.flac');
    final jpeg = File(
      paths.join('test', 'fixtures', 'audio_metadata', 'cover.jpg'),
    ).readAsBytesSync();
    file.writeAsBytesSync(
      _prependFlacPicture(
        file.readAsBytesSync(),
        jpeg,
        pictureType: 3,
        mimeType: 'image/jpeg',
      ),
    );

    final inspected = reader.read(file.path);

    expect(inspected.artworkData, jpeg);
    expect(inspected.artworkMimeType, 'image/jpeg');
    expect(inspected.warnings, isEmpty);
  });

  test(
    'rejects tiny compressed artwork declaring excessive pixel dimensions',
    () {
      final file = fixture.copy('tagged.flac');
      final png = File(
        paths.join('test', 'fixtures', 'audio_metadata', 'cover.png'),
      ).readAsBytesSync();
      ByteData.sublistView(png).setUint32(16, 0xffffffff);
      file.writeAsBytesSync(
        _prependFlacPicture(file.readAsBytesSync(), png, pictureType: 3),
      );

      final inspected = reader.read(file.path);

      expect(inspected.title, '星の航路');
      expect(inspected.artworkData, isNull);
      expect(inspected.artworkMimeType, isNull);
      expect(inspected.warnings, [AudioInspectionWarning.artworkTooLarge]);
    },
  );

  test('retains a track with an unsupported cover format', () {
    final file = fixture.copy('tagged.flac');
    final gif = base64Decode(
      'R0lGODlhAQABAIAAAAAAAP///ywAAAAAAQABAAACAUwAOw==',
    );
    file.writeAsBytesSync(
      _prependFlacPicture(
        file.readAsBytesSync(),
        gif,
        pictureType: 3,
        mimeType: 'image/gif',
      ),
    );

    final inspected = reader.read(file.path);

    expect(inspected.title, '星の航路');
    expect(inspected.artworkData, isNull);
    expect(inspected.warnings, [AudioInspectionWarning.unsupportedArtwork]);
  });

  test('retains a track when a JPEG cover has a truncated segment', () {
    final file = fixture.copy('tagged.flac');
    final invalid = Uint8List.fromList([0xff, 0xd8, 0xff, 0xc0, 0, 17, 8]);
    file.writeAsBytesSync(
      _prependFlacPicture(
        file.readAsBytesSync(),
        invalid,
        pictureType: 3,
        mimeType: 'image/jpeg',
      ),
    );

    final inspected = reader.read(file.path);

    expect(inspected.title, '星の航路');
    expect(inspected.artworkData, isNull);
    expect(inspected.warnings, [AudioInspectionWarning.invalidArtwork]);
  });
}

Uint8List _prependFlacPicture(
  Uint8List original,
  Uint8List image, {
  int pictureType = 4,
  String mimeType = 'image/png',
}) {
  final payload = BytesBuilder(copy: false);
  void integer(int value) {
    final bytes = ByteData(4)..setUint32(0, value);
    payload.add(bytes.buffer.asUint8List());
  }

  integer(pictureType);
  final mime = ascii.encode(mimeType);
  integer(mime.length);
  payload.add(mime);
  integer(0);
  integer(1);
  integer(1);
  integer(24);
  integer(0);
  integer(image.length);
  payload.add(image);
  final block = payload.takeBytes();

  // STREAMINFO must remain the first FLAC block.
  final streamInfoLength =
      (original[5] << 16) | (original[6] << 8) | original[7];
  final offset = 8 + streamInfoLength;
  return Uint8List.fromList([
    ...original.sublist(0, offset),
    6,
    (block.length >> 16) & 0xff,
    (block.length >> 8) & 0xff,
    block.length & 0xff,
    ...block,
    ...original.sublist(offset),
  ]);
}
