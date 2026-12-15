import 'dart:math' as math;
import 'dart:ui';

final class WindowPlacement {
  const WindowPlacement(this.normalBounds, {required this.maximized});

  static const defaultSize = Size(1100, 760);
  static const minimumSize = Size(720, 560);
  static const miniMinimum = Size(304, 158);
  static const miniMaximum = Size(620, 200);

  final Rect normalBounds;
  final bool maximized;

  static Rect? _overlappingArea(List<Rect> workAreas, Rect frame) {
    Rect? target;
    var bestArea = 0.0;
    for (final area in workAreas) {
      final overlap = area.intersect(frame);
      if (overlap.isEmpty) continue;
      final surface = overlap.width * overlap.height;
      if (surface > bestArea) {
        target = area;
        bestArea = surface;
      }
    }
    return target;
  }

  static Rect restoreMiniBounds(
    List<Rect> workAreas, {
    required Rect current,
    required Rect? saved,
  }) {
    if (saved != null) {
      return restoreBounds(
            workAreas,
            saved,
            minimum: miniMinimum,
            maximum: miniMaximum,
          ) ??
          saved;
    }
    const size = Size(436, 192);
    const inset = 16.0;
    final area = _overlappingArea(workAreas, current) ?? workAreas.firstOrNull;
    if (area == null) {
      return Rect.fromCenter(
        center: current.center,
        width: size.width,
        height: size.height,
      );
    }
    final width = math.min(size.width, area.width);
    final height = math.min(size.height, area.height);
    return Rect.fromLTWH(
      math.max(area.left, area.right - width - inset),
      math.min(area.top + inset, area.bottom - height),
      width,
      height,
    );
  }

  // The first work area is the primary display. Both the saved frame and
  // display rectangles use nativeapi's logical desktop coordinates.
  static Rect? restoreBounds(
    List<Rect> workAreas,
    Rect? saved, {
    Size minimum = minimumSize,
    Size maximum = Size.infinite,
  }) {
    if (workAreas.isEmpty) return null;
    final match = saved == null ? null : _overlappingArea(workAreas, saved);
    final target = match ?? workAreas.first;
    final size = saved?.size ?? defaultSize;
    final width = math.min(
      target.width,
      size.width.clamp(minimum.width, maximum.width).toDouble(),
    );
    final height = math.min(
      target.height,
      size.height.clamp(minimum.height, maximum.height).toDouble(),
    );
    if (saved == null || match == null) {
      return Rect.fromCenter(
        center: target.center,
        width: width,
        height: height,
      );
    }
    return Rect.fromLTWH(
      saved.left
          .clamp(target.left, math.max(target.left, target.right - width))
          .toDouble(),
      saved.top
          .clamp(target.top, math.max(target.top, target.bottom - height))
          .toDouble(),
      width,
      height,
    );
  }

  WindowPlacement capture(
    Rect frame, {
    required bool minimized,
    required bool maximized,
  }) {
    if (minimized || !frame.isFinite || frame.isEmpty) return this;
    var normal = frame;
    if (maximized) {
      // Moving a maximized window to another monitor must not save the full
      // monitor rectangle as the size used by Restore.
      normal = frame.contains(normalBounds.center)
          ? normalBounds
          : Rect.fromCenter(
              center: frame.center,
              width: normalBounds.width,
              height: normalBounds.height,
            );
    }
    if (normal == normalBounds && this.maximized == maximized) return this;
    return WindowPlacement(normal, maximized: maximized);
  }
}
