import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';

import '../domain/song_tags.dart';
import 'tag_header.dart';

const _keys = {
  TagField.title: 'TITLE',
  TagField.artist: 'ARTIST',
  TagField.albumArtist: 'ALBUMARTIST',
  TagField.album: 'ALBUM',
  TagField.year: 'DATE',
  TagField.genre: 'GENRE',
  TagField.track: 'TRACKNUMBER',
  TagField.disc: 'DISCNUMBER',
  TagField.lyrics: 'LYRICS',
};

final _fields = {
  for (final e in _keys.entries) e.value: e.key,
  'ALBUM_ARTIST': TagField.albumArtist,
  'ITUNES_CDDB_TRACKNUMBER': TagField.track,
};

typedef _Block = ({int type, Uint8List data});
typedef _Comment = ({TagField? field, Uint8List bytes});

TagHeader readFlac(RandomAccessFile file) {
  if (!FlacParser.canUserParser(file)) throw TagFailure.unsupported;
  final blocks = <_Block>[];
  _Comments? comments;
  while (true) {
    final header = readExact(file, 4);
    final type = header[0] & 127;
    final length = ByteData.sublistView(header).getUint32(0) & 0xffffff;
    if (file.positionSync() + length > maxTagBytes ||
        blocks.length >= maxFields) {
      throw TagFailure.tooLarge;
    }
    if ((type == 0) != blocks.isEmpty ||
        type == 0 && length != 34 ||
        type == 127) {
      throw TagFailure.invalid;
    }
    final data = readExact(file, length);
    if (type == 4) {
      if (comments != null) throw TagFailure.invalid;
      comments = _Comments.read(data);
    }
    if (type == 6) _checkPicture(data);
    blocks.add((type: type, data: data));
    if (header[0] & 128 != 0) break;
  }
  final length = file.positionSync();
  final frame = readExact(file, 4);
  if (frame[0] != 255 || frame[1] & 254 != 248) throw TagFailure.invalid;
  file.setPositionSync(0);
  final prefix = readExact(file, length);
  file.setPositionSync(0);
  final tags = FlacParser(fetchImage: true).parse(file);
  return TagHeader(
    bytes: prefix,
    fields: {
      TagField.title: tags.title.firstOrNull,
      TagField.artist: tags.artist.join('; '),
      TagField.albumArtist: tags.albumArtist.join('; '),
      TagField.album: tags.album.firstOrNull,
      TagField.year: tags.date.firstOrNull?.year.toString(),
      TagField.genre: tags.genres.join('; '),
      TagField.track: tags.trackNumber.firstOrNull?.toString(),
      TagField.disc: tags.discNumber?.toString(),
      TagField.lyrics: tags.lyric,
    },
    pictures: tags.pictures,
    encode: (patch, image) {
      final output = <_Block>[];
      final cover = coverIndex(tags.pictures);
      var picture = 0;
      var description = uint32(0);
      for (final block in blocks) {
        if (block.type == 6 &&
            picture++ == cover &&
            (image != null || patch.removeArtwork)) {
          final data = ByteData.sublistView(block.data);
          final offset = 8 + data.getUint32(4);
          description = Uint8List.sublistView(
            block.data,
            offset,
            offset + 4 + data.getUint32(offset),
          );
          continue;
        }
        if (block.type == 4 && patch.values.isNotEmpty) continue;
        output.add(block);
      }
      if (patch.values.isNotEmpty) {
        final original = comments ?? _Comments(uint32(0), const []);
        output.add((type: 4, data: original.edit(patch.values)));
      }
      if (image != null) {
        output.add((type: 6, data: _pictureBytes(image, description)));
      }
      final bytes = BytesBuilder(copy: false)..add(ascii.encode('fLaC'));
      for (final (i, block) in output.indexed) {
        final length = block.data.length;
        if (length > 0xffffff || bytes.length + length + 4 > maxTagBytes) {
          throw TagFailure.tooLarge;
        }
        final type = block.type | (i == output.length - 1 ? 128 : 0);
        bytes
          ..add(uint32(type << 24 | length))
          ..add(block.data);
      }
      return bytes.takeBytes();
    },
  );
}

class _Comments {
  _Comments(this.vendor, this.entries);
  final Uint8List vendor;
  final List<_Comment> entries;

  factory _Comments.read(Uint8List block) {
    final data = ByteData.sublistView(block);
    final start = data.getUint32(0, Endian.little) + 4;
    final count = data.getUint32(start, Endian.little);
    if (count > maxFields) throw TagFailure.tooLarge;
    final entries = <_Comment>[];
    var at = start + 4;
    for (var i = 0; i < count; i++) {
      final length = data.getUint32(at, Endian.little);
      at += 4;
      final raw = Uint8List.sublistView(block, at, at + length);
      final delimiter = raw.indexOf(61);
      if (delimiter <= 0) throw TagFailure.invalid;
      final key = ascii.decoder.convert(raw, 0, delimiter).toUpperCase();
      if (key == 'METADATA_BLOCK_PICTURE') throw TagFailure.unsupported;
      entries.add((field: _fields[key], bytes: raw));
      at += length;
    }
    if (at != block.length) throw TagFailure.invalid;
    return _Comments(Uint8List.sublistView(block, 0, start), entries);
  }

  Uint8List edit(Map<TagField, String?> edits) {
    final kept = <Uint8List>[];
    final suffixes = <TagField, String>{};
    for (final entry in entries) {
      final field = entry.field;
      if (field == null || !edits.containsKey(field)) {
        kept.add(entry.bytes);
      } else if (field == TagField.track ||
          field == TagField.disc ||
          field == TagField.year) {
        // A single stored value may also include the total or the rest of a date.
        final suffix = RegExp(r'^\w+=[0-9]+([/-].+)$')
            .firstMatch(utf8.decode(entry.bytes));
        if (suffix != null) suffixes[field] = suffix[1]!;
      }
    }
    for (final edit in edits.entries) {
      if (edit.value == null) continue;
      kept.add(
        utf8.encode(
          '${_keys[edit.key]}=${edit.value}${suffixes[edit.key] ?? ''}',
        ),
      );
    }
    final output = BytesBuilder(copy: false)
      ..add(vendor)
      ..add(uint32(kept.length, Endian.little));
    for (final value in kept) {
      output
        ..add(uint32(value.length, Endian.little))
        ..add(value);
    }
    return output.takeBytes();
  }
}

// Validate nested lengths against the picture block, not the audio file.
void _checkPicture(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  final description = 8 + data.getUint32(4);
  final length = description + 20 + data.getUint32(description);
  if (length + 4 + data.getUint32(length) != bytes.length) {
    throw TagFailure.invalid;
  }
}

Uint8List _pictureBytes(TagArtwork image, Uint8List description) =>
    (BytesBuilder(copy: false)
          ..add(uint32(3))
          ..add(uint32(image.mime.length))
          ..add(ascii.encode(image.mime))
          ..add(description)
          ..add(uint32(image.width))
          ..add(uint32(image.height))
          ..add(uint32(image.depth))
          ..add(uint32(0))
          ..add(uint32(image.bytes.length))
          ..add(image.bytes))
        .takeBytes();
