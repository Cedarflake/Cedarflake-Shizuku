import 'dart:async';
import 'dart:io';

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/action_menu_button.dart';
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
    final strings = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        Expanded(
          child: snapshot.total == 0
              ? LibraryEmptyState(
                  icon: Symbols.library_music_rounded,
                  title: strings.emptyLibrary,
                  description: strings.emptyLibraryHint,
                )
              : FocusTraversalGroup(
                  child: NotificationListener<ScrollNotification>(
                    onNotification: (notification) {
                      if (notification.depth == 0 &&
                          notification.metrics.axis == Axis.vertical &&
                          notification.metrics.extentAfter < 600) {
                        unawaited(controller.loadMore());
                      }
                      return false;
                    },
                    child: ListView.builder(
                      key: const PageStorageKey('library-songs'),
                      itemCount: snapshot.tracks.length,
                      itemBuilder: (context, index) {
                        final track = snapshot.tracks[index];
                        final art = track.artworkPath;
                        final fallback = ColoredBox(
                          color: colors.surfaceContainerHighest,
                          child: const Center(
                            child: Icon(Symbols.music_note_rounded),
                          ),
                        );
                        return Card.filled(
                          margin: EdgeInsets.zero,
                          elevation: 0,
                          color: colors.surfaceContainerLow,
                          shape: libraryItemShape(
                            index,
                            snapshot.tracks.length,
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ListTile(
                                key: ValueKey('track-${track.id}'),
                                contentPadding: EdgeInsetsDirectional.fromSTEB(
                                  16,
                                  index == 0 ? 8 : 0,
                                  24,
                                  index == snapshot.tracks.length - 1 ? 8 : 0,
                                ),
                                onTap:
                                    playTrack == null || controller.isRetiring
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
                                            errorBuilder: (_, error, stack) =>
                                                fallback,
                                          ),
                                  ),
                                ),
                                title: Text(
                                  track.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: Text(
                                  [
                                    track.artist ?? strings.unknownArtist,
                                    track.album,
                                  ].whereType<String>().join(' · '),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(_duration(track.durationMs)),
                                    if (playNext != null &&
                                        addToQueue != null) ...[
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
                              if (index < snapshot.tracks.length - 1)
                                const Divider(height: 1),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  String _duration(int? milliseconds) {
    if (milliseconds == null) return '—';
    final seconds = milliseconds ~/ 1000;
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }
}
