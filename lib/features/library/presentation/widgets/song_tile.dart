import 'dart:math' as math;

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/action_menu_button.dart';
import '../../../../app/presentation/app_notifications.dart';
import '../../../../app/presentation/artwork_provider.dart';
import '../../../../app/presentation/explorer_actions.dart';
import '../../../../app/presentation/song_information.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../playback/domain/playback_state.dart';
import '../../../playback/presentation/widgets/playback_activity_indicator.dart';
import '../../../playback/presentation/widgets/playback_progress.dart'
    show playbackTime;
import '../../domain/library_browse.dart';
import '../../domain/library_snapshot.dart';
import '../motion/browse_motion.dart';
import 'library_item_shape.dart';
import 'song_actions.dart';
import 'song_favorite_button.dart';
import 'song_metadata_links.dart';
import 'song_selection.dart';

class SongTile extends StatefulWidget {
  const SongTile({
    required this.track,
    required this.index,
    required this.selection,
    required this.playTrack,
    this.compact = false,
    this.drag,
    this.onCollection,
    super.key,
  });

  final TrackSummary track;
  final int index;
  final SongSelectionState selection;
  final ValueChanged<TrackSummary>? playTrack;
  final bool compact;
  final Widget? drag;
  final void Function(BuildContext, LibraryGroup)? onCollection;

  static Widget prototype({bool compact = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 1),
    child: ListTile(
      minTileHeight: compact ? 60 : 64,
      title: const Text(' '),
      subtitle: const Text(' '),
    ),
  );

  @override
  State<SongTile> createState() => _SongTileState();
}

class _SongTileState extends State<SongTile> {
  bool _hover = false;
  bool _focus = false;
  final _menu = MenuController();
  final _anchor = GlobalKey();

  Future<void> _retry() {
    // The notice can outlive the row when the list scrolls or the page changes.
    final controller = SongActions.of(context).library;
    final notifications = AppNotifications.of(context);
    final s = AppLocalizations.of(context);
    final id = widget.track.id;
    final play = widget.playTrack;

    Future<void> attempt() async {
      if (!notifications.mounted || controller.isRetiring) return;
      final track = controller.trackById(id);
      if (track == null) {
        notifications.show(SnackBar(content: Text(s.listChanged)));
        return;
      }
      final recovered = track.playable
          ? track
          : await controller.retryTrack(id);
      if (!notifications.mounted || controller.isRetiring) return;
      if (recovered != null) {
        play?.call(recovered);
      } else if (controller.failure == null) {
        notifications.show(
          SnackBar(
            content: Text(s.audioPlaybackFailed),
            action: SnackBarAction(label: s.retry, onPressed: attempt),
            persist: false,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    }

    return attempt();
  }

  void _openMenu(TapUpDetails event) {
    final box = _anchor.currentContext?.findRenderObject() as RenderBox?;
    if (box != null) {
      _menu.open(position: box.globalToLocal(event.globalPosition));
    }
  }

  @override
  Widget build(BuildContext context) {
    // Reuse the row while a rail or queue animation stays in one width range.
    final largeType = MediaQuery.textScalerOf(context).scale(14) > 22;
    Widget row({
      bool cramped = true,
      bool heart = true,
      bool status = true,
      double albumWidth = 0,
      double genreWidth = 0,
    }) => Builder(
      builder: (context) => _tile(
        context,
        cramped: cramped,
        heart: heart,
        status: status,
        albumWidth: albumWidth,
        genreWidth: genreWidth,
      ),
    );
    late final regular = row(cramped: false);
    late final compact = row();
    late final withoutHeart = row(heart: false);
    late final minimal = row(heart: false, status: false);
    Widget withMetadata(double width) {
      // Allocate the former trailing heart slot to the metadata columns.
      const actions = 120.0;
      final available = width * .48 - actions;
      final genre = width >= 920 ? available * .38 : 0.0;
      return row(
        cramped: false,
        albumWidth: genre > 0
            ? available - genre
            : math.min(width / 4, available),
        genreWidth: genre,
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Focus(
        canRequestFocus: false,
        onFocusChange: (value) => setState(() => _focus = value),
        child: MouseRegion(
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: Material(
            type: MaterialType.transparency,
            child: GestureDetector(
              onSecondaryTapUp: _openMenu,
              child: LayoutBuilder(
                builder: (context, bounds) => switch (bounds.maxWidth) {
                  < 350 => minimal,
                  < 360 => withoutHeart,
                  < 404 => compact,
                  >= 715 when widget.onCollection != null && !largeType =>
                    withMetadata(bounds.maxWidth),
                  _ => largeType ? compact : regular,
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tile(
    BuildContext context, {
    required bool cramped,
    required bool heart,
    required bool status,
    required double albumWidth,
    required double genreWidth,
  }) {
    final track = widget.track;
    final selection = widget.selection;
    final actions = SongActions.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final s = AppLocalizations.of(context);
    final current = actions.isCurrent(track);
    final selected = selection.contains(track.id);
    final textColor = !track.playable
        ? colors.onSurfaceVariant.withValues(alpha: 0.65)
        : current
        ? colors.primary
        : colors.onSurface;
    final canRetry =
        actions.library.canMutate &&
        (track.unplayable || track.missing && track.sourceId == null);
    final canPlay =
        track.playable &&
        widget.playTrack != null &&
        !actions.library.isRetiring;
    final highlight = current && !selection.active;
    final shape = selected
        ? RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(
                selection.includesRow(widget.index - 1) ? 5 : 15,
              ),
              bottom: Radius.circular(
                selection.includesRow(widget.index + 1) ? 5 : 15,
              ),
            ),
          )
        : highlight
        ? const RoundedRectangleBorder(
            borderRadius: BorderRadiusDirectional.horizontal(
              start: Radius.circular(32),
              end: Radius.circular(18),
            ),
          )
        : libraryItemShape;
    final surface = selected
        ? colors.secondaryContainer
        : colors.primary.withValues(alpha: highlight ? .11 : 0);
    return TweenAnimationBuilder<Decoration?>(
      duration: reduceBrowseMotion(context) ? Duration.zero : Durations.medium1,
      curve: Curves.easeInOut,
      tween: DecorationTween(
        end: ShapeDecoration(color: surface, shape: shape),
      ),
      // ListTile paints its ink directly. Both states use the same interpolated
      // ink, so changing selection never snaps the hover or splash border.
      builder: (context, decoration, child) {
        final ink = decoration! as ShapeDecoration;
        return ListTileTheme.merge(
          shape: ink.shape,
          tileColor: ink.color,
          selectedTileColor: ink.color,
          child: child!,
        );
      },
      child: ListTile(
        key: ValueKey('track-${track.id}'),
        minTileHeight: widget.compact ? 60 : 64,
        selected: selected || highlight,
        selectedColor: colors.onSecondaryContainer,
        horizontalTitleGap: cramped ? 8 : 14,
        contentPadding: EdgeInsetsDirectional.only(
          end: widget.drag == null ? 4 : 0,
        ),
        onTap: () => selection.choose(
          widget.index,
          play: canPlay
              ? () => widget.playTrack!(track)
              : canRetry
              ? _retry
              : null,
        ),
        leading: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: cramped
                  ? 32
                  : widget.compact
                  ? 38
                  : 46,
              child: Center(
                child: BrowseSwap(
                  identity: current,
                  alignment: Alignment.center,
                  child: _number(actions, current, theme),
                ),
              ),
            ),
            _ArtworkChoice(
              key: ValueKey('track-choice-${track.id}'),
              size: widget.compact || cramped ? 42 : 48,
              track: track,
              selected: selected,
              onTap: () => selection.choose(widget.index, artwork: true),
            ),
          ],
        ),
        title: Text(
          track.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleMedium?.copyWith(color: textColor),
        ),
        subtitle: Text(
          [
            if (track.missing)
              s.songMissing
            else if (track.unplayable)
              s.audioPlaybackFailed,
            track.artist ?? s.unknownArtist,
            if (albumWidth == 0) track.album,
          ].whereType<String>().join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: track.playable ? colors.onSurfaceVariant : textColor,
          ),
        ),

        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (heart) _heart(actions),
            if (albumWidth > 0) ...[
              // The heart and album buttons supply the other 20 dp of inset.
              const SizedBox(width: 28),
              SongMetadataLinks(
                track: track,
                albumWidth: albumWidth,
                genreWidth: genreWidth,
                activate: (action) =>
                    selection.choose(widget.index, play: action),
                open: (group) => widget.onCollection!(context, group),
              ),
            ],
            if (status)
              SizedBox(
                width: cramped ? 52 : 60,
                child: Center(child: _status(canRetry, theme, s)),
              ),
            _more(actions, s),
            ?widget.drag,
          ],
        ),
      ),
    );
  }

  Widget _number(SongActions actions, bool current, ThemeData theme) {
    final playback = actions.playback;
    if (current && playback != null) {
      return SizedBox.square(
        dimension: 20,
        child: FittedBox(
          child: ListenableBuilder(
            listenable: playback.controls,
            builder: (context, _) => PlaybackActivityIndicator(
              playing: playback.snapshot.phase == PlaybackPhase.playing,
              color: theme.colorScheme.primary,
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          (widget.index + 1).toString(),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  Widget _heart(SongActions actions) {
    final track = widget.track;
    final liked = actions.library.snapshot.personal.liked.contains(track.id);
    final visible = _hover || _focus || liked;
    return IgnorePointer(
      ignoring: !visible,
      child: Opacity(
        opacity: visible ? 1 : 0,
        alwaysIncludeSemantics: true,
        child: SongFavoriteButton(
          buttonKey: ValueKey('track-favorite-${track.id}'),
          liked: liked,
          onPressed: () => actions.favorite(context, [track]),
        ),
      ),
    );
  }

  Widget _status(bool canRetry, ThemeData theme, AppLocalizations s) {
    final track = widget.track;
    if (!track.playable && canRetry) {
      return TextButton(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 4),
        ),
        onPressed: _retry,
        child: FittedBox(fit: BoxFit.scaleDown, child: Text(s.retry)),
      );
    }
    if (track.missing) {
      return IconButton(
        tooltip: s.songInformation,
        icon: const Icon(Symbols.link_off_rounded),
        onPressed: () => SongInformation.showMissing(context, track),
      );
    }
    final seconds = track.durationMs;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        seconds == null ? '—' : playbackTime(Duration(milliseconds: seconds)),
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _more(SongActions actions, AppLocalizations s) {
    final selection = widget.selection;
    final track = widget.track;
    final multi = selection.contains(track.id) && selection.count > 1;
    return KeyedSubtree(
      key: ValueKey('track-menu-${track.id}'),
      child: ActionMenuButton(
        anchorKey: _anchor,
        controller: _menu,
        tooltip: s.trackActions,
        children: [
          ...actions.menu(
            context,
            multi ? selection.selected : [track],
            remove: selection.remove,
            onReturn: selection.restoreFocus,
          ),
          if (!multi) ...[
            SongInformation.libraryItem(context, track),
            if (!track.missing)
              ExplorerActions.item(context, track.path, trackId: track.id),
          ],
        ],
      ),
    );
  }
}

class _ArtworkChoice extends StatelessWidget {
  const _ArtworkChoice({
    super.key,
    required this.track,
    required this.selected,
    required this.size,
    required this.onTap,
  });
  final TrackSummary track;
  final bool selected;
  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final s = AppLocalizations.of(context);
    final reduce =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.reduceMotionOf(context);
    final fallback = ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Center(
        child: Icon(Symbols.music_note_rounded, color: colors.onSurfaceVariant),
      ),
    );
    final path = track.artworkPath;
    final front = ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: path == null
          ? fallback
          : Image(
              image: ResizeImage.resizeIfNeeded(104, null, artworkFile(path)),
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => fallback,
            ),
    );
    final back = Center(
      child: CircleAvatar(
        radius: 16,
        backgroundColor: colors.primary,
        child: Icon(Symbols.check_rounded, color: colors.onPrimary, size: 20),
      ),
    );
    return Semantics(
      checked: selected,
      label: selected ? s.deselectSong(track.title) : s.selectSong(track.title),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: SizedBox.square(
          dimension: size,
          child: ExcludeSemantics(
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: selected ? 1 : 0),
              curve: Curves.easeOutCubic,
              duration: reduce
                  ? Duration.zero
                  : const Duration(milliseconds: 220),
              builder: (context, value, child) {
                final flipped = value >= 0.5;
                return Transform(
                  alignment: Alignment.center,
                  transformHitTests: false,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 1 / (size * 8))
                    ..rotateY(math.pi * (flipped ? value - 1 : value)),
                  child: IndexedStack(
                    index: flipped ? 1 : 0,
                    sizing: StackFit.expand,
                    children: [front, back],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
