import 'dart:ui' show lerpDouble;

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/track_list_physics.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/library_browse.dart';
import '../../domain/library_snapshot.dart';
import '../motion/browse_motion.dart';
import 'collection_actions.dart';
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
    this.trailing = const [],
    this.album = false,
    this.description = '',
    required this.tracks,
    required this.onBack,
    required this.artwork,
    required this.locator,
  }) : _duration = Duration(
         milliseconds: tracks.fold<int>(
           0,
           (sum, t) => sum + (t.durationMs ?? 0),
         ),
       );

  final String title;
  final String description;
  final List<Widget> trailing;
  final bool album;

  SliverPersistentHeader pinned(Widget? toolbar) => SliverPersistentHeader(
    pinned: true,
    delegate: toolbar == null ? this : _ToolbarHeader(toolbar),
  );
  final List<TrackSummary> tracks;
  final VoidCallback onBack;
  final Duration _duration;
  final Widget artwork;
  final Widget locator;

  String _durationLabel(AppLocalizations s) {
    final hours = _duration.inHours;
    final minutes = _duration.inMinutes % Duration.minutesPerHour;
    final seconds = _duration.inSeconds % Duration.secondsPerMinute;
    if (hours > 0) {
      return minutes == 0
          ? s.collectionHours(hours)
          : s.collectionHoursMinutes(hours, minutes);
    }
    if (minutes == 0) return s.collectionSeconds(seconds);
    return seconds == 0
        ? s.collectionMinutes(minutes)
        : s.collectionMinutesSeconds(minutes, seconds);
  }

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
    final progress = (shrinkOffset / (maxExtent - minExtent)).clamp(0.0, 1.0);
    final side = lerpDouble(96, 40, progress)!;
    final font = lerpDouble(26, 17, progress)!;
    final scale = MediaQuery.textScalerOf(context);
    return BrowseSwap(
      identity: false,
      child: ColoredBox(
        color: theme.colorScheme.surfaceBright,
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, bounds) {
                  final showInfo = bounds.maxHeight >= scale.scale(54);
                  final showDescription =
                      description.isNotEmpty &&
                      bounds.maxHeight >= scale.scale(105);
                  final heading = Row(
                    children: [
                      const SizedBox(width: 12),
                      IconButton(
                        tooltip: s.goBack,
                        onPressed: onBack,
                        icon: const Icon(Symbols.arrow_back_rounded),
                      ),
                      const SizedBox(width: 8),
                      SizedBox.square(dimension: side, child: artwork),
                      SizedBox(width: lerpDouble(18, 12, progress)),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Flexible(
                              child: Text(
                                title,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontSize: font,
                                  height: 1.2,
                                  fontWeight: FontWeight.w600,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (showInfo) ...[
                              const SizedBox(height: 4),
                              Text(
                                [
                                  s.groupCount(tracks.length),
                                  if (_duration.inSeconds > 0)
                                    _durationLabel(s),
                                ].join(' · '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium,
                              ),
                            ],
                            if (showDescription) ...[
                              const SizedBox(height: 4),
                              Text(
                                description,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ],
                        ),
                      ),
                      locator,
                      const SizedBox(width: 8),
                      CollectionActions(
                        availableWidth: bounds.maxWidth,
                        onPlay: SongActions.of(context).play,
                        select: ({required shuffle}) =>
                            LibraryResults(songs: tracks)
                                .selectAll(shuffle: shuffle, origin: title),
                        tracks: album ? tracks : const [],
                        album: album,
                      ),
                      ...trailing,
                      if (trailing.isEmpty) const SizedBox(width: 12),
                    ],
                  );
                  return heading;
                },
              ),
            ),
            const Divider(height: 1),
          ],
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(CollectionDetailHeader oldDelegate) => true;
}
