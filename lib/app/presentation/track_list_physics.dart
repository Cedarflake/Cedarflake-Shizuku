import 'package:material_ui/material_ui.dart';

class TrackListPhysics extends ScrollPhysics {
  TrackListPhysics({super.parent});

  static const cacheExtent = ScrollCacheExtent.pixels(72);
  final _drag = _DragFrame();

  @override
  TrackListPhysics applyTo(ScrollPhysics? ancestor) =>
      TrackListPhysics(parent: buildParent(ancestor));

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    final delta = super.applyPhysicsToUserOffset(position, offset);
    // Thumb drags report zero activity velocity, even when skipping whole pages.
    if (delta.abs() >= position.viewportDimension / 2) _drag.deferImages();
    return delta;
  }

  @override
  bool recommendDeferredLoading(
    double velocity,
    ScrollMetrics metrics,
    BuildContext context,
  ) =>
      _drag.deferred ||
      super.recommendDeferredLoading(velocity, metrics, context);
}

class _DragFrame {
  bool deferred = false;

  void deferImages() {
    if (deferred) return;
    deferred = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => deferred = false);
  }
}
