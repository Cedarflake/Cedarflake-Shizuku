import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/action_menu_button.dart';
import '../../../../app/presentation/explorer_actions.dart';
import '../../../../app/presentation/song_information.dart';
import '../../../../app/presentation/panel_header.dart';
import '../../../../app/presentation/scroll_tooltip_dismissal.dart';
import '../../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../../app/presentation/track_list_locator.dart';
import '../../../../app/presentation/track_list_physics.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/listening/listening_controller.dart';
import '../../application/playback_session.dart';
import '../../domain/playback_state.dart';
import '../../domain/playback_queue.dart';
import 'playback_activity_indicator.dart';
import 'playback_failure_text.dart';
import 'track_artwork.dart';

typedef QueuePlaylistAction = Future<void> Function(
  BuildContext context,
  Iterable<PlaybackTrack> tracks,
);

class PlaybackQueuePanel extends StatefulWidget {
  const PlaybackQueuePanel({
    required this.session,
    required this.addToPlaylist,
    this.listening,
    required this.onClose,
    required this.closeFocus,
    required this.locator,
    super.key,
  });
  final PlaybackSession session;
  final QueuePlaylistAction addToPlaylist;
  final ListeningController? listening;
  final VoidCallback onClose;
  final FocusNode closeFocus;
  final TrackListLocator locator;

  @override
  State<PlaybackQueuePanel> createState() => _PlaybackQueuePanelState();
}

class _PlaybackQueuePanelState extends State<PlaybackQueuePanel> {
  static const _rowShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(14)),
  );

  static const _rowPadding = EdgeInsets.symmetric(horizontal: 8, vertical: 2);

  static const _listInset = 12.0;

  List<QueueEntry>? _draggedEntries;
  PlaybackSession get session => widget.session;

  Widget _trackStatus(
    BuildContext context,
    QueueEntry entry, {
    required bool failed,
  }) {
    return SizedBox.square(
      dimension: failed ? 40 : 24,
      child: Center(
        child: failed
            ? IconButton(
                key: ValueKey('queue-retry-${entry.id}'),
                tooltip: AppLocalizations.of(context).retry,
                onPressed: session.isRetiring
                    ? null
                    : () => session.playEntry(entry.id),
                icon: const Icon(Symbols.replay_rounded),
              )
            : ListenableBuilder(
                listenable: session.playback.controls,
                builder: (context, _) {
                  final state = session.playback.snapshot;
                  return PlaybackActivityIndicator(
                    playing:
                        state.phase == PlaybackPhase.playing &&
                        !state.buffering,
                    color: Theme.of(context).colorScheme.primary,
                  );
                },
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      session,
      widget.listening,
      session.catalogChanges,
    ]),
    builder: (context, _) {
      final queue = session.snapshot;
      final playback = session.playback.snapshot;
      final strings = AppLocalizations.of(context);
      final colors = Theme.of(context).colorScheme;
      final index = session.currentIndex;
      final count = queue.entries.length;
      final headerButton = IconButton.styleFrom(
        minimumSize: const Size.square(40),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      );
      widget.locator.update(
        index == null || count == 0
            ? null
            : (position) {
                // All rows share one measured prototype, including at large text scales.
                final extent =
                    (position.maxScrollExtent +
                        position.viewportDimension -
                        2 * _listInset) /
                    count;
                final start = _listInset + index * extent;
                return (start: start, end: start + extent);
              },
      );
      final panel = Card.filled(
        margin: EdgeInsets.zero,
        color: colors.surfaceBright,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Column(
              children: [
                PanelHeader(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        Expanded(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Flexible(
                                child: Text(
                                  strings.playbackQueue,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                strings.queueTrackCount(queue.entries.length),
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: colors.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),

                        widget.locator.button(const ValueKey('queue-locate')),
                        IconButton(
                          key: const ValueKey('queue-add-to-playlist'),
                          style: headerButton,
                          tooltip: strings.addToPlaylist,
                          onPressed:
                              count == 0 || session.isRetiring || queue.loading
                              ? null
                              : () => widget.addToPlaylist(
                                  context,
                                  queue.entries.map((entry) => entry.track),
                                ),
                          icon: const Icon(Symbols.playlist_add_rounded),
                        ),
                        IconButton(
                          key: const ValueKey('clear-queue'),
                          style: headerButton,
                          // The lower cross shifts the symbol's visual center down.
                          padding: const EdgeInsets.fromLTRB(8, 7, 8, 9),
                          tooltip: strings.clearQueue,
                          onPressed: queue.entries.isEmpty || session.isRetiring
                              ? null
                              : session.clear,
                          icon: const Icon(Symbols.playlist_remove_rounded),
                        ),

                        IconButton(
                          key: const ValueKey('close-queue'),
                          style: headerButton,
                          focusNode: widget.closeFocus,
                          tooltip: strings.closeQueue,
                          onPressed: widget.onClose,
                          icon: const Icon(Symbols.close_rounded),
                        ),
                      ],
                    ),
                  ),
                ),
                if (queue.loading)
                  LinearProgressIndicator(semanticsLabel: strings.loadingQueue),
                Expanded(
                  child: queue.entries.isEmpty
                      ? const SizedBox.shrink()
                      : ScrollTooltipDismissal(
                          child: ReorderableListView.builder(
                            key: const PageStorageKey('queue-list'),
                            scrollController: widget.locator.scroll,
                            physics: TrackListPhysics(),
                            scrollCacheExtent: TrackListPhysics.cacheExtent,
                            // Measure a single two-line row at the current text scale
                            // so dragging the thumb can skip intervening tracks.
                            prototypeItem: const ListTile(
                              minTileHeight: 64,
                              contentPadding: _rowPadding,
                              title: Text(' '),
                              subtitle: Text(' '),
                            ),
                            buildDefaultDragHandles: false,
                            proxyDecorator: (child, index, animation) =>
                                AnimatedBuilder(
                                  animation: animation,
                                  child: child,
                                  builder: (context, child) => Material(
                                    color:
                                        CardTheme.of(context).color ??
                                        colors.surfaceContainerHighest,
                                    shape: _rowShape,
                                    clipBehavior: Clip.antiAlias,
                                    elevation:
                                        6 *
                                        Curves.easeInOut.transform(
                                          animation.value,
                                        ),
                                    child: child,
                                  ),
                                ),
                            padding: ShizukuScrollBehavior.contentPadding(
                              horizontal: 8,
                              top: _listInset,
                              bottom: _listInset,
                            ).resolve(Directionality.of(context)),
                            itemCount: queue.entries.length,
                            onReorderStart: (_) =>
                                _draggedEntries = queue.entries,
                            onReorderItem: (oldIndex, newIndex) {
                              if (identical(
                                _draggedEntries,
                                session.snapshot.entries,
                              )) {
                                session.reorder(oldIndex, newIndex);
                              }
                              _draggedEntries = null;
                            },
                            itemBuilder: (context, index) {
                              final entry = queue.entries[index];
                              final current = queue.currentId == entry.id;
                              final resolved =
                                  session.resolveTrack?.call(entry.track) ??
                                  entry.track;
                              final dimmed =
                                  resolved.unavailable &&
                                  !(current &&
                                      playback.phase == PlaybackPhase.playing);
                              final textColor = dimmed
                                  ? Theme.of(context).disabledColor
                                  : null;
                              final details =
                                  current &&
                                      identical(playback.track, entry.track)
                                  ? widget.listening?.details
                                  : null;
                              final failure =
                                  current && playback.failure != null
                                  ? playback.failure
                                  : queue.failedIds.contains(entry.id)
                                  ? PlaybackFailure.invalidMedia
                                  : null;
                              return Material(
                                key: ValueKey('queue-entry-${entry.id}'),
                                type: MaterialType.transparency,
                                shape: _rowShape,
                                clipBehavior: Clip.antiAlias,
                                child: ListTile(
                                  minTileHeight: 64,
                                  horizontalTitleGap: 10,
                                  selected: current,
                                  selectedTileColor: Color.alphaBlend(
                                    colors.primary.withValues(alpha: .15),
                                    colors.surfaceBright,
                                  ),
                                  textColor: textColor,
                                  selectedColor: textColor ?? colors.primary,
                                  shape: _rowShape,
                                  contentPadding: _rowPadding,
                                  onTap: session.isRetiring
                                      ? null
                                      : () => session.playEntry(entry.id),
                                  leading: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (current && failure == null)
                                        _trackStatus(
                                          context,
                                          entry,
                                          failed: false,
                                        )
                                      else
                                        SizedBox(
                                          width: 24,
                                          child: Center(
                                            child: FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                '${index + 1}',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall
                                                    ?.copyWith(
                                                      color: colors
                                                          .onSurfaceVariant,
                                                    ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      const SizedBox(width: 6),
                                      TrackArtwork(
                                        path: entry.track.artworkPath,
                                        bytes: details?.artwork,
                                        size: 40,
                                      ),
                                    ],
                                  ),
                                  title: Text(
                                    details?.title ?? entry.track.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle: Text(
                                    failure == null
                                        ? details?.artist ??
                                              entry.track.artist ??
                                              strings.unknownArtist
                                        : playbackFailureText(strings, failure),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: failure == null
                                          ? textColor ?? colors.onSurfaceVariant
                                          : playbackFailureColor(
                                              colors,
                                              failure,
                                            ),
                                    ),
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (failure != null)
                                        _trackStatus(
                                          context,
                                          entry,
                                          failed: true,
                                        ),
                                      ActionMenuButton(
                                        key: ValueKey('queue-menu-${entry.id}'),
                                        tooltip: strings.trackActions,
                                        children: [
                                          MenuItemButton(
                                            leadingIcon: const Icon(
                                              Symbols.playlist_add_rounded,
                                            ),
                                            onPressed: session.isRetiring
                                                ? null
                                                : () => widget.addToPlaylist(
                                                    context,
                                                    [entry.track],
                                                  ),
                                            child: Text(strings.addToPlaylist),
                                          ),
                                          SongInformation.item(
                                            context,
                                            entry.track,
                                          ),
                                          ExplorerActions.item(
                                            context,
                                            entry.track.path,
                                            trackId: entry.track.id,
                                          ),
                                          MenuItemButton(
                                            leadingIcon: const Icon(
                                              Symbols.arrow_upward_rounded,
                                            ),
                                            onPressed:
                                                session.isRetiring || index == 0
                                                ? null
                                                : () => session.reorder(
                                                    index,
                                                    index - 1,
                                                  ),
                                            child: Text(strings.moveUp),
                                          ),
                                          MenuItemButton(
                                            leadingIcon: const Icon(
                                              Symbols.arrow_downward_rounded,
                                            ),
                                            onPressed:
                                                session.isRetiring ||
                                                    index ==
                                                        queue.entries.length - 1
                                                ? null
                                                : () => session.reorder(
                                                    index,
                                                    index + 1,
                                                  ),
                                            child: Text(strings.moveDown),
                                          ),
                                          MenuItemButton(
                                            leadingIcon: const Icon(
                                              Symbols.playlist_remove_rounded,
                                            ),
                                            onPressed: session.isRetiring
                                                ? null
                                                : () =>
                                                      session.remove(entry.id),
                                            child: Text(
                                              strings.removeFromQueue,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(width: 4),
                                      ReorderableDragStartListener(
                                        key: ValueKey('queue-drag-${entry.id}'),
                                        index: index,
                                        enabled: !session.isRetiring,
                                        child: Tooltip(
                                          message: strings.reorderTrack,
                                          child: const SizedBox(
                                            width: 24,
                                            height: 48,
                                            child: Icon(
                                              Symbols.drag_handle_rounded,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                ),
              ],
            ),
            if (queue.entries.isEmpty)
              IgnorePointer(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Symbols.queue_music_rounded,
                        size: 48,
                        color: colors.primary,
                      ),
                      const SizedBox(height: 16),
                      Text(strings.emptyQueue),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
      return ScrollbarTheme(
        data: ScrollbarTheme.of(context).copyWith(mainAxisMargin: 16),
        child: widget.locator.observe(panel),
      );
    },
  );
}
