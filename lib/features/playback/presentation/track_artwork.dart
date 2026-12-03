import 'dart:io';

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

class TrackArtwork extends StatelessWidget {
  const TrackArtwork({required this.path, required this.size, super.key});
  final String? path;
  final double size;

  @override
  Widget build(BuildContext context) {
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
          child: path == null
              ? fallback
              : Image.file(
                  File(path!),
                  fit: BoxFit.cover,
                  cacheWidth: (size * MediaQuery.devicePixelRatioOf(context))
                      .ceil()
                      .clamp(64, 1024),
                  errorBuilder: (_, _, _) => fallback,
                ),
        ),
      ),
    );
  }
}
