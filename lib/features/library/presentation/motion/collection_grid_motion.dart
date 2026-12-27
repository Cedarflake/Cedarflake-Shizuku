import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/track_list_physics.dart';
import 'browse_motion.dart';

/// A viewport-lazy grid whose hit regions and artwork move together.
/// Ask each collection how much vertical space it needs at a given cell width.
class ReflowingGrid extends StatelessWidget {
  const ReflowingGrid({
    required this.width,
    required this.columns,
    required this.gap,
    required this.heightForWidth,
    required this.tiles,
    this.rowGap,
    this.minimumWidth = 96,
    super.key,
  });
  final double width, gap, minimumWidth;
  final int columns;
  final double? rowGap;
  final double Function(double width) heightForWidth;
  final SliverChildDelegate tiles;

  @override
  Widget build(BuildContext context) {
    // A maximized window can shrink in a single frame. Limit the departing
    // count so a row never has to squeeze below the width of its actions.
    final limit = math.max(columns, (width + gap) ~/ (minimumWidth + gap));
    Widget grid(double count) {
      final shown = math.min(limit.toDouble(), count);
      final cell = math.max(0.0, (width + gap) / shown - gap);
      return SliverGrid(
        gridDelegate: _CoverGridDelegate(
          shown,
          heightForWidth(cell),
          gap,
          rowGap ?? gap,
        ),
        delegate: tiles,
      );
    }

    if (reduceBrowseMotion(context)) return grid(columns.toDouble());
    return TweenAnimationBuilder<double>(
      tween: Tween(end: columns.toDouble()),
      duration: Durations.medium2,
      curve: Easing.standard,
      builder: (context, value, _) => grid(value),
    );
  }
}

// Interpolate the column count so an interrupted resize starts at the visible
// positions. The framework's regular grid handles both settled endpoints.
class _CoverGridDelegate extends SliverGridDelegateWithFixedCrossAxisCount {
  _CoverGridDelegate(this.columns, double height, double gap, double rowGap)
    : super(
        crossAxisCount: columns.floor(),
        crossAxisSpacing: gap,
        mainAxisSpacing: rowGap,
        mainAxisExtent: height,
      );

  final double columns;

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
    if (columns == crossAxisCount) return super.getLayout(constraints);
    final stride = (constraints.crossAxisExtent + crossAxisSpacing) / columns;
    return _MovingTiles(
      columns: columns,
      mainStride: mainAxisExtent! + mainAxisSpacing,
      crossStride: stride,
      width: stride - crossAxisSpacing,
      height: mainAxisExtent!,
      reverse: axisDirectionIsReversed(constraints.crossAxisDirection),
    );
  }

  @override
  bool shouldRelayout(covariant _CoverGridDelegate oldDelegate) =>
      oldDelegate.columns != columns || super.shouldRelayout(oldDelegate);
}

class _MovingTiles extends SliverGridLayout {
  const _MovingTiles({
    required this.columns,
    required this.mainStride,
    required this.crossStride,
    required this.width,
    required this.height,
    required this.reverse,
  });

  final double columns;
  final double mainStride;
  final double crossStride;
  final double width, height;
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
      mainAxisExtent: height,
      crossAxisExtent: width,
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

class GalleryScrollPhysics extends TrackListPhysics {
  GalleryScrollPhysics({super.parent});

  @override
  GalleryScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      GalleryScrollPhysics(parent: buildParent(ancestor));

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
