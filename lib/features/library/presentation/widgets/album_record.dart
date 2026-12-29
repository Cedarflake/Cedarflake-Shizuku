import 'dart:math' as math;

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/afterglow.dart';
import '../../../../app/presentation/shape_hit_region.dart';
import '../../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../playback/domain/playback_state.dart';
import '../../../playback/presentation/widgets/playback_activity_indicator.dart';
import '../../domain/library_browse.dart';
import '../../domain/library_snapshot.dart';
import '../library_labels.dart';
import '../motion/browse_motion.dart';
import 'printed_playback.dart';
import 'record_artwork.dart';
import 'song_actions.dart';

/// The record stays mounted when the grid gives way to its track list.
class AlbumRecord extends StatelessWidget {
  const AlbumRecord({
    required this.album,
    required this.tracks,
    required this.position,
    required this.total,
    required this.onTurn,
    required this.child,
    this.scope,
    this.heroTag,
    this.onOpen,
    super.key,
  });
  final LibraryGroup album;
  final CollectionKey? scope;
  final List<TrackSummary> tracks;
  final int position;
  final int total;
  final ValueChanged<int>? onTurn;
  final VoidCallback? onOpen;
  final Object? heroTag;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final actions = SongActions.of(context);
    final playback = actions.playback;
    final current = playback != null && tracks.any(actions.isCurrent);
    final s = AppLocalizations.of(context);
    final title = groupName(s, album);
    final saved = actions.library.collections.saved(tracks, album: true);
    const colors = [
      AfterglowTone.iris,
      AfterglowTone.melon,
      AfterglowTone.sea,
      AfterglowTone.blue,
      AfterglowTone.berry,
      AfterglowTone.citrus,
    ];
    final tone = colors[position % colors.length];
    final ink = tone.ink;
    final scaler = MediaQuery.textScalerOf(context);
    final reduced = reduceBrowseMotion(context);

    Widget turnButton(bool back) {
      final shape = RoundedRectangleBorder(
        borderRadius: BorderRadiusDirectional.horizontal(
          start: Radius.circular(back ? 22 : 7),
          end: Radius.circular(back ? 7 : 22),
        ),
      );
      return ShapeHitRegion(
        shape: shape,
        child: IconButton(
          key: ValueKey(back ? 'previous-album' : 'next-album'),
          tooltip: back ? s.previousAlbum : s.nextAlbum,
          onPressed: onTurn == null ? null : () => onTurn!(back ? -1 : 1),
          style: IconButton.styleFrom(
            backgroundColor: ink.withValues(alpha: .1),
            foregroundColor: ink,
            disabledForegroundColor: ink.withValues(alpha: .45),
            fixedSize: const Size.square(40),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: shape,
          ),
          icon: Icon(
            back ? Symbols.chevron_left_rounded : Symbols.chevron_right_rounded,
          ),
        ),
      );
    }

    final turns = Row(
      mainAxisSize: MainAxisSize.min,
      children: [turnButton(true), const SizedBox(width: 3), turnButton(false)],
    );
    Widget favorite(bool compact) => ShapeHitRegion(
      shape: const CircleBorder(),
      child: IconButton(
        key: const ValueKey('record-favorite'),
        isSelected: saved,
        tooltip: saved ? s.unsaveAlbum : s.saveAlbum,
        onPressed: tracks.isEmpty
            ? null
            : () => actions.favorite(context, tracks, album: true),
        style: IconButton.styleFrom(
          backgroundColor: saved ? ink : ink.withValues(alpha: .12),
          foregroundColor: saved ? tone.surface(context) : ink,
          disabledForegroundColor: ink.withValues(alpha: .45),
          fixedSize: Size.square(PrintedPlayback.buttonSize(compact)),
          shape: const CircleBorder(),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        icon: Icon(Symbols.favorite_rounded, fill: saved ? 1 : 0),
      ),
    );
    Widget cover(bool playing) => RecordArtwork(
      // Keep the destination Hero mounted when the sleeve moves between
      // the compact row and the wide column during a flight.
      key: GlobalObjectKey(context),
      album: album,
      tone: tone,
      playing: playing,
      heroTag: heroTag,
      onTurn: onTurn,
      onOpen: onOpen,
    );
    // Keep the sleeve mounted when moving to or from the playing album.
    final art = playback == null
        ? cover(false)
        : ListenableBuilder(
            listenable: playback.controls,
            builder: (_, _) => cover(
              current && playback.snapshot.phase == PlaybackPhase.playing,
            ),
          );
    final meta = [
      album.artist ??
          (tracks.isNotEmpty ? tracks.first.albumArtist : null) ??
          s.unknownArtist,
      s.groupCount(tracks.length),
    ].join(' · ');

    Widget liner(double size) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Tooltip(
          message: title,
          child: InkWell(
            key: const ValueKey('record-title'),
            onTap: onOpen,
            borderRadius: BorderRadius.circular(8),
            hoverColor: ink.withValues(alpha: .06),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: ink,
                      fontWeight: FontWeight.w700,
                      fontSize: size,
                      height: 1.22,
                      letterSpacing: -.4,
                    ),
                  ),
                ),
                if (onOpen != null) ...[
                  const SizedBox(width: 6),
                  Icon(Symbols.north_east_rounded, color: ink, size: 20),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 3),
        Tooltip(
          message: meta,
          child: Text(
            meta,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(height: 1.28, color: ink.withValues(alpha: .86)),
          ),
        ),
      ],
    );

    Widget panel({
      required bool compact,
      required double width,
      required double height,
    }) {
      final turnable = total > 1;
      final actions = PrintedPlayback(
        tone: tone,
        tracks: tracks,
        origin: title,
        source: LibrarySources.group(album.key, scope: scope),
        compact: compact,
      );
      final small = width < 470 || height < 132;
      final face = compact
          ? Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(0, 6, 12, 6),
              child: Row(
                children: [
                  SizedBox(
                    width: math.min(width * .38, height * 1.4),
                    child: art,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Flexible(
                          child: ClipRect(
                            child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: AlignmentDirectional.centerStart,
                                child: SizedBox(
                                  width:
                                      width -
                                      math.min(width * .38, height * 1.4) -
                                      18,
                                  child: liner(small ? 18 : 22),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            if (turnable) turns,
                            const Spacer(),
                            actions,
                            const SizedBox(width: 4),
                            favorite(compact),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 22, 4),
                  child: Row(
                    children: [
                      Icon(Symbols.album_rounded, size: 22, color: ink),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${(position + 1).toString().padLeft(2, '0')}  /  ${total.toString().padLeft(2, '0')}',
                          style: Theme.of(context).textTheme.labelLarge
                              ?.copyWith(
                                color: ink,
                                fontWeight: FontWeight.w600,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (current)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: ListenableBuilder(
                            listenable: playback.controls,
                            builder: (_, _) => PlaybackActivityIndicator(
                              playing:
                                  playback.snapshot.phase ==
                                  PlaybackPhase.playing,
                              color: ink,
                            ),
                          ),
                        ),
                      if (turnable) turns,
                    ],
                  ),
                ),
                Expanded(child: art),
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(22, 14, 20, 12),
                  child: liner((width * .085).clamp(23.0, 32.0)),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 16, 18),
                  child: Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 215),
                            child: actions,
                          ),
                        ),
                      ),
                      favorite(compact),
                    ],
                  ),
                ),
              ],
            );
      return SizedBox(
        width: width,
        height: height,
        child: TweenAnimationBuilder<Color?>(
          duration: reduced ? Duration.zero : Durations.medium2,
          curve: Curves.easeInOut,
          tween: ColorTween(end: tone.surface(context)),
          child: face,
          builder: (context, color, child) => RecordPaper(
            color: color!,
            // Timed once by this tween, not again by the Material surface.
            child: Material(
              color: color,
              animationDuration: Duration.zero,
              clipBehavior: Clip.antiAlias,
              borderRadius: BorderRadiusDirectional.only(
                topStart: const Radius.circular(24),
                topEnd: Radius.circular(compact ? 28 : 56),
                bottomStart: const Radius.circular(24),
                bottomEnd: const Radius.circular(24),
              ),
              child: child,
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, box) {
        final wide =
            box.maxWidth >= math.max(690, scaler.scale(475)) &&
            box.maxHeight >= math.max(310, 160 + scaler.scale(116));
        final width = wide
            ? (box.maxWidth * .418).clamp(275.0, 520.0)
            : box.maxWidth - 16;
        final height = wide
            ? box.maxHeight
            : math.min(
                164.0,
                (box.maxHeight * .48).clamp(108.0, 156.0) +
                    (scaler.scale(12) - 12).clamp(0.0, 8.0),
              );
        return Flex(
          direction: wide ? Axis.horizontal : Axis.vertical,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsetsDirectional.only(end: wide ? 0 : 16),
              child: panel(compact: !wide, width: width, height: height),
            ),
            SizedBox(width: wide ? 14 : 0, height: wide ? 0 : 8),
            Expanded(child: child),
          ],
        );
      },
    );
  }
}

class RecordTracks extends StatelessWidget {
  const RecordTracks({
    required this.tracks,
    required this.onBack,
    required this.child,
    this.locate,
    this.selectionBar,
    super.key,
  });
  final List<TrackSummary> tracks;
  final VoidCallback onBack;
  final Widget? selectionBar;
  final Widget? locate;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final s = AppLocalizations.of(context);
    final actions = SongActions.of(context);
    final time = Duration(
      milliseconds: tracks.fold<int>(0, (sum, t) => sum + (t.durationMs ?? 0)),
    );
    return Column(
      children: [
        SizedBox(
          height: 56,
          child: BrowseSwap(
            identity: selectionBar != null,
            alignment: Alignment.center,
            child:
                selectionBar ??
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 12),
                  child: Row(
                    children: [
                      IconButton(
                        key: const ValueKey('collection-back'),
                        tooltip: s.goBack,
                        onPressed: onBack,
                        icon: const Icon(Symbols.arrow_back_rounded),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: s.albumTracks,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              if (time > Duration.zero)
                                TextSpan(
                                  text: '   ${collectionDuration(s, time)}',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      ?locate,
                      if (actions.enqueue != null)
                        AddToQueueButton(tracks: tracks),
                      if (actions.addToPlaylist != null)
                        IconButton(
                          tooltip: s.addToPlaylist,
                          onPressed: tracks.isEmpty
                              ? null
                              : () => actions.addToPlaylist!(context, tracks),
                          icon: const Icon(Symbols.playlist_add_rounded),
                        ),
                    ],
                  ),
                ),
          ),
        ),
        Expanded(
          child: Padding(
            padding: ShizukuScrollBehavior.contentPadding(horizontal: 4),
            child: child,
          ),
        ),
      ],
    );
  }
}
