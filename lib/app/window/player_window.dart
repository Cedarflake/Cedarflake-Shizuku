import 'package:flutter/widgets.dart';
import 'package:window_manager/window_manager.dart' show Window;

enum PlayerForm { regular, mini, fullscreen }

abstract interface class PlayerWindowHost {
  void changeForm(PlayerForm form, {required bool pinned});
  void pinMini(bool pinned);
}

class PlayerWindow extends ChangeNotifier {
  PlayerWindow(this._host);

  final PlayerWindowHost _host;
  PlayerForm _form = PlayerForm.regular;
  bool _pinned = false;

  PlayerForm get form => _form;
  bool get mini => _form == PlayerForm.mini;
  bool get fullscreen => _form == PlayerForm.fullscreen;
  bool get pinned => _pinned;

  void enterMini() => _switch(PlayerForm.mini);
  void enterFullscreen() => _switch(PlayerForm.fullscreen);
  void restore() => _switch(PlayerForm.regular);

  void _switch(PlayerForm next) {
    if (next == _form) return;
    // Windows can draw synchronously inside SetWindowPos. Freeze the regular
    // subtree before shrinking and release it only after expanding.
    final old = _form;
    if (next == PlayerForm.mini) {
      _form = next;
      notifyListeners();
      try {
        _host.changeForm(next, pinned: _pinned);
      } catch (_) {
        _form = old;
        notifyListeners();
        rethrow;
      }
      return;
    }
    _host.changeForm(next, pinned: _pinned);
    _form = next;
    notifyListeners();
  }

  void togglePin() {
    if (!mini) return;
    _host.pinMini(!_pinned);
    _pinned = !_pinned;
    notifyListeners();
  }
}

class PlayerWindowScope extends InheritedNotifier<PlayerWindow> {
  const PlayerWindowScope({
    super.key,
    required super.notifier,
    required super.child,
    this.nativeWindow,
  });

  final Window? nativeWindow;

  static Window? nativeWindowOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<PlayerWindowScope>()
      ?.nativeWindow;

  static PlayerWindow? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PlayerWindowScope>()?.notifier;
}
