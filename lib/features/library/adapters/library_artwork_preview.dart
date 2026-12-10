import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as image;

const libraryArtworkRevision = 1;
const libraryArtworkPreviewMaxBytes = 256 * 1024;
const _maxPixels = 16 * 1024 * 1024;

Uint8List? createLibraryArtworkPreview(Uint8List bytes, String? mimeType) {
  if (bytes.isEmpty || bytes.length > 8 * 1024 * 1024) return null;
  try {
    final image.Decoder decoder;
    switch (mimeType) {
      case 'image/png':
        decoder = image.PngDecoder(maxPixels: _maxPixels);
      case 'image/jpeg':
        decoder = image.JpegDecoder(maxPixels: _maxPixels);
      default:
        return null;
    }
    final info = decoder.startDecode(bytes);
    if (info == null ||
        info.width < 1 ||
        info.height < 1 ||
        info.width > 4096 ||
        info.height > 4096 ||
        info.width * info.height > _maxPixels) {
      return null;
    }
    final decoded = decoder.decodeFrame(0);
    if (decoded == null) return null;
    final orientation = decoded.exif.imageIfd.orientation;
    final source = orientation != null && orientation != 1
        ? image.bakeOrientation(decoded)
        : decoded;
    for (final limit in const [512, 256, 128]) {
      final scale = math.min(
        1.0,
        limit / math.max(source.width, source.height),
      );
      final preview = image
          .copyResize(
            source,
            width: math.max(1, (source.width * scale).round()),
            height: math.max(1, (source.height * scale).round()),
            interpolation: image.Interpolation.average,
          )
          .convert(
            format: image.Format.uint8,
            numChannels: source.hasAlpha ? 4 : 3,
            noAnimation: true,
          );
      // Derived previews contain pixels only, keeping embedded metadata out of
      // their size budget. Playback reads the original artwork separately.
      preview.exif = image.ExifData();
      preview.iccProfile = null;
      preview.textData = null;
      final encoded = preview.hasAlpha
          ? image.encodePng(preview, singleFrame: true, level: 3)
          : image.encodeJpg(preview, quality: 85);
      if (encoded.length <= libraryArtworkPreviewMaxBytes) return encoded;
    }
  } on image.ImageException {
    return null;
  }
  return null;
}
