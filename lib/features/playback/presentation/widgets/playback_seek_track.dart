import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/playback_dynamics.dart';
import '../../domain/playback_phrasing.dart';
import '../motion/playback_wave_motion.dart';

/// Supplies the missing wavy track while Slider owns input and accessibility.
class PlaybackSeekTrack extends StatefulWidget {
  const PlaybackSeekTrack({
    required this.playing,
    required this.child,
    this.bpm,
    this.position = Duration.zero,
    this.rate = 1,
    this.delay = Duration.zero,
    this.kicks = const [],
    this.phrasing,
    this.dynamics,
    this.hoverLabel,
    this.waitingLabel,
    this.padding,
    super.key,
  });

  static const verticalOffset = 10.0;
  final bool playing;
  final Widget child;
  final String Function(double fraction)? hoverLabel;
  final String? waitingLabel;
  final EdgeInsetsGeometry? padding;
  final double? bpm;
  final Duration position;
  final double rate;
  final Duration delay;
  final List<PlaybackKick> kicks;
  final PlaybackPhrasing? phrasing;
  final ValueListenable<PlaybackDynamics?>? dynamics;

  @override
  State<PlaybackSeekTrack> createState() => _PlaybackSeekTrackState();
}

class _PlaybackSeekTrackState extends State<PlaybackSeekTrack>
    with TickerProviderStateMixin {
  final _motion = PlaybackWaveMotion();
  final _wave = ValueNotifier(const PlaybackWaveState());
  late final _ticker = createTicker(_advance);
  AnimationController? _stillIndicator;
  Duration _lastTick = Duration.zero;
  double _visibleWaveWidth = 0;
  Rect _track = Rect.zero;
  final _cursor = ValueNotifier<double?>(null);
  final _signals = Queue<({Duration due, PlaybackDynamics value})>();
  final _tempos = Queue<({Duration due, double? bpm})>();
  double? _bpm;

  void _advance(Duration elapsed) {
    final previous = _lastTick;
    _lastTick = elapsed;
    final seconds = (elapsed - previous).inMicroseconds / 1000000;
    _signalAge += seconds;
    while (_signals.isNotEmpty && _signals.first.due <= elapsed) {
      _applySignal(_signals.removeFirst().value);
    }
    while (_tempos.isNotEmpty && _tempos.first.due <= elapsed) {
      _bpm = _tempos.removeFirst().bpm;
    }
    _wave.value = _motion.advance(
      // Clamp wall-clock gaps before scaling to media time.
      seconds: math.min(seconds, 1 / 30) * widget.rate,
      visibleWidth: _visibleWaveWidth,
      features: _signalAge <= 0.5 ? _features : null,
      accent: _signalAge <= 0.5 ? _pendingAccent : null,
      bpm: _bpm,
      position: widget.position - widget.delay * widget.rate,
      kicks: widget.kicks,
      phrasing: widget.phrasing,
    );
    if (seconds > 0) _pendingAccent = null;
  }

  late final _trackShape = _WaveTrackShape(
    wave: _wave,
    onMetrics: (width, rect) {
      _visibleWaveWidth = width;
      _track = rect;
    },
  );
  late final AppLifecycleListener _lifecycle;
  bool _visible = true;
  PlaybackMotionFeatures? _features;
  PlaybackAccent? _pendingAccent;
  Duration? _signalPosition;
  int? _signalGeneration;
  double _signalAge = double.infinity;

  void _dynamicsChanged() {
    final signal = widget.dynamics?.value;
    if (signal == null) {
      _resetEvidence();
      return;
    }
    final elapsed = _signalPosition == null
        ? null
        : signal.position - _signalPosition!;
    if (_signalGeneration != signal.generation ||
        elapsed == null ||
        elapsed.isNegative ||
        elapsed > const Duration(milliseconds: 500)) {
      _resetEvidence();
    }
    _signalPosition = signal.position;
    _signalGeneration = signal.generation;
    if (widget.delay == Duration.zero) {
      _applySignal(signal);
    } else if (widget.playing) {
      // At 30 Hz, half a second holds at most 16 ordinary PCM observations.
      if (_signals.length >= 32) _signals.removeFirst();
      _signals.add((due: _lastTick + widget.delay, value: signal));
    }
  }

  void _resetEvidence() {
    _signals.clear();
    _tempos.clear();
    _bpm = widget.bpm;
    _features = null;
    _pendingAccent = null;
    _signalPosition = null;
    _signalGeneration = null;
    _motion.clearTransient();
  }

  void _applySignal(PlaybackDynamics signal) {
    _features = signal.features;
    if (signal.accent case final accent?) {
      if (_ticker.isActive &&
          (_pendingAccent == null ||
              accent.impactScore > _pendingAccent!.impactScore)) {
        _pendingAccent = accent;
      }
    }
    _signalAge = 0;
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
    if (widget.hoverLabel == null) _cursor.value = null;
    if (oldWidget.delay != widget.delay ||
        oldWidget.rate != widget.rate ||
        widget.position < oldWidget.position ||
        widget.position - oldWidget.position >
            const Duration(milliseconds: 500)) {
      _resetEvidence();
    } else if (oldWidget.bpm != widget.bpm) {
      if (widget.delay == Duration.zero || !widget.playing) {
        _bpm = widget.bpm;
      } else {
        if (_tempos.length >= 4) _tempos.removeFirst();
        _tempos.add((due: _lastTick + widget.delay, bpm: widget.bpm));
      }
    }
    if (oldWidget.dynamics != widget.dynamics) {
      oldWidget.dynamics?.removeListener(_dynamicsChanged);
      widget.dynamics?.addListener(_dynamicsChanged);
      _dynamicsChanged();
    }
    _syncMotion();
  }

  bool get _canAnimate =>
      _visible &&
      TickerMode.valuesOf(context).enabled &&
      !MediaQuery.disableAnimationsOf(context) &&
      !MediaQuery.reduceMotionOf(context);

  void _syncMotion() {
    final enabled = _canAnimate;
    final animate = widget.playing && enabled;
    if (animate && !_ticker.isActive) {
      _lastTick = Duration.zero;
      _ticker.start();
    } else if (!animate && _ticker.isActive) {
      _ticker.stop();
      _lastTick = Duration.zero;
      _resetEvidence();
    }
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: SizedBox(
      height: 40,
      child: MouseRegion(
        onEnter: widget.hoverLabel == null
            ? null
            : (event) => _cursor.value = event.localPosition.dx,
        onHover: widget.hoverLabel == null
            ? null
            : (event) => _cursor.value = event.localPosition.dx,
        onExit: (_) => _cursor.value = null,
        child: Stack(
          clipBehavior: Clip.none,
          fit: StackFit.expand,
          children: [
            if (widget.waitingLabel case final label?)
              _waitingTrack(context, label)
            else
              _WaveRepaint(
                animation: _wave,
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    padding: widget.padding,
                    trackHeight: 4,
                    trackShape: _trackShape,
                    showValueIndicator: ShowValueIndicator.onDrag,
                  ),
                  // Keep this portal separate from the volume slider's traversal parent.
                  child: Semantics(container: true, child: widget.child),
                ),
              ),
            if (widget.hoverLabel case final label?)
              IgnorePointer(
                child: ExcludeSemantics(
                  child: ValueListenableBuilder<double?>(
                    valueListenable: _cursor,
                    builder: (context, x, _) => _hoverTime(context, label, x),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _waitingTrack(BuildContext context, String label) {
    final theme = SliderTheme.of(context);
    // With implicit padding the overlay determines the ends of the seek track.
    final overlay = theme.overlayShape ?? const RoundSliderOverlayShape();
    final padding =
        widget.padding ??
        theme.padding ??
        EdgeInsets.symmetric(
          horizontal: overlay.getPreferredSize(true, false).width / 2,
        );
    final animate = _canAnimate;
    return Padding(
      padding: padding.add(
        const EdgeInsets.only(top: PlaybackSeekTrack.verticalOffset * 2),
      ),
      child: Center(
        child: TickerMode(
          enabled: animate,
          child: LinearProgressIndicator(
            semanticsLabel: label,
            minHeight: 4,
            // A stationary frame keeps reduced motion indeterminate.
            controller: animate
                ? null
                : (_stillIndicator ??= AnimationController(
                    vsync: this,
                    value: 0.35,
                  )),
          ),
        ),
      ),
    );
  }

  Widget _hoverTime(
    BuildContext context,
    String Function(double) label,
    double? x,
  ) {
    if (x == null || _track.isEmpty) return const SizedBox.shrink();
    final fraction = ((x - _track.left) / _track.width).clamp(0.0, 1.0);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final theme = Theme.of(context);
    return CustomSingleChildLayout(
      delegate: _TimePosition(x),
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.inverseSurface,
          borderRadius: BorderRadius.circular(9),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        child: Text(
          label(rtl ? 1 - fraction : fraction),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelMedium?.copyWith(
            height: 1.15,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: theme.colorScheme.onInverseSurface,
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    widget.dynamics?.removeListener(_dynamicsChanged);
    _lifecycle.dispose();
    _ticker.dispose();
    _stillIndicator?.dispose();
    _cursor.dispose();
    _wave.dispose();
    super.dispose();
  }
}

class _TimePosition extends SingleChildLayoutDelegate {
  const _TimePosition(this.x);
  final double x;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) => Offset(
    (x - childSize.width / 2).clamp(0.0, size.width - childSize.width),
    size.height / 2 + PlaybackSeekTrack.verticalOffset - 12 - childSize.height,
  );

  @override
  bool shouldRelayout(_TimePosition oldDelegate) => x != oldDelegate.x;
}

// The track reads the wave during paint. Its clock does not change Slider layout,
// input or semantics, so it must not rebuild SliderTheme on every animation tick.
class _WaveRepaint extends SingleChildRenderObjectWidget {
  const _WaveRepaint({required this.animation, required super.child});

  final Listenable animation;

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

  Listenable _animation;

  set animation(Listenable value) {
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
  const _WaveTrackShape({required this.wave, required this.onMetrics});

  final ValueListenable<PlaybackWaveState> wave;
  final void Function(double visibleWidth, Rect bounds) onMetrics;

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
    onMetrics(math.max(0, activeEnd), rect.shift(-offset));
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
      final state = wave.value;
      var x = inset;
      path.moveTo(x, state.height(x));
      // Eighth-wave cubics also resolve the blended accent's second harmonic.
      while (x < activeEnd) {
        final next = math.min(x + state.wavelength / 8, activeEnd);
        final third = (next - x) / 3;
        path.cubicTo(
          x + third,
          state.height(x) + state.slope(x) * third,
          next - third,
          state.height(next) - state.slope(next) * third,
          next,
          state.height(next),
        );
        x = next;
      }
      canvas.drawPath(path, paint);
    }
    canvas.restore();
  }
}
