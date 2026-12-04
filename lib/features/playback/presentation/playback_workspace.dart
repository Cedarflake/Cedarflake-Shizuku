import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../application/playback_session.dart';
import 'playback_queue_panel.dart';
import 'playback_feedback.dart';
import 'now_playing_page.dart';
import 'playback_bar.dart';

class PlaybackWorkspace extends StatefulWidget {
  const PlaybackWorkspace({
    required this.session,
    required this.browserBuilder,
    this.nativeRegions = true,
    super.key,
  });
  final PlaybackSession session;
  final bool nativeRegions;
  final Widget Function(Widget? footer, Widget? supportingPanel) browserBuilder;
  @override
  State<PlaybackWorkspace> createState() => _PlaybackWorkspaceState();
}

class _PlaybackWorkspaceState extends State<PlaybackWorkspace>
    with TickerProviderStateMixin {
  late final _spatial = AnimationController.unbounded(vsync: this);
  late final _effects = AnimationController.unbounded(vsync: this);
  final _entryFocus = FocusNode();
  final _backFocus = FocusNode();
  final _barKey = GlobalKey();
  final _queueFocus = FocusNode();
  final _queueCloseFocus = FocusNode();
  final _queueScroll = ScrollController();
  final _queueStorage = PageStorageBucket();
  bool _queueOpen = false;
  double _browserFooterHeight = 0;
  double _nowPlayingFooterHeight = 0;
  bool _open = false;

  void _show(bool open) {
    if (open == _open) return;
    final footerHeight = _barKey.currentContext?.size?.height;
    if (footerHeight != null) {
      if (open) {
        _browserFooterHeight = footerHeight;
      } else {
        _nowPlayingFooterHeight = footerHeight;
      }
    }
    setState(() => _open = open);
    final target = open ? 1.0 : 0.0;
    if (MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.reduceMotionOf(context)) {
      _spatial.value = target;
      _effects.value = target;
    } else {
      _spatial.animateWith(
        SpringSimulation(
          Springs.standardSlowSpatial,
          _spatial.value,
          target,
          _spatial.velocity,
        ),
      );
      _effects.animateWith(
        SpringSimulation(
          Springs.standardDefaultEffects,
          _effects.value,
          target,
          _effects.velocity,
        ),
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) (_open ? _backFocus : _entryFocus).requestFocus();
    });
  }

  void _showQueue(bool open) {
    if (open == _queueOpen) return;
    setState(() => _queueOpen = open);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) (open ? _queueCloseFocus : _queueFocus).requestFocus();
    });
  }

  Widget? _queuePanel() => _queueOpen
      ? PageStorage(
          bucket: _queueStorage,
          child: PlaybackQueuePanel(
            session: widget.session,
            onClose: () => _showQueue(false),
            closeFocus: _queueCloseFocus,
            scrollController: _queueScroll,
          ),
        )
      : null;

  @override
  Widget build(BuildContext context) => PlaybackFeedback(
    session: widget.session,
    anchorKey: _barKey,
    openQueue: () => _showQueue(true),
    child: CallbackShortcuts(
      bindings: _open || _queueOpen
          ? {
              const SingleActivator(LogicalKeyboardKey.escape): () =>
                  _queueOpen ? _showQueue(false) : _show(false),
            }
          : {},
      child: AnimatedBuilder(
        animation: Listenable.merge([_spatial, _effects]),
        builder: (context, _) => ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              ExcludeFocus(
                excluding: _open,
                child: ExcludeSemantics(
                  excluding: _open,
                  child: IgnorePointer(
                    ignoring: _open,
                    child: TickerMode(
                      enabled: !_open,
                      child: widget.browserBuilder(
                        _open
                            ? SizedBox(height: _browserFooterHeight)
                            : _playbackBar(),
                        _open ? null : _queuePanel(),
                      ),
                    ),
                  ),
                ),
              ),
              if (_open || _effects.value > 0.001)
                IgnorePointer(
                  ignoring: !_open,
                  child: ExcludeFocus(
                    excluding: !_open,
                    child: Column(
                      children: [
                        Expanded(
                          child: Opacity(
                            opacity: _effects.value.clamp(0, 1),
                            child: FractionalTranslation(
                              translation: Offset(
                                0,
                                (1 - _spatial.value) * 0.08,
                              ),
                              child: TickerMode(
                                enabled: _open,
                                child: NowPlayingPage(
                                  controller: widget.session.playback,
                                  supportingPanel: _open ? _queuePanel() : null,
                                  nativeRegions: widget.nativeRegions,
                                  backFocus: _backFocus,
                                  onBack: () => _show(false),
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (_open)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                            child: _playbackBar(),
                          )
                        else
                          SizedBox(height: _nowPlayingFooterHeight + 16),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _playbackBar() => PlaybackBar(
    key: _barKey,
    session: widget.session,
    queueFocus: _queueFocus,
    queueOpen: _queueOpen,
    toggleQueue: () => _showQueue(!_queueOpen),
    entryFocus: _entryFocus,
    openNowPlaying: () => _show(true),
  );

  @override
  void dispose() {
    _spatial.dispose();
    _effects.dispose();
    _entryFocus.dispose();
    _backFocus.dispose();
    _queueFocus.dispose();
    _queueCloseFocus.dispose();
    _queueScroll.dispose();
    super.dispose();
  }
}
