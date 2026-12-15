import 'dart:math' as math;

import 'package:flutter/rendering.dart' show RenderSliver;
import 'package:material_ui/material_ui.dart';

DragBoundaryDelegate<Rect> playlistDragBoundary(BuildContext context) =>
    _SongBounds(context.findRenderObject()! as RenderSliver);

// Constrain the proxy to the song rows, including the offscreen part of a
// long playlist. A viewport boundary would also prevent edge auto-scrolling.
class _SongBounds extends DragBoundaryDelegate<Rect> {
  _SongBounds(this.rows);
  final RenderSliver rows;

  @override
  bool isWithinBoundary(Rect draggedObject) =>
      nearestPositionWithinBoundary(draggedObject) == draggedObject;

  @override
  Rect nearestPositionWithinBoundary(Rect draggedObject) {
    final geometry = rows.geometry;
    if (!rows.attached ||
        geometry == null ||
        geometry.scrollExtent <= draggedObject.height) {
      return draggedObject;
    }
    final origin = MatrixUtils.transformPoint(
      rows.getTransformTo(null),
      Offset.zero,
    );
    final start = origin.dy - rows.constraints.scrollOffset;
    // At exact trailing-edge equality Flutter takes the last row's top
    // edge first and inserts before it. Stay just inside its lower half.
    final end =
        start +
        math.max(0.0, geometry.scrollExtent - draggedObject.height - 0.5);
    return Offset(origin.dx, draggedObject.top.clamp(start, end)) &
        draggedObject.size;
  }
}
