import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

class PlaybackActivityIndicator extends StatefulWidget {
  const PlaybackActivityIndicator({
    required this.playing,
    required this.color,
    super.key,
  });

  final bool playing;
  final Color color;

  @override
  State<PlaybackActivityIndicator> createState() =>
      _PlaybackActivityIndicatorState();
}

class _PlaybackActivityIndicatorState extends State<PlaybackActivityIndicator>
    with SingleTickerProviderStateMixin {
  late final _phase = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
    animationBehavior: AnimationBehavior.preserve,
  );
  late final AppLifecycleListener _lifecycle;
  bool _visible = true;

  @override
  void initState() {
    super.initState();
    final state = WidgetsBinding.instance.lifecycleState;
    _visible =
        state == null ||
        state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive;
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        _visible =
            state == AppLifecycleState.resumed ||
            state == AppLifecycleState.inactive;
        _syncMotion();
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMotion();
  }

  @override
  void didUpdateWidget(PlaybackActivityIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncMotion();
  }

  void _syncMotion() {
    final animate =
        widget.playing &&
        _visible &&
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context) &&
        !MediaQuery.reduceMotionOf(context);
    if (animate && !_phase.isAnimating) {
      _phase.repeat();
    } else if (!animate && _phase.isAnimating) {
      _phase.stop();
    }
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: CustomPaint(
        size: const Size.square(24),
        painter: _ActivityPainter(phase: _phase, color: widget.color),
      ),
    ),
  );

  @override
  void dispose() {
    _lifecycle.dispose();
    _phase.dispose();
    super.dispose();
  }
}

class _ActivityPainter extends CustomPainter {
  _ActivityPainter({required this.phase, required this.color})
    : super(repaint: phase);

  final Animation<double> phase;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (var bar = 0; bar < 3; bar++) {
      final height = 12 + 6 * math.sin((phase.value + bar / 3) * math.pi * 2);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(3.0 + bar * 7, 21 - height, 4, height),
          const Radius.circular(2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_ActivityPainter oldDelegate) =>
      oldDelegate.phase != phase || oldDelegate.color != color;
}
