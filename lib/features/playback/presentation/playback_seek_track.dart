import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/playback_dynamics.dart';

/// Supplies the missing wavy track while Slider owns input and accessibility.
class PlaybackSeekTrack extends StatefulWidget {
  const PlaybackSeekTrack({
    required this.playing,
    required this.child,
    this.bpm,
    this.dynamics,
    super.key,
  });

  static const verticalOffset = 10.0;
  final bool playing;
  final Slider child;
  final double? bpm;
  final ValueListenable<PlaybackDynamics?>? dynamics;

  @override
  State<PlaybackSeekTrack> createState() => _PlaybackSeekTrackState();
}

class _PlaybackSeekTrackState extends State<PlaybackSeekTrack>
    with SingleTickerProviderStateMixin {
  Duration get _period {
    final bpm = widget.bpm;
    if (_strength case final strength?) {
      final tempo = bpm == null || !bpm.isFinite
          ? 0.5
          : ((bpm - 60) / 240).clamp(0.0, 1.0);
      return Duration(
        microseconds: ((1600 - strength * 950 - tempo * 150) * 1000).round(),
      );
    }
    if (bpm == null || !bpm.isFinite || bpm <= 0) {
      return const Duration(milliseconds: 750);
    }
    return Duration(
      microseconds: (120000000 / bpm).clamp(500000, 1800000).round(),
    );
  }

  final _phase = ValueNotifier(0.0);
  late final _ticker = createTicker(_advance);
  Duration _lastTick = Duration.zero;

  void _advance(Duration elapsed) {
    final previous = _lastTick;
    _lastTick = elapsed;
    _phase.value =
        (_phase.value +
            (elapsed - previous).inMicroseconds / _period.inMicroseconds) %
        1;
  }

  late final _trackShape = _WaveTrackShape(phase: _phase);
  late final AppLifecycleListener _lifecycle;
  bool _visible = true;
  double? _strength;
  Duration? _signalPosition;

  void _dynamicsChanged() {
    final signal = widget.dynamics?.value;
    if (signal == null ||
        !signal.levelDb.isFinite ||
        !signal.activity.isFinite) {
      _strength = null;
      _signalPosition = null;
    } else {
      final level = ((signal.levelDb + 30) / 24).clamp(0.0, 1.0);
      final activity = (signal.activity * 4).clamp(0.0, 1.0);
      final target = (level * 0.85 + activity * 0.15).clamp(0.0, 1.0);
      final elapsed = _signalPosition == null
          ? null
          : signal.position - _signalPosition!;
      if (_strength == null ||
          elapsed == null ||
          elapsed.isNegative ||
          elapsed > const Duration(milliseconds: 500)) {
        _strength = target;
      } else {
        final smoothingUs = target > _strength! ? 80000 : 180000;
        final blend = 1 - math.exp(-elapsed.inMicroseconds / smoothingUs);
        _strength = _strength! + (target - _strength!) * blend;
      }
      _signalPosition = signal.position;
    }
    if (mounted) _syncMotion();
  }

  @override
  void initState() {
    super.initState();
    widget.dynamics?.addListener(_dynamicsChanged);
    _visible =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.inactive;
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
    if (_signalPosition == null) _dynamicsChanged();
    _syncMotion();
  }

  @override
  void didUpdateWidget(PlaybackSeekTrack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dynamics != widget.dynamics) {
      oldWidget.dynamics?.removeListener(_dynamicsChanged);
      widget.dynamics?.addListener(_dynamicsChanged);
      _dynamicsChanged();
    }
    _syncMotion();
  }

  void _syncMotion() {
    final animate =
        widget.playing &&
        _visible &&
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context) &&
        !MediaQuery.reduceMotionOf(context);
    if (animate && !_ticker.isActive) {
      _lastTick = Duration.zero;
      _ticker.start();
    } else if (!animate && _ticker.isActive) {
      _ticker.stop();
      _lastTick = Duration.zero;
    }
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: SizedBox(
      height: 40,
      child: _WaveRepaint(
        animation: _phase,
        child: SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 4,
            trackShape: _trackShape,
            showValueIndicator: ShowValueIndicator.onDrag,
          ),
          // Keep this portal separate from the volume slider's traversal parent.
          child: Semantics(container: true, child: widget.child),
        ),
      ),
    ),
  );

  @override
  void dispose() {
    widget.dynamics?.removeListener(_dynamicsChanged);
    _lifecycle.dispose();
    _ticker.dispose();
    _phase.dispose();
    super.dispose();
  }
}

// The track reads the phase during paint. Its clock does not change Slider layout,
// input or semantics, so it must not rebuild SliderTheme on every animation tick.
class _WaveRepaint extends SingleChildRenderObjectWidget {
  const _WaveRepaint({required this.animation, required super.child});

  final ValueListenable<double> animation;

  @override
  _RenderWaveRepaint createRenderObject(BuildContext context) =>
      _RenderWaveRepaint(animation);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderWaveRepaint renderObject,
  ) {
    renderObject.animation = animation;
  }
}

class _RenderWaveRepaint extends RenderProxyBox {
  _RenderWaveRepaint(this._animation);

  ValueListenable<double> _animation;

  set animation(ValueListenable<double> value) {
    if (identical(_animation, value)) return;
    if (attached) _animation.removeListener(markNeedsPaint);
    _animation = value;
    if (attached) _animation.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _animation.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _animation.removeListener(markNeedsPaint);
    super.detach();
  }
}

class _WaveTrackShape extends SliderTrackShape with BaseSliderTrackShape {
  const _WaveTrackShape({required this.phase});

  final ValueListenable<double> phase;
  static const _wavelength = 40.0;
  static const _amplitude = 3.0;

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) => super
      .getPreferredRect(
        parentBox: parentBox,
        offset: offset,
        sliderTheme: sliderTheme,
        isEnabled: isEnabled,
        isDiscrete: isDiscrete,
      )
      .shift(const Offset(0, PlaybackSeekTrack.verticalOffset));

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isEnabled = false,
    bool isDiscrete = false,
    required TextDirection textDirection,
  }) {
    final rect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    final strokeWidth = sliderTheme.trackHeight ?? 0;
    if (rect.width <= 0 || strokeWidth <= 0) return;
    final rtl = textDirection == TextDirection.rtl;
    final progress =
        (rtl ? rect.right - thumbCenter.dx : thumbCenter.dx - rect.left).clamp(
          0.0,
          rect.width,
        );
    final inset = strokeWidth / 2;
    final gap = (sliderTheme.trackGap ?? 6) + inset;
    final activeEnd = progress - gap;
    final inactiveStart = progress + gap;
    final canvas = context.canvas;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = strokeWidth;

    canvas.save();
    canvas.translate(rtl ? rect.right : rect.left, rect.center.dy);
    if (rtl) canvas.scale(-1, 1);
    if (inactiveStart < rect.width - inset) {
      paint.color = Color.lerp(
        sliderTheme.disabledInactiveTrackColor,
        sliderTheme.inactiveTrackColor,
        enableAnimation.value,
      )!;
      canvas.drawLine(
        Offset(inactiveStart, 0),
        Offset(rect.width - inset, 0),
        paint,
      );
    }
    if (activeEnd > inset) {
      paint.color = Color.lerp(
        sliderTheme.disabledActiveTrackColor,
        sliderTheme.activeTrackColor,
        enableAnimation.value,
      )!;
      final path = Path();
      const frequency = math.pi * 2 / _wavelength;
      double height(double x) =>
          _amplitude * math.sin(x * frequency - phase.value * math.pi * 2);
      double slope(double x) =>
          _amplitude *
          frequency *
          math.cos(x * frequency - phase.value * math.pi * 2);
      var x = inset;
      path.moveTo(x, height(x));
      // Quarter-wave cubic segments keep work proportional to the visible width.
      while (x < activeEnd) {
        final next = math.min(x + _wavelength / 4, activeEnd);
        final third = (next - x) / 3;
        path.cubicTo(
          x + third,
          height(x) + slope(x) * third,
          next - third,
          height(next) - slope(next) * third,
          next,
          height(next),
        );
        x = next;
      }
      canvas.drawPath(path, paint);
    }
    canvas.restore();
  }
}
