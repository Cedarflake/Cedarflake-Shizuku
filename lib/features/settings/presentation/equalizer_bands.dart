import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/presentation/shizuku_scroll_behavior.dart';
import '../../playback/domain/equalizer.dart';

class EqualizerBands extends StatelessWidget {
  const EqualizerBands({
    super.key,
    required this.gains,
    required this.range,
    required this.onAdjust,
  });

  final List<double> gains;
  final double range;
  final void Function(int index, double gain) onAdjust;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final label = Theme.of(context).textTheme.labelMedium;
    final height = (MediaQuery.sizeOf(context).height * .29).clamp(
      150.0,
      200.0,
    );
    return Row(
      children: [
        for (final (index, hz) in EqualizerProfile.frequencies.indexed)
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      signedGain(gains[index]),
                      style: label?.copyWith(
                        color: gains[index] == 0
                            ? colors.onSurfaceVariant
                            : colors.primary,
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  height: height,
                  width: double.infinity,
                  child: RotatedBox(
                    quarterTurns: 3,
                    child: GainSlider(
                      key: ValueKey('eq-band-$hz'),
                      label: '$hz Hz',
                      range: range,
                      value: gains[index],
                      onChanged: (gain) => onAdjust(index, gain),
                    ),
                  ),
                ),
                ExcludeSemantics(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      hz < 1000 ? '$hz' : '${hz ~/ 1000}k',
                      style: label?.copyWith(color: colors.onSurfaceVariant),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

String signedGain(double value) {
  final tenths = (value * 10).round();
  if (tenths == 0) return '0';
  final digits = tenths % 10 == 0 ? 0 : 1;
  return '${tenths > 0 ? '+' : ''}${(tenths / 10).toStringAsFixed(digits)}';
}

class GainSlider extends StatefulWidget {
  const GainSlider({
    super.key,
    required this.value,
    required this.label,
    this.range = EqualizerProfile.limit,
    required this.onChanged,
  });

  final double value;
  final String label;
  final double range;
  final ValueChanged<double> onChanged;

  @override
  State<GainSlider> createState() => _GainSliderState();
}

class _GainSliderState extends State<GainSlider> {
  bool _pointerAdjustment = false;
  // Several wheel ticks can arrive before the parent rebuilds the slider.
  late double _latest = widget.value;

  @override
  void didUpdateWidget(GainSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    _latest = widget.value;
  }

  void _set(double gain) {
    final value = gain.clamp(-widget.range, widget.range);
    if (_latest == value) return;
    _latest = value;
    widget.onChanged(value);
  }

  void _wheel(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) return;
    ShizukuScrollBehavior.registerControlWheel(event, () {
      if (!mounted) return;
      _set(((_latest * 10).round() - event.scrollDelta.dy.sign) / 10);
    });
  }

  void _adjust(double gain) {
    final tenths = (gain * 10).round();
    if (!_pointerAdjustment) {
      _set(tenths / 10);
      return;
    }
    _set(tenths.abs() <= 3 ? 0 : (tenths / 5).round() / 2);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SliderTheme(
      data: SliderTheme.of(context).copyWith(
        trackHeight: 24,
        trackShape: const _GainTrack(),
        trackGap: 5,
        activeTrackColor: colors.secondaryContainer,
        inactiveTrackColor: colors.secondaryContainer,
        secondaryActiveTrackColor: colors.primary,
        tickMarkShape: SliderTickMarkShape.noTickMark,
        showValueIndicator: ShowValueIndicator.never,
        thumbSize: const WidgetStateProperty<Size?>.fromMap({
          WidgetState.pressed: Size(2, 32),
          WidgetState.any: Size(4, 32),
        }),
      ),
      child: Semantics(
        label: widget.label,
        child: Listener(
          onPointerSignal: _wheel,
          // A single tap can resolve after pointer-up while a double tap is pending.
          onPointerDown: (_) => _pointerAdjustment = true,
          onPointerCancel: (_) => _pointerAdjustment = false,
          child: GestureDetector(
            excludeFromSemantics: true,
            onDoubleTap: () {
              _pointerAdjustment = false;
              _set(0);
            },
            child: Slider(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              min: -widget.range,
              max: widget.range,
              divisions: (widget.range * 20).round(),
              value: widget.value,
              onChanged: _adjust,
              onChangeEnd: (_) => _pointerAdjustment = false,
              semanticFormatterCallback: (value) => '${signedGain(value)} dB',
            ),
          ),
        ),
      ),
    );
  }
}

// The native secondary segment only paints toward the maximum. Direct just
// that segment toward zero on either side without reversing slider input.
class _GainTrack extends GappedSliderTrackShape {
  const _GainTrack();

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
    double additionalActiveTrackHeight = 2,
  }) {
    final center = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    ).center;
    super.paint(
      context,
      offset,
      parentBox: parentBox,
      sliderTheme: sliderTheme,
      enableAnimation: enableAnimation,
      thumbCenter: thumbCenter,
      secondaryOffset: center,
      textDirection: thumbCenter.dx < center.dx
          ? TextDirection.ltr
          : TextDirection.rtl,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
      additionalActiveTrackHeight: additionalActiveTrackHeight,
    );
  }
}
