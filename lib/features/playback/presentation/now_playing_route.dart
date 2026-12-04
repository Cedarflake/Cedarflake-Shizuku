import 'package:material_ui/material_ui.dart';

const nowPlayingMotionCurve = Curves.easeInOutCubicEmphasized;

PageRoute<void> createNowPlayingRoute({
  required WidgetBuilder builder,
  required Rect Function() sourceBounds,
  required Color closedColor,
  required Color openColor,
  required bool reduceMotion,
}) => PageRouteBuilder<void>(
  transitionDuration: reduceMotion
      ? Duration.zero
      : const Duration(milliseconds: 300),
  reverseTransitionDuration: reduceMotion
      ? Duration.zero
      : const Duration(milliseconds: 300),
  pageBuilder: (context, animation, secondaryAnimation) => builder(context),
  transitionsBuilder: (context, animation, secondaryAnimation, child) =>
      _PlayerContainerTransition(
        animation: animation,
        sourceBounds: sourceBounds,
        closedColor: closedColor,
        openColor: openColor,
        child: child,
      ),
);

class _PlayerContainerTransition extends StatelessWidget {
  const _PlayerContainerTransition({
    required this.animation,
    required this.sourceBounds,
    required this.closedColor,
    required this.openColor,
    required this.child,
  });
  final Animation<double> animation;
  final Rect Function() sourceBounds;
  final Color closedColor;
  final Color openColor;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final viewport = Offset.zero & constraints.biggest;
      final content = FadeTransition(
        alwaysIncludeSemantics: true,
        opacity: animation.drive(CurveTween(curve: const Interval(.3, 1))),
        child: child,
      );
      final surfaceOpacity = animation.drive(
        CurveTween(curve: const Interval(0, .15)),
      );
      return AnimatedBuilder(
        animation: animation,
        child: content,
        builder: (context, child) {
          final progress = nowPlayingMotionCurve.transform(animation.value);
          final bounds = RectTween(
            begin: sourceBounds(),
            end: viewport,
          ).transform(progress)!;
          final outline = RRect.fromRectAndRadius(
            bounds,
            Radius.circular(28 * (1 - progress)),
          );
          // Only the clip changes; the page keeps its final viewport layout.
          return ClipRRect(
            clipper: _PlayerContainerClipper(outline),
            child: Stack(
              fit: StackFit.expand,
              children: [
                FadeTransition(
                  opacity: surfaceOpacity,
                  child: ColoredBox(
                    color: Color.lerp(closedColor, openColor, progress)!,
                  ),
                ),
                child!,
              ],
            ),
          );
        },
      );
    },
  );
}

class _PlayerContainerClipper extends CustomClipper<RRect> {
  const _PlayerContainerClipper(this.outline);
  final RRect outline;

  @override
  RRect getClip(Size size) => outline;

  @override
  bool shouldReclip(_PlayerContainerClipper oldClipper) =>
      outline != oldClipper.outline;
}
