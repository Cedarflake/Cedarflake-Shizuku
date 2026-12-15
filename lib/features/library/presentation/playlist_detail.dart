import 'dart:ui' show lerpDouble;

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/action_menu_button.dart';
import '../../../app/presentation/scroll_tooltip_dismissal.dart';
import '../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../app/presentation/track_list_physics.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/library_browse.dart';
import '../domain/library_snapshot.dart';
import '../domain/personal_library.dart';
import 'browse_motion.dart';
import 'collection_artwork.dart';
import 'library_empty_state.dart';
import 'library_songs_view.dart';
import 'personal_songs.dart';
import 'playlist_actions.dart';
import 'playlist_editor.dart';
import 'playlist_scroll.dart';
import 'song_actions.dart';
import 'song_selection.dart';
import 'song_tile.dart';

class PlaylistDetail extends StatefulWidget {
  const PlaylistDetail({
    required this.playlist,
    required this.onBack,
    super.key,
  });
  final Playlist playlist;
  final VoidCallback onBack;
  @override
  State<PlaylistDetail> createState() => _PlaylistDetailState();
}

class _PlaylistDetailState extends State<PlaylistDetail> {
  final _locator = LibrarySongLocator(
    pinnedExtent: PlaylistScrollPhysics.collapsed,
  );
  List<int>? _pending;
  Playlist? _dragged;

  @override
  void didUpdateWidget(PlaylistDetail previous) {
    super.didUpdateWidget(previous);
    if (widget.playlist.revision != previous.playlist.revision) _pending = null;
  }

  Future<void> _arrange(List<int> order) async {
    if (_pending != null) return;
    final list = widget.playlist;
    setState(() => _pending = order);
    final result = await SongActions.of(context)
        .change(context, ArrangePlaylist(list, order));
    if (mounted && result == null && _pending == order) {
      setState(() => _pending = null);
    }
  }

  void _reorder(int from, int to) {
    // Accessibility move actions do not start a pointer drag.
    final original = _dragged ?? widget.playlist;
    _dragged = null;
    if (original.revision != widget.playlist.revision || from == to) {
      return;
    }
    final order = original.trackIds.toList();
    order.insert(to, order.removeAt(from));
    _arrange(order);
  }

  void _remove(List<TrackSummary> songs) {
    final ids = songs.map((t) => t.id).toSet();
    _arrange(
      widget.playlist.trackIds.where((id) => !ids.contains(id)).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final actions = SongActions.of(context);
    final s = AppLocalizations.of(context);
    final data = widget.playlist;
    final tracks = actions.library.lists.ordered(_pending ?? data.trackIds);
    final results = LibraryResults(songs: tracks);
    final colors = Theme.of(context).colorScheme;
    _locator.select(tracks, actions.current);
    final header = _PlaylistHeader(
      list: data,
      tracks: tracks,
      artwork: Hero(
        tag: ('playlist', data.id),
        curve: Curves.easeInOutCubicEmphasized,
        child: PlaylistArtwork(
          library: actions.library,
          playlist: data,
          tracks: tracks,
        ),
      ),
      onBack: widget.onBack,
      locator: _locator.button(const ValueKey('playlist-locate')),
      duration: tracks.fold(0, (sum, t) => sum + (t.durationMs ?? 0)),
    );

    return SongSelection(
      tracks: tracks,
      remove: _remove,
      builder: (selection, toolbar) => ScrollTooltipDismissal(
        child: _locator.observe(
          CustomScrollView(
            controller: _locator.scroll,
            key: PageStorageKey(('playlist', data.id)),
            physics: PlaylistScrollPhysics(),
            scrollCacheExtent: TrackListPhysics.cacheExtent,
            slivers: [
              SliverPersistentHeader(
                pinned: true,
                delegate: toolbar == null ? header : _ToolbarHeader(toolbar),
              ),
              if (tracks.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: LibraryEmptyState(
                    icon: Symbols.queue_music_rounded,
                    title: s.emptyPlaylist,
                    description: s.emptyPlaylistHint,
                  ),
                )
              else
                SliverPadding(
                  padding: ShizukuScrollBehavior.contentPadding(
                    horizontal: 12,
                    top: 8,
                    bottom: 16,
                  ),
                  sliver: SliverReorderableList(
                    key: _locator.rows,
                    prototypeItem: SongTile.prototype(compact: true),
                    itemCount: tracks.length,
                    onReorderStart: (_) => _dragged = data,
                    onReorderItem: _reorder,
                    dragBoundaryProvider: playlistDragBoundary,
                    proxyDecorator: (child, _, animation) => actions.wrap(
                      Material(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        clipBehavior: Clip.antiAlias,
                        elevation: 4,
                        color: colors.surfaceContainerHighest,
                        child: child,
                      ),
                    ),
                    itemBuilder: (context, index) {
                      final track = tracks[index];
                      return SongTile(
                        key: ValueKey(track.id),
                        track: track,
                        index: index,
                        selection: selection,
                        compact: true,
                        playTrack: (track) => actions.play?.call(
                          results.select(track, origin: data.name),
                        ),
                        drag: selection.active
                            ? null
                            : ReorderableDragStartListener(
                                key: ValueKey('playlist-drag-${track.id}'),
                                enabled: _pending == null,
                                index: index,
                                child: MouseRegion(
                                  cursor: SystemMouseCursors.grab,
                                  child: Tooltip(
                                    message: s.sortByDrag,
                                    child: const SizedBox.square(
                                      dimension: 40,
                                      child: Icon(
                                        Symbols.drag_indicator_rounded,
                                        size: 20,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _locator.dispose();
    super.dispose();
  }
}

class _ToolbarHeader extends SliverPersistentHeaderDelegate {
  _ToolbarHeader(this.bar);
  final Widget bar;
  @override
  double get minExtent => PlaylistScrollPhysics.selection;
  @override
  double get maxExtent => PlaylistScrollPhysics.selection;
  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => BrowseSwap(identity: true, child: bar);
  @override
  bool shouldRebuild(_ToolbarHeader oldDelegate) => bar != oldDelegate.bar;
}

class _PlaylistHeader extends SliverPersistentHeaderDelegate {
  _PlaylistHeader({
    required this.list,
    required this.tracks,
    required this.onBack,
    required this.artwork,
    required this.duration,
    required this.locator,
  });
  final Playlist list;
  final List<TrackSummary> tracks;
  final VoidCallback onBack;
  final int duration;
  final Widget artwork;
  final Widget locator;

  @override
  double get minExtent => PlaylistScrollPhysics.collapsed;
  @override
  double get maxExtent => PlaylistScrollPhysics.expanded;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final actions = SongActions.of(context);
    final s = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final progress = (shrinkOffset / (maxExtent - minExtent)).clamp(0.0, 1.0);
    final side = lerpDouble(96, 40, progress)!;
    final font = lerpDouble(26, 17, progress)!;
    final scale = MediaQuery.textScalerOf(context);
    return BrowseSwap(
      identity: false,
      child: ColoredBox(
        color: theme.colorScheme.surfaceBright,
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, bounds) {
                  final wide = bounds.maxWidth >= scale.scale(650);
                  final showInfo = bounds.maxHeight >= scale.scale(54);
                  final showDescription =
                      list.description.isNotEmpty &&
                      bounds.maxHeight >= scale.scale(105);
                  final heading = Row(
                    children: [
                      const SizedBox(width: 12),
                      IconButton(
                        tooltip: s.goBack,
                        onPressed: onBack,
                        icon: const Icon(Symbols.arrow_back_rounded),
                      ),
                      const SizedBox(width: 8),
                      SizedBox.square(dimension: side, child: artwork),
                      SizedBox(width: lerpDouble(18, 12, progress)),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Flexible(
                              child: Text(
                                list.name,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontSize: font,
                                  height: 1.2,
                                  fontWeight: FontWeight.w600,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (showInfo)
                              Text(
                                [
                                  s.groupCount(tracks.length),
                                  if (duration > 0)
                                    s.playlistMinutes(
                                      (duration / 60000).ceil(),
                                    ),
                                ].join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall,
                              ),
                            if (showDescription)
                              Text(
                                list.description,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                          ],
                        ),
                      ),
                      locator,
                      const SizedBox(width: 8),
                      CollectionPlayButtons(
                        tracks: tracks,
                        title: list.name,
                        extended: wide,
                        tonal: true,
                      ),
                      ActionMenuButton(
                        key: const ValueKey('playlist-menu'),
                        tooltip: s.playlistActions,
                        children: [
                          MenuItemButton(
                            leadingIcon: const Icon(Symbols.edit_rounded),
                            onPressed: () => editPlaylist(
                              context,
                              actions.library,
                              playlist: list,
                            ),
                            child: Text(s.editPlaylist),
                          ),
                          MenuItemButton(
                            leadingIcon: const Icon(
                              Symbols.file_upload_rounded,
                            ),
                            onPressed: () =>
                                exportPlaylist(context, list.name, tracks),
                            child: Text(s.exportPlaylist),
                          ),
                          MenuItemButton(
                            leadingIcon: const Icon(Symbols.delete_rounded),
                            onPressed: () async {
                              if (await confirmDeletePlaylist(context, list) &&
                                  context.mounted) {
                                onBack();
                              }
                            },
                            child: Text(s.deletePlaylist),
                          ),
                        ],
                      ),
                      const SizedBox(width: 12),
                    ],
                  );
                  return heading;
                },
              ),
            ),
            const Divider(height: 1),
          ],
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(_PlaylistHeader oldDelegate) => true;
}
