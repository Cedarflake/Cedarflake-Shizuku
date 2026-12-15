import 'dart:io';
import 'dart:typed_data';

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../application/library_controller.dart';
import '../application/library_gateway.dart';
import '../domain/library_snapshot.dart';
import '../domain/personal_library.dart';
import '../domain/personal_lists.dart';
import 'browse_motion.dart';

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
    final data = bytes;
    final file = path;
    final provider = data != null
        ? MemoryImage(data)
        : file != null
        ? FileImage(File(file))
        : null;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: AspectRatio(
        aspectRatio: 1,
        child: provider == null
            ? fallback
            : Image(
                image: ResizeImage.resizeIfNeeded(
                  cacheWidth,
                  null,
                  provider as ImageProvider,
                ),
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
    this.radius = 14,
    super.key,
  });
  final LibraryController library;
  final Playlist? playlist;
  final List<TrackSummary> tracks;
  final Uint8List? replacement;
  final bool reset;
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
    _custom = list != null && list.customCover ? _readCover(list) : null;
  }

  Future<Uint8List?> _readCover(Playlist list) async {
    try {
      return await widget.library.collections.playlistCover(
        list.id,
        list.revision,
      );
    } on LibraryFailure {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.replacement != null) {
      return CollectionArtwork(
        bytes: widget.replacement,
        radius: widget.radius,
      );
    }
    if (_custom != null && !widget.reset) {
      return FutureBuilder<Uint8List?>(
        future: _custom,
        builder: (context, snapshot) =>
            CollectionArtwork(bytes: snapshot.data, radius: widget.radius),
      );
    }
    final covers = PersonalLists.covers(widget.tracks, limit: 4);
    if (covers.length < 4) {
      return CollectionArtwork(
        path: covers.firstOrNull?.artworkPath,
        radius: widget.radius,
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

class AlbumPicker extends StatefulWidget {
  const AlbumPicker({
    required this.library,
    required this.onSelect,
    required this.onBack,
    this.tracks = const [],
    super.key,
  });
  final LibraryController library;
  final List<TrackSummary> tracks;
  final ValueChanged<Uint8List> onSelect;
  final VoidCallback onBack;

  @override
  State<AlbumPicker> createState() => _AlbumPickerState();
}

class _AlbumPickerState extends State<AlbumPicker> {
  bool _loading = false;
  bool _error = false;

  Future<void> _select(TrackSummary song) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      final bytes = await widget.library.files!.albumCover(song);
      if (mounted) widget.onSelect(bytes);
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final tabbed = widget.tracks.isNotEmpty;
    final picker = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: s.goBack,
              onPressed: widget.onBack,
              icon: const Icon(Symbols.arrow_back_rounded),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                s.coverPick,
                style: Theme.of(context).textTheme.titleLarge,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        if (tabbed)
          TabBar(
            tabs: [
              Tab(text: s.coverFromPlaylist),
              Tab(text: s.allAlbums),
            ],
          ),
        if (_error)
          Text(
            s.coverLoadError,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (_loading) const LinearProgressIndicator(),
        Flexible(
          child: SizedBox(
            height: 340,
            child: tabbed
                ? TabBarView(
                    physics: const NeverScrollableScrollPhysics(),
                    children: [
                      Builder(
                        builder: (context) => _covers(context, widget.tracks),
                      ),
                      Builder(
                        builder: (context) =>
                            _covers(context, widget.library.snapshot.tracks),
                      ),
                    ],
                  )
                : _covers(context, widget.library.snapshot.tracks),
          ),
        ),
      ],
    );
    return tabbed
        ? DefaultTabController(
            length: 2,
            animationDuration: reduceBrowseMotion(context)
                ? Duration.zero
                : null,
            child: picker,
          )
        : picker;
  }

  Widget _covers(BuildContext context, List<TrackSummary> tracks) {
    final s = AppLocalizations.of(context);
    final covers = PersonalLists.covers(tracks);
    return covers.isEmpty
        ? Center(child: Text(s.noArtwork))
        : GridView.builder(
            padding: const EdgeInsets.symmetric(vertical: 14),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 124,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
            ),
            itemCount: covers.length,
            itemBuilder: (context, index) {
              final song = covers[index];
              return Tooltip(
                message: song.album ?? song.title,
                child: InkWell(
                  key: ValueKey('album-art-${song.id}'),
                  borderRadius: BorderRadius.circular(12),
                  onTap: _loading ? null : () => _select(song),
                  child: CollectionArtwork(path: song.artworkPath),
                ),
              );
            },
          );
  }
}
