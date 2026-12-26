import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/window/player_window.dart';

/// The native frame changes in a single step. Move the live controls inside
/// the destination frame without resizing the window or rebuilding the route.
class PlayerFormMotion extends StatefulWidget {
  const PlayerFormMotion({required this.child, super.key});

  final Widget child;

  @override
  State<PlayerFormMotion> createState() => _PlayerFormMotionState();
}

class _PlayerFormMotionState extends State<PlayerFormMotion>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController.unbounded(vsync: this);
  PlayerForm? _previous;
  int _transition = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final form = PlayerWindowScope.maybeOf(context)?.form ?? PlayerForm.regular;
    final previous = _previous;
    _previous = form;
    if (MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.reduceMotionOf(context)) {
      _transition++;
      _motion.value = 0;
    } else if (previous != null && previous != form) {
      final expanding =
          form == PlayerForm.fullscreen || previous == PlayerForm.mini;
      final transition = ++_transition;
      final velocity = _motion.velocity;
      final start = _motion.isAnimating
          ? _motion.value
          : (expanding ? 1.0 : -1.0);
      _motion.value = start;
      // Native resize can leave both the layout frame and its queued vsync
      // timestamped before the new surface was visible. Paint the initial
      // transform now and start the spring on a fresh vsync.
      final binding = WidgetsBinding.instance;
      binding.scheduleFrameCallback((_) {
        binding.addPostFrameCallback((_) {
          if (!mounted || transition != _transition) return;
          _motion.animateWith(
            SpringSimulation(
              Springs.expressiveDefaultSpatial,
              start,
              0,
              velocity,
              snapToEnd: true,
            ),
          );
        });
      });
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _MotionScope(motion: _motion, child: widget.child);
}

class _MotionScope extends InheritedWidget {
  const _MotionScope({required this.motion, required super.child});
  final Animation<double> motion;

  @override
  bool updateShouldNotify(_MotionScope oldWidget) => oldWidget.motion != motion;
}

enum PlayerPart { artwork, information, bar }

class PlayerPartTransition extends StatelessWidget {
  const PlayerPartTransition(this.part, {required this.child, super.key});

  final PlayerPart part;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final motion = context
        .dependOnInheritedWidgetOfExactType<_MotionScope>()
        ?.motion;
    if (motion == null) return child;
    final offset = switch (part) {
      PlayerPart.artwork => const Offset(-.08, .055),
      PlayerPart.information => const Offset(.065, .09),
      PlayerPart.bar => const Offset(0, .18),
    };
    return SlideTransition(
      position: motion.drive(Tween(begin: Offset.zero, end: offset)),
      child: part == PlayerPart.artwork
          ? ScaleTransition(
              scale: motion.drive(Tween(begin: 1.0, end: .88)),
              child: child,
            )
          : child,
    );
  }
}
