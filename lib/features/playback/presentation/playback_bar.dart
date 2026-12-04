import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../application/playback_session.dart';
import 'playback_transport.dart';
import 'playback_progress.dart';
import 'playback_volume_control.dart';
import 'track_artwork.dart';

class PlaybackBar extends StatefulWidget {
  const PlaybackBar({
    required this.session,
    required this.toggleQueue,
    required this.queueFocus,
    required this.queueOpen,
    required this.openNowPlaying,
    required this.entryFocus,
    super.key,
  });
  final PlaybackSession session;
  final VoidCallback toggleQueue;
  final FocusNode queueFocus;
  final bool queueOpen;
  final VoidCallback openNowPlaying;
  final FocusNode entryFocus;

  @override
  State<PlaybackBar> createState() => _PlaybackBarState();
}

class _PlaybackBarState extends State<PlaybackBar> {
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.session, widget.session.playback]),
    builder: (context, _) {
      final state = widget.session.playback.snapshot;
      final track = state.track;
      final strings = AppLocalizations.of(context);
      final colors = Theme.of(context).colorScheme;
      final entry = Semantics(
        container: true,
        button: true,
        enabled: track != null,
        child: Tooltip(
          message: strings.openNowPlaying,
          child: InkWell(
            key: const ValueKey('now-playing-entry'),
            focusNode: widget.entryFocus,
            onTap: track == null ? null : widget.openNowPlaying,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TrackArtwork(path: track?.artworkPath, size: 48),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          track?.title ?? strings.chooseTrack,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        if (track != null)
                          Text(
                            track.artist ?? strings.unknownArtist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: colors.onSurfaceVariant),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      return Material(
        color: colors.surfaceContainer,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide =
                  constraints.maxWidth >= 760 &&
                  MediaQuery.textScalerOf(context).scale(14) < 22;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: entry,
                        ),
                      ),
                      SizedBox(width: wide ? 20 : 12),
                      PlaybackTransport(session: widget.session),
                      SizedBox(width: wide ? 20 : 12),
                      Expanded(
                        child: Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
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
                                icon: const Icon(Symbols.queue_music_rounded),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  PlaybackProgress(
                    state: state,
                    onSeek: widget.session.playback.seek,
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
