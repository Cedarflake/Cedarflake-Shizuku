import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/scroll_tooltip_dismissal.dart';
import '../../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/library_browse.dart';
import '../widgets/collection_artwork.dart';
import '../widgets/collection_detail_header.dart';
import '../widgets/collection_header.dart';
import '../motion/collection_route.dart';
import '../widgets/collection_tile.dart';
import '../widgets/library_songs_view.dart';
import '../widgets/song_actions.dart';
import '../widgets/song_selection.dart';

void openAlbum(BuildContext tile, LibraryGroup album) {
  openCollection(
    tile,
    radius: CollectionTile.radius,
    detail: (context, back) => _AlbumDetail(album: album, onBack: back),
  );
}

class _AlbumDetail extends StatefulWidget {
  const _AlbumDetail({required this.album, required this.onBack});
  final LibraryGroup album;
  final VoidCallback onBack;
  @override
  State<_AlbumDetail> createState() => _AlbumDetailState();
}

class _AlbumDetailState extends State<_AlbumDetail> {
  final _locator = LibrarySongLocator(
    pinnedExtent: CollectionScrollPhysics.collapsed,
  );

  @override
  Widget build(BuildContext context) {
    final actions = SongActions.of(context);
    final s = AppLocalizations.of(context);
    final album = widget.album;
    final title = groupName(s, album);
    final tracks = actions.library.lists.album(album.key);
    final results = LibraryResults(songs: tracks);
    _locator.select(tracks, actions.current);
    final header = CollectionDetailHeader(
      title: title,
      description: album.artist ?? '',
      tracks: tracks,
      onBack: widget.onBack,
      locator: _locator.button(const ValueKey('personal-locate')),
      artwork: Hero(
        tag: album.key,
        curve: Curves.easeInOutCubicEmphasized,
        child: CollectionArtwork(
          path: album.artwork,
          radius: CollectionTile.coverRadius,
          placeholder: Symbols.album_rounded,
        ),
      ),
      album: true,
    );
    return SongSelection(
      tracks: tracks,
      builder: (selection, toolbar) => ScrollTooltipDismissal(
        child: LibrarySongsView(
          listKey: PageStorageKey(('album', album.key)),
          locator: _locator,
          selection: selection,
          tracks: tracks,
          prefix: [header.pinned(toolbar)],
          physics: CollectionScrollPhysics(),
          rowPadding: ShizukuScrollBehavior.contentPadding(
            horizontal: 12,
            top: 8,
            bottom: 16,
          ),
          playTrack: (song) =>
              actions.play?.call(results.select(song, origin: title)),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _locator.dispose();
    super.dispose();
  }
}
