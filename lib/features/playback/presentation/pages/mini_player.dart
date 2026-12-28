import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/app_notifications.dart';
import '../../../../app/window/player_window.dart';
import '../../../../app/window/window_drag_region.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/listening/listening_controller.dart';
import '../../application/playback_session.dart';
import '../../application/timing/playback_tempo.dart';
import '../widgets/mini_transport.dart';
import '../widgets/playback_bar.dart';
import '../widgets/playback_transport.dart';
import '../motion/player_form_motion.dart';
import '../widgets/track_artwork.dart';
import '../motion/track_change_transition.dart';

// The toolbar can use a little of both side margins at the minimum width.
const _toolbarOutset = MiniTransport.sideInset;
const _actionHeight = 32.0;
const _maxArtworkSize = 114.0;
// Leave at least a square target for each of the six toolbar actions.
const _toolbarMinWidth = MiniTransport.toolbarSlots * _actionHeight;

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
                  colors.primary.withValues(alpha: .14),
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
                    inset - _toolbarOutset,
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
                        padding: const EdgeInsets.only(right: _toolbarOutset),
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
                      child: const WindowDragRegion(),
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
        final gap = (narrow ? 12.0 : 18.0) - _toolbarOutset;
        final size = math
            .min(space.maxHeight - 8, space.maxWidth - gap - _toolbarMinWidth)
            .clamp(0.0, narrow ? 92.0 : _maxArtworkSize);
        return Row(
          children: [
            Tooltip(
              message: [title, if (track != null) artist, ?album].join('\n'),
              excludeFromSemantics: true,
              child: PlayerPartTransition(
                PlayerPart.artwork,
                child: TrackArtwork(
                  path: track?.artworkPath,
                  bytes: details?.artwork,
                  loading: listening?.loading ?? false,
                  size: size,
                  decodeSize: _maxArtworkSize * TrackArtwork.thumbnailScale,
                  cornerRadius: 16,
                ),
              ),
            ),
            SizedBox(width: gap),
            Expanded(
              child: PlayerPartTransition(
                PlayerPart.information,
                child: _MiniControls(
                  window: window,
                  session: session,
                  narrow: narrow,
                  favoriteButton: track == null ? null : favoriteButton,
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
                              fontSize: narrow ? 18 : 20,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (track != null) ...[
                            const SizedBox(height: 4),
                            line(
                              artist,
                              text.bodyMedium?.copyWith(color: muted),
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

class _MiniControls extends StatefulWidget {
  const _MiniControls({
    required this.window,
    required this.session,
    required this.narrow,
    required this.favoriteButton,
    required this.information,
  });

  final PlayerWindow window;
  final PlaybackSession session;
  final bool narrow;
  final Widget? favoriteButton;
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
  final _controlsFocus = FocusNode(canRequestFocus: false);
  final _volumeButton = FocusNode();
  final _volumeSlider = FocusNode();
  bool _adjusting = false;
  bool _dragging = false;
  Timer? _leaving;
  bool _revealed = false;
  bool _hovering = false;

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
        (_controlsFocus.hasFocus &&
            FocusManager.instance.highlightMode ==
                FocusHighlightMode.traditional)) {
      return;
    }
    _leaving = Timer(const Duration(milliseconds: 210), () {
      // A pointer reversal can focus the volume button just before retiring
      // the controls. Tab must re-enter at the first visible action.
      if (_controlsFocus.hasFocus) Focus.of(context).requestFocus();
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
        !_controlsFocus.hasFocus ||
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
    _controlsFocus.dispose();
    _volumeButton.dispose();
    _leaving?.cancel();
    super.dispose();
  }

  Widget _toolbar(BuildContext context, double slotWidth) {
    final window = widget.window;
    final strings = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final actions = [
      ?widget.favoriteButton,
      PlaybackShuffleButton(session: widget.session),
      PlaybackRepeatButton(session: widget.session),
      IconButton(
        key: const ValueKey('mini-volume'),
        focusNode: _volumeButton,
        tooltip: _adjusting ? strings.r7ShowTransport : strings.r7ShowVolume,
        isSelected: _adjusting,
        icon: ListenableBuilder(
          listenable: widget.session.playback.volumeControls,
          builder: (context, _) => Icon(
            widget.session.playback.snapshot.volume == 0
                ? Symbols.volume_off_rounded
                : Symbols.volume_up_rounded,
          ),
        ),
        iconSize: 24,
        onPressed: _dragging ? null : _toggleVolume,
      ),
      IconButton(
        key: const ValueKey('mini-pin'),
        tooltip: window.pinned ? strings.r7UnpinMini : strings.r7PinMini,
        isSelected: window.pinned,
        icon: Transform.rotate(
          angle: math.pi / 4,
          child: Icon(Symbols.push_pin_rounded, fill: window.pinned ? 1 : 0),
        ),
        iconSize: 24,
        onPressed: window.togglePin,
      ),
      IconButton(
        key: const ValueKey('mini-restore'),
        tooltip: strings.restoreWindow,
        icon: const Icon(Symbols.open_in_full_rounded),
        iconSize: 20,
        onPressed: window.restore,
      ),
    ];
    return SizedBox(
      width: MiniTransport.toolbarSlots * slotWidth,
      height: _actionHeight,
      child: IconButtonTheme(
        data: IconButtonThemeData(
          style: ButtonStyle(
            padding: const WidgetStatePropertyAll(EdgeInsets.zero),
            shape: const WidgetStatePropertyAll(CircleBorder()),
            backgroundColor: WidgetStateProperty<Color?>.fromMap({
              WidgetState.selected: colors.primaryContainer,
            }),
            foregroundColor: WidgetStateProperty<Color?>.fromMap({
              WidgetState.disabled: null,
              WidgetState.selected: colors.onPrimaryContainer,
            }),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final action in actions)
              SizedBox(width: slotWidth, child: action),
          ],
        ),
      ),
    );
  }

  Widget _controls(bool reduced) {
    final transport = MiniTransport(
      session: widget.session,
      narrow: widget.narrow,
      expansion: reduced
          ? AlwaysStoppedAnimation(_adjusting ? 1.0 : 0.0)
          : _expansion,
      adjusting: _adjusting,
      dragging: _dragging,
      onDragChanged: _dragChanged,
      volumeFocus: _volumeSlider,
    );
    return LayoutBuilder(
      builder: (context, bounds) {
        // Move both rows together so the transport keeps its full layout and hit area.
        final gap =
            (bounds.maxHeight - _actionHeight - transport.playHeight) / 2;
        return Transform.translate(
          offset: Offset(0, math.max(0.0, gap / 2)),
          child: Stack(
            alignment: Alignment.topCenter,
            children: [
              _toolbar(context, transport.slotWidth(bounds.maxWidth)),
              Positioned.fill(top: _actionHeight, child: transport),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final reduced =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.reduceMotionOf(context);
    Widget swap({required bool controls, required Widget child}) {
      final visible = controls == _revealed;
      return ExcludeSemantics(
        excluding: !visible,
        child: IgnorePointer(
          ignoring: !visible,
          child: AnimatedSlide(
            duration: reduced
                ? Duration.zero
                : const Duration(milliseconds: 320),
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
        focusNode: _controlsFocus,
        onKeyEvent: (_, _) {
          _reveal();
          return KeyEventResult.ignored;
        },
        onFocusChange: (focused) {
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
                    padding: const EdgeInsets.fromLTRB(
                      _toolbarOutset,
                      14,
                      _toolbarOutset,
                      0,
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
              swap(controls: true, child: _controls(reduced)),
            ],
          ),
        ),
      ),
    );
  }
}
