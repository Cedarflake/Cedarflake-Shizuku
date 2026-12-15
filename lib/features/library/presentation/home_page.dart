import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/scroll_tooltip_dismissal.dart';
import '../../../app/presentation/shizuku_scroll_behavior.dart';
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
import 'library_empty_state.dart';
import 'personal_songs.dart';
import 'song_actions.dart';
import 'song_selection.dart';
import 'song_tile.dart';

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
    final recent = lists.recent.take(5).toList();
    final added = lists.newestAlbums.take(4).toList();
    return LayoutBuilder(
      builder: (context, box) {
        final wide =
            box.maxWidth >= MediaQuery.textScalerOf(context).scale(765);
        final showRecent = wide || !_showAdded;
        return SongSelection(
          tracks: showRecent ? recent : const [],
          builder: (selection, toolbar) {
            final recentView = _RecentSongs(
              tracks: recent,
              selection: selection,
            );
            final gallery = _RecentAlbums(
              paired: wide,
              groups: added,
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
                AnimatedSize(
                  alignment: Alignment.topCenter,
                  curve: Easing.standard,
                  duration: reduceBrowseMotion(context)
                      ? Duration.zero
                      : Durations.short3,
                  child: toolbar ?? const SizedBox.shrink(),
                ),
                Expanded(
                  child: ScrollTooltipDismissal(
                    child: SingleChildScrollView(
                      key: const PageStorageKey('home-contents'),
                      padding: ShizukuScrollBehavior.contentPadding(
                        horizontal: 16,
                        top: 16,
                        bottom: 18,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (session != null &&
                              session.playback.snapshot.track != null) ...[
                            ListenableBuilder(
                              listenable: session.playback.controls,
                              builder: (context, _) =>
                                  _ResumeCard(session: session, wide: wide),
                            ),
                            const SizedBox(height: 6),
                          ],
                          _sections(context, wide, recentView, gallery, more),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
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
                  children: [heading(s.recentPlayed, false), recent],
                ),
              ),
              const SizedBox(width: 20),
              Expanded(
                flex: 39,
                child: Column(
                  children: [heading(s.recentAdded, true), gallery],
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
                  ],
                ),
              ),
              const Divider(height: 1),
              const SizedBox(height: 8),
              BrowseSwap(
                identity: _showAdded,
                duration: time,
                resize: true,
                slideTabs: true,
                child: _showAdded ? gallery : recent,
              ),
            ],
          );
    return LayoutBuilder(
      builder: (context, bounds) => BrowseSwap(
        identity: wide,
        duration: time,
        resize: true,
        child: SizedBox(width: bounds.maxWidth, child: content),
      ),
    );
  }
}

class _ResumeCard extends StatelessWidget {
  const _ResumeCard({required this.session, required this.wide});
  final PlaybackSession session;
  final bool wide;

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
    final icon = Icon(
      failed
          ? Symbols.refresh_rounded
          : playing
          ? Symbols.pause_rounded
          : Symbols.play_arrow_rounded,
      fill: 1,
    );
    final play = failed
        ? session.retry
        : state.canControl
        ? session.togglePlaying
        : null;
    final side = wide ? 92.0 : 74.0;
    final time = reduceBrowseMotion(context)
        ? Duration.zero
        : Durations.medium1;
    return Card.filled(
      color: colors.secondaryContainer.withValues(alpha: 0.56),
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 16, 12),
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
                  Text(
                    source,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: colors.primary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    track.title,
                    style:
                        (wide
                                ? theme.textTheme.headlineSmall
                                : theme.textTheme.titleLarge)
                            ?.copyWith(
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
                      ].join('  ·  '),
                      style: theme.textTheme.bodyMedium?.copyWith(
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
            BrowseSwap(
              identity: wide,
              alignment: AlignmentDirectional.centerEnd,
              resize: true,
              duration: time,
              child: wide
                  ? FilledButton.icon(
                      key: const ValueKey('home-resume'),
                      onPressed: play,
                      icon: icon,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(112, 44),
                      ),
                      label: Text(
                        label,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: play == null ? null : colors.onPrimary,
                        ),
                      ),
                    )
                  : IconButton.filled(
                      key: const ValueKey('home-resume'),
                      tooltip: label,
                      onPressed: play,
                      icon: icon,
                    ),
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
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 30),
        child: LibraryEmptyState(
          icon: Symbols.history_rounded,
          title: s.noHistory,
          description: s.historyHint,
        ),
      );
    }
    return Column(
      children: [
        for (final (index, song) in tracks.indexed)
          SongTile(
            key: ValueKey(song.id),
            track: song,
            index: index,
            selection: selection,
            compact: true,
            playTrack: (song) => actions.play?.call(
              LibraryResults(songs: tracks)
                  .select(song, origin: s.recentPlayed),
            ),
          ),
      ],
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
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 30),
        child: LibraryEmptyState(
          icon: Symbols.album_rounded,
          title: s.emptyLibrary,
          description: s.emptyLibraryHint,
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        const gap = 4.0;
        final width = ((box.maxWidth - gap) / 2).clamp(
          64.0,
          paired ? 136.0 : 190.0,
        );
        return Center(
          child: SizedBox(
            width: 2 * width + gap,
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final group in groups)
                  SizedBox(
                    key: ValueKey(group.key),
                    width: width,
                    child: Builder(
                      builder: (tile) => InkWell(
                        onTap: () => onOpen(tile, group),
                        borderRadius: BorderRadius.circular(20),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Hero(
                                tag: group.key,
                                curve: Curves.easeInOutCubicEmphasized,
                                child: CollectionArtwork(
                                  path: group.artwork,
                                  placeholder: Symbols.album_rounded,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                groupName(s, group),
                                style: Theme.of(context).textTheme.titleSmall,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
