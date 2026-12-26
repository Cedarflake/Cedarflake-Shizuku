import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/trailing_menu_anchor.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../settings/presentation/equalizer.dart';
import '../../application/audio/playback_audio.dart';
import '../../application/playback_session.dart';
import '../../domain/playback_queue.dart';

String _multiplier(double rate) =>
    'x${rate.toStringAsFixed(rate == rate.round() ? 0 : 1)}';

class PlaybackRateButton extends StatefulWidget {
  const PlaybackRateButton({super.key, required this.audio});

  final PlaybackAudio audio;

  @override
  State<PlaybackRateButton> createState() => _PlaybackRateButtonState();
}

class _PlaybackRateButtonState extends State<PlaybackRateButton> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final audio = widget.audio;
    final label = AppLocalizations.of(context).playbackRate;
    return MenuAnchor(
      childFocusNode: _focus,
      style: const MenuStyle(
        alignment: AlignmentDirectional.topEnd,
        mouseCursor: WidgetStatePropertyAll(SystemMouseCursors.basic),
        padding: WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        ),
      ),
      alignmentOffset: const Offset(-238, -72),
      menuChildren: [
        SizedBox(
          width: 248,
          height: 48,
          child: ListenableBuilder(
            listenable: audio,
            builder: (context, _) => Row(
              children: [
                const Icon(Symbols.speed_rounded),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      tickMarkShape: SliderTickMarkShape.noTickMark,
                      showValueIndicator: ShowValueIndicator.never,
                    ),
                    child: Slider(
                      key: const ValueKey('rate-slider'),
                      autofocus: true,
                      min: PlaybackAudio.minRate,
                      max: PlaybackAudio.maxRate,
                      divisions: PlaybackAudio.rateDivisions,
                      value: audio.rate,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      semanticFormatterCallback: (value) =>
                          '$label ${_multiplier(value)}',
                      onChanged: audio.setRate,
                    ),
                  ),
                ),
                SizedBox(
                  width: 54,
                  child: Tooltip(
                    message: AppLocalizations.of(context).resetPlaybackRate,
                    child: TextButton(
                      key: const ValueKey('rate-reset'),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                      ),
                      onPressed: () => audio.setRate(1),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(_multiplier(audio.rate)),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
      builder: (context, menu, _) => ListenableBuilder(
        listenable: audio,
        builder: (context, _) => Tooltip(
          message: label,
          child: SizedBox(
            width: 54,
            child: TextButton(
              key: const ValueKey('playback-rate'),
              focusNode: _focus,
              style: TextButton.styleFrom(
                foregroundColor: audio.rate == 1
                    ? Theme.of(context).colorScheme.onSurfaceVariant
                    : null,
                backgroundColor: audio.rate == 1
                    ? null
                    : Theme.of(context).colorScheme.secondaryContainer,
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
              onPressed: () => menu.isOpen ? menu.close() : menu.open(),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(_multiplier(audio.rate)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PlaybackOptionsButton extends StatelessWidget {
  const PlaybackOptionsButton({
    required this.session,
    required this.compact,
    super.key,
  });

  final PlaybackSession session;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    final audio = session.playback.audio;
    final queue = session.snapshot;
    final loop = queue.repeat;
    void equalizer() => showEqualizerDialog(
      context,
      settings: audio.equalizer,
      outputId: audio.outputId,
      onChanged: audio.setEqualizer,
    );
    return ListenableBuilder(
      listenable: audio,
      builder: (context, _) {
        final enabled = audio.options.equalizer.enabled;
        if (!compact) {
          return IconButton(
            key: const ValueKey('playback-eq'),
            tooltip: strings.r8Equalizer,
            isSelected: enabled,
            onPressed: equalizer,
            icon: const Icon(Symbols.graphic_eq_rounded),
          );
        }
        return TrailingMenuAnchor(
          semanticLabel: strings.morePlayback,
          menuChildren: [
            MenuItemButton(
              key: const ValueKey('shuffle'),
              onPressed: session.toggleShuffle,
              leadingIcon: const Icon(Symbols.shuffle_rounded),
              trailingIcon: queue.shuffle
                  ? const Icon(Symbols.check_rounded)
                  : null,
              child: Text(strings.shufflePlayback),
            ),
            MenuItemButton(
              key: const ValueKey('repeat'),
              onPressed: session.cycleRepeat,
              leadingIcon: Icon(
                loop == PlaybackRepeatMode.one
                    ? Symbols.repeat_one_rounded
                    : Symbols.repeat_rounded,
              ),
              trailingIcon: loop != PlaybackRepeatMode.off
                  ? const Icon(Symbols.check_rounded)
                  : null,
              child: Text(switch (loop) {
                PlaybackRepeatMode.off => strings.repeatOff,
                PlaybackRepeatMode.all => strings.repeatAll,
                PlaybackRepeatMode.one => strings.repeatOne,
              }),
            ),
            MenuItemButton(
              key: const ValueKey('playback-eq'),
              onPressed: equalizer,
              leadingIcon: const Icon(Symbols.graphic_eq_rounded),
              trailingIcon: enabled ? const Icon(Symbols.check_rounded) : null,
              child: Text(strings.r8Equalizer),
            ),
          ],
          builder: (context, menu, _) => IconButton(
            key: const ValueKey('playback-more'),
            tooltip: strings.morePlayback,
            isSelected:
                enabled || queue.shuffle || loop != PlaybackRepeatMode.off,
            onPressed: () => menu.isOpen ? menu.close() : menu.open(),
            icon: const Icon(Symbols.more_horiz_rounded),
          ),
        );
      },
    );
  }
}
