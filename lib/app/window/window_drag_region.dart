import 'package:flutter/widgets.dart';
import 'package:window_manager/window_manager.dart' show DragToMoveArea;

import 'player_window.dart';

/// The native host owns dragging, title-bar double-clicks and the system menu.
class WindowDragRegion extends StatelessWidget {
  const WindowDragRegion({this.child = const SizedBox.expand(), super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => DragToMoveArea(
    window: PlayerWindowScope.nativeWindowOf(context),
    child: child,
  );
}
