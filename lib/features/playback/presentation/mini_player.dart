import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../../../app/presentation/app_notifications.dart';
import '../../../app/window/player_window.dart';
import '../../../l10n/app_localizations.dart';
import '../application/listening_controller.dart';
import '../application/playback_session.dart';
import '../application/playback_tempo.dart';
import 'mini_transport.dart';
import 'playback_bar.dart';
import 'player_form_motion.dart';
import 'track_artwork.dart';
import 'track_change_transition.dart';

// Align the visible restore glyph with the track while keeping its full hit area.
const _actionOutset = 12.0;
const _actionHeight = 32.0;
const _coverRadius = 16.0;

class MiniPlayer extends StatelessWidget {
  const MiniPlayer({
    required this.session,
    required this.window,
    required this.favoriteButton,
    required this.nativeRegions,
    this.listening,
    this.tempo,
    super.key,
  });

  final PlaybackSession session;
  final PlayerWindow window;
  final Widget favoriteButton;
  final bool nativeRegions;
  final ListeningController? listening;
  final PlaybackTempo? tempo;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): window.restore,
      },
      child: Focus(
        autofocus: true,
        skipTraversal: true,
        child: Material(
          color: colors.surfaceContainer,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(-.76, -.9),
                radius: 1.7,
                colors: [
                  colors.secondaryContainer.withValues(alpha: .38),
                  colors.surfaceContainer.withValues(alpha: 0),
                ],
              ),
            ),
            child: LayoutBuilder(
              builder: (context, bounds) {
                final narrow = bounds.maxWidth < 360;
                final inset = narrow ? 16.0 : 22.0;
                final vertical = bounds.maxHeight < 156 ? 12.0 : 16.0;
                final content = Padding(
                  padding: EdgeInsets.fromLTRB(
                    inset,
                    vertical,
                    inset - _actionOutset,
                    vertical - 2,
                  ),
                  child: Column(
                    children: [
                      Expanded(
                        child: ListenableBuilder(
                          listenable: Listenable.merge([
                            session,
                            session.playback.controls,
                            listening,
                          ]),
                          builder: (context, _) => _content(context, narrow),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(right: _actionOutset),
                        child: AppNotificationAnchor(
                          active: true,
                          child: PlayerPartTransition(
                            PlayerPart.bar,
                            child: SessionProgress(
                              session: session,
                              tempo: tempo,
                              compact: true,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
                if (!nativeRegions) return content;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: vertical + _actionHeight,
                      child: DragToMoveArea(child: const SizedBox.expand()),
                    ),
                    content,
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, bool narrow) {
    final track = session.playback.snapshot.track;
    final details = listening?.details;
    final strings = AppLocalizations.of(context);
    final title = details?.title ?? track?.title ?? strings.nothingPlaying;
    final artist = details?.artist ?? track?.artist ?? strings.unknownArtist;
    final album = details?.album ?? track?.album;
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final muted = theme.colorScheme.onSurfaceVariant;
    Widget line(String value, TextStyle? style) =>
        Text(value, style: style, maxLines: 1, overflow: TextOverflow.ellipsis);
    return LayoutBuilder(
      builder: (context, space) {
        final size = math.min(
          narrow ? 92.0 : 114.0,
          math.max(0.0, space.maxHeight - 8),
        );
        return Row(
          children: [
            Tooltip(
              message: [title, if (track != null) artist, ?album].join('\n'),
              excludeFromSemantics: true,
              child: PlayerPartTransition(
                PlayerPart.artwork,
                child: Stack(
                  children: [
                    TrackArtwork(
                      path: track?.artworkPath,
                      bytes: details?.artwork,
                      loading: listening?.loading ?? false,
                      size: size,
                      decodeSize: 114,
                      cornerRadius: _coverRadius,
                    ),
                    if (track != null)
                      Positioned.fill(
                        child: _MiniFavorite(button: favoriteButton),
                      ),
                  ],
                ),
              ),
            ),
            SizedBox(width: narrow ? 12 : 18),
            Expanded(
              child: PlayerPartTransition(
                PlayerPart.information,
                child: _MiniControls(
                  window: window,
                  session: session,
                  narrow: narrow,
                  information: TrackChangeTransition(
                    identity: (title, artist, album),
                    child: SizedBox(
                      width: double.infinity,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          line(
                            title,
                            text.titleLarge?.copyWith(
                              fontSize: narrow ? 20 : 24,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (track != null) ...[
                            const SizedBox(height: 4),
                            line(
                              artist,
                              text.titleMedium?.copyWith(color: muted),
                            ),
                            if (album != null)
                              line(
                                album,
                                text.bodySmall?.copyWith(color: muted),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _MiniFavorite extends StatefulWidget {
  const _MiniFavorite({required this.button});

  final Widget button;

  @override
  State<_MiniFavorite> createState() => _MiniFavoriteState();
}

class _MiniFavoriteState extends State<_MiniFavorite> {
  bool _hovering = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final visible =
        _hovering ||
        (_focused &&
            FocusManager.instance.highlightMode ==
                FocusHighlightMode.traditional);
    final reduced =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.reduceMotionOf(context);
    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: Focus(
        canRequestFocus: false,
        onFocusChange: (focused) => setState(() => _focused = focused),
        // Only the affordance fades. The whole cover accepts the first click.
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          alwaysIncludeSemantics: true,
          duration: reduced ? Duration.zero : Durations.short3,
          child: Material(
            type: MaterialType.transparency,
            child: IconButtonTheme(
              data: IconButtonThemeData(
                style: IconButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.scrim
                      .withValues(alpha: .46),
                  foregroundColor: Colors.white,
                  overlayColor: Colors.black,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(_coverRadius),
                  ),
                ),
              ),
              child: widget.button,
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniControls extends StatefulWidget {
  const _MiniControls({
    required this.window,
    required this.session,
    required this.narrow,
    required this.information,
  });

  final PlayerWindow window;
  final PlaybackSession session;
  final bool narrow;
  final Widget information;

  @override
  State<_MiniControls> createState() => _MiniControlsState();
}

class _MiniControlsState extends State<_MiniControls>
    with SingleTickerProviderStateMixin {
  late final _expansion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 310),
  );
  final _volumeButton = FocusNode();
  final _volumeSlider = FocusNode();
  bool _adjusting = false;
  bool _dragging = false;
  Timer? _leaving;
  bool _revealed = false;
  bool _hovering = false;
  bool _focused = false;

  void _reveal() {
    _leaving?.cancel();
    if (!_revealed) {
      _expansion.reset();
      setState(() => _revealed = true);
    }
  }

  void _release() {
    _leaving?.cancel();
    if (!_revealed ||
        _hovering ||
        _dragging ||
        (_focused &&
            FocusManager.instance.highlightMode ==
                FocusHighlightMode.traditional)) {
      return;
    }
    _leaving = Timer(const Duration(milliseconds: 210), () {
      setState(() {
        _revealed = false;
        _adjusting = false;
      });
    });
  }

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addEarlyKeyEventHandler(_handleVolumeEscape);
  }

  // A hovered Tooltip otherwise consumes Escape before the controls receive it.
  KeyEventResult _handleVolumeEscape(KeyEvent event) {
    if (!_adjusting ||
        !_focused ||
        event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.escape ||
        ModalRoute.isCurrentOf(context) == false) {
      return KeyEventResult.ignored;
    }
    if (!_dragging) _toggleVolume();
    return KeyEventResult.handled;
  }

  void _toggleVolume() {
    setState(() => _adjusting = !_adjusting);
    if (_adjusting) {
      _expansion.forward();
      // A reversal must first remove the closing slider's focus exclusion.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _adjusting) _volumeSlider.requestFocus();
      });
    } else {
      _volumeButton.requestFocus();
      _expansion.reverse();
    }
  }

  void _dragChanged(bool dragging) {
    setState(() => _dragging = dragging);
    if (dragging) {
      _leaving?.cancel();
    } else {
      _release();
    }
  }

  @override
  void dispose() {
    FocusManager.instance.removeEarlyKeyEventHandler(_handleVolumeEscape);
    _expansion.dispose();
    _volumeSlider.dispose();
    _volumeButton.dispose();
    _leaving?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final window = widget.window;
    final strings = AppLocalizations.of(context);
    final reduced =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.reduceMotionOf(context);
    Widget swap({required bool controls, required Widget child}) {
      final visible = controls == _revealed;
      return IgnorePointer(
        ignoring: !visible,
        child: AnimatedSlide(
          duration: reduced ? Duration.zero : const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
          offset: visible ? Offset.zero : Offset(0, controls ? .1 : -.1),
          child: AnimatedOpacity(
            opacity: visible ? 1 : 0,
            onEnd: () {
              if (controls && !_revealed) _expansion.reset();
            },
            duration: reduced
                ? Duration.zero
                : const Duration(milliseconds: 160),
            child: child,
          ),
        ),
      );
    }

    return MouseRegion(
      // Keep the top strip draggable through the hover and metadata layers.
      hitTestBehavior: HitTestBehavior.translucent,
      onEnter: (_) {
        _hovering = true;
        _reveal();
      },
      onExit: (_) {
        _hovering = false;
        _release();
      },
      child: Focus(
        canRequestFocus: false,
        onKeyEvent: (_, _) {
          _reveal();
          return KeyEventResult.ignored;
        },
        onFocusChange: (focused) {
          _focused = focused;
          if (focused) {
            _reveal();
          } else {
            _release();
          }
        },
        child: TapRegion(
          onTapOutside: (_) => _release(),
          child: Stack(
            fit: StackFit.expand,
            children: [
              swap(
                controls: false,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: _reveal,
                  child: Padding(
                    padding: const EdgeInsets.only(
                      top: 14,
                      right: _actionOutset,
                    ),
                    child: LayoutBuilder(
                      builder: (context, bounds) => FittedBox(
                        fit: BoxFit.scaleDown,
                        child: SizedBox(
                          width: bounds.maxWidth,
                          child: IgnorePointer(child: widget.information),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              swap(
                controls: true,
                child: Stack(
                  children: [
                    Align(
                      alignment: AlignmentDirectional.topEnd,
                      child: SizedBox(
                        height: _actionHeight,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              key: const ValueKey('mini-volume'),
                              focusNode: _volumeButton,
                              tooltip: _adjusting
                                  ? strings.r7ShowTransport
                                  : strings.r7ShowVolume,
                              isSelected: _adjusting,
                              icon: Icon(
                                widget.session.playback.snapshot.volume == 0
                                    ? Symbols.volume_off_rounded
                                    : Symbols.volume_up_rounded,
                              ),
                              iconSize: 24,
                              padding: EdgeInsets.zero,
                              onPressed: _dragging ? null : _toggleVolume,
                            ),
                            IconButton(
                              key: const ValueKey('mini-pin'),
                              tooltip: window.pinned
                                  ? strings.r7UnpinMini
                                  : strings.r7PinMini,
                              isSelected: window.pinned,
                              icon: Transform.rotate(
                                angle: math.pi / 4,
                                child: Icon(
                                  Symbols.push_pin_rounded,
                                  fill: window.pinned ? 1 : 0,
                                ),
                              ),
                              iconSize: 24,
                              padding: EdgeInsets.zero,
                              onPressed: window.togglePin,
                            ),
                            IconButton(
                              key: const ValueKey('mini-restore'),
                              tooltip: strings.restoreWindow,
                              icon: const Icon(Symbols.open_in_full_rounded),
                              iconSize: 20,
                              padding: EdgeInsets.zero,
                              onPressed: window.restore,
                            ),
                          ],
                        ),
                      ),
                    ),
                    Positioned.fill(
                      top: _actionHeight,
                      right: _actionOutset,
                      child: MiniTransport(
                        session: widget.session,
                        narrow: widget.narrow,
                        expansion: reduced
                            ? AlwaysStoppedAnimation(_adjusting ? 1.0 : 0.0)
                            : _expansion,
                        adjusting: _adjusting,
                        dragging: _dragging,
                        onDragChanged: _dragChanged,
                        volumeFocus: _volumeSlider,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
