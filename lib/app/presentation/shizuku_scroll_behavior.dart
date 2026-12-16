import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class ShizukuScrollBehavior extends MaterialScrollBehavior {
  const ShizukuScrollBehavior({
    this.showScrollbars = true,
    this.symmetricGutter = false,
  });

  final bool showScrollbars;

  /// Keeps centered headers in place when a loading view becomes a list.
  final bool symmetricGutter;

  // Covers the Material desktop track at its widest, including both margins.
  static const _gutter = 16.0;

  // The motion overlay can register before the control below it. Both see
  // the same original signal, even when the control is rotated.
  static final _controlWheel = Expando<VoidCallback>();

  static void registerControlWheel(
    PointerScrollEvent event,
    VoidCallback adjust,
  ) {
    void handle() {
      adjust();
      event.respond(allowPlatformDefault: false);
    }

    _controlWheel[event.original ?? event] ??= handle;
    GestureBinding.instance.pointerSignalResolver.register(
      event,
      (_) => handle(),
    );
  }

  /// Count the reserved scrollbar space toward a page's existing trailing inset.
  static EdgeInsetsDirectional contentPadding({
    required double horizontal,
    double top = 0,
    double bottom = 0,
  }) => EdgeInsetsDirectional.fromSTEB(
    horizontal,
    top,
    (horizontal - _gutter).clamp(0.0, horizontal),
    bottom,
  );

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    final vertical = axisDirectionToAxis(details.direction) == Axis.vertical;
    final content = showScrollbars && vertical
        ? Padding(
            padding: EdgeInsetsDirectional.only(
              start: symmetricGutter ? _gutter : 0,
              end: _gutter,
            ),
            child: child,
          )
        : child;
    final decorated = showScrollbars
        ? super.buildScrollbar(context, content, details)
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
    final motion = identical(_motion?.delegate, position) ? _motion : null;
    final continuing =
        motion != null && (motion.target - position.pixels).sign == delta.sign;
    final origin = continuing ? motion.target : position.pixels;
    final target = (origin + delta)
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    if (target == position.pixels) {
      _stop();
      return;
    }
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      if (!mounted || !widget.controller.positions.contains(position)) return;
      final adjust =
          ShizukuScrollBehavior._controlWheel[event.original ?? event];
      if (adjust != null) {
        _stop();
        adjust();
        return;
      }
      if (motion != null) {
        if (motion.target != target) {
          motion.path.retarget(
            position.pixels,
            target,
            continuing ? motion.velocity : 0,
          );
        }
      } else {
        late final _WheelActivity activity;
        activity = _WheelActivity(
          position,
          _WheelSimulation(position.pixels, target),
          onDispose: () {
            if (identical(_motion, activity)) _motion = null;
          },
        );
        position.beginActivity(activity);
        _motion = activity;
      }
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
    ScrollPositionWithSingleContext position,
    this.path, {
    required this.onDispose,
  }) : super.simulation(position, path, vsync: position.context.vsync);

  final _WheelSimulation path;
  double get target => path.target;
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

// Keep one activity clock across wheel packets. Restarting its ticker on each
// packet can keep every animation frame at time zero until the wheel stops.
class _WheelSimulation extends Simulation {
  _WheelSimulation(double from, this.target) {
    retarget(from, target, 0);
  }

  static final _spring = SpringDescription.withDurationAndBounce(
    duration: const Duration(milliseconds: 120),
  );
  late ScrollSpringSimulation _segment;
  double target;
  Duration _inputFrame = WidgetsBinding.instance.currentSystemFrameTimeStamp;
  double _lastTime = 0;
  double _start = 0;

  void retarget(double from, double to, double velocity) {
    _start = _lastTime;
    target = to;
    _segment = ScrollSpringSimulation(
      _spring,
      from,
      to,
      velocity,
      tolerance: const Tolerance(distance: .25, velocity: 12),
    );
  }

  @override
  double x(double time) {
    // A ticker started between frames reports zero on its first vsync.
    // Count that frame, but never turn an idle gap into a large jump.
    if (time == 0) {
      final frame = WidgetsBinding.instance.currentSystemFrameTimeStamp;
      final elapsed =
          (frame - _inputFrame).inMicroseconds / Duration.microsecondsPerSecond;
      _start -= elapsed.clamp(0.0, 1 / 60);
      _inputFrame = frame;
    }
    _lastTime = time;
    return _segment.x(time - _start);
  }

  @override
  double dx(double time) => _segment.dx(time - _start);

  @override
  bool isDone(double time) => _segment.isDone(time - _start);
}
