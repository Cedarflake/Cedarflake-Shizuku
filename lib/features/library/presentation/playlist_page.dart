import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/panel_header.dart';
import '../../../app/presentation/scroll_tooltip_dismissal.dart';
import '../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/personal_library.dart';
import 'collection_artwork.dart';
import 'collection_route.dart';
import 'collection_tile.dart';
import 'library_empty_state.dart';
import 'playlist_actions.dart';
import 'playlist_editor.dart';
import 'playlist_detail.dart';
import 'song_actions.dart';

class PlaylistPage extends StatefulWidget {
  const PlaylistPage({super.key});

  @override
  State<PlaylistPage> createState() => _PlaylistPageState();
}

class _PlaylistPageState extends State<PlaylistPage> {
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
                    horizontal: 16,
                    top: 8,
                    bottom: 8,
                  ),
                  child: ScrollTooltipDismissal(
                    child: CustomScrollView(
                      key: const PageStorageKey('playlist-grid'),
                      slivers: [
                        CollectionGrid(
                          itemCount: lists.length,
                          itemBuilder: (context, i) => _PlaylistTile(
                            key: ValueKey('playlist-${lists[i].id}'),
                            list: lists[i],
                          ),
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

class _PlaylistTile extends StatelessWidget {
  const _PlaylistTile({required this.list, required super.key});
  final Playlist list;
  @override
  Widget build(BuildContext context) {
    final library = SongActions.of(context).library;
    final s = AppLocalizations.of(context);
    return CollectionTile(
      title: list.name,
      subtitle: s.groupCount(list.trackIds.length),
      heroTag: ('playlist', list.id),
      artwork: PlaylistArtwork(
        library: library,
        playlist: list,
        tracks: library.lists.playlistArt(list),
        radius: CollectionTile.coverRadius,
      ),
      onOpen: (tile) => openCollection(
        tile,
        radius: CollectionTile.radius,
        detail: (context, back) {
          final data = SongActions.of(context).library.snapshot.personal;
          return PlaylistDetail(
            playlist: data.playlist(list.id) ?? list,
            onBack: back,
          );
        },
      ),
    );
  }
}
