import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Only the toolbars participate. The progress track and lyrics remain live.
class PlayerChromeHost extends StatefulWidget {
  const PlayerChromeHost({
    required this.autoHide,
    required this.child,
    super.key,
  });

  final bool autoHide;
  final Widget child;

  @override
  State<PlayerChromeHost> createState() => _PlayerChromeHostState();
}

class _PlayerChromeHostState extends State<PlayerChromeHost> {
  final _hovered = <Object>{};
  final _focused = <Object>{};
  Timer? _timer;
  bool _keyboard = false;
  bool _hidden = false;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(PlayerChromeHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.autoHide != oldWidget.autoHide) {
      _hidden = false;
      _schedule();
    }
  }

  void _schedule() {
    _timer?.cancel();
    if (!widget.autoHide ||
        _hovered.isNotEmpty ||
        (_keyboard && _focused.isNotEmpty)) {
      return;
    }
    _timer = Timer(const Duration(seconds: 3), () {
      setState(() => _hidden = true);
    });
  }

  void _wake({required bool keyboard}) {
    _keyboard = keyboard;
    if (_hidden) setState(() => _hidden = false);
    _schedule();
  }

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    onKeyEvent: (_, _) {
      _wake(keyboard: true);
      return KeyEventResult.ignored;
    },
    child: Listener(
      behavior: HitTestBehavior.translucent,
      onPointerHover: (_) => _wake(keyboard: false),
      onPointerDown: (_) => _wake(keyboard: false),
      onPointerMove: (_) => _wake(keyboard: false),
      onPointerSignal: (_) => _wake(keyboard: false),
      child: _ChromeVisibility(
        owner: this,
        hidden: _hidden,
        child: widget.child,
      ),
    ),
  );

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

class _ChromeVisibility extends InheritedWidget {
  const _ChromeVisibility({
    required this.owner,
    required this.hidden,
    required super.child,
  });

  final _PlayerChromeHostState owner;
  final bool hidden;

  @override
  bool updateShouldNotify(_ChromeVisibility oldWidget) =>
      oldWidget.hidden != hidden || oldWidget.owner != owner;
}

class PlayerChrome extends StatefulWidget {
  const PlayerChrome({required this.child, super.key});

  final Widget child;

  @override
  State<PlayerChrome> createState() => _PlayerChromeState();
}

class _PlayerChromeState extends State<PlayerChrome> {
  _PlayerChromeHostState? _owner;

  void _setActive(Set<Object>? group, bool active) {
    if (group == null) return;
    if (active) {
      group.add(this);
    } else {
      group.remove(this);
    }
    _owner?._schedule();
  }

  void _detach() {
    _setActive(_owner?._hovered, false);
    _setActive(_owner?._focused, false);
  }

  @override
  Widget build(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<_ChromeVisibility>();
    if (_owner != scope?.owner) {
      _detach();
      _owner = scope?.owner;
    }
    if (scope == null) return widget.child;
    final hidden = scope.hidden;
    final reduced =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.reduceMotionOf(context);
    return Focus(
      canRequestFocus: false,
      onFocusChange: (focused) {
        _setActive(_owner?._focused, focused);
        if (focused && hidden) _owner?._wake(keyboard: true);
      },
      child: MouseRegion(
        onEnter: (_) => _setActive(_owner?._hovered, true),
        onExit: (_) => _setActive(_owner?._hovered, false),
        child: IgnorePointer(
          ignoring: hidden,
          child: AnimatedOpacity(
            opacity: hidden ? 0 : 1,
            duration: reduced
                ? Duration.zero
                : const Duration(milliseconds: 240),
            curve: Curves.easeInOut,
            child: widget.child,
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _detach();
    super.dispose();
  }
}
