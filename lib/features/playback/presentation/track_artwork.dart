import 'dart:io';
import 'dart:typed_data';

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

class TrackArtwork extends StatelessWidget {
  const TrackArtwork({
    required this.path,
    required this.size,
    this.bytes,
    super.key,
  });
  final String? path;
  final double size;
  final Uint8List? bytes;

  @override
  Widget build(BuildContext context) {
    final provider = trackArtworkProvider(path: path, bytes: bytes);
    final colors = Theme.of(context).colorScheme;
    final fallback = ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Center(
        child: Icon(
          Symbols.music_note_rounded,
          size: size * 0.45,
          color: colors.onSurfaceVariant,
        ),
      ),
    );
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(size > 100 ? 24 : 10),
        child: SizedBox.square(
          dimension: size,
          child: provider == null
              ? fallback
              : Image(
                  image: ResizeImage.resizeIfNeeded(
                    (size * MediaQuery.devicePixelRatioOf(context))
                        .ceil()
                        .clamp(64, 1024),
                    null,
                    provider,
                  ),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => fallback,
                ),
        ),
      ),
    );
  }
}

ImageProvider? trackArtworkProvider({String? path, Uint8List? bytes}) =>
    path != null
    ? FileImage(File(path))
    : bytes != null
    ? MemoryImage(bytes)
    : null;
