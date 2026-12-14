import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/panel_header.dart';
import '../../../app/presentation/scroll_tooltip_dismissal.dart';
import '../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../l10n/app_localizations.dart';
import 'collection_artwork.dart';
import 'library_empty_state.dart';
import 'playlist_actions.dart';
import 'playlist_detail.dart';
import 'playlist_editor.dart';
import 'song_actions.dart';

class PlaylistPage extends StatefulWidget {
  const PlaylistPage({super.key});

  @override
  State<PlaylistPage> createState() => _PlaylistPageState();
}

class _PlaylistPageState extends State<PlaylistPage> {
  int? _selected;
  bool _importing = false;

  Future<void> _import() async {
    if (_importing) return;
    setState(() => _importing = true);
    try {
      await importPlaylist(context);
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final library = SongActions.of(context).library;
    final data = library.snapshot.personal;
    final selected = _selected == null ? null : data.playlist(_selected!);
    if (selected != null) {
      return PlaylistDetail(
        key: ValueKey(selected.id),
        playlist: selected,
        onBack: () => setState(() => _selected = null),
      );
    }
    final theme = Theme.of(context);
    final scale = MediaQuery.textScalerOf(context);
    final lists = data.playlists;
    return Column(
      children: [
        PanelHeader(
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: 24, end: 16),
            child: LayoutBuilder(
              builder: (context, box) {
                final full = box.maxWidth >= scale.scale(490);
                void add() => editPlaylist(context, library);
                final load = _importing || !library.canMutate ? null : _import;
                return Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.playlists,
                        style: theme.textTheme.titleLarge,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (full) ...[
                      TextButton.icon(
                        onPressed: load,
                        icon: const Icon(Symbols.file_download_rounded),
                        label: Text(s.importPlaylist),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonalIcon(
                        onPressed: add,
                        icon: const Icon(Symbols.add_rounded),
                        label: Text(s.newPlaylist),
                      ),
                    ] else ...[
                      IconButton(
                        onPressed: load,
                        tooltip: s.importPlaylist,
                        icon: const Icon(Symbols.file_download_rounded),
                      ),
                      IconButton.filledTonal(
                        onPressed: add,
                        tooltip: s.newPlaylist,
                        icon: const Icon(Symbols.add_rounded),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
        Expanded(
          child: lists.isEmpty
              ? LibraryEmptyState(
                  icon: Symbols.queue_music_rounded,
                  title: s.noPlaylists,
                  description: s.noPlaylistsHint,
                )
              : Padding(
                  padding: ShizukuScrollBehavior.contentPadding(
                    horizontal: 22,
                    top: 16,
                    bottom: 14,
                  ),
                  child: ScrollTooltipDismissal(
                    child: CustomScrollView(
                      key: const PageStorageKey('playlist-grid'),
                      slivers: [
                        SliverLayoutBuilder(
                          builder: (context, box) {
                            const spacing = 18.0;
                            final n = ((box.crossAxisExtent + spacing) / 204)
                                .ceil()
                                .clamp(1, 1000);
                            final side =
                                (box.crossAxisExtent + spacing) / n - spacing;
                            return SliverGrid.builder(
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: n,
                                    crossAxisSpacing: spacing,
                                    mainAxisSpacing: 16,
                                    mainAxisExtent: side + scale.scale(44) + 12,
                                  ),
                              itemCount: lists.length,
                              itemBuilder: (context, i) {
                                final list = lists[i];
                                return InkWell(
                                  key: ValueKey('playlist-${list.id}'),
                                  onTap: () =>
                                      setState(() => _selected = list.id),
                                  borderRadius: BorderRadius.circular(16),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      PlaylistArtwork(
                                        library: library,
                                        playlist: list,
                                        tracks: library.lists.playlistArt(list),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        list.name,
                                        style: theme.textTheme.titleSmall,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Text(
                                        s.groupCount(list.trackIds.length),
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: theme
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}
