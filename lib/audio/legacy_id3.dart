import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as p;

import 'inspected_audio.dart';

// ID3v1 has no charset field. Only consider an alternative to UTF-8 when
// the file name corroborates it or a single Windows code page is plausible.
InspectedAudio? recoverId3v1(File file) {
  if (p.extension(file.path).toLowerCase() != '.mp3') {
    return null;
  }
  final handle = file.openSync();
  final Uint8List tag;
  try {
    final size = handle.lengthSync();
    if (size < 128) return null;
    handle.setPositionSync(size - 128);
    tag = handle.readSync(128);
  } finally {
    handle.closeSync();
  }
  if (tag.length != 128 ||
      ascii.decode(tag.sublist(0, 3), allowInvalid: true) != 'TAG') {
    return null;
  }
  final name = p.basenameWithoutExtension(file.path).toLowerCase();
  final fields = [
    for (final offset in [3, 33, 63])
      Uint8List.fromList(
        tag.sublist(offset, offset + 30).takeWhile((b) => b != 0).toList(),
      ),
  ];
  final known = fields.map((raw) {
    try {
      return utf8.decode(raw).trim();
    } on FormatException {
      return null;
    }
  }).toList();
  final candidates = <List<String?>>[];
  final matches = <List<String?>>[];
  for (final cp
      in Platform.isWindows ? const [936, 950, 932, 949] : const <int>[]) {
    final parts = [
      for (var i = 0; i < 3; i++) known[i] ?? _convert(fields[i], cp),
    ];
    if (parts.every((s) => s != null)) candidates.add(parts);
    if (parts.indexed.any((entry) {
      final text = entry.$2;
      if (known[entry.$1] != null || text == null || text.isEmpty) return false;
      final needle = p.basenameWithoutExtension(text).toLowerCase();
      return needle.length >= 2 && name.contains(needle);
    })) {
      matches.add(parts);
    }
  }
  final choices = matches.isNotEmpty ? matches : candidates;
  String? field(int i) {
    final options = choices.map((parts) => parts[i]).toSet();
    final value = known[i] ?? (options.length == 1 ? options.single : null);
    return value == null ||
            value.isEmpty ||
            value.contains(RegExp(r'[\x00-\x1f\x7f]'))
        ? null
        : value;
  }

  final title = field(0);
  return InspectedAudio(
    title: title ?? p.basename(file.path),
    artist: field(1),
    album: field(2),
    warnings: [
      if (title == null || (known[1] == null && field(1) == null))
        AudioInspectionWarning.unsupportedMetadata,
    ],
  );
}

final _wide = DynamicLibrary.open('kernel32.dll')
    .lookupFunction<
      Int32 Function(
        Uint32,
        Uint32,
        Pointer<Uint8>,
        Int32,
        Pointer<Utf16>,
        Int32,
      ),
      int Function(int, int, Pointer<Uint8>, int, Pointer<Utf16>, int)
    >('MultiByteToWideChar');

String? _convert(Uint8List field, int codePage) => using((arena) {
  final bytes = arena<Uint8>(field.length);
  bytes.asTypedList(field.length).setAll(0, field);
  final chars = arena<Uint16>(field.length).cast<Utf16>();
  const rejectInvalid = 8;
  final n = _wide(
    codePage,
    rejectInvalid,
    bytes,
    field.length,
    chars,
    field.length,
  );
  return n > 0 ? chars.toDartString(length: n).trim() : null;
});
