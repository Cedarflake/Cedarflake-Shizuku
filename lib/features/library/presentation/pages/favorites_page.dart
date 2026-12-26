import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../../l10n/app_localizations.dart';
import 'album_detail.dart';
import '../widgets/library_empty_state.dart';
import '../widgets/library_groups.dart';
import 'personal_songs.dart';
import '../dialogs/playlist_actions.dart';
import '../widgets/song_actions.dart';

class FavoritesPage extends StatefulWidget {
  const FavoritesPage({super.key});
  @override
  State<FavoritesPage> createState() => _FavoritesPageState();
}

class _FavoritesPageState extends State<FavoritesPage> {
  bool _albums = false;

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
              horizontal: 16,
              top: 8,
              bottom: 8,
            ),
            child: CustomScrollView(
              key: const PageStorageKey('saved-albums'),
              slivers: [
                GroupSliver(
                  groups: albums,
                  onOpen: openAlbum,
                  shareCover: true,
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
