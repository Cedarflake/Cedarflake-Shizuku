import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';

import '../domain/song_tags.dart';
import 'tag_header.dart';

const _ids = {
  TagField.title: 'TIT2',
  TagField.artist: 'TPE1',
  TagField.albumArtist: 'TPE2',
  TagField.album: 'TALB',
  TagField.year: 'TDRC',
  TagField.genre: 'TCON',
  TagField.track: 'TRCK',
  TagField.disc: 'TPOS',
  TagField.lyrics: 'USLT',
};

typedef _Frame = ({String id, Uint8List raw});

TagHeader readId3(RandomAccessFile file) {
  final tagged = MP3Parser.hasID3v2Tag(file);
  if (ApeParser.canUserParser(file) || !tagged && MP3Parser.hasID3v1Tag(file)) {
    throw TagFailure.unsupported;
  }
  file.setPositionSync(0);
  var version = 4;
  var bytes = Uint8List(0);
  final frames = <_Frame>[];
  if (tagged) {
    final header = readExact(file, 10);
    version = header[3];
    if ((version != 3 && version != 4) || header[4] != 0 || header[5] != 0) {
      // Extended headers, unsynchronisation and footers require different offsets.
      throw TagFailure.unsupported;
    }
    final length = _syncSize(header, 6);
    file.setPositionSync(0);
    bytes = readExact(file, length + 10);
    final data = ByteData.sublistView(bytes);
    var at = 10;
    while (at < bytes.length && bytes[at] != 0) {
      if (frames.length == maxFields) throw TagFailure.tooLarge;
      if (at + 10 > bytes.length) throw TagFailure.invalid;
      final id = ascii.decoder.convert(bytes, at, at + 4);
      if (!RegExp(r'^[A-Z0-9]{4}$').hasMatch(id)) throw TagFailure.invalid;
      final size = version == 4
          ? _syncSize(bytes, at + 4)
          : data.getUint32(at + 4);
      if (size == 0 || at + 10 + size > bytes.length) throw TagFailure.invalid;
      if (data.getUint16(at + 8) != 0) throw TagFailure.unsupported;
      // Absolute offsets in these frames require a chapter-aware writer.
      if (const {'CHAP', 'CTOC', 'ASPI', 'SEEK', 'RBUF'}.contains(id)) {
        throw TagFailure.unsupported;
      }
      if (id.startsWith('T') && size > 1024 * 1024 ||
          id == 'TCON' && size > 8192) {
        throw TagFailure.tooLarge;
      }
      final end = at + 10 + size;
      frames.add((id: id, raw: Uint8List.sublistView(bytes, at, end)));
      at = end;
    }
    if (bytes.skip(at).any((b) => b != 0)) throw TagFailure.invalid;
  }
  final audio = readExact(file, 4);
  if (audio[0] != 0xff || audio[1] & 0xe6 != 0xe2) throw TagFailure.unsupported;
  file.setPositionSync(0);
  final tags = MP3Parser(fetchImage: true).parse(file);
  if (tags.samplerate == null) throw TagFailure.invalid;
  return TagHeader(
    bytes: bytes,
    fields: {
      TagField.title: tags.songName,
      TagField.artist: tags.leadPerformer,
      TagField.albumArtist: tags.bandOrOrchestra,
      TagField.album: tags.album,
      TagField.year: tags.year?.toString(),
      TagField.genre: tags.contentType,
      TagField.track: tags.trackNumber?.toString(),
      TagField.disc: tags.discNumber?.toString(),
      TagField.lyrics: tags.lyric,
    },
    pictures: tags.pictures,
    encode: (patch, image) => _write(version, frames, tags, patch, image),
  );
}

int _syncSize(Uint8List bytes, int at) {
  var value = 0;
  for (var i = at; i < at + 4; i++) {
    if (bytes[i] > 127) throw TagFailure.invalid;
    value = (value << 7) | bytes[i];
  }
  return value;
}

List<int> _syncBytes(int length) => [
  for (var shift = 21; shift >= 0; shift -= 7) (length >> shift) & 127,
];

Uint8List _write(
  int version,
  List<_Frame> frames,
  Mp3Metadata tags,
  TagPatch patch,
  TagArtwork? image,
) {
  final body = BytesBuilder(copy: false);
  final v4 = version == 4;
  final edits = {
    for (final field in patch.values.keys)
      field == TagField.year && !v4 ? 'TYER' : _ids[field]!: field,
  };
  void add(String id, Uint8List payload) {
    body
      ..add(ascii.encode(id))
      ..add(v4 ? _syncBytes(payload.length) : uint32(payload.length))
      ..add(const [0, 0])
      ..add(payload);
  }

  var pictureIndex = 0;
  var lyricCount = 0;
  var pictureEncoding = 0;
  List<int> description = const [0];
  List<int> language = ascii.encode('und');
  var lyricDescription = '';
  final cover = coverIndex(tags.pictures);
  for (final frame in frames) {
    final id = frame.id;
    if (id == 'APIC' &&
        pictureIndex++ == cover &&
        (image != null || patch.removeArtwork)) {
      pictureEncoding = frame.raw[10];
      final start = frame.raw.indexOf(0, 11) + 2;
      final end = frame.raw.length - tags.pictures[cover].bytes.length;
      description = Uint8List.sublistView(frame.raw, start, end);
      continue;
    }
    if (id == 'USLT' && patch.values.containsKey(TagField.lyrics)) {
      final descriptor = tags.lyricDescription;
      if (++lyricCount > 1 || descriptor == null) throw TagFailure.unsupported;
      lyricDescription = descriptor;
      language = frame.raw.sublist(11, 14);
    }
    if (id == 'TDRC' && v4 && patch.values[TagField.year] != null) {
      final updated = _updateDate(frame.raw, patch.values[TagField.year]!);
      if (updated != null) {
        edits.remove(id);
        body.add(updated);
        continue;
      }
    }
    if (edits.containsKey(id)) continue;
    if (patch.values.containsKey(TagField.year) &&
        const {'TDRC', 'TYER', 'TRDA'}.contains(id)) {
      continue;
    }
    body.add(frame.raw);
  }
  for (final edit in edits.entries) {
    final field = edit.value;
    var value = patch.values[field];
    if (value == null) continue;
    final total = switch (field) {
      TagField.track => tags.trackTotal,
      TagField.disc => tags.totalDics,
      _ => null,
    };
    if (total != null) value = '$value/$total';
    final data = BytesBuilder(copy: false)..addByte(v4 ? 3 : 1);
    if (field == TagField.lyrics) {
      data
        ..add(language)
        ..add(v4 ? utf8.encode(lyricDescription) : _utf16(lyricDescription))
        ..add(v4 ? const [0] : const [0, 0]);
    }
    data.add(v4 ? utf8.encode(value) : _utf16(value));
    add(edit.key, data.takeBytes());
  }
  if (image != null) {
    add(
      'APIC',
      (BytesBuilder(copy: false)
            ..addByte(pictureEncoding)
            ..add(ascii.encode(image.mime))
            ..add(const [0, 3])
            ..add(description)
            ..add(image.bytes))
          .takeBytes(),
    );
  }
  if (body.isEmpty) body.add(Uint8List(16));
  if (body.length + 10 > maxTagBytes) throw TagFailure.tooLarge;
  return (BytesBuilder(copy: false)
        ..add([73, 68, 51, version, 0, 0])
        ..add(_syncBytes(body.length))
        ..add(body.takeBytes()))
      .takeBytes();
}

Uint8List _utf16(String value) {
  final data = ByteData(2 + 2 * value.length)
    ..setUint16(0, 0xfeff, Endian.little);
  for (var i = 0; i < value.length; i++) {
    data.setUint16(2 + 2 * i, value.codeUnitAt(i), Endian.little);
  }
  return data.buffer.asUint8List();
}

// Preserve month, day and recording time when only the year changes.
Uint8List? _updateDate(Uint8List frame, String year) {
  final wide = frame[10] == 1 || frame[10] == 2;
  var start = 11;
  if (frame[10] == 1) {
    start += 2;
    if (frame[11] == 254) start++;
  } else if (frame[10] == 2) {
    start++;
  }
  final step = wide ? 2 : 1;
  if (frame.length <= start + step * 4) return null;
  final output = Uint8List.fromList(frame);
  for (var i = 0; i < 4; i++) {
    final index = start + step * i;
    if (frame[index] < 48 || frame[index] > 57) return null;
    output[index] = year.codeUnitAt(i);
  }
  return output;
}
