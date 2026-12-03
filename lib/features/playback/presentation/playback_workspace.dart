import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../application/playback_controller.dart';
import 'now_playing_page.dart';
import 'playback_bar.dart';

class PlaybackWorkspace extends StatefulWidget {
  const PlaybackWorkspace({
    required this.controller,
    required this.child,
    super.key,
  });
  final PlaybackController controller;
  final Widget child;
  @override
  State<PlaybackWorkspace> createState() => _PlaybackWorkspaceState();
}

class _PlaybackWorkspaceState extends State<PlaybackWorkspace>
    with TickerProviderStateMixin {
  late final _spatial = AnimationController.unbounded(vsync: this);
  late final _effects = AnimationController.unbounded(vsync: this);
  final _entryFocus = FocusNode();
  final _backFocus = FocusNode();
  bool _open = false;

  void _show(bool open) {
    if (open == _open) return;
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

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: _open
        ? {const SingleActivator(LogicalKeyboardKey.escape): () => _show(false)}
        : {},
    child: Column(
      children: [
        Expanded(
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
                        child: widget.child,
                      ),
                    ),
                  ),
                  if (_open || _effects.value > 0.001)
                    IgnorePointer(
                      ignoring: !_open,
                      child: ExcludeFocus(
                        excluding: !_open,
                        child: Opacity(
                          opacity: _effects.value.clamp(0, 1),
                          child: FractionalTranslation(
                            translation: Offset(0, (1 - _spatial.value) * 0.08),
                            child: NowPlayingPage(
                              controller: widget.controller,
                              backFocus: _backFocus,
                              onBack: () => _show(false),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        PlaybackBar(
          controller: widget.controller,
          entryFocus: _entryFocus,
          openNowPlaying: () => _show(true),
        ),
      ],
    ),
  );

  @override
  void dispose() {
    _spatial.dispose();
    _effects.dispose();
    _entryFocus.dispose();
    _backFocus.dispose();
    super.dispose();
  }
}
