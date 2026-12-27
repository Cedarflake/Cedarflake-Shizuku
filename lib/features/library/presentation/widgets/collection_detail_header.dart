import 'dart:ui' show lerpDouble;

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/afterglow.dart';
import '../../../../app/presentation/track_list_physics.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../playback/domain/playback_queue.dart';
import '../../domain/library_snapshot.dart';
import '../library_labels.dart';
import '../motion/browse_motion.dart';
import 'printed_playback.dart';
import 'song_actions.dart';

class CollectionScrollPhysics extends TrackListPhysics {
  CollectionScrollPhysics({super.parent});

  static const expanded = 128.0;
  static const collapsed = 64.0;
  static const selection = 56.0;

  @override
  CollectionScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      CollectionScrollPhysics(parent: buildParent(ancestor));

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) {
    // Once the header has scrolled away, swapping it for the selection
    // toolbar should leave the same rows under the pointer in both directions.
    final delta = newPosition.maxScrollExtent - oldPosition.maxScrollExtent;
    if (oldPosition.pixels > 0 &&
        oldPosition.viewportDimension == newPosition.viewportDimension &&
        delta.abs() == expanded - selection) {
      return (newPosition.pixels + delta).clamp(
        newPosition.minScrollExtent,
        newPosition.maxScrollExtent,
      );
    }
    return super.adjustPositionForNewDimensions(
      oldPosition: oldPosition,
      newPosition: newPosition,
      isScrolling: isScrolling,
      velocity: velocity,
    );
  }
}

class _ToolbarHeader extends SliverPersistentHeaderDelegate {
  _ToolbarHeader(this.bar);
  final Widget bar;
  @override
  double get minExtent => CollectionScrollPhysics.selection;
  @override
  double get maxExtent => CollectionScrollPhysics.selection;
  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => BrowseSwap(identity: true, child: bar);
  @override
  bool shouldRebuild(_ToolbarHeader oldDelegate) => bar != oldDelegate.bar;
}

class CollectionDetailHeader extends SliverPersistentHeaderDelegate {
  CollectionDetailHeader({
    required this.title,
    required this.source,
    this.trailing = const [],
    required this.tone,
    required this.duration,
    this.description = '',
    required this.tracks,
    required this.onBack,
    required this.artwork,
    required this.locator,
  });

  final String title;
  final QueueSource source;
  final String description;
  final List<Widget> trailing;
  final AfterglowTone tone;

  SliverPersistentHeader pinned(Widget? toolbar) => SliverPersistentHeader(
    pinned: true,
    delegate: toolbar == null ? this : _ToolbarHeader(toolbar),
  );
  final List<TrackSummary> tracks;
  final VoidCallback onBack;
  final Duration duration;
  final Widget artwork;
  final Widget locator;

  @override
  double get minExtent => CollectionScrollPhysics.collapsed;
  @override
  double get maxExtent => CollectionScrollPhysics.expanded;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final s = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final surface = theme.colorScheme.surfaceBright;
    final progress = (shrinkOffset / (maxExtent - minExtent)).clamp(0.0, 1.0);
    final ink = tone;
    return BrowseSwap(
      identity: false,
      child: ColoredBox(
        color: surface,
        child: Container(
          width: double.infinity,
          height: double.infinity,
          margin: EdgeInsetsDirectional.fromSTEB(
            12,
            6 * (1 - progress),
            0,
            6 * (1 - progress),
          ),
          decoration: BoxDecoration(
            color: Color.lerp(surface, ink.surface(context), .14),
            borderRadius: BorderRadius.circular(22 - 6 * progress),
          ),
          child: LayoutBuilder(
            builder: (context, bounds) {
              final width = bounds.maxWidth;
              final narrow = width <= 518;
              final split = narrow && bounds.maxHeight >= 108;
              final actionBar = _playlistActions(context, ink, width, split);
              final coverWidth = split
                  ? 99.0
                  : lerpDouble(width <= 755 ? 138 : 165, 80, progress)!;
              final font = lerpDouble(
                narrow
                    ? 18
                    : width <= 755
                    ? 22
                    : 29,
                17,
                progress,
              )!;
              return Padding(
                padding: EdgeInsetsDirectional.only(start: narrow ? 4 : 12),
                child: Flex(
                  direction: split ? Axis.vertical : Axis.horizontal,
                  crossAxisAlignment: split
                      ? CrossAxisAlignment.end
                      : CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: s.goBack,
                            onPressed: onBack,
                            icon: const Icon(Symbols.arrow_back_rounded),
                          ),
                          if (!narrow || split) ...[
                            SizedBox(width: narrow ? 4 : 8),
                            SizedBox(width: coverWidth, child: artwork),
                            SizedBox(width: width <= 755 ? 10 : 16),
                          ],
                          Expanded(
                            child: LayoutBuilder(
                              builder: (context, textBounds) =>
                                  _heading(context, textBounds.maxHeight, font),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.only(bottom: split ? 4 : 0),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          locator,
                          if (!narrow) const SizedBox(width: 8),
                          actionBar,
                          ...trailing,
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _heading(BuildContext context, double height, double font) {
    final theme = Theme.of(context);
    final s = AppLocalizations.of(context);
    final scale = MediaQuery.textScalerOf(context);
    final spare = height - scale.scale(font) * 1.25;
    final info = scale.scale(13) * 1.4 + 5;
    final detail = theme.textTheme.bodySmall?.copyWith(
      fontSize: 13,
      height: 1.4,
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Flexible(
          child: Tooltip(
            message: title,
            child: Text(
              title,
              style: theme.textTheme.titleLarge?.copyWith(
                fontSize: font,
                height: 1.2,
                fontWeight: FontWeight.w700,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        if (description.isNotEmpty && spare >= info * 2 && height > 80)
          Tooltip(
            message: description,
            child: Text(
              description,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: detail,
            ),
          ),
        if (spare >= info && height > 64)
          Text(
            [
              s.groupCount(tracks.length),
              if (duration.inSeconds > 0) collectionDuration(s, duration),
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: detail,
          ),
      ],
    );
  }

  Widget _playlistActions(
    BuildContext context,
    AfterglowTone tone,
    double width,
    bool split,
  ) {
    final actions = SongActions.of(context);
    final scale = MediaQuery.textScalerOf(context);
    final label = width >= scale.scale(split ? 350 : 735);
    final extras = width >= (split ? 410 : 735);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: label ? 48 + scale.scale(128) : 84,
          ),
          child: PrintedPlayback(
            tone: tone,
            tracks: tracks,
            origin: title,
            source: source,
            compact: !label,
            onPaper: false,
          ),
        ),
        if (extras && actions.enqueue != null) AddToQueueButton(tracks: tracks),
        if (extras && actions.addToPlaylist != null)
          IconButton(
            tooltip: AppLocalizations.of(context).addToPlaylist,
            onPressed: tracks.isEmpty
                ? null
                : () => actions.addToPlaylist!(context, tracks),
            icon: const Icon(Symbols.playlist_add_rounded),
          ),
      ],
    );
  }

  @override
  bool shouldRebuild(CollectionDetailHeader oldDelegate) => true;
}
