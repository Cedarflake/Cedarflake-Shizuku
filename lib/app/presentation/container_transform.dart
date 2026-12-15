import 'package:material_ui/material_ui.dart';

/// A route-local expansion that leaves the destination at its final scale.
class ContainerTransform extends StatefulWidget {
  const ContainerTransform({
    required this.animation,
    required this.curve,
    required this.closedRadius,
    this.reverseCurve,
    this.contentInterval,
    required this.sourceBounds,
    required this.closedColor,
    required this.openColor,
    required this.child,
    super.key,
  });
  final Animation<double> animation;
  final Curve curve;
  final Curve? reverseCurve;
  final Interval? contentInterval;
  final double closedRadius;
  final Rect Function() sourceBounds;
  final Color closedColor;
  final Color openColor;
  final Widget child;

  @override
  State<ContainerTransform> createState() => _ContainerTransformState();
}

class _ContainerTransformState extends State<ContainerTransform> {
  // A route owns one clock. CurvedAnimation retains its current curve if a
  // return interrupts the opening motion, just like the matching Hero flight.
  late final _motion = CurvedAnimation(
    parent: widget.animation,
    curve: widget.curve,
    reverseCurve: widget.reverseCurve,
  );

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final animation = widget.animation;
      final viewport = Offset.zero & constraints.biggest;
      final content = FadeTransition(
        alwaysIncludeSemantics: true,
        opacity: widget.contentInterval == null
            ? animation.drive(CurveTween(curve: const Interval(.3, 1)))
            : _motion.drive(CurveTween(curve: widget.contentInterval!)),
        child: widget.child,
      );
      final interval = widget.contentInterval;
      final surfaceOpacity = interval == null
          ? animation.drive(CurveTween(curve: const Interval(0, .15)))
          : _motion.drive(CurveTween(curve: const Interval(0, .38)));
      final panel = AnimatedBuilder(
        animation: animation,
        child: content,
        builder: (context, child) {
          final progress = _motion.value;
          final bounds = RectTween(
            begin: widget.sourceBounds(),
            end: viewport,
          ).transform(progress)!;
          final outline = RRect.fromRectAndRadius(
            bounds,
            Radius.circular(widget.closedRadius * (1 - progress)),
          );
          // Only the clip changes; the page keeps its final viewport layout.
          return ClipRRect(
            clipper: _ContainerClipper(outline),
            child: Stack(
              fit: StackFit.expand,
              children: [
                FadeTransition(
                  opacity: surfaceOpacity,
                  child: ColoredBox(
                    color: Color.lerp(
                      widget.closedColor,
                      widget.openColor,
                      progress,
                    )!,
                  ),
                ),
                child!,
              ],
            ),
          );
        },
      );
      if (interval == null) return panel;
      // The grid and the detail use the same spatial progress in both
      // directions. This keeps the source visible right up to the handoff.
      return Stack(
        fit: StackFit.expand,
        children: [
          FadeTransition(
            opacity: _motion.drive(
              CurveTween(curve: Interval(0, interval.begin)),
            ),
            child: ColoredBox(color: widget.openColor),
          ),
          panel,
        ],
      );
    },
  );
}

class _ContainerClipper extends CustomClipper<RRect> {
  const _ContainerClipper(this.outline);
  final RRect outline;

  @override
  RRect getClip(Size size) => outline;

  @override
  bool shouldReclip(_ContainerClipper oldClipper) =>
      outline != oldClipper.outline;
}
