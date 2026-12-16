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
    this.mini,
    this.fold = 0,
    this.showModes = true,
    super.key,
  });
  final PlaybackSession session;
  final ({Size play, double side})? mini;
  final double fold;
  final bool showModes;

  @override
  Widget build(BuildContext context) {
    final compact = mini != null;
    Widget sideButton(Widget button, double direction) {
      final size = mini?.side;
      if (size == null) return button;
      return Transform.translate(
        offset: Offset(direction * 14 * fold, 0),
        child: SizedBox.square(dimension: size, child: button),
      );
    }

    final state = session.playback.snapshot;
    final queue = session.snapshot;
    final strings = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final busy =
        queue.loading ||
        state.phase == PlaybackPhase.loading ||
        state.phase == PlaybackPhase.closing;
    final failed = state.failure != null;
    Widget skip(bool forward) => IconButton(
      key: ValueKey(forward ? 'seek-forward' : 'seek-back'),
      tooltip: forward ? strings.seekForward15 : strings.seekBack15,
      onPressed: !state.canSeek || busy
          ? null
          : () =>
                session.playback.seekBy(Duration(seconds: forward ? 15 : -15)),
      padding: EdgeInsets.zero,
      style: compact
          ? IconButton.styleFrom(
              backgroundColor: colors.secondaryContainer.withValues(alpha: .55),
              disabledBackgroundColor: colors.onSurface.withValues(alpha: .06),
              shape: const CircleBorder(),
            )
          : null,
      icon: ExcludeSemantics(
        child: Stack(
          alignment: Alignment.center,
          children: [
            Transform.flip(
              flipX: forward,
              child: const Icon(Symbols.replay_rounded, size: 28, weight: 400),
            ),
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                '15',
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontSize: 10,
                  height: 1,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return IconButtonTheme(
      data: const IconButtonThemeData(
        variant: StyleVariant.material3Expressive,
      ),
      child: Row(
        mainAxisSize: compact ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          if (!compact && showModes) PlaybackShuffleButton(session: session),
          sideButton(skip(false), 2),
          sideButton(
            IconButton.filledTonal(
              key: const ValueKey('previous-track'),
              padding: compact ? EdgeInsets.zero : null,
              tooltip: strings.previousTrack,
              onPressed: session.canPrevious ? session.previous : null,
              icon: const Icon(Symbols.skip_previous_rounded, fill: 1),
            ),
            1,
          ),
          SizedBox.fromSize(
            size: mini?.play ?? const Size(72, 56),
            child: IconButton.filled(
              key: const ValueKey('play-pause'),
              iconSize: 28,
              padding: compact
                  ? EdgeInsets.zero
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
          sideButton(
            IconButton.filledTonal(
              key: const ValueKey('next-track'),
              padding: compact ? EdgeInsets.zero : null,
              tooltip: strings.nextTrack,
              onPressed: session.canNext ? session.next : null,
              icon: const Icon(Symbols.skip_next_rounded, fill: 1),
            ),
            -1,
          ),
          sideButton(skip(true), -2),
          if (!compact && showModes) PlaybackRepeatButton(session: session),
        ],
      ),
    );
  }
}

class PlaybackShuffleButton extends StatelessWidget {
  const PlaybackShuffleButton({required this.session, super.key});
  final PlaybackSession session;

  @override
  Widget build(BuildContext context) => IconButton(
    key: const ValueKey('shuffle'),
    tooltip: AppLocalizations.of(context).shufflePlayback,
    isSelected: session.snapshot.shuffle,
    onPressed: session.isRetiring ? null : session.toggleShuffle,
    icon: const Icon(Symbols.shuffle_rounded),
  );
}

class PlaybackRepeatButton extends StatelessWidget {
  const PlaybackRepeatButton({required this.session, super.key});
  final PlaybackSession session;

  @override
  Widget build(BuildContext context) {
    final repeat = session.snapshot.repeat;
    final strings = AppLocalizations.of(context);
    final repeatLabel = switch (repeat) {
      PlaybackRepeatMode.off => strings.repeatOff,
      PlaybackRepeatMode.all => strings.repeatAll,
      PlaybackRepeatMode.one => strings.repeatOne,
    };
    return IconButton(
      key: const ValueKey('repeat'),
      tooltip: repeatLabel,
      isSelected: repeat != PlaybackRepeatMode.off,
      onPressed: session.isRetiring ? null : session.cycleRepeat,
      icon: Icon(
        repeat == PlaybackRepeatMode.one
            ? Symbols.repeat_one_rounded
            : Symbols.repeat_rounded,
      ),
    );
  }
}
