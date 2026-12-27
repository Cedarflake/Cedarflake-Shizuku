import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/action_menu_button.dart';
import '../../../../app/presentation/scroll_tooltip_dismissal.dart';
import '../../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/library_browse.dart';
import '../../domain/library_snapshot.dart';
import '../../domain/personal_lists.dart';
import '../dialogs/playlist_actions.dart';
import '../motion/browse_motion.dart';
import '../motion/collection_grid_motion.dart';
import '../widgets/collection_header.dart';
import '../widgets/favorite_panels.dart';
import '../widgets/library_empty_state.dart';
import '../widgets/library_groups.dart';
import '../widgets/library_songs_view.dart';
import '../widgets/song_actions.dart';
import '../widgets/song_selection.dart';
import 'album_detail.dart';

class FavoritesPage extends StatefulWidget {
  const FavoritesPage({required this.onGenre, super.key});

  final ValueChanged<LibraryGroup> onGenre;

  @override
  State<FavoritesPage> createState() => _FavoritesPageState();
}

class _FavoritesPageState extends State<FavoritesPage> {
  final _locator = LibrarySongLocator();
  bool _albums = false;
  LibrarySort? _sort;
  List<TrackSummary>? _original;
  List<TrackSummary>? _sorted;

  List<TrackSummary> _order(List<TrackSummary> tracks) {
    final sort = _sort;
    if (sort == null) return tracks;
    if (_original != tracks) {
      _original = tracks;
      _sorted = tracks.toList()..sort(sort.compareTracks);
    }
    return _sorted!;
  }

  void _sortBy(LibrarySort? sort) => setState(() {
    _original = null;
    _sorted = null;
    _sort = sort;
  });

  @override
  Widget build(BuildContext context) {
    final actions = SongActions.of(context);
    final lists = actions.library.lists;
    final s = AppLocalizations.of(context);
    final liked = _order(lists.liked);
    final albums = lists.savedAlbums;
    final tracks = _albums ? lists.savedAlbumSongs : liked;
    final result = LibraryResults(songs: liked);
    _locator.select(liked, _albums ? null : actions.current);
    return SongSelection(
      tracks: _albums ? const [] : liked,
      inlineToolbar: true,
      builder: (selection, bar) => LayoutBuilder(
        builder: (context, box) {
          final height = (box.maxHeight * .40).clamp(122.0, 168.0);
          return Column(
            children: [
              SizedBox(height: box.maxHeight < 400 ? 10 : 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SizedBox(
                  height: height,
                  child: FavoritePanels(
                    albums: _albums,
                    liked: liked,
                    saved: albums,
                    savedSongs: lists.savedAlbumSongs,
                    selection: bar,
                    onSelect: (next) {
                      if (_albums != next) setState(() => _albums = next);
                    },
                    menu: _menu(context, s, actions, tracks),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ScrollTooltipDismissal(
                  child: BrowsePanes(
                    index: _albums ? 1 : 0,
                    child: _albums
                        ? _saved(context, lists, s, actions)
                        : liked.isEmpty
                        ? LibraryEmptyState(
                            icon: Symbols.favorite_rounded,
                            title: s.noFavoriteSongs,
                            description: s.noFavoriteSongsHint,
                          )
                        : Padding(
                            padding: ShizukuScrollBehavior.contentPadding(
                              horizontal: 12,
                              top: 4,
                              bottom: 16,
                            ),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                LibrarySongsView(
                                  listKey: const PageStorageKey('liked'),
                                  locator: _locator,
                                  tracks: liked,
                                  selection: selection,
                                  onCollection: (tile, group) {
                                    if (group.key.section ==
                                        LibrarySection.genres) {
                                      widget.onGenre(group);
                                      return;
                                    }
                                    openAlbum(
                                      tile,
                                      group,
                                      shelf: (lists) => lists.likedAlbums,
                                      shareCover: false,
                                    );
                                  },
                                  playTrack: (track) => actions.play?.call(
                                    result.select(
                                      track,
                                      origin: s.likedSongs,
                                      source: LibrarySources.liked,
                                    ),
                                  ),
                                ),
                                PositionedDirectional(
                                  end: 24,
                                  bottom: 8,
                                  child: _locator.button(
                                    const ValueKey('personal-locate'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _menu(
    BuildContext context,
    AppLocalizations s,
    SongActions actions,
    List<TrackSummary> tracks,
  ) {
    final playable = tracks.any((track) => track.playable);
    return ActionMenuButton(
      key: const ValueKey('favorites-menu'),
      tooltip: s.favoriteActions,
      children: [
        if (!_albums)
          SongSortMenu(
            current: _sort,
            select: _sortBy,
            nested: true,
            restoreFavoriteOrder: () => _sortBy(null),
          ),
        if (actions.enqueue != null)
          MenuItemButton(
            leadingIcon: const Icon(Symbols.queue_music_rounded),
            onPressed: !playable
                ? null
                : () => actions.enqueue!(tracks, next: false),
            child: Text(s.addToQueue),
          ),
        if (actions.addToPlaylist != null)
          MenuItemButton(
            leadingIcon: const Icon(Symbols.playlist_add_rounded),
            onPressed: tracks.isEmpty
                ? null
                : () => actions.addToPlaylist!(context, tracks),
            child: Text(s.addToPlaylist),
          ),
        if (!_albums)
          MenuItemButton(
            leadingIcon: const Icon(Symbols.file_upload_rounded),
            onPressed: tracks.isEmpty || actions.library.media == null
                ? null
                : () => exportPlaylist(context, s.likedSongs, tracks),
            child: Text(s.exportPlaylist),
          ),
      ],
    );
  }

  Widget _saved(
    BuildContext context,
    PersonalLists lists,
    AppLocalizations s,
    SongActions actions,
  ) {
    final albums = lists.savedAlbums;
    if (albums.isEmpty) {
      return LibraryEmptyState(
        icon: Symbols.album_rounded,
        title: s.noFavoriteAlbums,
        description: s.noFavoriteAlbumsHint,
      );
    }
    return Padding(
      padding: ShizukuScrollBehavior.contentPadding(
        horizontal: 16,
        top: 4,
        bottom: 12,
      ),
      child: CustomScrollView(
        physics: GalleryScrollPhysics(),
        primary: false,
        key: const PageStorageKey('saved-albums'),
        slivers: [
          GroupSliver(
            groups: albums,
            shareCover: true,
            onOpen: (tile, album) =>
                openAlbum(tile, album, shelf: (lists) => lists.savedAlbums),
            albumAction: (group) => IconButton(
              tooltip: s.unsaveAlbum,
              icon: const Icon(Symbols.favorite_rounded, fill: 1),
              color: Theme.of(context).colorScheme.primary,
              onPressed: () => actions.favorite(
                context,
                lists
                    .ordered(lists.snapshot.personal.savedAlbumTracks)
                    .where((song) => PersonalLists.albumOf(song) == group.key)
                    .toList(),
                album: true,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _locator.dispose();
    super.dispose();
  }
}
