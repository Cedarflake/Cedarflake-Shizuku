import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cedarflake_shizuku/audio/artwork_preview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;

void main() {
  test('previews retain first-frame alpha and bound decoded dimensions', () {
    final source = image.Image(width: 1024, height: 768, numChannels: 4)
      ..clear(image.ColorRgba8(30, 90, 140, 128));
    source.addFrame(
      image.Image(width: 1024, height: 768, numChannels: 4)
        ..clear(image.ColorRgba8(200, 0, 0, 255)),
    );
    final bytes = createArtworkPreview(image.encodePng(source), 'image/png');
    expect(bytes, isNotNull);
    expect(bytes!.length, lessThanOrEqualTo(artworkPreviewMaxBytes));
    final preview = image.decodePng(bytes)!;
    expect((preview.width, preview.height, preview.numFrames), (512, 384, 1));
    expect(preview.getPixel(0, 0).r, 30);
    expect(preview.getPixel(0, 0).a, 128);

    expect(
      createArtworkPreview(
        image.encodePng(image.Image(width: 4097, height: 1)),
        'image/png',
      ),
      isNull,
    );
    expect(
      createArtworkPreview(Uint8List(8 * 1024 * 1024 + 1), 'image/png'),
      isNull,
    );
    expect(
      createArtworkPreview(Uint8List.fromList([1, 2]), 'image/png'),
      isNull,
    );
  });

  test('large PNG previews fit the byte budget and JPEG uses its decoder', () {
    final random = Random(9);
    final source = image.Image(width: 512, height: 512, numChannels: 4);
    for (final pixel in source) {
      pixel.setRgba(
        random.nextInt(256),
        random.nextInt(256),
        random.nextInt(256),
        random.nextInt(256),
      );
    }
    final bytes = createArtworkPreview(image.encodePng(source), 'image/png');
    expect(bytes, isNotNull);
    expect(bytes!.length, lessThanOrEqualTo(artworkPreviewMaxBytes));
    expect(image.decodePng(bytes)!.width, lessThan(512));
    final jpeg = createArtworkPreview(
      File('test/fixtures/audio_metadata/cover.jpg').readAsBytesSync(),
      'image/jpeg',
    );
    expect(jpeg, isNotNull);
    expect(image.decodeJpg(jpeg!)!.width, lessThanOrEqualTo(512));
    expect(
      createArtworkPreview(Uint8List.fromList([255, 216]), 'image/jpeg'),
      isNull,
    );
  });
}
