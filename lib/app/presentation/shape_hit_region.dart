import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Limit pointer input to the visible surface without clipping ink, focus
/// indicators, or semantics. The original control still owns all gestures.
class ShapeHitRegion extends SingleChildRenderObjectWidget {
  const ShapeHitRegion({
    required ShapeBorder this.shape,
    required super.child,
    super.key,
  }) : surfaces = const [];

  /// For controls that handle taps above their individual [DecoratedBox]es.
  /// Place each key on the painted box, inside any transparent padding.
  const ShapeHitRegion.group({
    required this.surfaces,
    required super.child,
    super.key,
  }) : shape = null;

  final ShapeBorder? shape;
  final List<GlobalKey> surfaces;

  @override
  RenderShapeHitRegion createRenderObject(BuildContext context) =>
      RenderShapeHitRegion._(shape, surfaces, Directionality.of(context));

  @override
  void updateRenderObject(
    BuildContext context,
    RenderShapeHitRegion renderObject,
  ) {
    renderObject
      ..shape = shape
      ..surfaces = surfaces
      ..direction = Directionality.of(context);
  }
}

class RenderShapeHitRegion extends RenderProxyBox {
  RenderShapeHitRegion._(this.shape, this.surfaces, this.direction);

  ShapeBorder? shape;
  List<GlobalKey> surfaces;
  TextDirection direction;

  bool _contains(Offset position) {
    if (shape case final border?) {
      return border
          .getOuterPath(Offset.zero & size, textDirection: direction)
          .contains(position);
    }
    for (final key in surfaces) {
      final box = key.currentContext?.findRenderObject();
      if (box is! RenderDecoratedBox || !box.attached || !box.hasSize) continue;
      final local = box.globalToLocal(position, ancestor: this);
      if (box.size.contains(local) &&
          box.decoration.hitTest(
            box.size,
            local,
            textDirection: box.configuration.textDirection,
          )) {
        return true;
      }
    }
    return false;
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      _contains(position) && super.hitTestChildren(result, position: position);
}
