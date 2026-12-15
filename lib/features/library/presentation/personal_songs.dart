import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/panel_header.dart';
import '../../../app/presentation/scroll_tooltip_dismissal.dart';
import '../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/library_browse.dart';
import '../domain/library_snapshot.dart';
import 'collection_artwork.dart';
import 'browse_motion.dart';
import 'collection_header.dart';
import 'collection_route.dart';
import 'library_songs_view.dart';
import 'song_actions.dart';
import 'song_selection.dart';

void openAlbum(BuildContext tile, LibraryGroup album) {
  openCollection(
    tile,
    radius: 16,
    detail: (context, back) {
      final library = SongActions.of(context).library;
      return PersonalSongs(
        key: ValueKey(album.key),
        title: groupName(AppLocalizations.of(context), album),
        tracks: library.lists.album(album.key),
        album: album,
        onBack: back,
      );
    },
  );
}

class PersonalSongs extends StatefulWidget {
  const PersonalSongs({
    required this.title,
    required this.tracks,
    this.tabs,
    this.onBack,
    this.trailing,
    this.album,
    this.empty,
    this.sortable = false,
    super.key,
  });

  final String title;
  final List<TrackSummary> tracks;
  final ({Widget bar, Widget body, Widget actions, bool active})? tabs;
  final VoidCallback? onBack;
  final Widget Function(List<TrackSummary>)? trailing;
  final LibraryGroup? album;
  final bool sortable;
  final Widget? empty;

  @override
  State<PersonalSongs> createState() => _PersonalSongsState();
}

class _PersonalSongsState extends State<PersonalSongs> {
  final _locator = LibrarySongLocator();
  LibrarySort? _sort;
  late List<TrackSummary> _ordered;

  @override
  void initState() {
    super.initState();
    _order();
  }

  void _order() {
    _ordered = widget.tracks;
    if (_sort case final sort?) {
      _ordered = widget.tracks.toList()..sort(sort.compareTracks);
    }
  }

  @override
  void didUpdateWidget(PersonalSongs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tracks != widget.tracks) _order();
  }

  @override
  Widget build(BuildContext context) {
    final actions = SongActions.of(context);
    final s = AppLocalizations.of(context);
    final songs = _ordered;
    final results = LibraryResults(songs: songs);
    _locator.select(songs, actions.current);
    final liked =
        songs.isNotEmpty &&
        actions.library.snapshot.personal.savedAlbumTracks.contains(
          songs.first.id,
        );
    final tabs = widget.tabs;
    final alternate = tabs?.active ?? false;
    return SongSelection(
      tracks: alternate ? const [] : songs,
      builder: (selection, toolbar) {
        final rows = songs.isEmpty && widget.empty != null
            ? widget.empty!
            : Padding(
                padding: ShizukuScrollBehavior.contentPadding(
                  horizontal: 12,
                  top: 12,
                  bottom: 16,
                ),
                child: ScrollTooltipDismissal(
                  child: LibrarySongsView(
                    listKey: PageStorageKey((
                      'personal',
                      widget.album?.key ?? widget.title,
                    )),
                    tracks: songs,
                    locator: _locator,
                    selection: selection,
                    playTrack: (song) => actions.play?.call(
                      results.select(song, origin: widget.title),
                    ),
                  ),
                ),
              );
        return Column(
          children: [
            BrowseSwap(
              identity: toolbar != null,
              child:
                  toolbar ??
                  PanelHeader(
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(end: 12),
                      child: Row(
                        children: [
                          if (widget.onBack != null) ...[
                            const SizedBox(width: 12),
                            IconButton(
                              onPressed: widget.onBack,
                              tooltip: s.goBack,
                              icon: const Icon(Symbols.arrow_back_rounded),
                            ),
                            const SizedBox(width: 8),
                          ],
                          if (widget.album case final album?) ...[
                            SizedBox.square(
                              dimension: 36,
                              child: Hero(
                                tag: album.key,
                                curve: Curves.easeInOutCubicEmphasized,
                                child: CollectionArtwork(
                                  path: album.artwork,
                                  radius: 8,
                                  placeholder: Symbols.album_rounded,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                          ],
                          Expanded(
                            child:
                                tabs?.bar ??
                                Text(
                                  widget.title,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                          ),
                          if (alternate)
                            tabs!.actions
                          else if (songs.isNotEmpty) ...[
                            _locator.button(const ValueKey('personal-locate')),
                            CollectionPlayButtons(
                              tracks: songs,
                              title: widget.title,
                            ),
                            if (widget.album != null)
                              IconButton(
                                onPressed: () => actions.favorite(
                                  context,
                                  songs,
                                  album: true,
                                ),
                                tooltip: liked ? s.unsaveAlbum : s.saveAlbum,
                                icon: Icon(
                                  Symbols.favorite_rounded,
                                  fill: liked ? 1 : 0,
                                ),
                              ),
                            if (actions.addToPlaylist != null)
                              IconButton(
                                onPressed: () =>
                                    actions.addToPlaylist!(context, songs),
                                tooltip: s.addToPlaylist,
                                icon: const Icon(Symbols.playlist_add_rounded),
                              ),
                            if (widget.sortable)
                              SongSortMenu(
                                current: _sort,
                                restoreFavoriteOrder: () => setState(() {
                                  _sort = null;
                                  _order();
                                }),
                                select: (sort) => setState(() {
                                  _sort = sort;
                                  _order();
                                }),
                              ),
                            ?widget.trailing?.call(songs),
                          ],
                        ],
                      ),
                    ),
                  ),
            ),
            Expanded(
              child: tabs == null
                  ? rows
                  : TabBarView(
                      physics: const NeverScrollableScrollPhysics(),
                      children: [
                        _tab(rows, active: !alternate),
                        _tab(tabs.body, active: alternate),
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _tab(Widget page, {required bool active}) => ExcludeFocus(
    excluding: !active,
    child: IgnorePointer(ignoring: !active, child: page),
  );

  @override
  void dispose() {
    _locator.dispose();
    super.dispose();
  }
}

class CollectionPlayButtons extends StatelessWidget {
  const CollectionPlayButtons({
    required this.tracks,
    required this.title,
    this.extended = false,
    this.tonal = false,
    super.key,
  });
  final List<TrackSummary> tracks;
  final String title;
  final bool extended;
  final bool tonal;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final play = SongActions.of(context).play;
    VoidCallback? action(bool shuffle) {
      final selection = LibraryResults(songs: tracks)
          .selectAll(shuffle: shuffle, origin: title);
      return play == null || selection == null ? null : () => play(selection);
    }

    final playIcon = const Icon(Symbols.play_arrow_rounded, fill: 1);
    final shuffle = const Icon(Symbols.shuffle_rounded);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (extended)
          FilledButton.icon(
            onPressed: action(false),
            icon: playIcon,
            label: Text(s.playAll),
          )
        else if (tonal)
          IconButton.filled(
            tooltip: s.playAll,
            onPressed: action(false),
            icon: playIcon,
          )
        else
          IconButton(
            tooltip: s.playAll,
            onPressed: action(false),
            icon: playIcon,
          ),
        if (tonal) ...[
          const SizedBox(width: 6),
          IconButton.filledTonal(
            tooltip: s.shufflePlayback,
            onPressed: action(true),
            icon: shuffle,
          ),
        ] else
          IconButton(
            tooltip: s.shufflePlayback,
            onPressed: action(true),
            icon: shuffle,
          ),
      ],
    );
  }
}
