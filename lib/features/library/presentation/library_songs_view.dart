import 'dart:io';

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/action_menu_button.dart';
import '../../../app/presentation/app_notifications.dart';
import '../../../app/presentation/track_list_physics.dart';
import '../../../l10n/app_localizations.dart';
import '../application/library_controller.dart';
import '../domain/library_snapshot.dart';
import 'library_empty_state.dart';
import 'library_item_shape.dart';

class LibrarySongsView extends StatelessWidget {
  const LibrarySongsView({
    required this.controller,
    required this.snapshot,
    this.playTrack,
    this.playNext,
    this.addToQueue,
    super.key,
  });
  final LibraryController controller;
  final LibrarySnapshot snapshot;
  final void Function(TrackSummary)? playTrack;
  final void Function(TrackSummary)? playNext;
  final void Function(TrackSummary)? addToQueue;

  @override
  Widget build(BuildContext context) {
    final count = snapshot.tracks.length;
    if (count == 0) {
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
      child: CustomScrollView(
        key: const PageStorageKey('library-songs'),
        semanticChildCount: count,
        physics: TrackListPhysics(),
        scrollCacheExtent: TrackListPhysics.cacheExtent,
        slivers: [
          SliverToBoxAdapter(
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
              child: IndexedSemantics(
                index: count - 1,
                child: _song(context, count - 1),
              ),
            ),
        ],
      ),
    );
  }

  Widget _song(BuildContext context, int index) {
    final strings = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final count = snapshot.tracks.length;
    final track = snapshot.tracks[index];
    final canRetry =
        controller.isReady && !controller.importing && !snapshot.scanning;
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
              textColor: track.unplayable ? colors.onSurfaceVariant : null,
              onTap: track.unplayable
                  ? (canRetry ? retry : null)
                  : playTrack == null || controller.isRetiring
                  ? null
                  : () => playTrack!(track),
              leading: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox.square(
                  dimension: 52,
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
                  if (track.unplayable) strings.audioPlaybackFailed,
                  track.artist ?? strings.unknownArtist,
                  track.album,
                ].whereType<String>().join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: track.unplayable
                  ? TextButton(
                      onPressed: canRetry ? retry : null,
                      child: Text(strings.retry),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_duration(track.durationMs)),
                        if (playNext != null && addToQueue != null) ...[
                          const SizedBox(width: 12),
                          ActionMenuButton(
                            key: ValueKey('track-menu-${track.id}'),
                            tooltip: strings.trackActions,
                            children: [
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
                          ),
                        ],
                      ],
                    ),
            ),
          ),
          if (index < count - 1) const Divider(height: 1),
        ],
      ),
    );
  }

  String _duration(int? milliseconds) {
    if (milliseconds == null) return '—';
    final seconds = milliseconds ~/ 1000;
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }
}
