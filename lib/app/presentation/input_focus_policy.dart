import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

class InputFocusPolicy extends StatefulWidget {
  const InputFocusPolicy({required this.child, super.key});

  final Widget child;

  @override
  State<InputFocusPolicy> createState() => _InputFocusPolicyState();
}

class _InputFocusPolicyState extends State<InputFocusPolicy> {
  late final FocusHighlightStrategy _previousStrategy;
  late final KeyEventCallback _keyHandler;

  @override
  void initState() {
    super.initState();
    _previousStrategy = FocusManager.instance.highlightStrategy;
    _keyHandler = _handleKeyEvent;
    HardwareKeyboard.instance.addHandler(_keyHandler);
  }

  bool _handleKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent || event is KeyRepeatEvent) {
      FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.alwaysTraditional;
    }
    return false;
  }

  void _handlePointerDown(PointerDownEvent event) {
    // Automatic mode does not hide desktop focus indicators after mouse input.
    // Keep logical focus for return paths and change only its presentation.
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTouch;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_keyHandler);
    FocusManager.instance.highlightStrategy = _previousStrategy;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Listener(onPointerDown: _handlePointerDown, child: widget.child);
}
