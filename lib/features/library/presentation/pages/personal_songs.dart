import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/panel_header.dart';
import '../../../../app/presentation/scroll_tooltip_dismissal.dart';
import '../../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/library_browse.dart';
import '../../domain/library_snapshot.dart';
import '../motion/browse_motion.dart';
import '../widgets/collection_header.dart';
import '../widgets/collection_actions.dart';
import '../widgets/library_songs_view.dart';
import '../widgets/song_actions.dart';
import '../widgets/song_selection.dart';

class PersonalSongs extends StatefulWidget {
  const PersonalSongs({
    required this.title,
    required this.tracks,
    this.tabs,
    this.onBack,
    this.trailing,
    this.empty,
    this.sortable = false,
    super.key,
  });

  final String title;
  final List<TrackSummary> tracks;
  final ({Widget bar, Widget body, Widget actions, bool active})? tabs;
  final VoidCallback? onBack;
  final Widget Function(List<TrackSummary>)? trailing;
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
    final title = widget.title;
    final results = LibraryResults(songs: songs);
    _locator.select(songs, actions.current);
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
                    listKey: PageStorageKey(('personal', title)),
                    tracks: songs,
                    locator: _locator,
                    selection: selection,
                    playTrack: (song) =>
                        actions.play?.call(results.select(song, origin: title)),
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
                            if (widget.onBack != null) ...[
                              const SizedBox(width: 12),
                              IconButton(
                                onPressed: widget.onBack,
                                tooltip: s.goBack,
                                icon: const Icon(Symbols.arrow_back_rounded),
                              ),
                              const SizedBox(width: 8),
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
                                    ),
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
