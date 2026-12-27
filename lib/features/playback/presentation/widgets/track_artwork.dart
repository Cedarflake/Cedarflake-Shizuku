import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/afterglow.dart';
import '../../../../app/presentation/artwork_provider.dart';
import '../../../../app/presentation/shizuku_icon.dart';
import '../motion/track_change_transition.dart';

class TrackArtwork extends StatefulWidget {
  const TrackArtwork({
    required this.path,
    required this.size,
    this.bytes,
    this.cornerRadius,
    this.decodeSize,
    this.loading = false,
    super.key,
  });
  final String? path;
  final double size;
  final Uint8List? bytes;
  final double? cornerRadius;
  final bool loading;

  /// Logical decode size, independent of an animated display size.
  final double? decodeSize;

  static const thumbnailRadius = 12.0;

  // Leave room for downsampling fine detail in the two small current-track views.
  static const thumbnailScale = 2.0;

  static ImageProvider coverProvider(ImageProvider source, int pixels) =>
      _CoverImage(source, pixels);

  double get _cornerRadius =>
      cornerRadius ?? (size > 100 ? 24 : thumbnailRadius);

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
          loading: larger.loading,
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
  State<TrackArtwork> createState() => _TrackArtworkState();
}

class _TrackArtworkState extends State<TrackArtwork> {
  DisposableBuildContext<_TrackArtworkState>? _imageContext;
  ImageProvider? _requested;
  String? _requestedPath;
  ImageProvider? _displayed;
  ImageStream? _pendingStream;
  ImageStreamListener? _pendingListener;
  int _pixels = 0;
  int _revision = 0;
  bool _hasPresented = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _select();
  }

  @override
  void didUpdateWidget(TrackArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    _select();
  }

  void _select() {
    final provider = artworkProvider(path: widget.path, bytes: widget.bytes);
    final pixels =
        ((widget.decodeSize ?? widget.size) *
                MediaQuery.devicePixelRatioOf(context))
            .ceil()
            .clamp(64, 1024);
    if (provider == _requested &&
        widget.path == _requestedPath &&
        pixels == _pixels) {
      if (provider == null && !widget.loading) _present(null);
      return;
    }
    _revision++;
    _stopListening();
    _requested = provider;
    _requestedPath = widget.path;
    _pixels = pixels;
    if (provider == null) {
      if (!widget.loading) _present(null);
      return;
    }
    _resolve(
      provider,
      fallback: widget.bytes != null && widget.path != null
          ? artworkFile(widget.path!)
          : null,
    );
  }

  void _resolve(ImageProvider provider, {ImageProvider? fallback}) {
    final revision = _revision;
    final image = TrackArtwork.coverProvider(provider, _pixels);
    final stream = ScrollAwareImageProvider(
      context: _imageContext ??= DisposableBuildContext(this),
      imageProvider: image,
    ).resolve(createLocalImageConfiguration(context));
    var ready = false;
    final listener = ImageStreamListener(
      (info, _) {
        info.dispose();
        if (!mounted || revision != _revision || ready) return;
        ready = true;
        _present(image);
        // Keep the decoded frame live until Image subscribes during the build.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (identical(_pendingStream, stream)) _stopListening();
        });
      },
      onError: (Object error, StackTrace? stack) {
        if (!mounted || revision != _revision || ready) return;
        _stopListening();
        if (fallback != null) {
          _resolve(fallback);
        } else {
          _present(null);
        }
      },
    );
    _pendingStream = stream;
    _pendingListener = listener;
    stream.addListener(listener);
  }

  void _present(ImageProvider? image) {
    if (_displayed == image && _hasPresented) return;
    setState(() {
      _hasPresented = true;
      _displayed = image;
    });
  }

  void _stopListening() {
    final stream = _pendingStream;
    final listener = _pendingListener;
    _pendingStream = null;
    _pendingListener = null;
    if (stream != null && listener != null) stream.removeListener(listener);
  }

  @override
  void dispose() {
    _revision++;
    _stopListening();
    _imageContext?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final displayed = _displayed;
    final colors = Theme.of(context).colorScheme;
    final fallback = widget.size < 70
        ? ColoredBox(
            color: colors.surfaceContainerHighest,
            child: Center(
              child: Icon(
                Symbols.music_note_rounded,
                size: widget.size * .45,
                color: colors.onSurfaceVariant,
              ),
            ),
          )
        : DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [colors.secondaryContainer, colors.surfaceContainer],
              ),
            ),
            child: Center(
              child: FractionallySizedBox(
                widthFactor: .84,
                heightFactor: .84,
                child: CustomPaint(
                  painter: RecordGrooves(
                    surface: Color.alphaBlend(
                      colors.primary.withValues(alpha: .09),
                      colors.surfaceContainer,
                    ),
                    lines: colors.onSurface.withValues(alpha: .12),
                  ),
                  child: Center(
                    child: FractionallySizedBox(
                      widthFactor: .40,
                      heightFactor: .40,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: colors.surfaceContainer,
                        ),
                        child: Center(
                          child: ShizukuIcon(
                            size: widget.size * .21,
                            color: colors.primary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget._cornerRadius),
        child: SizedBox.square(
          dimension: widget.size,
          child: TrackChangeTransition(
            // Initial decoding does not add a fade over the route's Hero flight.
            key: ValueKey(_hasPresented),
            identity: _displayed,
            overlay: true,
            child: SizedBox.expand(
              child: displayed == null
                  ? fallback
                  : Image(
                      image: displayed,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => fallback,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

typedef _CoverKey = ({Object source, int coverPixels});

// Flutter 3.50 has no ResizeImagePolicy.cover. Let the original provider load
// the bytes, and size the short edge for the square crop before decoding.
class _CoverImage extends ImageProvider<_CoverKey> {
  const _CoverImage(this.source, this.pixels);

  final ImageProvider source;
  final int pixels;

  @override
  Future<_CoverKey> obtainKey(ImageConfiguration configuration) => source
      .obtainKey(configuration)
      .then((key) => (source: key, coverPixels: pixels));

  @override
  ImageStreamCompleter loadImage(_CoverKey key, ImageDecoderCallback decode) {
    final stream = source.loadImage(key.source, (buffer, {getTargetSize}) {
      assert(getTargetSize == null);
      return decode(buffer, getTargetSize: _targetSize);
    });
    // A failure must evict the resized key as well as the underlying source.
    stream.addEphemeralErrorListener((_, _) {
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(key));
    });
    return stream;
  }

  ui.TargetImageSize _targetSize(int width, int height) {
    if (width <= pixels || height <= pixels) return const ui.TargetImageSize();
    final short = width < height ? width : height;
    int scaled(int side) => (side * pixels + short - 1) ~/ short;
    return ui.TargetImageSize(width: scaled(width), height: scaled(height));
  }

  @override
  bool operator ==(Object other) =>
      other is _CoverImage && other.source == source && other.pixels == pixels;

  @override
  int get hashCode => Object.hash(source, pixels);
}
