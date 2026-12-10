import 'dart:io';
import 'dart:typed_data';

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

class TrackArtwork extends StatelessWidget {
  const TrackArtwork({
    required this.path,
    required this.size,
    this.bytes,
    this.cornerRadius,
    this.decodeSize,
    super.key,
  });
  final String? path;
  final double size;
  final Uint8List? bytes;
  final double? cornerRadius;

  /// Logical decode size, independent of an animated display size.
  final double? decodeSize;

  double get _cornerRadius => cornerRadius ?? (size > 100 ? 24 : 10);

  static Widget buildHeroFlight(
    BuildContext flightContext,
    Animation<double> animation,
    HeroFlightDirection direction,
    BuildContext fromContext,
    BuildContext toContext,
  ) {
    final from = (fromContext.widget as Hero).child as TrackArtwork;
    final to = (toContext.widget as Hero).child as TrackArtwork;
    double radius(BuildContext context, TrackArtwork artwork) {
      final box = context.findRenderObject()! as RenderBox;
      return artwork._cornerRadius *
          box.getTransformTo(null).getMaxScaleOnAxis();
    }

    final fromRadius = radius(fromContext, from);
    final toRadius = radius(toContext, to);
    final radiusTween = Tween<double>(
      begin: direction == HeroFlightDirection.push ? fromRadius : toRadius,
      end: direction == HeroFlightDirection.push ? toRadius : fromRadius,
    );
    final larger = from.size >= to.size ? from : to;
    return AnimatedBuilder(
      animation: animation,
      child: FittedBox(
        fit: BoxFit.cover,
        child: TrackArtwork(
          path: larger.path,
          bytes: larger.bytes,
          size: larger.size,
          decodeSize: larger.decodeSize,
          cornerRadius: 0,
        ),
      ),
      builder: (context, child) => ClipRRect(
        borderRadius: BorderRadius.circular(radiusTween.evaluate(animation)),
        child: child,
      ),
    );
  }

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
    final pixels =
        ((decodeSize ?? size) * MediaQuery.devicePixelRatioOf(context))
            .ceil()
            .clamp(64, 1024);
    Widget picture(ImageProvider image, {bool original = false}) => Image(
      image: ResizeImage.resizeIfNeeded(pixels, null, image),
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) =>
          original && path != null ? picture(FileImage(File(path!))) : fallback,
    );
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(_cornerRadius),
        child: SizedBox.square(
          dimension: size,
          child: provider == null
              ? fallback
              : picture(provider, original: bytes != null),
        ),
      ),
    );
  }
}

ImageProvider? trackArtworkProvider({String? path, Uint8List? bytes}) =>
    bytes != null
    ? MemoryImage(bytes)
    : path != null
    ? FileImage(File(path))
    : null;
