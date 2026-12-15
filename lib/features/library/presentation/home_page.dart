import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/scroll_tooltip_dismissal.dart';
import '../../../app/presentation/track_list_physics.dart';
import '../../../l10n/app_localizations.dart';
import '../../playback/application/playback_session.dart';
import '../../playback/domain/playback_state.dart';
import '../../playback/presentation/playback_progress.dart' show playbackTime;
import '../domain/library_browse.dart';
import '../domain/library_snapshot.dart';
import 'album_detail.dart';
import 'browse_motion.dart';
import 'collection_artwork.dart';
import 'collection_header.dart';
import 'collection_tile.dart';
import 'expanding_play_button.dart';
import 'library_empty_state.dart';
import 'library_songs_view.dart';
import 'personal_songs.dart';
import 'song_actions.dart';
import 'song_selection.dart';

enum _HomeView { recent, added }

class HomePage extends StatefulWidget {
  const HomePage({required this.session, super.key});
  final PlaybackSession? session;
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  _HomeView? _view;
  bool _showAdded = false;

  @override
  Widget build(BuildContext context) => BrowseTransition(
    location: _view,
    depth: _view == null ? 0 : 1,
    child: _page(context),
  );

  Widget _page(BuildContext context) {
    final lists = SongActions.of(context).library.lists;
    final s = AppLocalizations.of(context);
    if (_view case final view?) {
      final (title, tracks) = switch (view) {
        _HomeView.added => (s.recentAdded, lists.added),
        _HomeView.recent => (s.recentPlayed, lists.recent),
      };
      return PersonalSongs(
        key: ValueKey(view),
        title: title,
        tracks: tracks,
        onBack: () => setState(() => _view = null),
      );
    }
    final session = widget.session;
    final canResume =
        session != null && session.playback.snapshot.track != null;
    final scale = MediaQuery.textScalerOf(context);
    final breakpoint = scale.scale(765);
    final recent = lists.recent;
    Widget overview(bool wide, {bool compact = false}) {
      final showRecent = wide || !_showAdded;
      return SongSelection(
        tracks: showRecent ? recent : const [],
        builder: (selection, toolbar) {
          final recentView = _RecentSongs(tracks: recent, selection: selection);
          final gallery = _RecentAlbums(
            paired: wide,
            groups: lists.newestAlbums,
            onOpen: (tile, group) {
              if (wide) setState(() => _showAdded = true);
              openAlbum(tile, group);
            },
          );
          Widget more(bool added) => TextButton(
            onPressed: (added ? lists.added : lists.recent).isEmpty
                ? null
                : () => setState(
                    () => _view = added ? _HomeView.added : _HomeView.recent,
                  ),
            child: Text(
              s.viewAll,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          );
          return Column(
            children: [
              if (reduceBrowseMotion(context))
                toolbar ?? const SizedBox.shrink()
              else
                AnimatedSize(
                  alignment: Alignment.topCenter,
                  curve: Easing.standard,
                  duration: Durations.short3,
                  child: toolbar ?? const SizedBox.shrink(),
                ),
              Expanded(
                child: ScrollTooltipDismissal(
                  child: Padding(
                    padding: EdgeInsetsDirectional.only(
                      start: 16,
                      top: compact ? 8 : 16,
                      bottom: compact ? 8 : 18,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (canResume) ...[
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 16),
                            child: ListenableBuilder(
                              listenable: session.playback.controls,
                              builder: (context, _) => _ResumeCard(
                                session: session,
                                wide: wide,
                                compact: compact,
                              ),
                            ),
                          ),
                          if (!compact) const SizedBox(height: 6),
                        ],
                        Expanded(
                          child: _sections(
                            context,
                            wide,
                            recentView,
                            gallery,
                            more,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      );
    }

    // Reuse each layout while the rail or queue changes width frame by frame.
    late final narrow = overview(false);
    late final wide = overview(true);
    late final compactNarrow = overview(false, compact: true);
    late final compactWide = overview(true, compact: true);
    return LayoutBuilder(
      builder: (context, box) {
        // Reserve room for selection, section headers and one complete song.
        final paired = box.maxWidth >= breakpoint;
        if (canResume && box.maxHeight < 170 + scale.scale(120)) {
          return paired ? compactWide : compactNarrow;
        }
        return paired ? wide : narrow;
      },
    );
  }

  Widget _sections(
    BuildContext context,
    bool wide,
    Widget recent,
    Widget gallery,
    Widget Function(bool) more,
  ) {
    final s = AppLocalizations.of(context);
    final time = reduceBrowseMotion(context)
        ? Duration.zero
        : Durations.medium2;
    Widget heading(String label, bool isAdded) => SizedBox(
      height: 56,
      child: Row(
        children: [
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontSize: 18),
            ),
          ),
          more(isAdded),
          const SizedBox(width: 16),
        ],
      ),
    );

    final content = wide
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 61,
                child: Column(
                  children: [
                    heading(s.recentPlayed, false),
                    Expanded(child: recent),
                  ],
                ),
              ),
              // The left scrollbar already reserves 16 of the 20 dp gap.
              const SizedBox(width: 4),
              Expanded(
                flex: 39,
                child: Column(
                  children: [
                    heading(s.recentAdded, true),
                    Expanded(child: gallery),
                  ],
                ),
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DefaultTabController(
                length: 2,
                animationDuration: time,
                initialIndex: _showAdded ? 1 : 0,
                child: Row(
                  children: [
                    Expanded(
                      child: TabBar(
                        tabAlignment: TabAlignment.start,
                        isScrollable: true,
                        dividerHeight: 0,
                        labelPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                        ),
                        splashBorderRadius: const BorderRadius.vertical(
                          top: Radius.circular(12),
                        ),
                        tabs: [
                          Tab(text: s.recentPlayed),
                          Tab(text: s.recentAdded),
                        ],
                        onTap: (index) =>
                            setState(() => _showAdded = index == 1),
                      ),
                    ),
                    more(_showAdded),
                    const SizedBox(width: 16),
                  ],
                ),
              ),
              const Divider(height: 1, endIndent: 16),
              const SizedBox(height: 8),
              Expanded(
                child: ClipRect(
                  child: BrowseSwap(
                    identity: _showAdded,
                    duration: time,
                    slideTabs: true,
                    child: _showAdded ? gallery : recent,
                  ),
                ),
              ),
            ],
          );
    return BrowseSwap(
      identity: wide,
      duration: time,
      child: SizedBox.expand(child: content),
    );
  }
}

class _ResumeCard extends StatelessWidget {
  const _ResumeCard({
    required this.session,
    required this.wide,
    required this.compact,
  });
  final PlaybackSession session;
  final bool wide;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final state = session.playback.snapshot;
    final track = state.track!;
    final s = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final index = session.currentIndex;
    final source = [
      session.origin ?? s.playbackQueue,
      if (index != null) '${index + 1} / ${session.snapshot.entries.length}',
    ].join('  ·  ');
    final playing = state.playWhenReady;
    final failed = state.phase == PlaybackPhase.failed;
    final label = failed
        ? s.retry
        : playing
        ? s.pause
        : s.continueListening;
    final icon = failed
        ? Symbols.refresh_rounded
        : playing
        ? Symbols.pause_rounded
        : Symbols.play_arrow_rounded;
    final play = failed
        ? session.retry
        : state.canControl
        ? session.togglePlaying
        : null;
    final side = compact
        ? 56.0
        : wide
        ? 92.0
        : 74.0;
    final titleStyle = compact
        ? theme.textTheme.titleSmall?.copyWith(height: 1.2)
        : wide
        ? theme.textTheme.headlineSmall
        : theme.textTheme.titleLarge;
    final subtitleStyle = compact
        ? theme.textTheme.bodySmall?.copyWith(height: 1.2)
        : theme.textTheme.bodyMedium;
    final time = reduceBrowseMotion(context)
        ? Duration.zero
        : Durations.medium1;
    return Card.filled(
      color: colors.secondaryContainer.withValues(alpha: 0.56),
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: compact
            ? const EdgeInsetsDirectional.fromSTEB(12, 6, 16, 6)
            : const EdgeInsetsDirectional.fromSTEB(12, 12, 16, 12),
        child: Row(
          children: [
            AnimatedContainer(
              duration: time,
              curve: Easing.standard,
              width: side,
              height: side,
              child: CollectionArtwork(path: track.artworkPath),
            ),
            AnimatedContainer(
              duration: time,
              curve: Easing.standard,
              width: wide ? 18 : 12,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!compact) ...[
                    Text(
                      source,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colors.primary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                  ],
                  Text(
                    track.title,
                    style: titleStyle?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  ListenableBuilder(
                    listenable: session.playback,
                    builder: (context, _) => Text(
                      [
                        track.artist ?? s.unknownArtist,
                        s.listenedTo(
                          playbackTime(session.playback.snapshot.position),
                        ),
                        if (compact) source,
                      ].join('  ·  '),
                      style: subtitleStyle?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            ExpandingPlayButton(
              key: const ValueKey('home-resume'),
              expanded: wide,
              icon: icon,
              label: label,
              onPressed: play,
              minimumHeight: 44,
            ),
          ],
        ),
      ),
    );
  }
}

class _RecentSongs extends StatelessWidget {
  const _RecentSongs({required this.tracks, required this.selection});
  final List<TrackSummary> tracks;
  final SongSelectionState selection;

  @override
  Widget build(BuildContext context) {
    final actions = SongActions.of(context);
    final s = AppLocalizations.of(context);
    if (tracks.isEmpty) {
      return LibraryEmptyState(
        icon: Symbols.history_rounded,
        title: s.noHistory,
        description: s.historyHint,
      );
    }
    return LibrarySongsView(
      listKey: const PageStorageKey('home-recent'),
      tracks: tracks,
      selection: selection,
      compact: true,
      playTrack: (song) => actions.play?.call(
        LibraryResults(songs: tracks).select(song, origin: s.recentPlayed),
      ),
    );
  }
}

class _RecentAlbums extends StatelessWidget {
  const _RecentAlbums({
    required this.groups,
    required this.paired,
    required this.onOpen,
  });
  final void Function(BuildContext, LibraryGroup) onOpen;
  final bool paired;
  final List<LibraryGroup> groups;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    if (groups.isEmpty) {
      return LibraryEmptyState(
        icon: Symbols.album_rounded,
        title: s.emptyLibrary,
        description: s.emptyLibraryHint,
      );
    }
    final label = Theme.of(context).textTheme.titleSmall!;
    final line =
        MediaQuery.textScalerOf(context).scale(label.fontSize!) *
        (label.height ?? 1.3);
    final tiles = SliverChildBuilderDelegate((context, index) {
      final group = groups[index];
      return CollectionTile.album(
        key: ValueKey(group.key),
        album: group,
        title: groupName(s, group),
        onOpen: (tile) => onOpen(tile, group),
      );
    }, childCount: groups.length);
    return CustomScrollView(
      key: const PageStorageKey('home-added'),
      primary: false,
      physics: TrackListPhysics(),
      scrollCacheExtent: TrackListPhysics.cacheExtent,
      slivers: [
        SliverLayoutBuilder(
          builder: (context, box) {
            const gap = CollectionTile.gap;
            final available = box.crossAxisExtent + gap;
            final columns = paired ? (available ~/ (160 + gap)).clamp(2, 4) : 2;
            final caption = 8 + line.ceilToDouble();
            final maxWidth = paired
                ? ((box.viewportMainAxisExtent - gap) / 2 - caption).clamp(
                    136.0,
                    216.0,
                  )
                : (box.viewportMainAxisExtent - caption).clamp(100.0, 190.0);
            final width = (available / columns - gap).clamp(0.0, maxWidth);
            final inset = (available - columns * (width + gap)) / 2;
            return SliverPadding(
              padding: EdgeInsets.symmetric(
                horizontal: inset.clamp(0.0, double.infinity),
              ),
              sliver: SliverGrid(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: gap,
                  mainAxisSpacing: gap,
                  mainAxisExtent: width + caption,
                ),
                delegate: tiles,
              ),
            );
          },
        ),
      ],
    );
  }
}
