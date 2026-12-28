import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../application/playback_session.dart';
import 'playback_transport.dart';

class MiniTransport extends StatelessWidget {
  const MiniTransport({
    required this.session,
    required this.narrow,
    required this.expansion,
    required this.adjusting,
    required this.dragging,
    required this.onDragChanged,
    required this.volumeFocus,
    super.key,
  });

  final PlaybackSession session;
  final bool narrow;
  final Animation<double> expansion;
  final bool adjusting;
  final bool dragging;
  final ValueChanged<bool> onDragChanged;
  final FocusNode volumeFocus;

  static const _curve = Cubic(.32, 0, .22, 1);
  static const toolbarSlots = 6;
  static const sideInset = 4.0;

  // The two seek buttons share the centers of the outer toolbar slots.
  double slotWidth(double available) =>
      math.min(available / toolbarSlots, narrow ? 34.0 : 40.0);

  double get playHeight => narrow ? 42 : 48;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: toolbarSlots * 40.0),
        child: LayoutBuilder(
          builder: (context, bounds) => AnimatedBuilder(
            animation: expansion,
            builder: (context, _) {
              final progress = _curve.transform(expansion.value);
              final fold = const Interval(0, .36).transform(progress);
              final slot = slotWidth(bounds.maxWidth);
              // Four round buttons and a wider play button leave four equal gaps.
              final play = Size(slot * 1.6, playHeight);
              final volumeWidth = (bounds.maxWidth - 2 * sideInset).clamp(
                0.0,
                228.0,
              );
              final width = lerpDouble(play.width, volumeWidth, progress)!;
              return Stack(
                alignment: Alignment.center,
                children: [
                  if (adjusting || progress > 0)
                    _layer(
                      volume: true,
                      child: SizedBox(
                        width: width,
                        height: play.height + 10,
                        child: ListenableBuilder(
                          listenable: session.playback.volumeControls,
                          builder: (context, _) =>
                              _volume(context, play.height, progress),
                        ),
                      ),
                    ),
                  if (fold < 1)
                    _layer(
                      volume: false,
                      child: Opacity(
                        opacity: 1 - fold,
                        child: SizedBox(
                          width: slot * toolbarSlots,
                          child: PlaybackTransport(
                            session: session,
                            mini: (play: play, side: slot),
                            fold: fold,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _layer({required bool volume, required Widget child}) {
    final inactive = volume != adjusting;
    return ExcludeFocus(
      key: ValueKey(volume),
      excluding: inactive,
      child: ExcludeSemantics(
        excluding: inactive,
        child: IgnorePointer(ignoring: inactive, child: child),
      ),
    );
  }

  Widget _volume(BuildContext context, double height, double progress) {
    final controller = session.playback;
    final level = controller.snapshot.volume;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final split = const Interval(.28, .82).transform(progress);
    final tint = const Interval(.19, .63).transform(progress);
    final radius = lerpDouble(height / 2, narrow ? 14 : 16, progress)!;
    final strings = AppLocalizations.of(context);
    return SliderTheme(
      data: SliderTheme.of(context).copyWith(
        trackShape: _VolumeTrack(radius, split),
        trackHeight: height,
        trackGap: narrow ? 7 : 8,
        activeTrackColor: colors.primary,
        inactiveTrackColor: Color.lerp(
          colors.primary,
          colors.secondaryContainer,
          tint,
        ),
        thumbSize: WidgetStateProperty.fromMap({
          WidgetState.pressed: Size(2, height + 10),
          WidgetState.any: Size(4, height + 10),
        }),
        thumbColor: colors.primary.withValues(alpha: split),
        showValueIndicator: ShowValueIndicator.never,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Semantics(
            container: true,
            child: Slider(
              key: const ValueKey('playback-volume'),
              focusNode: volumeFocus,
              padding: EdgeInsets.zero,
              value: level,
              semanticFormatterCallback: (value) =>
                  '${strings.volume} ${(value * 100).round()}%',
              onChangeStart: (_) => onDragChanged(true),
              onChanged: controller.isRetiring ? null : controller.setVolume,
              onChangeEnd: (_) => onDragChanged(false),
            ),
          ),
          if (progress > .86)
            IgnorePointer(
              child: ExcludeSemantics(
                child: Opacity(
                  opacity: const Interval(.86, 1).transform(progress),
                  child: ListenableBuilder(
                    listenable: volumeFocus,
                    builder: (context, _) => _mark(theme, level),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _mark(ThemeData theme, double level) {
    final keyboard =
        volumeFocus.hasFocus &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    final number = dragging || keyboard;
    final short = level < .27;
    if (!number && short && level > 0) return const SizedBox.shrink();
    final colors = theme.colorScheme;
    final color = short ? colors.onSecondaryContainer : colors.onPrimary;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Align(
        alignment: number && short
            ? AlignmentDirectional.centerEnd
            : AlignmentDirectional.centerStart,
        child: number
            ? Text(
                '${(level * 100).round()}',
                style: theme.textTheme.labelLarge?.copyWith(color: color),
              )
            : Icon(
                level == 0
                    ? Symbols.volume_off_rounded
                    : Symbols.volume_up_rounded,
                size: 20,
                color: color,
              ),
      ),
    );
  }
}

// The play button's surface widens before separating at the live thumb.
class _VolumeTrack extends SliderTrackShape with BaseSliderTrackShape {
  const _VolumeTrack(this.radius, this.split);

  final double radius;
  final double split;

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
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final track = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
    );
    final active = sliderTheme.activeTrackColor!;
    final inactive = sliderTheme.inactiveTrackColor!;
    final gap = lerpDouble(-1, sliderTheme.trackGap!, split)!;
    final rtl = textDirection == TextDirection.rtl;
    final canvas = context.canvas;
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(track, Radius.circular(radius)));
    void segment(double left, double right, Color color) {
      if (right <= left) return;
      final rect = Rect.fromLTRB(left, track.top, right, track.bottom);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(3 * split)),
        Paint()..color = color,
      );
    }

    segment(
      track.left,
      math.min(track.right, thumbCenter.dx - gap),
      rtl ? inactive : active,
    );
    segment(
      math.max(track.left, thumbCenter.dx + gap),
      track.right,
      rtl ? active : inactive,
    );
    canvas.restore();
  }
}
