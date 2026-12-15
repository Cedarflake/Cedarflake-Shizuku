import 'dart:ui' show lerpDouble;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/track_list_physics.dart';
import 'browse_motion.dart';
import 'collection_tile.dart';

class HomeAlbumGrid extends StatelessWidget {
  const HomeAlbumGrid({required this.tiles, required this.split, super.key});

  final SliverChildDelegate tiles;
  final double split;

  @override
  Widget build(BuildContext context) {
    final label = Theme.of(context).textTheme.titleSmall!;
    final line =
        MediaQuery.textScalerOf(context).scale(label.fontSize!) *
        (label.height ?? 1.3);
    final caption = 8 + line.ceilToDouble();
    final reduced = reduceBrowseMotion(context);
    return CustomScrollView(
      key: const PageStorageKey('home-added'),
      primary: false,
      physics: _AlbumScrollPhysics(),
      scrollCacheExtent: TrackListPhysics.cacheExtent,
      slivers: [
        SliverLayoutBuilder(
          builder: (context, box) {
            const gap = CollectionTile.gap;
            final available = box.crossAxisExtent + gap;
            // During the slide a compact pane crosses widths that are never
            // available to the settled column. Keep its two-column layout.
            final target = split == 1
                ? (available ~/ (160 + gap)).clamp(2, 4)
                : 2;
            final height = box.viewportMainAxisExtent;
            final maxWidth = lerpDouble(
              (height - caption).clamp(100.0, 190.0),
              ((height - gap) / 2 - caption).clamp(136.0, 216.0),
              split,
            )!;

            Widget grid(double columns) {
              final width = (available / columns - gap).clamp(0.0, maxWidth);
              final inset = (available - columns * (width + gap)) / 2;
              return SliverPadding(
                padding: EdgeInsets.symmetric(
                  horizontal: inset.clamp(0.0, double.infinity),
                ),
                sliver: SliverGrid(
                  gridDelegate: _AlbumGridDelegate(columns, width + caption),
                  delegate: tiles,
                ),
              );
            }

            if (reduced) return grid(target.toDouble());
            return TweenAnimationBuilder<double>(
              tween: Tween(end: target.toDouble()),
              duration: Durations.medium2,
              curve: Easing.standard,
              builder: (context, value, _) => grid(value),
            );
          },
        ),
      ],
    );
  }
}

// Interpolate the column count so an interrupted resize starts at the visible
// positions. The framework's regular grid handles both settled endpoints.
class _AlbumGridDelegate extends SliverGridDelegateWithFixedCrossAxisCount {
  _AlbumGridDelegate(this.columns, double height)
    : super(
        crossAxisCount: columns.floor(),
        crossAxisSpacing: CollectionTile.gap,
        mainAxisSpacing: CollectionTile.gap,
        mainAxisExtent: height,
      );

  final double columns;

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
    if (columns == crossAxisCount) return super.getLayout(constraints);
    final stride = (constraints.crossAxisExtent + crossAxisSpacing) / columns;
    return _MovingAlbums(
      columns: columns,
      mainStride: mainAxisExtent! + mainAxisSpacing,
      crossStride: stride,
      reverse: axisDirectionIsReversed(constraints.crossAxisDirection),
    );
  }

  @override
  bool shouldRelayout(covariant _AlbumGridDelegate oldDelegate) =>
      oldDelegate.columns != columns || super.shouldRelayout(oldDelegate);
}

class _MovingAlbums extends SliverGridLayout {
  const _MovingAlbums({
    required this.columns,
    required this.mainStride,
    required this.crossStride,
    required this.reverse,
  });

  final double columns;
  final double mainStride;
  final double crossStride;
  final bool reverse;

  double _row(int index) {
    final n = columns.floor();
    return lerpDouble(index ~/ n, index ~/ (n + 1), columns - n)!;
  }

  @override
  SliverGridGeometry getGeometryForChildIndex(int index) {
    final n = columns.floor();
    final column = lerpDouble(index % n, index % (n + 1), columns - n)!;
    return SliverGridGeometry(
      scrollOffset: _row(index) * mainStride,
      crossAxisOffset: (reverse ? columns - 1 - column : column) * crossStride,
      mainAxisExtent: mainStride - CollectionTile.gap,
      crossAxisExtent: crossStride - CollectionTile.gap,
    );
  }

  // floor(i/n) differs from i/n by less than one row. Invert the blended
  // strides, then refine locally even thousands of albums into a collection.
  int _firstAfter(double row) {
    if (row < 0) return 0;
    final n = columns.floor();
    final step = lerpDouble(1 / n, 1 / (n + 1), columns - n)!;
    var index = (row / step).floor();
    while (_row(index) <= row) {
      index++;
    }
    return index;
  }

  @override
  int getMinChildIndexForScrollOffset(double scrollOffset) =>
      _firstAfter(scrollOffset / mainStride - 1);

  @override
  int getMaxChildIndexForScrollOffset(double scrollOffset) =>
      _firstAfter(scrollOffset / mainStride) - 1;

  @override
  double computeMaxScrollOffset(int childCount) => childCount == 0
      ? 0
      : getGeometryForChildIndex(childCount - 1).trailingScrollOffset;
}

class _AlbumScrollPhysics extends TrackListPhysics {
  _AlbumScrollPhysics({super.parent});

  @override
  _AlbumScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      _AlbumScrollPhysics(parent: buildParent(ancestor));

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) {
    if (oldPosition.maxScrollExtent > 0 &&
        !oldPosition.outOfRange &&
        oldPosition.maxScrollExtent != newPosition.maxScrollExtent) {
      final fraction = oldPosition.pixels / oldPosition.maxScrollExtent;
      return fraction * newPosition.maxScrollExtent;
    }
    return super.adjustPositionForNewDimensions(
      oldPosition: oldPosition,
      newPosition: newPosition,
      isScrolling: isScrolling,
      velocity: velocity,
    );
  }
}
