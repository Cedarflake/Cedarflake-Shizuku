import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/app_localizations.dart';
import '../../domain/playback_state.dart';
import '../../domain/playback_dynamics.dart';
import '../../domain/playback_phrasing.dart';
import 'playback_seek_track.dart';
import 'wave_sync_scope.dart';

String playbackTime(Duration value) {
  final seconds = value.inSeconds.clamp(0, 359999);
  final hours = seconds ~/ 3600;
  return '${hours > 0 ? '$hours:' : ''}${(seconds ~/ 60 % 60).toString().padLeft(hours > 0 ? 2 : 1, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
}

class PlaybackProgress extends StatefulWidget {
  const PlaybackProgress({
    required this.state,
    required this.onSeek,
    this.compact = false,
    this.bpm,
    this.kicks = const [],
    this.phrasing,
    this.dynamics,
    super.key,
  });

  final PlaybackSnapshot state;
  final ValueChanged<Duration> onSeek;
  final bool compact;
  final double? bpm;
  final List<PlaybackKick> kicks;
  final PlaybackPhrasing? phrasing;
  final ValueListenable<PlaybackDynamics?>? dynamics;

  @override
  State<PlaybackProgress> createState() => _PlaybackProgressState();
}

class _PlaybackProgressState extends State<PlaybackProgress>
    with SingleTickerProviderStateMixin {
  // Bound prediction when the backend stops reporting its playback clock.
  static const _prediction = Duration(milliseconds: 500);
  late final _position = AnimationController.unbounded(
    vsync: this,
    animationBehavior: AnimationBehavior.preserve,
  );
  final _seekFocus = FocusNode();
  final _elapsedSeconds = ValueNotifier(0);
  final _sliderPosition = ValueNotifier(0.0);
  double _windowWidthPx = 0;
  late final AppLifecycleListener _lifecycle;
  double? _drag;
  PlaybackTrack? _dragTrack;
  bool _visible = true;
  bool _motionEnabled = false;
  bool _hovered = false;
  bool _keyFocus = false;

  @override
  void initState() {
    super.initState();
    _position.addListener(_publishPosition);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _visible = lifecycle == null || _isVisible(lifecycle);
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        _visible = _isVisible(state);
        _sync(reset: true);
      },
    );
    _sync(reset: true);
  }

  void _publishPosition() {
    final value = _position.value;
    final seconds = value.round() ~/ 1000;
    // Each Slider value invalidates semantics. Only coalesce predicted motion
    // below 1/8 of a physical pixel, even if the track filled the window.
    final delta = (value - _sliderPosition.value).abs();
    if (_position.isAnimating &&
        seconds == _elapsedSeconds.value &&
        _windowWidthPx > 0 &&
        delta < 100 &&
        delta * _windowWidthPx * 8 < widget.state.duration.inMilliseconds) {
      return;
    }
    _elapsedSeconds.value = seconds;
    _sliderPosition.value = value;
  }

  bool _isVisible(AppLifecycleState state) =>
      state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _windowWidthPx =
        MediaQuery.sizeOf(context).width *
        MediaQuery.devicePixelRatioOf(context);
    final enabled =
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context) &&
        !MediaQuery.reduceMotionOf(context);
    if (enabled != _motionEnabled) {
      _motionEnabled = enabled;
      _sync(reset: true);
    }
  }

  @override
  void didUpdateWidget(PlaybackProgress oldWidget) {
    super.didUpdateWidget(oldWidget);
    final old = oldWidget.state;
    final state = widget.state;
    final changedTrack = old.track != state.track;
    if (changedTrack || !state.canSeek || state.buffering) {
      _drag = null;
      _dragTrack = null;
    }
    if (changedTrack ||
        old.rate != state.rate ||
        old.position != state.position ||
        old.phase != state.phase ||
        old.duration != state.duration ||
        old.pendingSeek != state.pendingSeek ||
        old.buffering != state.buffering ||
        old.canSeek != state.canSeek) {
      _sync(
        reset:
            changedTrack ||
            old.phase == PlaybackPhase.loading ||
            state.position < old.position ||
            old.pendingSeek != state.pendingSeek ||
            old.buffering != state.buffering ||
            (state.position.inMilliseconds - _position.value).abs() > 1000,
      );
    }
  }

  void _sync({required bool reset}) {
    final state = widget.state;
    final maximum = state.duration.inMilliseconds.toDouble().clamp(
      1.0,
      double.infinity,
    );
    final reported =
        (_drag ??
                (state.pendingSeek ?? state.position).inMilliseconds.toDouble())
            .clamp(0.0, maximum);
    final advancing =
        state.canSeek &&
        state.phase == PlaybackPhase.playing &&
        !state.buffering &&
        state.pendingSeek == null &&
        _drag == null &&
        _visible &&
        _motionEnabled;
    if (!advancing) {
      _position.value = reported;
      return;
    }
    if (reset) _position.value = reported;
    final target = (reported + _prediction.inMilliseconds * state.rate).clamp(
      0.0,
      maximum,
    );
    if (target <= _position.value) {
      _position.stop();
      return;
    }
    // Retarget from the displayed value; ordinary clock samples never jump back.
    _position.animateTo(
      target,
      duration: Duration(
        microseconds: ((target - reported) * 1000 / state.rate).round(),
      ),
      curve: Curves.linear,
    );
  }

  void _startPreview(double value) {
    // Mini keeps its first Tab stop on the toolbar revealed by the keyboard.
    if (!widget.compact) _seekFocus.requestFocus();
    setState(() => _dragTrack = widget.state.track);
    _preview(value);
  }

  void _preview(double value) {
    if (_dragTrack == null || _dragTrack != widget.state.track) return;
    _drag = value;
    _position.value = value;
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final strings = AppLocalizations.of(context);
    final maximum = state.duration.inMilliseconds.toDouble().clamp(
      1.0,
      double.infinity,
    );
    final style = Theme.of(context).textTheme.labelMedium?.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    const inset = EdgeInsets.only(top: PlaybackSeekTrack.verticalOffset * 2);
    final opening = state.phase == PlaybackPhase.loading;
    final waiting = opening || (state.buffering && state.canControl);
    final total = playbackTime(
      opening && state.duration == Duration.zero
          ? state.track?.measuredDuration ?? state.duration
          : state.duration,
    );
    String timeLabel(double value) {
      final time = playbackTime(Duration(milliseconds: value.round()));
      return '$time / $total';
    }

    String describe(double value) =>
        '${strings.playbackPosition} ${timeLabel(value)}';

    return RepaintBoundary(
      child: Row(
        children: [
          if (!widget.compact)
            Padding(
              padding: inset,
              child: ValueListenableBuilder<int>(
                valueListenable: _elapsedSeconds,
                builder: (context, seconds, _) => Text(
                  playbackTime(Duration(seconds: seconds)),
                  style: style,
                ),
              ),
            ),
          Expanded(
            child: Focus(
              canRequestFocus: false,
              onFocusChange: widget.compact
                  ? (focused) {
                      setState(
                        () => _keyFocus =
                            focused &&
                            FocusManager.instance.highlightMode ==
                                FocusHighlightMode.traditional,
                      );
                    }
                  : null,
              child: MouseRegion(
                onEnter: widget.compact
                    ? (_) => setState(() => _hovered = true)
                    : null,
                onExit: widget.compact
                    ? (_) => setState(() => _hovered = false)
                    : null,
                child: PlaybackSeekTrack(
                  padding: widget.compact ? EdgeInsets.zero : null,
                  waitingLabel: !waiting
                      ? null
                      : opening
                      ? strings.loadingTrack
                      : strings.bufferingTrack,
                  hoverLabel:
                      waiting ||
                          widget.compact ||
                          !state.canSeek ||
                          _dragTrack != null
                      ? null
                      : (fraction) => timeLabel(fraction * maximum),
                  rate: state.rate,
                  delay: Duration(
                    milliseconds: WaveSyncScope.of(context)?.delayMs ?? 0,
                  ),
                  bpm: widget.bpm,
                  position: state.position,
                  kicks: widget.kicks,
                  phrasing: widget.phrasing,
                  dynamics: widget.dynamics,
                  playing:
                      state.phase == PlaybackPhase.playing &&
                      !state.buffering &&
                      state.pendingSeek == null,
                  child: ValueListenableBuilder<double>(
                    valueListenable: _sliderPosition,
                    builder: (context, position, _) {
                      final value = position.clamp(0.0, maximum);
                      return Slider(
                        key: const ValueKey('playback-seek'),
                        focusNode: _seekFocus,
                        value: value,
                        max: maximum,
                        label: timeLabel(value),
                        showValueIndicator: !widget.compact
                            ? null
                            : _hovered || _drag != null || _keyFocus
                            ? ShowValueIndicator.alwaysVisible
                            : ShowValueIndicator.never,
                        semanticFormatterCallback: describe,
                        onChangeStart: state.canSeek ? _startPreview : null,
                        onChanged: state.canSeek ? _preview : null,
                        onChangeEnd: state.canSeek
                            ? (value) {
                                if (_dragTrack == null ||
                                    _dragTrack != state.track) {
                                  return;
                                }
                                setState(() {
                                  _dragTrack = null;
                                  _drag = null;
                                });
                                _position.value = value;
                                widget.onSeek(
                                  Duration(milliseconds: value.round()),
                                );
                              }
                            : null,
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
          if (!widget.compact)
            Padding(
              padding: inset,
              child: Text(total, style: style),
            ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _seekFocus.dispose();
    _position.dispose();
    _sliderPosition.dispose();
    _elapsedSeconds.dispose();
    super.dispose();
  }
}
