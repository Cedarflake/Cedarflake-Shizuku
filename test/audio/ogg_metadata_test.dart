import 'dart:convert';
import 'dart:typed_data';

import 'package:cedarflake_shizuku/audio/dart_audio_metadata_reader.dart';
import 'package:cedarflake_shizuku/audio/inspected_audio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/metadata_fixture.dart';

void main() {
  const reader = DartAudioMetadataReader();
  late MetadataFixture fixture;
  setUp(() {
    fixture = MetadataFixture();
  });

  test('reads an Opus final packet continued onto the end-of-stream page', () {
    final file = fixture.copy('tagged.opus');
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
        final file = fixture.copy('tagged.opus');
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
        final file = fixture.copy('tagged.opus');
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
        final file = fixture.copy('tagged.opus');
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
      final file = fixture.copy('tagged.opus');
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
}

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
