import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/action_menu_button.dart';
import '../../../../app/presentation/scroll_tooltip_dismissal.dart';
import '../../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../../app/presentation/track_list_physics.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/library_browse.dart';
import '../../domain/library_snapshot.dart';
import '../../domain/personal_library.dart';
import '../widgets/collection_artwork.dart';
import '../widgets/collection_detail_header.dart';
import '../widgets/library_empty_state.dart';
import '../widgets/library_songs_view.dart';
import '../dialogs/playlist_actions.dart';
import '../dialogs/playlist_editor.dart';
import '../motion/playlist_scroll.dart';
import '../widgets/song_actions.dart';
import '../widgets/song_selection.dart';
import '../widgets/song_tile.dart';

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
    pinnedExtent: CollectionScrollPhysics.collapsed,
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
    final actions = SongActions.of(context);
    final result = await actions.change(
      context,
      () => actions.library.collections.arrangePlaylist(list, order),
    );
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
    final header = CollectionDetailHeader(
      title: data.name,
      description: data.description,
      trailing: [
        ActionMenuButton(
          key: const ValueKey('playlist-menu'),
          tooltip: s.playlistActions,
          children: [
            MenuItemButton(
              leadingIcon: const Icon(Symbols.edit_rounded),
              onPressed: () =>
                  editPlaylist(context, actions.library, playlist: data),
              child: Text(s.editPlaylist),
            ),
            MenuItemButton(
              leadingIcon: const Icon(Symbols.file_upload_rounded),
              onPressed: () => exportPlaylist(context, data.name, tracks),
              child: Text(s.exportPlaylist),
            ),
            MenuItemButton(
              leadingIcon: const Icon(Symbols.delete_rounded),
              onPressed: () async {
                if (await confirmDeletePlaylist(context, data) &&
                    context.mounted) {
                  widget.onBack();
                }
              },
              child: Text(s.deletePlaylist),
            ),
          ],
        ),
      ],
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
    );

    return SongSelection(
      tracks: tracks,
      remove: _remove,
      builder: (selection, toolbar) => ScrollTooltipDismissal(
        child: _locator.observe(
          CustomScrollView(
            controller: _locator.scroll,
            key: PageStorageKey(('playlist', data.id)),
            physics: CollectionScrollPhysics(),
            scrollCacheExtent: TrackListPhysics.cacheExtent,
            slivers: [
              header.pinned(toolbar),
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
                                      child: Icon(Symbols.drag_handle_rounded),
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
