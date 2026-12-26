import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../app/window/player_window.dart';
import '../../application/playback_session.dart';
import '../../application/listening/listening_controller.dart';
import '../../application/timing/playback_tempo.dart';
import '../../domain/playback_state.dart';
import 'playback_transport.dart';
import 'playback_audio_controls.dart';
import 'playback_progress.dart';
import 'player_chrome.dart';
import 'playback_volume_control.dart';
import 'track_artwork.dart';
import '../motion/track_change_transition.dart';
import '../motion/now_playing_route.dart';

class PlaybackBar extends StatefulWidget {
  const PlaybackBar({
    required this.session,
    required this.favoriteButton,
    this.listening,
    this.tempo,
    required this.toggleQueue,
    required this.queueFocus,
    required this.queueOpen,
    required this.nowPlaying,
    required this.toggleNowPlaying,
    required this.entryFocus,
    this.artworkHeroTag,
    super.key,
  });
  final PlaybackSession session;
  final Widget favoriteButton;
  final ListeningController? listening;
  final PlaybackTempo? tempo;
  final VoidCallback toggleQueue;
  final FocusNode queueFocus;
  final bool queueOpen;
  final bool nowPlaying;
  final VoidCallback toggleNowPlaying;
  final FocusNode entryFocus;
  final Object? artworkHeroTag;

  @override
  State<PlaybackBar> createState() => _PlaybackBarState();
}

class _PlaybackBarState extends State<PlaybackBar> {
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      widget.session,
      widget.session.playback.controls,
      widget.session.catalogChanges,
      widget.listening,
    ]),
    builder: (context, _) {
      final state = widget.session.playback.snapshot;
      final track = state.track;
      final details = widget.listening?.details;
      final dimmed =
          track != null &&
          state.phase != PlaybackPhase.playing &&
          (widget.session.resolveTrack?.call(track) ?? track).unavailable;
      final dimColor = dimmed ? Theme.of(context).disabledColor : null;
      final strings = AppLocalizations.of(context);
      final colors = Theme.of(context).colorScheme;
      final fullscreen =
          widget.nowPlaying &&
          (PlayerWindowScope.maybeOf(context)?.fullscreen ?? false);
      final title = track == null
          ? strings.nothingPlaying
          : details?.title ?? track.title;
      final artist = details?.artist ?? track?.artist ?? strings.unknownArtist;
      final canToggle = widget.nowPlaying || track != null;
      const entryInset = 4.0;
      const maxArtworkSize = 48.0;
      final entry = Semantics(
        container: true,
        button: true,
        enabled: canToggle,
        hint: !canToggle
            ? null
            : widget.nowPlaying
            ? strings.backToLibrary
            : strings.openNowPlaying,
        child: Tooltip(
          message: track == null ? title : '$title\n$artist',
          excludeFromSemantics: true,
          child: InkWell(
            key: const ValueKey('now-playing-entry'),
            focusNode: widget.entryFocus,
            onTap: canToggle ? widget.toggleNowPlaying : null,
            borderRadius: BorderRadius.circular(
              TrackArtwork.thumbnailRadius + entryInset,
            ),
            child: Padding(
              padding: const EdgeInsets.all(entryInset),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final coverSize = track == null
                      ? maxArtworkSize
                      : (constraints.maxWidth * .4).clamp(36.0, maxArtworkSize);
                  final gap = coverSize / 4;
                  final scaler = MediaQuery.textScalerOf(context);
                  final minimumText = track == null
                      ? scaler.scale(14) * title.runes.length
                      : scaler.scale(18);
                  final showDetails =
                      constraints.maxWidth >= coverSize + gap + minimumText;
                  final size = constraints.maxWidth.clamp(0.0, coverSize);
                  final artwork = TrackArtwork(
                    path: track?.artworkPath,
                    bytes: details?.artwork,
                    loading: widget.listening?.loading ?? false,
                    size: size,
                    decodeSize: maxArtworkSize * TrackArtwork.thumbnailScale,
                  );
                  return Semantics(
                    label: showDetails
                        ? null
                        : track == null
                        ? title
                        : '$title, $artist',
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.artworkHeroTag case final tag?)
                          SizedBox.square(
                            dimension: size,
                            child: Hero(
                              tag: tag,
                              curve: nowPlayingMotionCurve,
                              reverseCurve: nowPlayingMotionCurve,
                              flightShuttleBuilder:
                                  TrackArtwork.buildHeroFlight,
                              child: artwork,
                            ),
                          )
                        else
                          artwork,
                        if (showDetails) ...[
                          SizedBox(width: gap),
                          Flexible(
                            child: TrackChangeTransition(
                              identity: (title, artist, track == null),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(color: dimColor),
                                  ),
                                  if (track != null)
                                    Text(
                                      artist,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color:
                                                dimColor ??
                                                colors.onSurfaceVariant,
                                          ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      return Material(
        color: fullscreen ? Colors.transparent : colors.surfaceContainer,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final enlarged = MediaQuery.textScalerOf(context).scale(14) >= 22;
              final wide = constraints.maxWidth >= 972 && !enlarged;
              final compact = constraints.maxWidth < (enlarged ? 790 : 710);
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PlayerChrome(
                    child: Row(
                      children: [
                        Expanded(
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: fullscreen
                                ? const SizedBox.shrink()
                                : Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Flexible(child: entry),
                                      if (track != null) widget.favoriteButton,
                                    ],
                                  ),
                          ),
                        ),
                        SizedBox(width: wide ? 16 : 6),
                        PlaybackTransport(
                          session: widget.session,
                          showModes: !compact,
                        ),
                        SizedBox(width: wide ? 16 : 6),
                        Expanded(
                          child: Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerEnd,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  PlaybackRateButton(
                                    audio: widget.session.playback.audio,
                                  ),
                                  PlaybackOptionsButton(
                                    session: widget.session,
                                    compact: compact,
                                  ),
                                  if (wide)
                                    SizedBox(
                                      width: 180,
                                      child: PlaybackVolumeControl(
                                        controller: widget.session.playback,
                                      ),
                                    )
                                  else
                                    PlaybackVolumeControl(
                                      controller: widget.session.playback,
                                      compact: true,
                                    ),
                                  IconButton(
                                    key: const ValueKey('open-queue'),
                                    focusNode: widget.queueFocus,
                                    tooltip: widget.queueOpen
                                        ? strings.closeQueue
                                        : strings.openQueue,
                                    isSelected: widget.queueOpen,
                                    onPressed: widget.toggleQueue,
                                    icon: const Icon(
                                      Symbols.queue_music_rounded,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: entryInset,
                    ),
                    child: SessionProgress(
                      session: widget.session,
                      tempo: widget.tempo,
                    ),
                  ),
                  if (state.buffering && state.canControl)
                    LinearProgressIndicator(
                      semanticsLabel: strings.bufferingTrack,
                    ),
                ],
              );
            },
          ),
        ),
      );
    },
  );
}

class SessionProgress extends StatelessWidget {
  const SessionProgress({
    required this.session,
    this.tempo,
    this.compact = false,
    super.key,
  });

  final PlaybackSession session;
  final PlaybackTempo? tempo;
  final bool compact;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([session.playback, tempo]),
    builder: (context, _) => PlaybackProgress(
      state: session.playback.snapshot,
      compact: compact,
      bpm: tempo?.bpm,
      kicks: tempo?.kicks ?? const [],
      phrasing: tempo?.phrasing,
      dynamics: session.playback.dynamics,
      onSeek: session.playback.seek,
    ),
  );
}
