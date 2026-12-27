import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/scroll_tooltip_dismissal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/library_browse.dart';
import '../../domain/personal_lists.dart';
import '../library_labels.dart';
import '../motion/browse_motion.dart';
import '../motion/collection_route.dart';
import '../widgets/album_record.dart';
import '../widgets/collection_tile.dart';
import '../widgets/library_songs_view.dart';
import '../widgets/song_actions.dart';
import '../widgets/song_selection.dart';

void openAlbum(
  BuildContext tile,
  LibraryGroup album, {
  List<LibraryGroup> Function(PersonalLists)? shelf,
  bool shareCover = true,
}) {
  openCollection(
    tile,
    radius: CollectionTile.radius,
    detail: (context, back) => _AlbumDetail(
      album: album,
      onBack: back,
      shelf: shelf,
      shareCover: shareCover,
    ),
  );
}

class _AlbumDetail extends StatefulWidget {
  const _AlbumDetail({
    required this.album,
    required this.onBack,
    required this.shelf,
    required this.shareCover,
  });
  final List<LibraryGroup> Function(PersonalLists)? shelf;
  final bool shareCover;
  final LibraryGroup album;
  final VoidCallback onBack;
  @override
  State<_AlbumDetail> createState() => _AlbumDetailState();
}

class _AlbumDetailState extends State<_AlbumDetail> {
  final _locator = LibrarySongLocator();
  late LibraryGroup _album = widget.album;

  @override
  Widget build(BuildContext context) {
    final actions = SongActions.of(context);
    final lists = actions.library.lists;
    final s = AppLocalizations.of(context);
    final shelf = widget.shelf?.call(lists) ?? lists.newestAlbums;
    final index = shelf.indexWhere((g) => g.key == _album.key);
    final albums = index < 0 ? [_album, ...shelf] : shelf;
    final position = index < 0 ? 0 : index;
    final album = albums[position];
    final title = groupName(s, album);
    final tracks = lists.album(album.key);
    final results = LibraryResults(songs: tracks);
    _locator.select(tracks, actions.current);
    return SongSelection(
      scope: album.key,
      tracks: tracks,
      inlineToolbar: true,
      builder: (selection, toolbar) => ScrollTooltipDismissal(
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 0, 16),
          child: AlbumRecord(
            album: album,
            tracks: tracks,
            position: position,
            total: albums.length,
            heroTag: widget.shareCover && album.key == widget.album.key
                ? album.key
                : null,
            onTurn: albums.length < 2
                ? null
                : (delta) => setState(() {
                    _album = albums[(position + delta) % albums.length];
                  }),
            child: RecordTracks(
              tracks: tracks,
              locate: _locator.button(const ValueKey('personal-locate')),
              selectionBar: toolbar,
              onBack: widget.onBack,
              child: BrowseTransition(
                location: album.key,
                depth: 1,
                child: LibrarySongsView(
                  listKey: PageStorageKey(('album', album.key)),
                  locator: _locator,
                  selection: selection,
                  tracks: tracks,
                  playTrack: (song) => actions.play?.call(
                    results.select(
                      song,
                      origin: title,
                      source: LibrarySources.group(album.key),
                    ),
                  ),
                ),
              ),
            ),
          ),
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
