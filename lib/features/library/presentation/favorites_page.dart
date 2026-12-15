import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/library_browse.dart';
import 'collection_header.dart';
import 'library_empty_state.dart';
import 'library_groups.dart';
import 'personal_songs.dart';
import 'playlist_actions.dart';
import 'song_actions.dart';

class FavoritesPage extends StatefulWidget {
  const FavoritesPage({super.key});
  @override
  State<FavoritesPage> createState() => _FavoritesPageState();
}

class _FavoritesPageState extends State<FavoritesPage> {
  bool _albums = false;
  LibraryGroup? _album;

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    animationDuration:
        MediaQuery.disableAnimationsOf(context) ||
            MediaQuery.reduceMotionOf(context)
        ? Duration.zero
        : null,
    initialIndex: _albums ? 1 : 0,
    child: _contents(context),
  );

  Widget _contents(BuildContext context) {
    final actions = SongActions.of(context);
    final lists = actions.library.lists;
    final s = AppLocalizations.of(context);
    final liked = lists.liked;
    if (_album case final album?) {
      return PersonalSongs(
        key: ValueKey(album.key),
        title: groupName(s, album),
        onBack: () => setState(() => _album = null),
        tracks: lists.album(album.key),
        album: true,
      );
    }
    final tabs = TabBar(
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      dividerHeight: 0,
      splashBorderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
      padding: const EdgeInsetsDirectional.only(start: 8),
      onTap: (index) => setState(() => _albums = index == 1),
      tabs: [
        Tab(text: s.songs),
        Tab(text: s.albums),
      ],
    );
    final albums = lists.savedAlbums;
    final albumGrid = albums.isEmpty
        ? LibraryEmptyState(
            icon: Symbols.album_rounded,
            title: s.noFavoriteAlbums,
            description: s.noFavoriteAlbumsHint,
          )
        : Padding(
            padding: ShizukuScrollBehavior.contentPadding(
              horizontal: 24,
              top: 12,
              bottom: 16,
            ),
            child: CustomScrollView(
              key: const PageStorageKey('saved-albums'),
              slivers: [
                GroupSliver(
                  groups: albums,
                  onOpen: (album) => setState(() => _album = album),
                ),
              ],
            ),
          );
    return PersonalSongs(
      title: s.likedSongs,
      tracks: liked,
      tabs: (
        bar: tabs,
        active: _albums,
        actions: Padding(
          padding: const EdgeInsetsDirectional.only(end: 12),
          child: Text(s.albumCount(albums.length)),
        ),
        body: albumGrid,
      ),
      sortable: true,
      trailing: (songs) => IconButton(
        tooltip: s.exportPlaylist,
        onPressed: () => exportPlaylist(context, s.likedSongs, songs),
        icon: const Icon(Symbols.file_upload_rounded),
      ),
      empty: LibraryEmptyState(
        icon: Symbols.favorite_rounded,
        title: s.noFavoriteSongs,
        description: s.noFavoriteSongsHint,
      ),
    );
  }
}
