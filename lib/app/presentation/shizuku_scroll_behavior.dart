import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class ShizukuScrollBehavior extends MaterialScrollBehavior {
  const ShizukuScrollBehavior({this.showScrollbars = true});

  final bool showScrollbars;

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    final decorated = showScrollbars
        ? super.buildScrollbar(context, child, details)
        : child;
    final controller = details.controller;
    if (controller == null || details.direction != AxisDirection.down) {
      return decorated;
    }
    return _WheelMotion(controller: controller, child: decorated);
  }
}

class _WheelMotion extends StatefulWidget {
  const _WheelMotion({required this.controller, required this.child});

  final ScrollController controller;
  final Widget child;

  @override
  State<_WheelMotion> createState() => _WheelMotionState();
}

class _WheelMotionState extends State<_WheelMotion> {
  _WheelActivity? _motion;

  bool get _enabled =>
      TickerMode.valuesOf(context).enabled &&
      !MediaQuery.disableAnimationsOf(context) &&
      !MediaQuery.reduceMotionOf(context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_enabled) _stop();
  }

  @override
  void didUpdateWidget(_WheelMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) _stop();
  }

  void _stop() => _motion?.delegate.goIdle();

  void _onSignal(PointerSignalEvent event) {
    if (event is PointerScrollInertiaCancelEvent) {
      _stop();
      return;
    }
    if (event is! PointerScrollEvent ||
        event.kind != PointerDeviceKind.mouse ||
        event.scrollDelta.dy == 0 ||
        !_enabled ||
        widget.controller.positions.length != 1 ||
        HardwareKeyboard.instance.logicalKeysPressed.any(
          ScrollConfiguration.of(context).pointerAxisModifiers.contains,
        )) {
      return;
    }
    final position = widget.controller.position;
    if (position is! ScrollPositionWithSingleContext ||
        !position.hasContentDimensions ||
        !position.physics.shouldAcceptUserOffset(position)) {
      return;
    }
    final delta = event.scrollDelta.dy;
    final previous = _motion;
    final origin = previous != null && previous.direction == delta.sign
        ? previous.target
        : position.pixels;
    final target = (origin + delta)
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    if (target == position.pixels) {
      _stop();
      return;
    }
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      if (!mounted || !widget.controller.positions.contains(position)) return;
      late final _WheelActivity motion;
      motion = _WheelActivity(
        position,
        from: position.pixels,
        target: target,
        direction: delta.sign,
        vsync: position.context.vsync,
        onDispose: () {
          if (identical(_motion, motion)) _motion = null;
        },
      );
      position.beginActivity(motion);
      _motion = motion;
      event.respond(allowPlatformDefault: false);
    });
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      widget.child,
      // A translucent sibling sees wheel signals first while pointer gestures
      // still reach the original Scrollable and its controls.
      Positioned.fill(
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerSignal: _onSignal,
          onPointerDown: (_) => _stop(),
          onPointerPanZoomStart: (_) => _stop(),
        ),
      ),
    ],
  );

  @override
  void dispose() {
    final controller = widget.controller;
    final motion = _motion;
    // Scrollable disposes its activity during subtree retirement. If only the
    // decorator is replaced, stop after the remaining notification tree is active.
    if (motion != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (identical(_motion, motion) &&
            controller.positions.any(
              (position) => identical(position, motion.delegate),
            )) {
          motion.delegate.goIdle();
        }
      });
    }
    super.dispose();
  }
}

class _WheelActivity extends DrivenScrollActivity {
  _WheelActivity(
    super.delegate, {
    required super.from,
    required this.target,
    required this.direction,
    required super.vsync,
    required this.onDispose,
  }) : super(
         to: target,
         duration: const Duration(milliseconds: 180),
         curve: Curves.easeOutCubic,
       );

  final double target;
  final double direction;
  final VoidCallback onDispose;

  @override
  bool get shouldIgnorePointer => false;

  @override
  void applyNewDimensions() {
    final position = delegate as ScrollPosition;
    // Lazy lists refine their extent as rows appear; a valid target stays valid.
    if (position.outOfRange ||
        target < position.minScrollExtent ||
        target > position.maxScrollExtent) {
      delegate.goIdle();
    }
  }

  @override
  void resetActivity() => delegate.goIdle();

  @override
  void dispose() {
    onDispose();
    super.dispose();
  }
}
