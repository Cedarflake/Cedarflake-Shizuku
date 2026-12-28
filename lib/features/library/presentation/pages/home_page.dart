import 'dart:math' as math;

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/scroll_tooltip_dismissal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../playback/application/playback_session.dart';
import '../../../playback/domain/playback_state.dart';
import '../../../playback/presentation/widgets/playback_progress.dart'
    show playbackTime;
import '../../domain/library_browse.dart';
import '../../domain/library_snapshot.dart';
import '../library_labels.dart';
import '../motion/browse_motion.dart';
import '../widgets/collection_artwork.dart';
import '../widgets/collection_tile.dart';
import '../widgets/expanding_play_button.dart';
import '../widgets/home_album_grid.dart';
import '../widgets/home_sections.dart';
import '../widgets/library_empty_state.dart';
import '../widgets/library_songs_view.dart';
import '../widgets/song_actions.dart';
import '../widgets/song_selection.dart';
import 'album_detail.dart';
import 'personal_songs.dart';

enum _HomeView { recent, added }

class HomePage extends StatefulWidget {
  const HomePage({required this.session, this.openNowPlaying, super.key});
  final PlaybackSession? session;
  final VoidCallback? openNowPlaying;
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
        albums: view == _HomeView.added ? lists.newestAlbums : null,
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
          final groups = lists.newestAlbums;
          final tiles = SliverChildBuilderDelegate((context, index) {
            final group = groups[index];
            return CollectionTile.album(
              key: ValueKey(group.key),
              album: group,
              title: groupName(s, group),
              onOpen: (tile) {
                if (wide) setState(() => _showAdded = true);
                openAlbum(tile, group);
              },
            );
          }, childCount: groups.length);
          Widget gallery(double split) => groups.isEmpty
              ? LibraryEmptyState(
                  icon: Symbols.album_rounded,
                  title: s.emptyLibrary,
                  description: s.emptyLibraryHint,
                )
              : HomeAlbumGrid(split: split, tiles: tiles);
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
          return ScrollTooltipDismissal(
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
                          openNowPlaying: widget.openNowPlaying,
                          wide: wide,
                          compact: compact,
                        ),
                      ),
                    ),
                    if (!compact) const SizedBox(height: 6),
                  ],
                  Expanded(
                    child: HomeSections(
                      paired: wide,
                      selectionBar: toolbar,
                      showAdded: _showAdded,
                      onTab: (added) => setState(() => _showAdded = added),
                      recent: recentView,
                      gallery: gallery,
                      more: more,
                    ),
                  ),
                ],
              ),
            ),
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
        // Leave room for the section headers and a full row of album covers and titles.
        final paired = box.maxWidth >= breakpoint;
        if (canResume && box.maxHeight < 300 + scale.scale(120)) {
          return paired ? compactWide : compactNarrow;
        }
        return paired ? wide : narrow;
      },
    );
  }
}

class _ResumeCard extends StatelessWidget {
  const _ResumeCard({
    required this.session,
    required this.openNowPlaying,
    required this.wide,
    required this.compact,
  });
  final PlaybackSession session;
  final VoidCallback? openNowPlaying;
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
        ? 98.0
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
      color: Color.alphaBlend(
        colors.primary.withValues(alpha: .11),
        colors.surfaceBright,
      ),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: Stack(
        alignment: AlignmentDirectional.centerEnd,
        children: [
          Positioned.fill(
            child: FractionallySizedBox(
              alignment: AlignmentDirectional.centerEnd,
              widthFactor: .62,
              child: RepaintBoundary(
                child: CustomPaint(painter: _TidePrint(colors.primary)),
              ),
            ),
          ),
          Padding(
            padding: compact
                ? const EdgeInsetsDirectional.fromSTEB(12, 6, 16, 6)
                : const EdgeInsetsDirectional.fromSTEB(14, 14, 18, 14),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: time,
                  curve: Easing.standard,
                  width: side,
                  height: side,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(15),
                    boxShadow: [
                      BoxShadow(
                        color: colors.shadow.withValues(alpha: .2),
                        blurRadius: 15,
                        spreadRadius: -6,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CollectionArtwork(path: track.artworkPath, radius: 15),
                      Material(
                        type: MaterialType.transparency,
                        child: Tooltip(
                          message: s.openNowPlaying,
                          child: InkWell(
                            key: const ValueKey('home-open-player'),
                            borderRadius: BorderRadius.circular(15),
                            onTap: openNowPlaying,
                          ),
                        ),
                      ),
                    ],
                  ),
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
                        listenable: session.playback.timeline,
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
                  loading: state.phase == PlaybackPhase.loading,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TidePrint extends CustomPainter {
  const _TidePrint(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width;
    final height = size.height;
    final sun = Offset(width * .55, height * .51);
    final radius = math.min(height * .33, width * .21);
    final brush = Paint()..color = color.withValues(alpha: .10);
    canvas.drawCircle(sun, radius, brush);
    brush
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final scale in [1.22, 1.43]) {
      brush.color = color.withValues(alpha: scale == 1.22 ? .22 : .13);
      canvas.drawCircle(sun, radius * scale, brush);
    }
    brush
      ..strokeWidth = 1.3
      ..color = color.withValues(alpha: .48);
    for (final (x, y, span) in [(.36, .31, 7.0), (.40, .24, 5.0)]) {
      final left = width * x, top = height * y;
      canvas.drawPath(
        Path()
          ..moveTo(left, top)
          ..relativeQuadraticBezierTo(span * .7, 0, span, span * .6)
          ..relativeQuadraticBezierTo(span * .3, -span * .6, span, -span * .75),
        brush,
      );
    }
    brush.strokeWidth = .9;
    for (var i = 0; i < 21; i++) {
      final y = height * (.44 + i * .036);
      final bend = height * (.36 - i * .023);
      final ink = color.withValues(alpha: .09 + i * .008);
      brush.shader = LinearGradient(
        colors: [ink.withValues(alpha: 0), ink],
        stops: const [0, .45],
      ).createShader(Offset.zero & size);
      canvas.drawPath(
        Path()
          ..moveTo(-width * .05, y + height * .12)
          ..quadraticBezierTo(width * .16, y - bend, width * .375, y)
          ..quadraticBezierTo(
            width * .59,
            y + bend,
            width * .78,
            y - height * .1,
          )
          ..quadraticBezierTo(
            width * .97,
            y - height * .2 - bend,
            width * 1.17,
            y - height * .12,
          ),
        brush,
      );
    }
  }

  @override
  bool shouldRepaint(_TidePrint oldDelegate) => color != oldDelegate.color;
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
      animateRecent: true,
      selection: selection,
      compact: true,
      playTrack: (song) => actions.play?.call(
        LibraryResults(
          songs: tracks,
        ).select(song, origin: s.recentPlayed, source: LibrarySources.recent),
      ),
    );
  }
}
