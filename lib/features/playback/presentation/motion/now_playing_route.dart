import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/container_transform.dart';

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
      ContainerTransform(
        curve: nowPlayingMotionCurve,
        closedRadius: 28,
        animation: animation,
        sourceBounds: sourceBounds,
        closedColor: closedColor,
        openColor: openColor,
        child: child,
      ),
);
