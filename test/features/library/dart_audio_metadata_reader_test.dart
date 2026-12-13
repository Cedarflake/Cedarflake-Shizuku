import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cedarflake_shizuku/features/library/adapters/dart_audio_metadata_reader.dart';
import 'package:cedarflake_shizuku/features/library/adapters/local_song_file_reader.dart';
import 'package:cedarflake_shizuku/features/library/domain/inspected_audio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as paths;

void main() {
  late Directory temporary;
  const reader = DartAudioMetadataReader();

  setUp(() {
    temporary = Directory.systemTemp.createTempSync('shizuku_metadata_');
  });
  tearDown(() => temporary.deleteSync(recursive: true));

  File fixtureCopy(String name) =>
      File(paths.join('test', 'fixtures', 'audio_metadata', name))
          .copySync(paths.join(temporary.path, '音楽 – $name'));

  test(
    'song information reads source parameters and releases the file',
    () async {
      final file = fixtureCopy('tagged.flac');
      final original = file.readAsBytesSync();
      final info = (await readLocalSongFile(file.path))!;
      expect(info.tags?.title, '星の航路');
      expect(info.codec, 'flac');
      expect(info.bitDepth, 16);
      expect(info.channels, 2);
      expect(info.sampleRate, 48000);
      expect(info.durationMs, 3000);
      expect(info.size, original.length);
      expect(file.readAsBytesSync(), original);
      file.deleteSync();
      expect(await readLocalSongFile(file.path), isNull);
    },
  );

  for (final extension in ['mp3', 'flac', 'm4a', 'ogg', 'opus']) {
    test(
      'reads $extension tags and timing without modifying Unicode paths',
      () {
        final file = fixtureCopy('tagged.$extension');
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

  test('reads an Opus final packet continued onto the end-of-stream page', () {
    final file = fixtureCopy('tagged.opus');
    final pages = _oggPages(file.readAsBytesSync());
    final last = pages.last;
    expect(last.flags, 4);
    expect(last.lacing, [255, 42]);
    final divided = [
      last.copyWith(
        flags: 0,
        granule: -1,
        lacing: [255],
        data: last.data.sublist(0, 255),
      ),
      last.copyWith(flags: 5, lacing: [42], data: last.data.sublist(255)),
    ];
    expect(divided.expand((page) => page.data), last.data);
    final original = _encodeOggPages([
      ...pages.take(pages.length - 1),
      ...divided,
    ]);
    file.writeAsBytesSync(original);

    final inspected = reader.read(file.path);

    expect(inspected.title, '星の航路');
    expect(inspected.durationMs, 3000);
    expect(inspected.warnings, isEmpty);
    expect(file.readAsBytesSync(), original);
  });

  for (var leadingBytes = 0; leadingBytes < 4; leadingBytes++) {
    test(
      'reads an Opus comment length with $leadingBytes bytes before a page boundary',
      () {
        final file = fixtureCopy('tagged.opus');
        final pages = _oggPages(file.readAsBytesSync());
        final tags = pages[1].data;
        final countOffset =
            12 + ByteData.sublistView(tags).getUint32(8, Endian.little);
        final count = ByteData.sublistView(tags)
            .getUint32(countOffset, Endian.little);
        final fillerLength = 255 - leadingBytes - (countOffset + 8);
        final filler = ascii.encode('COMMENT=${'x' * (fillerLength - 8)}');
        final packet = Uint8List.fromList([
          ...tags.sublist(0, countOffset),
          ..._littleEndian32(count + 1),
          ..._littleEndian32(filler.length),
          ...filler,
          ...tags.sublist(countOffset + 4),
        ]);
        final original = _encodeOggPages(_replaceOpusTags(pages, packet));
        file.writeAsBytesSync(original);

        final inspected = reader.read(file.path);

        expect(inspected.title, '星の航路');
        expect(inspected.artist, 'Shizuku Fixture');
        expect(inspected.album, 'Fixture Album');
        expect(inspected.genre, 'Test');
        expect(inspected.durationMs, 3000);
        expect(file.readAsBytesSync(), original);
      },
    );
  }

  for (final vendorLength in [243, 242, 241, 240, 600]) {
    test(
      'reads an Opus vendor and count across pages with $vendorLength vendor bytes',
      () {
        final file = fixtureCopy('tagged.opus');
        final pages = _oggPages(file.readAsBytesSync());
        final tags = pages[1].data;
        final countOffset =
            12 + ByteData.sublistView(tags).getUint32(8, Endian.little);
        final packet = Uint8List.fromList([
          ...ascii.encode('OpusTags'),
          ..._littleEndian32(vendorLength),
          ...ascii.encode('v' * vendorLength),
          ...tags.sublist(countOffset),
        ]);
        final original = _encodeOggPages(_replaceOpusTags(pages, packet));
        file.writeAsBytesSync(original);

        final inspected = reader.read(file.path);

        expect(inspected.title, '星の航路');
        expect(inspected.artist, 'Shizuku Fixture');
        expect(inspected.durationMs, 3000);
        expect(file.readAsBytesSync(), original);
      },
    );
  }

  for (final field in ['vendor', 'comment']) {
    test(
      'rejects an oversized Ogg $field declaration and releases the file',
      () {
        final file = fixtureCopy('tagged.opus');
        final pages = _oggPages(file.readAsBytesSync());
        final tags = Uint8List.fromList(pages[1].data);
        final data = ByteData.sublistView(tags);
        final fieldOffset = field == 'vendor'
            ? 8
            : 16 + data.getUint32(8, Endian.little);
        data.setUint32(fieldOffset, 0xffffffff, Endian.little);
        final original = _encodeOggPages(_replaceOpusTags(pages, tags));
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
                  contains('remaining file'),
                ),
          ),
        );
        expect(file.readAsBytesSync(), original);
        file.deleteSync();
      },
    );
  }

  for (final ending in <String, List<int>>{
    'count': [1, 0],
    'comment length': [..._littleEndian32(1), 8, 0],
    'comment data': [
      ..._littleEndian32(1),
      ..._littleEndian32(8),
      ...ascii.encode('TITLE'),
    ],
  }.entries) {
    test('rejects truncated Ogg ${ending.key} after a continued vendor', () {
      final file = fixtureCopy('tagged.opus');
      final pages = _oggPages(file.readAsBytesSync());
      final packet = Uint8List.fromList([
        ...ascii.encode('OpusTags'),
        ..._littleEndian32(244),
        ...ascii.encode('v' * 244),
        ...ending.value,
      ]);
      final original = _encodeOggPages(
        _replaceOpusTags(pages.take(2).toList(), packet),
      );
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
                contains('remaining file'),
              ),
        ),
      );
      expect(file.readAsBytesSync(), original);
      file.deleteSync();
    });
  }

  test('uses the original filename and unknown fields for untagged WAV', () {
    final file = File(paths.join(temporary.path, '名前のない曲.wav'));
    final original = _silentWav();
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
    final file = fixtureCopy('tagged.mp3');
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
    final file = fixtureCopy('tagged.mp3');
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
    final file = File(paths.join(temporary.path, 'repeated_headers.mp3'));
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
    final file = File(paths.join(temporary.path, 'invalid_frame_prefix.mp3'));
    final original =
        (BytesBuilder(copy: false)
              ..add(_emptyId3Header)
              ..add(Uint8List(2 * 1024 * 1024))
              ..add(fixtureCopy('tagged.mp3').readAsBytesSync()))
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

  test('selects the front cover instead of an earlier back cover', () {
    final file = fixtureCopy('tagged.flac');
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
      final file = fixtureCopy('tagged.flac');
      const limitedReader = DartAudioMetadataReader(maxArtworkBytes: 100);

      final inspected = limitedReader.read(file.path);

      expect(inspected.title, '星の航路');
      expect(inspected.artworkData, isNull);
      expect(inspected.artworkMimeType, isNull);
      expect(inspected.warnings, [AudioInspectionWarning.artworkTooLarge]);
    },
  );

  test('can inspect tags without requesting artwork', () {
    final file = fixtureCopy('tagged.flac');
    const textOnlyReader = DartAudioMetadataReader(maxArtworkBytes: 0);

    final inspected = textOnlyReader.read(file.path);

    expect(inspected.title, '星の航路');
    expect(inspected.artworkData, isNull);
    expect(inspected.warnings, isEmpty);
  });

  test('accepts a bounded JPEG cover from its image header', () {
    final file = fixtureCopy('tagged.flac');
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
      final file = fixtureCopy('tagged.flac');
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
    final file = fixtureCopy('tagged.flac');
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
    final file = fixtureCopy('tagged.flac');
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

  for (final name in ['declared_4gib_picture.flac', 'declared_2gib_id3.mp3']) {
    test('rejects $name before allocating its declared payload', () {
      final file = fixtureCopy(name);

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
    final file = fixtureCopy('raw.aac');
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
    final file = File(paths.join(temporary.path, 'broken.mp3'));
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
      final file = File(paths.join(temporary.path, 'empty.aac'))..createSync();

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
    final path = paths.join(temporary.path, 'missing.mp3');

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

class _OggPage {
  const _OggPage({
    required this.flags,
    required this.granule,
    required this.serial,
    required this.lacing,
    required this.data,
  });

  final int flags;
  final int granule;
  final int serial;
  final List<int> lacing;
  final Uint8List data;

  _OggPage copyWith({
    int? flags,
    int? granule,
    List<int>? lacing,
    Uint8List? data,
  }) => _OggPage(
    flags: flags ?? this.flags,
    granule: granule ?? this.granule,
    serial: serial,
    lacing: lacing ?? this.lacing,
    data: data ?? this.data,
  );
}

List<_OggPage> _oggPages(Uint8List bytes) {
  final result = <_OggPage>[];
  for (var offset = 0; offset < bytes.length;) {
    expect(ascii.decode(bytes.sublist(offset, offset + 4)), 'OggS');
    final header = ByteData.sublistView(bytes, offset);
    final segments = bytes[offset + 26];
    final payloadStart = offset + 27 + segments;
    final lacing = bytes.sublist(offset + 27, payloadStart);
    final end =
        payloadStart + lacing.fold<int>(0, (sum, length) => sum + length);
    result.add(
      _OggPage(
        flags: bytes[offset + 5],
        granule: header.getInt64(6, Endian.little),
        serial: header.getUint32(14, Endian.little),
        lacing: lacing,
        data: bytes.sublist(payloadStart, end),
      ),
    );
    offset = end;
  }
  return result;
}

List<_OggPage> _replaceOpusTags(List<_OggPage> pages, Uint8List packet) {
  final original = pages[1];
  final split = packet.length > 255;
  final remaining = split ? packet.sublist(255) : packet;
  return [
    pages.first,
    if (split)
      original.copyWith(
        flags: 0,
        granule: -1,
        lacing: [255],
        data: packet.sublist(0, 255),
      ),
    original.copyWith(
      flags: split ? 1 : 0,
      granule: 0,
      lacing: [
        ...List.filled(remaining.length ~/ 255, 255),
        remaining.length % 255,
      ],
      data: remaining,
    ),
    ...pages.skip(2),
  ];
}

Uint8List _encodeOggPages(List<_OggPage> pages) {
  final output = BytesBuilder(copy: false);
  for (var sequence = 0; sequence < pages.length; sequence++) {
    final page = pages[sequence];
    expect(page.lacing.length, lessThanOrEqualTo(255));
    expect(
      page.lacing.fold<int>(0, (sum, length) => sum + length),
      page.data.length,
    );
    final bytes = Uint8List(27 + page.lacing.length + page.data.length);
    bytes.setRange(0, 4, ascii.encode('OggS'));
    bytes[5] = page.flags;
    final header = ByteData.sublistView(bytes)
      ..setInt64(6, page.granule, Endian.little)
      ..setUint32(14, page.serial, Endian.little)
      ..setUint32(18, sequence, Endian.little);
    bytes[26] = page.lacing.length;
    bytes.setRange(27, 27 + page.lacing.length, page.lacing);
    bytes.setRange(27 + page.lacing.length, bytes.length, page.data);
    var checksum = 0;
    for (final byte in bytes) {
      checksum ^= byte << 24;
      for (var bit = 0; bit < 8; bit++) {
        checksum =
            ((checksum << 1) ^ (checksum & 0x80000000 == 0 ? 0 : 0x04c11db7)) &
            0xffffffff;
      }
    }
    header.setUint32(22, checksum, Endian.little);
    output.add(bytes);
  }
  return output.takeBytes();
}

Uint8List _littleEndian32(int value) =>
    (ByteData(4)..setUint32(0, value, Endian.little)).buffer.asUint8List();

Uint8List _silentWav() {
  const sampleRate = 8000;
  const dataLength = sampleRate * 2;
  final bytes = Uint8List(44 + dataLength);
  final header = ByteData.sublistView(bytes);
  bytes.setRange(0, 4, ascii.encode('RIFF'));
  header.setUint32(4, bytes.length - 8, Endian.little);
  bytes.setRange(8, 16, ascii.encode('WAVEfmt '));
  header.setUint32(16, 16, Endian.little);
  header.setUint16(20, 1, Endian.little);
  header.setUint16(22, 1, Endian.little);
  header.setUint32(24, sampleRate, Endian.little);
  header.setUint32(28, sampleRate * 2, Endian.little);
  header.setUint16(32, 2, Endian.little);
  header.setUint16(34, 16, Endian.little);
  bytes.setRange(36, 40, ascii.encode('data'));
  header.setUint32(40, dataLength, Endian.little);
  return bytes;
}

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
