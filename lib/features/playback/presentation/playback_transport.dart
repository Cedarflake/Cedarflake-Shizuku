import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../application/playback_session.dart';
import '../domain/playback_queue.dart';
import '../domain/playback_state.dart';
import 'track_change_transition.dart';

class PlaybackTransport extends StatelessWidget {
  const PlaybackTransport({
    required this.session,
    this.compact = false,
    super.key,
  });
  final PlaybackSession session;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final state = session.playback.snapshot;
    final queue = session.snapshot;
    final strings = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final busy =
        queue.loading ||
        state.phase == PlaybackPhase.loading ||
        state.phase == PlaybackPhase.closing;
    final failed = state.failure != null;
    final repeatLabel = switch (queue.repeat) {
      PlaybackRepeatMode.off => strings.repeatOff,
      PlaybackRepeatMode.all => strings.repeatAll,
      PlaybackRepeatMode.one => strings.repeatOne,
    };
    return IconButtonTheme(
      data: const IconButtonThemeData(
        variant: StyleVariant.material3Expressive,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!compact)
            IconButton(
              key: const ValueKey('shuffle'),
              tooltip: strings.shufflePlayback,
              isSelected: queue.shuffle,
              onPressed: session.isRetiring ? null : session.toggleShuffle,
              icon: const Icon(Symbols.shuffle_rounded),
            ),
          IconButton.filledTonal(
            key: const ValueKey('previous-track'),
            tooltip: strings.previousTrack,
            onPressed: session.canPrevious ? session.previous : null,
            icon: const Icon(Symbols.skip_previous_rounded, fill: 1),
          ),
          SizedBox(
            width: compact ? 64 : 72,
            height: compact ? 48 : 56,
            child: IconButton.filled(
              key: const ValueKey('play-pause'),
              iconSize: 28,
              padding: compact
                  ? const EdgeInsets.symmetric(horizontal: 18, vertical: 10)
                  : const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
              tooltip: busy
                  ? queue.loading
                        ? strings.loadingQueue
                        : state.phase == PlaybackPhase.closing
                        ? strings.stoppingPlayback
                        : strings.loadingTrack
                  : failed
                  ? strings.retry
                  : state.playWhenReady
                  ? strings.pause
                  : state.phase == PlaybackPhase.completed
                  ? strings.replay
                  : strings.play,
              style: ButtonStyle(
                sizeVariant: ButtonSizeVariant.medium,
                iconButtonWidth: IconButtonWidthVariant.wide,
                shapeVariant: ButtonShapeVariant.round,
                backgroundColor: busy
                    ? WidgetStatePropertyAll(colors.primary)
                    : null,
                foregroundColor: busy
                    ? WidgetStatePropertyAll(colors.onPrimary)
                    : null,
              ),
              onPressed: session.isRetiring || busy
                  ? null
                  : failed
                  ? session.retry
                  : state.canControl
                  ? session.togglePlaying
                  : queue.entries.isNotEmpty
                  ? () => session.playEntry(queue.entries.first.id)
                  : null,
              icon: TrackChangeTransition(
                identity: (
                  busy,
                  failed,
                  state.playWhenReady,
                  state.phase == PlaybackPhase.completed,
                ),
                child: busy
                    ? SizedBox.square(
                        dimension: 28,
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: colors.onPrimary,
                          ),
                        ),
                      )
                    : Icon(
                        failed
                            ? Symbols.replay_rounded
                            : state.playWhenReady
                            ? Symbols.pause_rounded
                            : state.phase == PlaybackPhase.completed
                            ? Symbols.replay_rounded
                            : Symbols.play_arrow_rounded,
                        fill: 1,
                        weight: 400,
                      ),
              ),
            ),
          ),
          IconButton.filledTonal(
            key: const ValueKey('next-track'),
            tooltip: strings.nextTrack,
            onPressed: session.canNext ? session.next : null,
            icon: const Icon(Symbols.skip_next_rounded, fill: 1),
          ),
          if (!compact)
            IconButton(
              key: const ValueKey('repeat'),
              tooltip: repeatLabel,
              isSelected: queue.repeat != PlaybackRepeatMode.off,
              onPressed: session.isRetiring ? null : session.cycleRepeat,
              icon: Icon(
                queue.repeat == PlaybackRepeatMode.one
                    ? Symbols.repeat_one_rounded
                    : Symbols.repeat_rounded,
              ),
            ),
        ],
      ),
    );
  }
}
