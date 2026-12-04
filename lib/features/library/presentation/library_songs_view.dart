import 'dart:io';

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/action_menu_button.dart';
import '../../../l10n/app_localizations.dart';
import '../application/library_controller.dart';
import '../domain/library_snapshot.dart';
import 'library_empty_state.dart';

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
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: ListTile(
                          key: ValueKey('track-${track.id}'),
                          onTap: playTrack == null || controller.isRetiring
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
                              if (playNext != null && addToQueue != null)
                                ActionMenuButton(
                                  key: ValueKey('track-menu-${track.id}'),
                                  tooltip: strings.trackActions,
                                  children: [
                                    MenuItemButton(
                                      onPressed: controller.isRetiring
                                          ? null
                                          : () => playNext!(track),
                                      child: Text(strings.playNext),
                                    ),
                                    MenuItemButton(
                                      onPressed: controller.isRetiring
                                          ? null
                                          : () => addToQueue!(track),
                                      child: Text(strings.addToQueue),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
        if (snapshot.total > 100)
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              IconButton(
                tooltip: strings.previousPage,
                onPressed: !controller.isRetiring && snapshot.page > 0
                    ? () => controller.refresh(page: snapshot.page - 1)
                    : null,
                icon: const Icon(Symbols.chevron_left_rounded),
              ),
              Text('${snapshot.page + 1} / ${(snapshot.total + 99) ~/ 100}'),
              IconButton(
                tooltip: strings.nextPage,
                onPressed:
                    !controller.isRetiring &&
                        (snapshot.page + 1) * 100 < snapshot.total
                    ? () => controller.refresh(page: snapshot.page + 1)
                    : null,
                icon: const Icon(Symbols.chevron_right_rounded),
              ),
            ],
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
