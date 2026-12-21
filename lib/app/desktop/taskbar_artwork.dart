import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:nativeapi/nativeapi.dart' as native;

import '../../audio/local_exchange.dart';
import '../../features/library/adapters/library_artwork_preview.dart';

enum TaskbarIcon {
  previous(Symbols.skip_previous_rounded),
  play(Symbols.play_arrow_rounded),
  pause(Symbols.pause_rounded),
  retry(Symbols.refresh_rounded),
  next(Symbols.skip_next_rounded),
  like(Symbols.favorite_rounded),
  liked(Symbols.favorite_rounded),
  missing(Symbols.music_note_rounded);

  const TaskbarIcon(this.symbol);

  final IconData symbol;

  /// The shell takes bitmaps. Rasterize the player's glyphs only when the
  /// system appearance changes, independently of progress and track updates.
  Future<native.Image> render(Brightness brightness) async {
    final placeholder = this == missing;
    final size = placeholder ? 192 : 48;
    final foreground = switch (this) {
      TaskbarIcon.liked => const Color(0xfffa4055),
      TaskbarIcon.missing => const Color(0xffc1c7ce),
      _ =>
        brightness == Brightness.dark
            ? const Color(0xfff7f7f7)
            : const Color(0xff202124),
    };
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    if (placeholder) canvas.drawColor(const Color(0xff303437), BlendMode.src);
    final glyph = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(symbol.codePoint),
        style: TextStyle(
          fontFamily: symbol.fontFamily,
          package: symbol.fontPackage,
          color: foreground,
          fontSize: placeholder ? 82 : 54,
          height: 1,
          fontVariations: [
            ui.FontVariation('FILL', this == like ? 0 : 1),
            const ui.FontVariation('wght', 550),
            const ui.FontVariation('opsz', 20),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    glyph.paint(
      canvas,
      Offset((size - glyph.width) / 2, (size - glyph.height) / 2),
    );
    glyph.dispose();
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(size, size);
      try {
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        final icon = bytes == null
            ? null
            : native.Image.fromBase64(
                base64Encode(Uint8List.sublistView(bytes)),
              );
        if (icon == null) throw StateError('Taskbar icon unavailable');
        return icon;
      } finally {
        image.dispose();
      }
    } finally {
      picture.dispose();
    }
  }
}

typedef TaskbarCover = ({String? path, Uint8List? embedded});

/// Send only bounded, in-memory cover data to the shell. A file-backed GDI+
/// image could keep the cache file locked while the song is playing.
Future<String?> taskbarCover(TaskbarCover source) => Isolate.run(() {
  if (source.path case final path?) {
    try {
      return base64Encode(
        readLocalBytes(path, limit: libraryArtworkPreviewMaxBytes),
      );
    } on FileSystemException {
      // A cache entry may have been evicted since the track was queued.
    } on FormatException {
      // A replaced cache file may exceed the preview budget.
    }
  }
  final bytes = source.embedded;
  if (bytes == null || bytes.isEmpty) return null;
  final preview = createLibraryArtworkPreview(
    bytes,
    bytes.first == 0x89 ? 'image/png' : 'image/jpeg',
  );
  return preview == null ? null : base64Encode(preview);
}, debugName: 'taskbar-cover');
