import 'dart:io';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
// The local upstream patch owns this internal allocation boundary.
// ignore: implementation_imports
import 'package:audio_metadata_reader/src/utils/buffer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory temporary;
  late RandomAccessFile reader;

  setUp(() {
    temporary = Directory.systemTemp.createTempSync('shizuku_buffer_');
    final file = File('${temporary.path}${Platform.pathSeparator}sparse.dat');
    final writer = file.openSync(mode: FileMode.write);
    try {
      writer.truncateSync(17 * 1024 * 1024);
    } finally {
      writer.closeSync();
    }
    reader = file.openSync();
  });
  tearDown(() {
    reader.closeSync();
    temporary.deleteSync(recursive: true);
  });

  test('rejects a read larger than the single allocation budget', () {
    final buffer = Buffer(randomAccessFile: reader);

    expect(
      () => buffer.read(16 * 1024 * 1024 + 1),
      throwsA(
        isA<MetadataParserException>().having(
          (error) => error.message,
          'message',
          contains('16 MiB'),
        ),
      ),
    );
  });

  test('shares the cumulative budget across buffers for the same reader', () {
    const megabyte = 1024 * 1024;
    final first = Buffer(randomAccessFile: reader);
    for (var index = 0; index < 32; index++) {
      first.setPositionSync(0);
      first.read(megabyte);
    }
    final second = Buffer(randomAccessFile: reader);
    for (var index = 0; index < 32; index++) {
      second.setPositionSync(0);
      second.read(megabyte);
    }

    expect(
      () => second.read(1),
      throwsA(
        isA<MetadataParserException>().having(
          (error) => error.message,
          'message',
          contains('64 MiB'),
        ),
      ),
    );
  });
}
