import 'dart:io';
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import 'package:image/image.dart' as image;

import '../domain/song_tags.dart';

const maxTagBytes = 16 * 1024 * 1024;
const maxPictureBytes = 8 * 1024 * 1024;
const maxFields = 4096;

Uint8List readExact(RandomAccessFile file, int count) {
  if (count > maxTagBytes) throw TagFailure.tooLarge;
  final bytes = file.readSync(count);
  if (bytes.length != count) throw TagFailure.invalid;
  return bytes;
}

Uint8List uint32(int value, [Endian order = Endian.big]) =>
    (ByteData(4)..setUint32(0, value, order)).buffer.asUint8List();

int coverIndex(List<Picture> pictures) {
  final front = pictures.indexWhere(
    (p) => p.pictureType == PictureType.coverFront,
  );
  return front >= 0
      ? front
      : pictures.indexWhere((p) => p.pictureType == PictureType.other);
}

/// The metadata reader supplies field values. Preserve the actual frame or
/// block bytes separately because its replacement writers rebuild whole tags.
class TagHeader {
  TagHeader({
    required this.bytes,
    required Map<TagField, String?> fields,
    required List<Picture> pictures,
    required this.encode,
  }) : values = Map.unmodifiable({
         for (final field in fields.entries)
           if (field.value case final value? when value.isNotEmpty)
             field.key: value,
       }) {
    final index = coverIndex(pictures);
    picture = index < 0 ? null : pictures[index];
    if ((picture?.bytes.length ?? 0) > maxPictureBytes) {
      throw TagFailure.tooLarge;
    }
  }

  final Uint8List bytes;
  final Map<TagField, String> values;
  late final Picture? picture;
  final Uint8List Function(TagPatch patch, TagArtwork? artwork) encode;
}

typedef TagArtwork = ({
  Uint8List bytes,
  String mime,
  int width,
  int height,
  int depth,
});

TagArtwork? validatePatch(TagPatch patch) {
  for (final entry in patch.values.entries) {
    final value = entry.value;
    if (value == null) continue;
    if (value.length > (entry.key == TagField.lyrics ? 1024 * 1024 : 4096)) {
      throw TagFailure.tooLarge;
    }
    if (value.trim().isEmpty || value.contains('\u0000')) {
      throw TagFailure.invalid;
    }
    if (entry.key == TagField.year &&
        !RegExp(r'^[1-9][0-9]{3}$').hasMatch(value)) {
      throw TagFailure.invalid;
    }
    if ((entry.key == TagField.track || entry.key == TagField.disc) &&
        !RegExp(r'^[1-9][0-9]{0,5}$').hasMatch(value)) {
      throw TagFailure.invalid;
    }
  }
  final bytes = patch.artwork;
  if (bytes == null) return null;
  if (patch.removeArtwork || bytes.length < 8) throw TagFailure.invalid;
  if (bytes.length > maxPictureBytes) throw TagFailure.tooLarge;
  const maxPixels = 4096 * 4096;
  final png = image.PngDecoder(maxPixels: maxPixels);
  final isPng = png.isValidFile(bytes);
  final decoder = isPng ? png : image.JpegDecoder(maxPixels: maxPixels);
  final info = decoder.startDecode(bytes);
  if (info == null || info.numFrames > 1) throw TagFailure.invalid;
  if (info.width > 4096 || info.height > 4096) throw TagFailure.tooLarge;
  final decoded = decoder.decodeFrame(0);
  if (decoded == null) throw TagFailure.invalid;
  return (
    bytes: bytes,
    mime: isPng ? 'image/png' : 'image/jpeg',
    width: decoded.width,
    height: decoded.height,
    depth: decoded.bitsPerChannel * decoded.numChannels,
  );
}
