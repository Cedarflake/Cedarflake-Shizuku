import 'dart:math' as math;

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/action_menu_button.dart';
import '../../../../app/presentation/afterglow.dart';
import '../../../../app/presentation/panel_header.dart';
import '../../../../app/presentation/scroll_tooltip_dismissal.dart';
import '../../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../playback/application/playback_session.dart';
import '../../domain/library_snapshot.dart';
import '../../domain/personal_library.dart';
import '../dialogs/playlist_editor.dart';
import '../library_labels.dart';
import '../motion/collection_grid_motion.dart';
import '../motion/collection_route.dart';
import '../widgets/library_empty_state.dart';
import '../widgets/playlist_cassette.dart';
import '../widgets/playlist_menu.dart';
import '../widgets/song_actions.dart';
import 'playlist_detail.dart';

class PlaylistPage extends StatelessWidget {
  const PlaylistPage({this.session, super.key});

  final PlaybackSession? session;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final library = SongActions.of(context).library;
    final lists = library.snapshot.personal.playlists;
    return LayoutBuilder(
      builder: (context, bounds) {
        final narrow = bounds.maxWidth <= 518;
        final gutter = narrow ? 12.0 : 24.0;
        return Column(
          children: [
            PanelHeader(
              divider: false,
              child: Padding(
                padding: EdgeInsetsDirectional.fromSTEB(
                  gutter + 5,
                  0,
                  gutter,
                  8,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: narrow ? 50 : 60),
                  child: _heading(context, lists.length, bounds.maxWidth),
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
                  : ScrollTooltipDismissal(
                      child: CustomScrollView(
                        physics: GalleryScrollPhysics(),
                        key: const PageStorageKey('playlist-grid'),
                        slivers: [
                          SliverPadding(
                            padding: ShizukuScrollBehavior.contentPadding(
                              horizontal: gutter,
                              top: 4,
                              bottom: 22,
                            ),
                            sliver: _CassetteGrid(
                              lists: lists,
                              session: session,
                              width: bounds.maxWidth,
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _heading(BuildContext context, int count, double width) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final s = AppLocalizations.of(context);
    final library = SongActions.of(context).library;
    final load = library.canImportPlaylist ? library.importPlaylist : null;
    void add() => editPlaylist(context, library);
    final scale = MediaQuery.textScalerOf(context);
    final full = width >= scale.scale(550);
    final showLabel = width >= scale.scale(410);
    const tone = AfterglowTone.melon;
    final style = FilledButton.styleFrom(
      foregroundColor: tone.ink,
      backgroundColor: tone.surface(context),
      minimumSize: Size(44, full ? 45 : 41),
      padding: EdgeInsets.symmetric(horizontal: showLabel ? 17 : 9),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(19)),
    );
    return Row(
      children: [
        Expanded(
          child: Row(
            spacing: 10,
            children: [
              Flexible(
                child: Text(
                  s.playlists,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: full ? 29 : 24,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              DecoratedBox(
                decoration: ShapeDecoration(
                  color: colors.primaryContainer,
                  shape: const StadiumBorder(),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 3,
                  ),
                  child: Text(
                    '$count',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (full)
          TextButton.icon(
            onPressed: load,
            icon: const Icon(Symbols.file_download_rounded),
            label: Text(s.importPlaylist),
          )
        else
          IconButton(
            onPressed: load,
            tooltip: s.importPlaylist,
            icon: const Icon(Symbols.file_download_rounded),
          ),
        const SizedBox(width: 8),
        if (showLabel)
          FilledButton.icon(
            style: style,
            onPressed: add,
            icon: const Icon(Symbols.add_rounded, size: 23, weight: 500),
            label: Text(s.newPlaylist),
          )
        else
          IconButton.filled(
            style: style,
            onPressed: add,
            tooltip: s.newPlaylist,
            icon: const Icon(Symbols.add_rounded),
          ),
      ],
    );
  }
}

class _CassetteGrid extends StatelessWidget {
  const _CassetteGrid({
    required this.lists,
    required this.session,
    required this.width,
  });
  final List<Playlist> lists;
  final PlaybackSession? session;
  final double width;

  @override
  Widget build(BuildContext context) {
    final narrow = width <= 518;
    final gap = narrow
        ? 11.0
        : width <= 755
        ? 16.0
        : 19.0;
    final scale = MediaQuery.textScalerOf(context);
    final lineHeight =
        (scale.scale(narrow ? 14 : 16) * 1.35).ceilToDouble() +
        (scale.scale(narrow ? 12 : 13) * 1.35).ceilToDouble();
    final caption = math.max(lineHeight + 2, ActionMenuButton.extent) + 7;
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final columns = width < scale.scale(330)
            ? 1
            : width <= 755
            ? 2
            : math.max(3, (width / 340).round());
        return ReflowingGrid(
          columns: columns,
          width: constraints.crossAxisExtent,
          gap: gap,
          minimumWidth: 160,
          rowGap: narrow ? 15 : 18,
          heightForWidth: (cell) =>
              cell / PlaylistCassette.aspectRatio + caption,
          tiles: SliverChildBuilderDelegate(
            (context, i) => _PlaylistTile(
              key: ValueKey('playlist-${lists[i].id}'),
              list: lists[i],
              session: session,
              narrow: narrow,
            ),
            childCount: lists.length,
          ),
        );
      },
    );
  }
}

class _PlaylistTile extends StatefulWidget {
  const _PlaylistTile({
    required this.list,
    required this.session,
    required this.narrow,
    required super.key,
  });

  final Playlist list;
  final PlaybackSession? session;
  final bool narrow;

  @override
  State<_PlaylistTile> createState() => _PlaylistTileState();
}

class _PlaylistTileState extends State<_PlaylistTile> {
  List<TrackSummary>? _catalog;
  List<int>? _ids;
  late Duration _duration;
  late List<TrackSummary> _covers;

  void _open() {
    final list = widget.list;
    final session = widget.session;
    openCollection(
      context,
      radius: PlaylistCassette.radius,
      detail: (context, back) {
        final data = SongActions.of(context).library.snapshot.personal;
        return PlaylistDetail(
          playlist: data.playlist(list.id) ?? list,
          onBack: back,
          session: session,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final library = SongActions.of(context).library;
    final s = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final list = widget.list;
    final ids = list.trackIds;
    // A change of current song must not rescan every visible playlist.
    if (!identical(_catalog, library.snapshot.tracks) ||
        !identical(_ids, ids)) {
      _catalog = library.snapshot.tracks;
      _ids = ids;
      _duration = playlistDuration(
        ids.map(library.trackById).whereType<TrackSummary>(),
      );
      _covers = library.lists.playlistArt(list);
    }

    final label = [
      s.groupCount(ids.length),
      if (_duration.inSeconds > 0) collectionDuration(s, _duration),
    ].join(' · ');
    return PlaylistCassette(
      library: library,
      playlist: list,
      duration: _duration,
      tracks: _covers,
      session: widget.session,
      tooltip: list.name,
      onPressed: _open,
      caption: Padding(
        padding: EdgeInsetsDirectional.only(
          top: 7,
          start: widget.narrow ? 1 : 5,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    list.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: widget.narrow ? 14 : 16,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                    ),
                  ),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: widget.narrow ? 12 : 13,
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            PlaylistMenu(
              key: ValueKey('playlist-menu-${list.id}'),
              playlist: list,
            ),
          ],
        ),
      ),
    );
  }
}
