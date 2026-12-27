import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_lyric/flutter_lyric.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/shizuku_loading.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../settings/domain/appearance_preferences.dart';
import '../../../settings/presentation/appearance_scope.dart';
import '../../../settings/presentation/lyric_style_dialog.dart';
import '../../../settings/presentation/lyric_typography.dart';
import '../motion/lyrics_scroll_behavior.dart';
import 'playback_progress.dart';
import 'player_chrome.dart';

class PlaybackLyrics extends StatefulWidget {
  const PlaybackLyrics({
    required this.trackKey,
    required this.text,
    required this.position,
    required this.playing,
    required this.canSeek,
    required this.pendingSeek,
    this.completedSeeks = 0,
    required this.offset,
    required this.onSeek,
    required this.onPlayFrom,
    required this.onOffsetChanged,
    required this.onRetry,
    this.loading = false,
    this.unavailable = false,
    this.offsetSaveFailed = false,
    this.lineAnchorY,
    super.key,
  });

  final String trackKey;
  final String? text;
  final Duration position;
  final bool playing;
  final bool canSeek;
  final Duration? pendingSeek;
  final int completedSeeks;
  final Duration offset;
  final bool loading;
  final bool unavailable;
  final bool offsetSaveFailed;
  final double? lineAnchorY;
  final ValueChanged<Duration> onSeek;
  final ValueChanged<Duration> onPlayFrom;
  final ValueChanged<Duration> onOffsetChanged;
  final VoidCallback onRetry;

  @override
  State<PlaybackLyrics> createState() => _PlaybackLyricsState();
}

class _PlaybackLyricsState extends State<PlaybackLyrics> {
  static const _offsetLimit = Duration(seconds: 60);
  final _lyricsFocus = FocusNode();
  final _offsetFocus = FocusNode();
  final _styleFocus = FocusNode();
  late final _LyricsProgressSource _progress;
  late final LyricController _controller;
  LyricDocument? _document;
  bool _following = true;
  bool _focusHighlight = false;
  bool _enabled = true;
  int? _selectedIndex;
  DialogRoute<void>? _lyricDialog;
  StateSetter? _rebuildOffset;

  bool get _reducedMotion =>
      MediaQuery.disableAnimationsOf(context) ||
      MediaQuery.reduceMotionOf(context);

  @override
  void initState() {
    super.initState();
    _progress = _LyricsProgressSource();
    _updateProgress();
    _controller = LyricController(progressSource: _progress);
    _loadText();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _enabled = TickerMode.valuesOf(context).enabled;
    _controller.progressSource = _enabled ? _progress : null;
  }

  @override
  void didUpdateWidget(PlaybackLyrics oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.trackKey != widget.trackKey ||
        oldWidget.text != widget.text) {
      _dismissLyricDialog();
    }
    if (oldWidget.offsetSaveFailed != widget.offsetSaveFailed &&
        _lyricDialog != null) {
      final current = _lyricDialog;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            identical(current, _lyricDialog) &&
            current?.isActive == true) {
          _rebuildOffset?.call(() {});
        }
      });
    }
    _updateProgress();
    if (oldWidget.trackKey != widget.trackKey ||
        oldWidget.text != widget.text) {
      _loadText();
    } else {
      _controller.timeOffset = widget.offset;
      if (widget.completedSeeks != oldWidget.completedSeeks ||
          widget.pendingSeek != null &&
              widget.pendingSeek != oldWidget.pendingSeek) {
        unawaited(_controller.resumeFollow(animate: false));
      }
    }
  }

  void _updateProgress() => _progress.update(
    widget.pendingSeek ?? widget.position,
    widget.playing && widget.pendingSeek == null,
  );

  void _loadText() {
    _selectedIndex = null;
    _following = true;
    _document = null;
    final text = widget.text?.replaceFirst(RegExp(r'^\uFEFF'), '');
    if (text != null && text.trim().isNotEmpty) {
      try {
        final parsed = LyricDocument.parse(text);
        if (parsed.lines.isNotEmpty) _document = parsed;
      } on FormatException {
        // Preserve unrecognized text as ordinary lyrics.
      } on ArgumentError {
        // Invalid timing cannot create a synthetic playback line.
      }
    }
    _controller.timeOffset = widget.offset;
    final document = _document;
    if (document == null) {
      _controller.clear();
    } else {
      _controller.loadDocument(document);
    }
  }

  void _resume() =>
      unawaited(_controller.resumeFollow(animate: !_reducedMotion));

  void _seekLine(int index) {
    final document = _document;
    if (!widget.canSeek || document == null) return;
    final position =
        document.lines[index].start - document.offset - widget.offset;
    _seekTo(position < Duration.zero ? Duration.zero : position);
  }

  void _seekTo(Duration position, {bool play = false}) {
    if (!widget.canSeek || !_enabled) return;
    _lyricsFocus.requestFocus();
    // Following must see the requested position before the host rebuilds.
    _progress.update(position, false);
    final action = play ? widget.onPlayFrom : widget.onSeek;
    action(position);
    _resume();
  }

  void _browse(int direction) {
    final lines = _document?.lines;
    if (lines == null || lines.isEmpty || !_enabled) return;
    final current = _selectedIndex ?? _controller.activeLineIndex ?? 0;
    final target = (current + direction).clamp(0, lines.length - 1).toInt();
    setState(() => _selectedIndex = target);
    unawaited(_controller.scrollToLine(target, animate: !_reducedMotion));
  }

  void _setFocusHighlight(bool value) {
    if (mounted && _focusHighlight != value) {
      setState(() => _focusHighlight = value);
    }
  }

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      _setFocusHighlight(true);
      _browse(-1);
    } else if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      _setFocusHighlight(true);
      _browse(1);
    } else if (event.logicalKey == LogicalKeyboardKey.enter && widget.canSeek) {
      final index = _selectedIndex ?? _controller.activeLineIndex;
      if (index == null) return KeyEventResult.ignored;
      _seekLine(index);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => ScrollConfiguration(
      behavior: const LyricsScrollBehavior(),
      child: _buildContent(context, constraints),
    ),
  );

  Widget _buildContent(BuildContext context, BoxConstraints box) {
    final height = box.maxHeight;
    final strings = AppLocalizations.of(context);
    if (widget.loading) {
      return const ShizukuLoading();
    }
    if (widget.unavailable) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(strings.lyricsReadUnavailable),
            const SizedBox(height: 8),
            TextButton(onPressed: widget.onRetry, child: Text(strings.retry)),
          ],
        ),
      );
    }
    final text = widget.text;
    if (text == null || text.trim().isEmpty) {
      return Center(child: Text(strings.lyricsUnavailable));
    }
    final theme = Theme.of(context);
    final appearance = AppearanceScope.of(context);
    final style = appearance?.lyrics ?? defaultAppearance.lyrics;
    if (_document == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (appearance != null)
            PlayerChrome(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Row(children: [_styleButton(strings)]),
              ),
            ),
          Expanded(
            child: SingleChildScrollView(
              key: ValueKey(('plain-lyrics', widget.trackKey)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              child: Focus(
                focusNode: _lyricsFocus,
                canRequestFocus: _enabled,
                child: Text(
                  text,
                  textAlign: style.textAlign,
                  style: style.plainStyle(context),
                ),
              ),
            ),
          ),
        ],
      );
    }
    final colors = theme.colorScheme;
    final trackKey = widget.trackKey;
    final selected = _selectedIndex;
    final media = MediaQuery.of(context);
    final seekButton = _seekButtonMetrics(context);
    // Budget for the return action even while following. A second toolbar
    // line would move the focus anchor just as the user starts scrolling.
    final compact =
        box.maxWidth < media.textScaler.scale(appearance == null ? 193 : 332);
    final shortReturn =
        box.maxWidth < media.textScaler.scale(appearance == null ? 320 : 495);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PlayerChrome(
          child: Row(
            children: [
              if (appearance != null) _styleButton(strings, compact: compact),
              _lyricAction(
                key: const ValueKey('lyrics-offset'),
                label: strings.lyricsOffset,
                focusNode: _offsetFocus,
                icon: Symbols.timer_rounded,
                onPressed: _showOffsetDialog,
                compact: compact,
              ),
              if (!_following)
                _lyricAction(
                  key: const ValueKey('lyrics-return'),
                  label: strings.lyricsReturnToCurrent,
                  icon: Symbols.my_location_rounded,
                  onPressed: _resume,
                  compact: shortReturn,
                ),
            ],
          ),
        ),
        Expanded(
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onKeyEvent: _handleKey,
            child: FocusableActionDetector(
              key: const ValueKey('lyrics-focus'),
              focusNode: _lyricsFocus,
              enabled: _enabled,
              onFocusChange: (focused) => _setFocusHighlight(
                focused &&
                    HardwareKeyboard.instance.logicalKeysPressed.contains(
                      LogicalKeyboardKey.tab,
                    ),
              ),
              child: Listener(
                onPointerDown: (_) {
                  _setFocusHighlight(false);
                  _lyricsFocus.requestFocus();
                },
                onPointerSignal: (_) => _setFocusHighlight(false),
                child: Semantics(
                  label: strings.lyrics,
                  value: selected == null
                      ? null
                      : _document!.lines[selected].text,
                  onTap: selected == null || !widget.canSeek
                      ? null
                      : () => _seekLine(selected),
                  child: DecoratedBox(
                    key: const ValueKey('lyrics-focus-border'),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _focusHighlight
                            ? colors.primary
                            : Colors.transparent,
                      ),
                    ),
                    child: MediaQuery(
                      data: media.copyWith(disableAnimations: _reducedMotion),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final anchorY = widget.lineAnchorY;
                          final anchor = anchorY == null
                              ? const LyricAnchor.fraction(.5)
                              : LyricAnchor.pixels(
                                  (anchorY - (height - constraints.maxHeight))
                                      .clamp(0.0, constraints.maxHeight),
                                );
                          return LyricView(
                            key: ObjectKey(_document),
                            controller: _controller,
                            preset: style
                                .timedPreset(context)
                                .copyWith(
                                  activeAnchor: anchor,
                                  selectionAnchor: anchor,
                                  padding: EdgeInsetsDirectional.fromSTEB(
                                    16,
                                    0,
                                    seekButton.size.width + 24,
                                    0,
                                  ),
                                  selectedTextColor: colors.primary,
                                  selectionSnapMode:
                                      LyricSelectionSnapMode.none,
                                  resumeDelay: const Duration(seconds: 5),
                                  resumeOnTap: false,
                                  selectionForegroundBuilder:
                                      _selectionForeground,
                                ),
                            onLineTap: widget.canSeek
                                ? (line) => _seekTo(line.seekPosition)
                                : null,
                            onSelectionChanged: (line) {
                              if (mounted && widget.trackKey == trackKey) {
                                setState(() => _selectedIndex = line?.index);
                              }
                            },
                            onFollowChanged: (value) {
                              if (mounted && widget.trackKey == trackKey) {
                                setState(() => _following = value);
                              }
                            },
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  ({Size size, TextStyle style}) _seekButtonMetrics(BuildContext context) {
    final style = Theme.of(context).textTheme.labelMedium!
        .copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    final document = _document!;
    final lastPosition =
        document.lines.last.start - document.offset - widget.offset;
    final painter = TextPainter(
      text: TextSpan(text: playbackTime(lastPosition), style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    );
    try {
      painter.layout();
      return (
        size: Size(
          painter.width + 16 + 8 + 20,
          math.max(48.0, painter.height + 12),
        ),
        style: style,
      );
    } finally {
      painter.dispose();
    }
  }

  Widget _selectionForeground(
    BuildContext context,
    LyricSelectionDetails details,
  ) {
    if (!_enabled || !widget.canSeek || details.onTap == null) {
      return const SizedBox.shrink();
    }
    final metrics = _seekButtonMetrics(context);
    final document = _document;
    final time = playbackTime(details.line.seekPosition);
    final colors = Theme.of(context).colorScheme;
    return Stack(
      children: [
        PositionedDirectional(
          end: 8,
          top: (details.anchorY - metrics.size.height / 2).clamp(
            0.0,
            math.max(0.0, details.viewportSize.height - metrics.size.height),
          ),
          width: metrics.size.width,
          height: metrics.size.height,
          child: Semantics(
            label: AppLocalizations.of(context).lyricsSeekTo(time),
            child: TextButton.icon(
              key: const ValueKey('lyrics-seek'),
              onPressed: () {
                if (mounted &&
                    identical(document, _document) &&
                    !_following &&
                    _selectedIndex == details.line.index) {
                  _seekTo(details.line.seekPosition, play: true);
                }
              },
              style: TextButton.styleFrom(
                foregroundColor: colors.primary,
                backgroundColor: colors.surface.withValues(alpha: .90),
                side: BorderSide(color: colors.outlineVariant),
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                textStyle: metrics.style,
                iconSize: 16,
                shape: const StadiumBorder(),
                visualDensity: VisualDensity.standard,
                tapTargetSize: MaterialTapTargetSize.padded,
              ),
              icon: const Icon(Symbols.play_arrow_rounded, fill: 1),
              label: ExcludeSemantics(child: Text(time)),
            ),
          ),
        ),
      ],
    );
  }

  String _offsetSeconds(Duration offset) {
    final seconds = (offset.inMilliseconds / 1000).toStringAsFixed(1);
    return offset > Duration.zero ? '+$seconds' : seconds;
  }

  String _offsetLabel(AppLocalizations strings, Duration offset) =>
      strings.lyricsOffsetValue(_offsetSeconds(offset));

  Widget _lyricAction({
    required Key key,
    required String label,
    required IconData icon,
    required VoidCallback onPressed,
    required bool compact,
    FocusNode? focusNode,
  }) => compact
      ? IconButton(
          key: key,
          tooltip: label,
          focusNode: focusNode,
          onPressed: onPressed,
          icon: Icon(icon),
        )
      : Flexible(
          child: TextButton.icon(
            key: key,
            label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
            icon: Icon(icon),
            focusNode: focusNode,
            onPressed: onPressed,
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        );

  Widget _styleButton(AppLocalizations strings, {bool compact = false}) =>
      _lyricAction(
        key: const ValueKey('lyrics-style'),
        label: strings.r7LyricStyle,
        compact: compact,
        icon: Symbols.tune_rounded,
        focusNode: _styleFocus,
        onPressed: () {
          final appearance = AppearanceScope.of(context);
          if (appearance == null) return;
          _openDialog(
            _styleFocus,
            (_, _) => LyricStyleDialog(
              controller: appearance,
              playback: _document == null ? null : _controller,
              plainText: _document == null ? widget.text : null,
            ),
          );
        },
      );

  void _showOffsetDialog() {
    final trackKey = widget.trackKey;
    var offset = widget.offset;
    _openDialog(
      _offsetFocus,
      (context, route) => StatefulBuilder(
        builder: (context, setDialogState) {
          _rebuildOffset = setDialogState;
          final strings = AppLocalizations.of(context);
          void updateOffset(Duration value) {
            if (!mounted ||
                !identical(_lyricDialog, route) ||
                !route.isCurrent ||
                widget.trackKey != trackKey) {
              return;
            }
            setDialogState(
              () => offset = Duration(
                milliseconds: value.inMilliseconds.clamp(
                  -_offsetLimit.inMilliseconds,
                  _offsetLimit.inMilliseconds,
                ),
              ),
            );
            widget.onOffsetChanged(offset);
          }

          return LyricSettingsDialog(
            title: strings.lyricsOffset,
            width: 360,
            resetLabel: strings.lyricsResetOffset,
            onReset: offset == Duration.zero
                ? null
                : () => updateOffset(Duration.zero),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton.filledTonal(
                        tooltip: strings.lyricsLater,
                        onPressed: offset <= -_offsetLimit
                            ? null
                            : () => updateOffset(
                                offset - const Duration(milliseconds: 100),
                              ),
                        icon: const Icon(Symbols.remove_rounded),
                      ),
                      Flexible(
                        child: SizedBox(
                          width: MediaQuery.textScalerOf(context).scale(132),
                          child: Semantics(
                            label: _offsetLabel(strings, offset),
                            excludeSemantics: true,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '${_offsetSeconds(offset)} ${strings.secondsUnit}',
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.headlineSmall
                                    ?.copyWith(
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      IconButton.filledTonal(
                        key: const ValueKey('lyrics-earlier'),
                        tooltip: strings.lyricsEarlier,
                        onPressed: offset >= _offsetLimit
                            ? null
                            : () => updateOffset(
                                offset + const Duration(milliseconds: 100),
                              ),
                        icon: const Icon(Symbols.add_rounded),
                      ),
                    ],
                  ),
                ),
                if (widget.offsetSaveFailed)
                  Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          liveRegion: true,
                          child: Text(strings.lyricsOffsetSaveFailed),
                        ),
                      ),
                      TextButton(
                        onPressed: widget.onRetry,
                        child: Text(strings.retry),
                      ),
                    ],
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _openDialog(
    FocusNode trigger,
    Widget Function(BuildContext, DialogRoute<void>) builder,
  ) {
    if (_lyricDialog != null) return;
    final navigator = Navigator.of(context);
    final trackKey = widget.trackKey;
    late final DialogRoute<void> route;
    route = DialogRoute<void>(
      context: context,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
      animationStyle: _reducedMotion ? AnimationStyle.noAnimation : null,
      builder: (context) => builder(context, route),
    );
    _lyricDialog = route;
    unawaited(navigator.push<void>(route));
    unawaited(
      route.completed.then((_) {
        if (identical(_lyricDialog, route)) {
          _lyricDialog = null;
          _rebuildOffset = null;
        }
        if (mounted && widget.trackKey == trackKey && _lyricDialog == null) {
          trigger.requestFocus();
        }
      }),
    );
  }

  void _dismissLyricDialog() {
    final route = _lyricDialog;
    _lyricDialog = null;
    _rebuildOffset = null;
    if (route == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final navigator = route.navigator;
      if (route.isActive && navigator != null && navigator.mounted) {
        navigator.removeRoute(route);
      }
    });
  }

  @override
  void dispose() {
    _dismissLyricDialog();
    _controller.dispose();
    _progress.dispose();
    _lyricsFocus.dispose();
    _styleFocus.dispose();
    _offsetFocus.dispose();
    super.dispose();
  }
}

class _LyricsProgressSource implements LyricProgressSource {
  final _changes = StreamController<void>.broadcast(sync: true);
  @override
  Duration position = Duration.zero;
  @override
  bool isAdvancing = false;
  @override
  Stream<void> get changes => _changes.stream;

  void update(Duration nextPosition, bool advancing) {
    if (position == nextPosition && isAdvancing == advancing) return;
    position = nextPosition;
    isAdvancing = advancing;
    _changes.add(null);
  }

  void dispose() => unawaited(_changes.close());
}
