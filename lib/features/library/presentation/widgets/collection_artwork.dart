import 'dart:typed_data';

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/artwork_provider.dart';
import '../../application/library_controller.dart';
import '../../domain/library_snapshot.dart';
import '../../domain/personal_library.dart';
import '../../domain/personal_lists.dart';

class CollectionArtwork extends StatelessWidget {
  const CollectionArtwork({
    this.path,
    this.bytes,
    this.placeholder = Symbols.music_note_rounded,
    this.radius = 12,
    this.cacheWidth = 320,
    super.key,
  });
  final String? path;
  final Uint8List? bytes;
  final IconData placeholder;
  final double radius;
  final int cacheWidth;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final fallback = ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Center(
        child: FractionallySizedBox(
          widthFactor: .43,
          heightFactor: .43,
          child: FittedBox(
            child: Icon(placeholder, color: colors.onSurfaceVariant),
          ),
        ),
      ),
    );
    final provider = artworkProvider(path: path, bytes: bytes);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: AspectRatio(
        aspectRatio: 1,
        child: provider == null
            ? fallback
            : Image(
                image: ResizeImage.resizeIfNeeded(cacheWidth, null, provider),
                fit: BoxFit.cover,
                frameBuilder: (_, child, frame, _) =>
                    frame == null ? fallback : child,
                errorBuilder: (_, _, _) => fallback,
              ),
      ),
    );
  }
}

class PlaylistArtwork extends StatefulWidget {
  const PlaylistArtwork({
    required this.library,
    required this.tracks,
    this.playlist,
    this.replacement,
    this.reset = false,
    this.cassetteBuilder,
    this.radius = 14,
    super.key,
  });
  final LibraryController library;
  final Playlist? playlist;
  final List<TrackSummary> tracks;
  final Uint8List? replacement;
  final bool reset;

  /// Build the cassette around the resolved face. A Hero can then carry the
  /// existing image without starting another custom-cover read in the overlay.
  final Widget Function(Widget face)? cassetteBuilder;
  final double radius;

  @override
  State<PlaylistArtwork> createState() => _PlaylistArtworkState();
}

class _PlaylistArtworkState extends State<PlaylistArtwork> {
  Future<Uint8List?>? _custom;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(PlaylistArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playlist?.id != widget.playlist?.id ||
        oldWidget.playlist?.revision != widget.playlist?.revision ||
        oldWidget.library != widget.library) {
      _load();
    }
  }

  void _load() {
    final list = widget.playlist;
    _custom = list != null && list.customCover
        ? widget.library.collections.playlistCover(list)
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final cassette = widget.cassetteBuilder;
    Widget present(Widget face) => cassette?.call(face) ?? face;
    if (widget.replacement != null) {
      return present(
        CollectionArtwork(bytes: widget.replacement, radius: widget.radius),
      );
    }
    if (_custom != null && !widget.reset) {
      return FutureBuilder<Uint8List?>(
        key: ValueKey(widget.playlist?.id),
        future: _custom,
        builder: (context, snapshot) => present(
          cassette != null && !snapshot.hasData
              ? const SizedBox.expand()
              : CollectionArtwork(bytes: snapshot.data, radius: widget.radius),
        ),
      );
    }
    final covers = PersonalLists.covers(widget.tracks, limit: 4);
    if (cassette != null && covers.isEmpty) {
      return cassette(const SizedBox.expand());
    }
    if (covers.length < 4) {
      return present(
        CollectionArtwork(
          path: covers.firstOrNull?.artworkPath,
          radius: widget.radius,
        ),
      );
    }
    if (cassette != null) {
      return cassette(
        Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final track in covers)
              Expanded(
                child: CollectionArtwork(
                  path: track.artworkPath,
                  radius: 0,
                  cacheWidth: 180,
                ),
              ),
          ],
        ),
      );
    }
    return CoverMosaic(
      radius: widget.radius,
      paths: [for (final track in covers) track.artworkPath!],
    );
  }
}

class CoverMosaic extends StatelessWidget {
  const CoverMosaic({
    required this.paths,
    required this.radius,
    this.placeholder,
    super.key,
  });

  final List<String> paths;
  final double radius;
  final IconData Function(int index)? placeholder;

  @override
  Widget build(BuildContext context) {
    final gap = placeholder == null ? 0.0 : 1.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: AspectRatio(
        aspectRatio: 1,
        child: Column(
          spacing: gap,
          children: [
            for (final start in [0, 2])
              Expanded(
                child: Row(
                  spacing: gap,
                  children: [
                    for (final index in [start, start + 1])
                      Expanded(
                        child: CollectionArtwork(
                          path: paths.elementAtOrNull(index),
                          placeholder:
                              placeholder?.call(index) ??
                              Symbols.music_note_rounded,
                          radius: 0,
                          cacheWidth: 180,
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
