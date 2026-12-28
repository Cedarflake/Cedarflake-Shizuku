import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/app_notifications.dart';
import '../../../../app/presentation/artwork_provider.dart';
import '../../../../app/presentation/track_list_locator.dart';
import '../../../../app/window/player_window.dart';
import '../../../../app/window/window_placement.dart';
import '../../../settings/presentation/appearance_scope.dart';
import '../../application/listening/listening_controller.dart';
import '../../application/playback_session.dart';
import '../../application/timing/playback_tempo.dart';
import '../../domain/playback_state.dart';
import '../motion/now_playing_route.dart';
import '../motion/player_form_motion.dart';
import '../widgets/artwork_colors.dart';
import '../widgets/playback_bar.dart';
import '../widgets/playback_feedback.dart';
import '../widgets/playback_queue_panel.dart';
import '../widgets/player_chrome.dart';
import 'mini_player.dart';
import 'now_playing_page.dart';

class PlaybackWorkspace extends StatefulWidget {
  const PlaybackWorkspace({
    required this.session,
    required this.favoriteButton,
    required this.addToPlaylist,
    this.listening,
    this.tempo,
    required this.browserBuilder,
    this.nativeRegions = true,
    super.key,
  });
  final PlaybackSession session;
  final Widget favoriteButton;
  final QueuePlaylistAction addToPlaylist;
  final ListeningController? listening;
  final PlaybackTempo? tempo;
  final bool nativeRegions;
  final Widget Function(
    Widget? footer,
    Widget? supportingPanel,
    VoidCallback onCloseSupportingPanel,
    VoidCallback openNowPlaying,
  )
  browserBuilder;
  @override
  State<PlaybackWorkspace> createState() => _PlaybackWorkspaceState();
}

class _PlaybackWorkspaceState extends State<PlaybackWorkspace> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  final _heroController = HeroController();
  final _artworkHeroTag = Object();
  final _browserBarKey = GlobalKey();
  final _queuePanelKey = GlobalKey();
  final _entryFocus = FocusNode();
  final _playerEntryFocus = FocusNode();
  final _backFocus = FocusNode();
  final _browserQueueFocus = FocusNode();
  final _playerQueueFocus = FocusNode();
  final _queueCloseFocus = FocusNode();
  final _queueLocator = TrackListLocator();
  final _queueStorage = PageStorageBucket();
  final _browserQueueSnapshot = SnapshotController();
  final _playerQueueSnapshot = SnapshotController();
  bool _returningToBrowser = false;
  bool _preparingPlayer = false;
  final _nowPlaying = ValueNotifier(false);
  final _playerVisible = ValueNotifier(false);
  final _queueOpen = ValueNotifier(false);
  late final _viewChanges = Listenable.merge([
    _nowPlaying,
    _playerVisible,
    _queueOpen,
  ]);
  final _artworkColors = ArtworkColors();
  bool _coverColor = true;
  bool _alternateForm = false;
  Size? _regularSize;
  bool _displayingMini = false;
  PageRoute<void>? _playerRoute;
  Rect? _browserBarBounds;

  bool get _motionDisabled =>
      MediaQuery.disableAnimationsOf(context) ||
      MediaQuery.reduceMotionOf(context);

  @override
  void initState() {
    super.initState();
    widget.session.playback.controls.addListener(_updateArtwork);
    widget.listening?.addListener(_updateArtwork);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final window = PlayerWindowScope.maybeOf(context);
    final alternate = window != null && (window.mini || window.fullscreen);
    if (_alternateForm && !alternate && !_displayingMini) _returnFocus();
    _alternateForm = alternate;
    _coverColor = AppearanceScope.of(context)?.coverColor ?? true;
    _updateArtwork();
  }

  @override
  void didUpdateWidget(PlaybackWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) {
      oldWidget.session.playback.controls.removeListener(_updateArtwork);
      widget.session.playback.controls.addListener(_updateArtwork);
    }
    if (oldWidget.listening != widget.listening) {
      oldWidget.listening?.removeListener(_updateArtwork);
      widget.listening?.addListener(_updateArtwork);
    }
    _updateArtwork();
  }

  void _returnFocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_nowPlaying.value || _alternateForm || _displayingMini) {
        return;
      }
      (_queueOpen.value ? _queueCloseFocus : _backFocus).requestFocus();
    });
  }

  void _updateArtwork() => _artworkColors.select(
    _coverColor
        ? artworkProvider(
            path: widget.session.playback.snapshot.track?.artworkPath,
            bytes: widget.listening?.details.artwork,
          )
        : null,
    loading: _coverColor && (widget.listening?.loading ?? false),
  );

  Future<void> _openNowPlaying() async {
    final navigator = _navigatorKey.currentState;
    if (_preparingPlayer ||
        _nowPlaying.value ||
        _playerRoute != null ||
        navigator == null) {
      return;
    }
    if (_queueOpen.value && !_motionDisabled) {
      _preparingPlayer = true;
      _browserQueueSnapshot.allowSnapshotting = true;
      // Capture the source before its live queue moves into the incoming route.
      await WidgetsBinding.instance.endOfFrame;
      _preparingPlayer = false;
      if (!mounted) return;
    }
    if (_motionDisabled) _browserQueueSnapshot.allowSnapshotting = false;
    _measureBrowserBar();
    final bounds = _browserBarBounds;
    if (bounds == null) {
      _browserQueueSnapshot.allowSnapshotting = false;
      return;
    }
    final colors = Theme.of(context).colorScheme;
    final route = createNowPlayingRoute(
      builder: _buildNowPlaying,
      sourceBounds: () => _browserBarBounds ?? bounds,
      closedColor: PlaybackBar.browserSurface(colors),
      openColor: colors.surface,
      reduceMotion: _motionDisabled,
    );
    _playerRoute = route;
    _playerVisible.value = true;
    _nowPlaying.value = true;
    unawaited(navigator.push<void>(route));
    route.animation?.addStatusListener(_handlePlayerTransition);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _nowPlaying.value && route.isCurrent) {
        _backFocus.requestFocus();
      }
    });
    unawaited(
      route.completed.then((_) {
        route.animation?.removeStatusListener(_handlePlayerTransition);
        if (!mounted || !identical(route, _playerRoute)) return;
        _browserQueueSnapshot.allowSnapshotting = false;
        _playerQueueSnapshot.allowSnapshotting = false;
        _playerRoute = null;
        _playerVisible.value = false;
        _nowPlaying.value = false;
        // Route disposal can finish after the last frame while paused.
        // Request a frame if the browser has already gone idle.
        unawaited(
          WidgetsBinding.instance.endOfFrame.then((_) {
            if (mounted && !_nowPlaying.value) _entryFocus.requestFocus();
          }),
        );
      }),
    );
  }

  void _handlePlayerTransition(AnimationStatus status) {
    if (!mounted) return;
    if (status == AnimationStatus.completed ||
        status == AnimationStatus.dismissed) {
      _browserQueueSnapshot.allowSnapshotting = false;
    }
    if (status == AnimationStatus.dismissed) {
      _playerQueueSnapshot.allowSnapshotting = false;
      if (!_nowPlaying.value) _playerVisible.value = false;
    }
  }

  Future<void> _returnToBrowser() async {
    if (!_nowPlaying.value || _returningToBrowser) return;
    final route = _playerRoute;
    _returningToBrowser = true;
    if (_queueOpen.value && !_motionDisabled) {
      _playerQueueSnapshot.allowSnapshotting = true;
      await WidgetsBinding.instance.endOfFrame;
    }
    _returningToBrowser = false;
    if (!mounted) return;
    if (!_nowPlaying.value ||
        !identical(route, _playerRoute) ||
        (route != null &&
            !route.isCurrent &&
            route.animation?.status != AnimationStatus.reverse)) {
      _playerQueueSnapshot.allowSnapshotting = false;
      return;
    }
    _browserQueueSnapshot.allowSnapshotting = false;
    _measureBrowserBar();
    _nowPlaying.value = false;
    if (_motionDisabled ||
        _playerRoute?.animation?.status == AnimationStatus.dismissed) {
      _playerVisible.value = false;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_nowPlaying.value) _measureBrowserBar();
    });
  }

  Future<void> _closeNowPlaying() async {
    final route = _playerRoute;
    if (_returningToBrowser ||
        !_nowPlaying.value ||
        route == null ||
        !route.isCurrent) {
      return;
    }
    await _returnToBrowser();
    if (!mounted ||
        _nowPlaying.value ||
        !identical(route, _playerRoute) ||
        !route.isCurrent) {
      return;
    }
    if (_motionDisabled) {
      route.navigator?.removeRoute(route);
    } else {
      route.navigator?.pop();
    }
  }

  void _measureBrowserBar() {
    final bar = _browserBarKey.currentContext?.findRenderObject();
    final navigator = _navigatorKey.currentContext?.findRenderObject();
    if (bar is! RenderBox ||
        navigator is! RenderBox ||
        !bar.attached ||
        !bar.hasSize ||
        !navigator.hasSize) {
      return;
    }
    _browserBarBounds = MatrixUtils.transformRect(
      bar.getTransformTo(navigator),
      Offset.zero & bar.size,
    );
  }

  void _showQueue(bool open) {
    if (open == _queueOpen.value) return;
    _queueOpen.value = open;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || open != _queueOpen.value) return;
      if (open) _queueLocator.reveal();
      final trigger = _nowPlaying.value
          ? _playerQueueFocus
          : _browserQueueFocus;
      (open ? _queueCloseFocus : trigger).requestFocus();
    });
  }

  Widget? _queuePanel() => _queueOpen.value
      ? PageStorage(
          key: _queuePanelKey,
          bucket: _queueStorage,
          child: PlaybackQueuePanel(
            session: widget.session,
            addToPlaylist: widget.addToPlaylist,
            listening: widget.listening,
            onClose: () => _showQueue(false),
            closeFocus: _queueCloseFocus,
            locator: _queueLocator,
          ),
        )
      : null;

  @override
  Widget build(BuildContext context) {
    final window = PlayerWindowScope.maybeOf(context);
    final navigator = HeroControllerScope(
      controller: _heroController,
      child: Navigator(
        key: _navigatorKey,
        routeTraversalEdgeBehavior: TraversalEdgeBehavior.parentScope,
        onGenerateRoute: (settings) =>
            MaterialPageRoute<void>(settings: settings, builder: _buildBrowser),
      ),
    );
    return PlaybackFeedback(
      session: widget.session,
      openQueue: () {
        if (window?.mini ?? false) window?.restore();
        _showQueue(true);
      },
      child: PlayerFormMotion(
        child: Focus(
          autofocus: true,
          child: LayoutBuilder(
            builder: (context, bounds) {
              // The host can report a restored form before publishing its new
              // viewport. Keep the live route at its previous regular size.
              final pendingResize =
                  _displayingMini &&
                  bounds.maxWidth <= WindowPlacement.miniMaximum.width &&
                  bounds.maxHeight <= WindowPlacement.miniMaximum.height;
              final mini = window != null && (window.mini || pendingResize);
              if (_displayingMini && !mini) _returnFocus();
              _displayingMini = mini;
              if (!mini) _regularSize = bounds.biggest;
              final frozen = mini ? _regularSize : null;
              return Stack(
                fit: StackFit.expand,
                children: [
                  Offstage(
                    offstage: mini,
                    child: ExcludeFocus(
                      excluding: mini,
                      child: TickerMode(
                        enabled: !mini,
                        child: OverflowBox(
                          minWidth: frozen?.width,
                          maxWidth: frozen?.width,
                          minHeight: frozen?.height,
                          maxHeight: frozen?.height,
                          child: MediaQuery(
                            data: MediaQuery.of(context).copyWith(size: frozen),
                            child: navigator,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (window != null && mini)
                    ArtworkTheme(
                      colors: _artworkColors,
                      child: MiniPlayer(
                        session: widget.session,
                        favoriteButton: widget.favoriteButton,
                        listening: widget.listening,
                        tempo: widget.tempo,
                        window: window,
                        nativeRegions: widget.nativeRegions,
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildBrowser(BuildContext context) => ListenableBuilder(
    listenable: _viewChanges,
    builder: (context, _) => CallbackShortcuts(
      bindings: _queueOpen.value
          ? {
              const SingleActivator(LogicalKeyboardKey.escape): () =>
                  _showQueue(false),
            }
          : {},
      child: ExcludeFocus(
        excluding: _nowPlaying.value,
        child: ExcludeSemantics(
          excluding: _nowPlaying.value,
          child: IgnorePointer(
            ignoring: _nowPlaying.value,
            child: TickerMode(
              enabled: !_nowPlaying.value,
              // Portal children must retire with the route's semantic subtree.
              child: Overlay.wrap(
                child: widget.browserBuilder(
                  _playbackBar(nowPlaying: false),
                  !_queueOpen.value
                      ? null
                      : SnapshotWidget(
                          controller: _browserQueueSnapshot,
                          child: _nowPlaying.value
                              ? const SizedBox.expand()
                              : _queuePanel(),
                        ),
                  () => _showQueue(false),
                  _openNowPlaying,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _buildNowPlaying(BuildContext context) {
    final window = PlayerWindowScope.maybeOf(context);
    void dismiss() {
      if (_queueOpen.value) {
        _showQueue(false);
      } else if (window?.fullscreen ?? false) {
        window?.restore();
      } else {
        unawaited(_closeNowPlaying());
      }
    }

    return PopScope<void>(
      canPop: !(window?.fullscreen ?? false),
      onPopInvokedWithResult: (didPop, result) {
        if (mounted && didPop) unawaited(_returnToBrowser());
        if (mounted && !didPop && (window?.fullscreen ?? false)) dismiss();
      },
      child: ListenableBuilder(
        listenable: _viewChanges,
        builder: (context, _) => Actions(
          actions: {
            DismissIntent: CallbackAction<DismissIntent>(
              onInvoke: (_) {
                dismiss();
                return null;
              },
            ),
          },
          child: IgnorePointer(
            ignoring: !_nowPlaying.value,
            child: ExcludeFocus(
              excluding: !_nowPlaying.value,
              child: ExcludeSemantics(
                excluding: !_nowPlaying.value,
                child: TickerMode(
                  enabled: _playerVisible.value,
                  child: Overlay.wrap(
                    child: ArtworkTheme(
                      colors: _artworkColors,
                      child: ListenableBuilder(
                        listenable: widget.session.playback.controls,
                        builder: (context, child) => PlayerChromeHost(
                          autoHide:
                              (window?.fullscreen ?? false) &&
                              !_queueOpen.value &&
                              widget.session.playback.snapshot.phase ==
                                  PlaybackPhase.playing,
                          child: child!,
                        ),
                        child: Builder(
                          builder: (context) => ColoredBox(
                            color: Theme.of(context).colorScheme.surface,
                            child: Column(
                              children: [
                                Expanded(
                                  child: NowPlayingPage(
                                    controller: widget.session.playback,
                                    onPlayFrom: widget.session.playFrom,
                                    listening: widget.listening,
                                    artworkHeroTag: _artworkHeroTag,
                                    onCloseQueue: () => _showQueue(false),
                                    supportingPanel: !_queueOpen.value
                                        ? null
                                        : SnapshotWidget(
                                            controller: _playerQueueSnapshot,
                                            child: _nowPlaying.value
                                                ? _queuePanel()
                                                : const SizedBox.expand(),
                                          ),
                                    nativeRegions: widget.nativeRegions,
                                    backFocus: _backFocus,
                                    onBack: _closeNowPlaying,
                                  ),
                                ),
                                PlayerPartTransition(
                                  PlayerPart.bar,
                                  child: _playerBarTransition(),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _playerBarTransition() => LayoutBuilder(
    builder: (context, constraints) {
      const target = EdgeInsets.fromLTRB(24, 0, 24, 16);
      final bar = _playbackBar(nowPlaying: true);
      final animation = _playerRoute?.animation;
      if (_motionDisabled || animation == null) {
        return Padding(padding: target, child: bar);
      }
      return AnimatedBuilder(
        animation: animation,
        child: bar,
        builder: (context, child) {
          final bounds = _browserBarBounds;
          final source = bounds == null
              ? target
              : EdgeInsets.fromLTRB(
                  bounds.left.clamp(0, constraints.maxWidth),
                  0,
                  (constraints.maxWidth - bounds.right).clamp(
                    0,
                    constraints.maxWidth,
                  ),
                  16,
                );
          return Padding(
            padding: EdgeInsets.lerp(
              source,
              target,
              nowPlayingMotionCurve.transform(animation.value),
            )!,
            child: child,
          );
        },
      );
    },
  );

  Widget _playbackBar({required bool nowPlaying}) => Builder(
    builder: (context) => AppNotificationAnchor(
      active:
          nowPlaying == _playerVisible.value &&
          !(PlayerWindowScope.maybeOf(context)?.mini ?? false),
      child: PlaybackBar(
        key: nowPlaying ? null : _browserBarKey,
        session: widget.session,
        favoriteButton: widget.favoriteButton,
        listening: widget.listening,
        tempo: widget.tempo,
        queueFocus: nowPlaying ? _playerQueueFocus : _browserQueueFocus,
        queueOpen: _queueOpen.value,
        toggleQueue: () => _showQueue(!_queueOpen.value),
        entryFocus: nowPlaying ? _playerEntryFocus : _entryFocus,
        nowPlaying: nowPlaying,
        toggleNowPlaying: nowPlaying ? _closeNowPlaying : _openNowPlaying,
        artworkHeroTag: nowPlaying ? null : _artworkHeroTag,
      ),
    ),
  );

  @override
  void dispose() {
    _playerRoute?.animation?.removeStatusListener(_handlePlayerTransition);
    widget.session.playback.controls.removeListener(_updateArtwork);
    widget.listening?.removeListener(_updateArtwork);
    _artworkColors.dispose();
    _heroController.dispose();
    _nowPlaying.dispose();
    _playerVisible.dispose();
    _queueOpen.dispose();
    _entryFocus.dispose();
    _playerEntryFocus.dispose();
    _backFocus.dispose();
    _browserQueueFocus.dispose();
    _playerQueueFocus.dispose();
    _queueCloseFocus.dispose();
    _queueLocator.dispose();
    _browserQueueSnapshot.dispose();
    _playerQueueSnapshot.dispose();
    super.dispose();
  }
}
