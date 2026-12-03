import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../application/playback_controller.dart';
import '../domain/playback_state.dart';
import 'track_artwork.dart';

String playbackTime(Duration value) {
  final seconds = value.inSeconds.clamp(0, 359999);
  final hours = seconds ~/ 3600;
  return '${hours > 0 ? '$hours:' : ''}${(seconds ~/ 60 % 60).toString().padLeft(hours > 0 ? 2 : 1, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
}

class PlaybackBar extends StatefulWidget {
  const PlaybackBar({
    required this.controller,
    required this.openNowPlaying,
    required this.entryFocus,
    super.key,
  });
  final PlaybackController controller;
  final VoidCallback openNowPlaying;
  final FocusNode entryFocus;

  @override
  State<PlaybackBar> createState() => _PlaybackBarState();
}

class _PlaybackBarState extends State<PlaybackBar> {
  double? _drag;
  PlaybackTrack? _dragTrack;

  Future<void> _volume() => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(AppLocalizations.of(context).volume),
      content: SizedBox(
        width: 280,
        child: _VolumeControl(controller: widget.controller),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).done),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final state = widget.controller.snapshot;
      final track = state.track;
      final strings = AppLocalizations.of(context);
      final colors = Theme.of(context).colorScheme;
      if (_dragTrack != track || !state.canSeek) _drag = null;
      final position =
          (_drag ??
                  (state.pendingSeek ?? state.position).inMilliseconds
                      .toDouble())
              .clamp(
                0.0,
                state.duration.inMilliseconds.toDouble().clamp(
                  1,
                  double.infinity,
                ),
              );
      return Material(
        color: colors.surfaceContainer,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final showVolume =
                  constraints.maxWidth >= 900 &&
                  MediaQuery.textScalerOf(context).scale(14) < 22;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (state.failure != null)
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 100),
                      child: SingleChildScrollView(
                        child: Row(
                          children: [
                            Icon(
                              Symbols.error_outline_rounded,
                              color: colors.error,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Semantics(
                                liveRegion: true,
                                child: Text(_failure(strings, state.failure!)),
                              ),
                            ),
                            TextButton(
                              key: const ValueKey('retry-playback'),
                              onPressed: widget.controller.isRetiring
                                  ? null
                                  : widget.controller.retry,
                              child: Text(strings.retry),
                            ),
                          ],
                        ),
                      ),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          container: true,
                          button: true,
                          enabled: track != null,
                          child: Tooltip(
                            message: strings.openNowPlaying,
                            child: InkWell(
                              key: const ValueKey('now-playing-entry'),
                              focusNode: widget.entryFocus,
                              onTap: track == null
                                  ? null
                                  : widget.openNowPlaying,
                              borderRadius: BorderRadius.circular(12),
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: Row(
                                  children: [
                                    TrackArtwork(
                                      path: track?.artworkPath,
                                      size: 48,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            track?.title ?? strings.chooseTrack,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall,
                                          ),
                                          if (track != null)
                                            Text(
                                              track.artist ??
                                                  strings.unknownArtist,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall,
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      if (state.phase == PlaybackPhase.loading ||
                          state.phase == PlaybackPhase.closing)
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: SizedBox.square(
                            dimension: 24,
                            child: CircularProgressIndicator(
                              semanticsLabel:
                                  state.phase == PlaybackPhase.loading
                                  ? strings.loadingTrack
                                  : strings.stoppingPlayback,
                            ),
                          ),
                        )
                      else
                        IconButton.filled(
                          key: const ValueKey('play-pause'),
                          tooltip: state.phase == PlaybackPhase.playing
                              ? strings.pause
                              : state.phase == PlaybackPhase.completed
                              ? strings.replay
                              : strings.play,
                          onPressed: state.canControl
                              ? widget.controller.togglePlaying
                              : null,
                          icon: Icon(
                            state.phase == PlaybackPhase.playing
                                ? Symbols.pause_rounded
                                : state.phase == PlaybackPhase.completed
                                ? Symbols.replay_rounded
                                : Symbols.play_arrow_rounded,
                            fill: 1,
                            size: 30,
                          ),
                        ),
                      const SizedBox(width: 8),
                      if (showVolume)
                        SizedBox(
                          width: 180,
                          child: _VolumeControl(controller: widget.controller),
                        )
                      else
                        IconButton(
                          key: const ValueKey('volume-settings'),
                          tooltip: strings.volume,
                          onPressed: widget.controller.isRetiring
                              ? null
                              : _volume,
                          icon: Icon(
                            state.volume == 0
                                ? Symbols.volume_off_rounded
                                : Symbols.volume_up_rounded,
                          ),
                        ),
                    ],
                  ),
                  Row(
                    children: [
                      Text(
                        playbackTime(Duration(milliseconds: position.round())),
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      Expanded(
                        child: Slider(
                          key: const ValueKey('playback-seek'),
                          value: position.toDouble(),
                          max: state.duration.inMilliseconds.toDouble().clamp(
                            1,
                            double.infinity,
                          ),
                          label: playbackTime(
                            Duration(milliseconds: position.round()),
                          ),
                          semanticFormatterCallback: (value) =>
                              '${strings.playbackPosition} ${playbackTime(Duration(milliseconds: value.round()))}',
                          onChangeStart: state.canSeek
                              ? (value) => setState(() {
                                  _dragTrack = track;
                                  _drag = value;
                                })
                              : null,
                          onChanged: state.canSeek
                              ? (value) => setState(() {
                                  _dragTrack = track;
                                  _drag = value;
                                })
                              : null,
                          onChangeEnd: state.canSeek
                              ? (value) {
                                  setState(() => _drag = null);
                                  widget.controller.seek(
                                    Duration(milliseconds: value.round()),
                                  );
                                }
                              : null,
                        ),
                      ),
                      Text(
                        playbackTime(state.duration),
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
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

class _VolumeControl extends StatelessWidget {
  const _VolumeControl({required this.controller});
  final PlaybackController controller;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final value = controller.snapshot.volume;
      return Row(
        children: [
          const Icon(Symbols.volume_up_rounded),
          Expanded(
            child: Slider(
              key: const ValueKey('playback-volume'),
              value: value,
              label: '${(value * 100).round()}%',
              semanticFormatterCallback: (value) =>
                  '${AppLocalizations.of(context).volume} ${(value * 100).round()}%',
              onChanged: controller.isRetiring ? null : controller.setVolume,
            ),
          ),
        ],
      );
    },
  );
}

String _failure(AppLocalizations strings, PlaybackFailure failure) =>
    switch (failure) {
      PlaybackFailure.missingFile => strings.audioFileUnavailable,
      PlaybackFailure.invalidMedia => strings.audioInvalid,
      PlaybackFailure.output => strings.audioOutputFailed,
      PlaybackFailure.unavailable => strings.audioBackendUnavailable,
      PlaybackFailure.operation => strings.audioPlaybackFailed,
    };
