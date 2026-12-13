import 'dart:io';

import 'package:flutter/rendering.dart' show RenderSliver;
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/action_menu_button.dart';
import '../../../app/presentation/explorer_actions.dart';
import '../../../app/presentation/song_information.dart';
import '../../../app/presentation/app_notifications.dart';
import '../../../app/presentation/track_list_locator.dart';
import '../../../app/presentation/track_list_physics.dart';
import '../../../l10n/app_localizations.dart';
import '../application/library_controller.dart';
import '../domain/library_browse.dart';
import '../domain/library_snapshot.dart';
import 'library_empty_state.dart';
import 'library_item_shape.dart';

class LibrarySongLocator extends TrackListLocator {
  final _first = GlobalKey();
  final _last = GlobalKey();
  List<TrackSummary>? _tracks;
  LibraryTrackReference? _song;
  int _index = -1;

  void select(List<TrackSummary> tracks, LibraryTrackReference? song) {
    if (!identical(tracks, _tracks) || _song != song) {
      _tracks = tracks;
      _song = song;
      _index = song == null
          ? -1
          : tracks.indexWhere(
              (t) => song.id != null
                  ? t.id == song.id
                  : t.path.toLowerCase() == song.path.toLowerCase(),
            );
    }
    update(_index < 0 ? null : _bounds);
  }

  // Section headers and grids can precede songs. Use their real layout, and
  // interpolate only the uniform middle rows between the two padded ends.
  TrackBounds? _bounds(ScrollPosition position) {
    final first = _first.currentContext?.findRenderObject() as RenderSliver?;
    if (first == null || first.geometry == null) return null;
    final start = first.constraints.precedingScrollExtent;
    final middle = start + first.geometry!.scrollExtent;
    if (_index == 0) return (start: start, end: middle);
    final last = _last.currentContext?.findRenderObject() as RenderSliver?;
    if (last == null || last.geometry == null) return null;
    final end = last.constraints.precedingScrollExtent;
    final count = _tracks!.length;
    if (_index == count - 1) {
      return (start: end, end: end + last.geometry!.scrollExtent);
    }
    final size = (end - middle) / (count - 2);
    final top = middle + (_index - 1) * size;
    return (start: top, end: top + size);
  }
}

class LibrarySongsView extends StatelessWidget {
  const LibrarySongsView({
    required this.controller,
    required this.tracks,
    required this.locator,
    this.listKey = const PageStorageKey('library-songs'),
    this.prefix = const [],
    this.playTrack,
    this.playNext,
    this.addToQueue,
    super.key,
  });
  final LibraryController controller;
  final List<TrackSummary> tracks;
  final LibrarySongLocator locator;
  final Key listKey;
  final List<Widget> prefix;
  final void Function(TrackSummary)? playTrack;
  final void Function(TrackSummary)? playNext;
  final void Function(TrackSummary)? addToQueue;

  @override
  Widget build(BuildContext context) {
    final count = tracks.length;
    if (count == 0 && prefix.isEmpty) {
      final strings = AppLocalizations.of(context);
      return LibraryEmptyState(
        icon: Symbols.library_music_rounded,
        title: strings.emptyLibrary,
        description: strings.emptyLibraryHint,
      );
    }
    // The two outside rows have extra vertical padding. Measure the uniform
    // middle once at the current text scale so scrollbar jumps can skip rows.
    return FocusTraversalGroup(
      child: locator.observe(
        CustomScrollView(
          key: listKey,
          controller: locator.scroll,
          physics: TrackListPhysics(),
          scrollCacheExtent: TrackListPhysics.cacheExtent,
          slivers: [
            ...prefix,
            if (count > 0)
              SliverToBoxAdapter(
                key: locator._first,
                child: IndexedSemantics(index: 0, child: _song(context, 0)),
              ),
            if (count > 2)
              SliverPrototypeExtentList(
                prototypeItem: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ListTile(title: Text(' '), subtitle: Text(' ')),
                    Divider(height: 1),
                  ],
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) => _song(context, index + 1),
                  childCount: count - 2,
                  semanticIndexOffset: 1,
                ),
              ),
            if (count > 1)
              SliverToBoxAdapter(
                key: locator._last,
                child: IndexedSemantics(
                  index: count - 1,
                  child: _song(context, count - 1),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _song(BuildContext context, int index) {
    final strings = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final count = tracks.length;
    final track = tracks[index];
    final canRetry =
        controller.isReady &&
        !controller.importing &&
        !controller.snapshot.scanning;
    Future<void> retry() async {
      final recovered = await controller.retryTrack(track.id);
      if (!context.mounted || controller.isRetiring) return;
      if (recovered != null) {
        playTrack?.call(recovered);
      } else if (controller.failure == null) {
        AppNotifications.of(context).show(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(strings.audioPlaybackFailed),
          ),
        );
      }
    }

    final art = track.artworkPath;
    final fallback = ColoredBox(
      color: colors.surfaceContainerHighest,
      child: const Center(child: Icon(Symbols.music_note_rounded)),
    );
    return Card.filled(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: colors.surfaceContainerLow,
      shape: libraryItemShape(index, count),
      clipBehavior: index == 0 || index == count - 1
          ? Clip.antiAlias
          : Clip.none,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: ListTile(
              key: ValueKey('track-${track.id}'),
              contentPadding: EdgeInsetsDirectional.fromSTEB(
                16,
                index == 0 ? 8 : 0,
                24,
                index == count - 1 ? 8 : 0,
              ),
              enabled: !track.missing,
              selected: index == locator._index,
              selectedTileColor: colors.secondaryContainer,
              selectedColor: colors.onSecondaryContainer,
              textColor: track.unplayable ? colors.onSurfaceVariant : null,
              onTap: track.missing
                  ? null
                  : track.unplayable
                  ? (canRetry ? retry : null)
                  : playTrack == null || controller.isRetiring
                  ? null
                  : () => playTrack!(track),
              leading: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: art == null
                      ? fallback
                      : Image.file(
                          File(art),
                          cacheWidth: 104,
                          fit: BoxFit.cover,
                          errorBuilder: (_, error, stack) => fallback,
                        ),
                ),
              ),
              title: Text(
                track.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                [
                  if (track.missing)
                    strings.songMissing
                  else if (track.unplayable)
                    strings.audioPlaybackFailed,
                  track.artist ?? strings.unknownArtist,
                  track.album,
                ].whereType<String>().join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: track.missing
                  ? SizedBox.square(
                      dimension: ActionMenuButton.extent,
                      child: IconButton(
                        tooltip: strings.songInformation,
                        icon: const Icon(Symbols.link_off_rounded),
                        onPressed: () =>
                            SongInformation.showMissing(context, track),
                      ),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _trackDetail(context, track, canRetry ? retry : null),
                        ActionMenuButton(
                          key: ValueKey('track-menu-${track.id}'),
                          tooltip: strings.trackActions,
                          children: [
                            if (!track.unplayable &&
                                playNext != null &&
                                addToQueue != null) ...[
                              MenuItemButton(
                                onPressed: controller.isRetiring
                                    ? null
                                    : () => playNext!(track),
                                leadingIcon: const Icon(
                                  Symbols.playlist_play_rounded,
                                ),
                                child: Text(strings.playNext),
                              ),
                              MenuItemButton(
                                onPressed: controller.isRetiring
                                    ? null
                                    : () => addToQueue!(track),
                                leadingIcon: const Icon(
                                  Symbols.playlist_add_rounded,
                                ),
                                child: Text(strings.addToQueue),
                              ),
                            ],
                            SongInformation.libraryItem(context, track),
                            ExplorerActions.item(
                              context,
                              track.path,
                              trackId: track.id,
                            ),
                          ],
                        ),
                      ],
                    ),
            ),
          ),
          if (index < count - 1) const Divider(height: 1),
        ],
      ),
    );
  }

  Widget _trackDetail(
    BuildContext context,
    TrackSummary track,
    VoidCallback? onRetry,
  ) => ConstrainedBox(
    constraints: BoxConstraints(
      minWidth: MediaQuery.textScalerOf(context).scale(ActionMenuButton.extent),
    ),
    child: track.unplayable
        ? TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            onPressed: onRetry,
            child: Text(AppLocalizations.of(context).retry),
          )
        : Text(_duration(track.durationMs), textAlign: TextAlign.center),
  );

  String _duration(int? milliseconds) {
    if (milliseconds == null) return '—';
    final seconds = milliseconds ~/ 1000;
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }
}
