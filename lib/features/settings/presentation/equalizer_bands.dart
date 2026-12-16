import 'package:material_ui/material_ui.dart';

import '../../playback/domain/equalizer.dart';

class EqualizerBands extends StatelessWidget {
  const EqualizerBands({
    super.key,
    required this.gains,
    required this.onAdjust,
  });

  final List<double> gains;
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
                      _signed(gains[index]),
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

String _signed(double value) => '${value > 0 ? '+' : ''}${value.round()}';

class GainSlider extends StatelessWidget {
  const GainSlider({
    super.key,
    required this.value,
    required this.label,
    required this.onChanged,
  });

  final double value;
  final String label;
  final ValueChanged<double> onChanged;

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
        label: label,
        child: Slider(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          min: -EqualizerProfile.limit,
          max: EqualizerProfile.limit,
          divisions: 24,
          value: value,
          onChanged: (value) => onChanged(value.roundToDouble()),
          semanticFormatterCallback: (value) => '${_signed(value)} dB',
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
