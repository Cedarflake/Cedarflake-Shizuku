import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/panel_header.dart';
import '../../../../app/presentation/scroll_tooltip_dismissal.dart';
import '../../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/library_browse.dart';
import '../../domain/library_snapshot.dart';
import '../motion/browse_motion.dart';
import '../motion/collection_grid_motion.dart';
import '../widgets/collection_actions.dart';
import '../widgets/library_groups.dart';
import '../widgets/library_songs_view.dart';
import '../widgets/song_actions.dart';
import '../widgets/song_selection.dart';
import 'album_detail.dart';

class PersonalSongs extends StatefulWidget {
  const PersonalSongs({
    required this.title,
    required this.tracks,
    required this.onBack,
    this.albums,
    super.key,
  });

  final String title;
  final List<TrackSummary> tracks;
  final List<LibraryGroup>? albums;
  final VoidCallback onBack;

  @override
  State<PersonalSongs> createState() => _PersonalSongsState();
}

class _PersonalSongsState extends State<PersonalSongs> {
  final _locator = LibrarySongLocator();
  @override
  Widget build(BuildContext context) {
    final actions = SongActions.of(context);
    final s = AppLocalizations.of(context);
    final songs = widget.tracks;
    final title = widget.title;
    final results = LibraryResults(songs: songs);
    _locator.select(songs, actions.current);
    final groups = widget.albums;
    final source = groups == null
        ? LibrarySources.recent
        : LibrarySources.added;
    return SongSelection(
      tracks: groups == null ? songs : const [],
      builder: (selection, toolbar) {
        final rows = groups != null && groups.isNotEmpty
            ? Padding(
                padding: ShizukuScrollBehavior.contentPadding(
                  horizontal: 16,
                  top: 8,
                  bottom: 12,
                ),
                child: ScrollTooltipDismissal(
                  child: CustomScrollView(
                    physics: GalleryScrollPhysics(),
                    key: const PageStorageKey('all-new-albums'),
                    slivers: [
                      GroupSliver(
                        groups: groups,
                        shareCover: true,
                        onOpen: openAlbum,
                      ),
                    ],
                  ),
                ),
              )
            : Padding(
                padding: ShizukuScrollBehavior.contentPadding(
                  horizontal: 12,
                  top: 12,
                  bottom: 16,
                ),
                child: ScrollTooltipDismissal(
                  child: LibrarySongsView(
                    listKey: PageStorageKey(('personal', title)),
                    tracks: songs,
                    animateRecent: groups == null,
                    locator: _locator,
                    selection: selection,
                    playTrack: (song) => actions.play?.call(
                      results.select(song, origin: title, source: source),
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
                    child: LayoutBuilder(
                      builder: (context, bounds) => Padding(
                        padding: const EdgeInsetsDirectional.only(end: 12),
                        child: Row(
                          children: [
                            ...[
                              const SizedBox(width: 12),
                              IconButton(
                                onPressed: widget.onBack,
                                tooltip: s.goBack,
                                icon: const Icon(Symbols.arrow_back_rounded),
                              ),
                              const SizedBox(width: 8),
                            ],
                            Expanded(
                              child: Text(
                                widget.title,
                                style: Theme.of(context).textTheme.titleMedium,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (songs.isNotEmpty) ...[
                              if (groups == null)
                                _locator.button(
                                  const ValueKey('personal-locate'),
                                ),
                              const SizedBox(width: 8),
                              CollectionActions(
                                availableWidth: bounds.maxWidth,
                                tracks: songs,
                                onPlay: actions.play,
                                select: ({required shuffle}) =>
                                    results.selectAll(
                                      shuffle: shuffle,
                                      origin: widget.title,
                                      source: source,
                                    ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
            ),
            Expanded(child: rows),
          ],
        );
      },
    );
  }

  @override
  void dispose() {
    _locator.dispose();
    super.dispose();
  }
}
