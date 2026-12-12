import 'dart:async';

import 'package:material_ui/material_ui.dart';

class AppNotifications extends StatefulWidget {
  const AppNotifications({required this.child, super.key});

  final Widget child;

  static AppNotificationsState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_NotificationScope>()!.owner;

  @override
  AppNotificationsState createState() => AppNotificationsState();
}

class AppNotice {
  AppNotice._(this._owner, this._bar);

  AppNotificationsState? _owner;
  SnackBar _bar;
  final _completion = Completer<SnackBarClosedReason>();

  Future<SnackBarClosedReason> get closed => _completion.future;

  void close() => _owner?._finish(this, SnackBarClosedReason.hide);

  void update(SnackBar bar) {
    if (_owner == null) return;
    _bar = bar;
    _owner!._schedule();
  }

  void _complete(SnackBarClosedReason reason) {
    _owner = null;
    if (!_completion.isCompleted) _completion.complete(reason);
  }
}

class AppNotificationsState extends State<AppNotifications> {
  ScaffoldMessengerState? _messenger;
  AppNotice? _ongoing;
  AppNotice? _transient;
  AppNotice? _rendered;
  SnackBar? _renderedBar;
  VoidCallback? _removeShown;
  int _generation = 0;
  bool _scheduled = false;
  bool _retired = false;

  EdgeInsets feedbackMargin = const EdgeInsets.fromLTRB(16, 0, 16, 144);

  AppNotice show(SnackBar bar, {bool ongoing = false}) {
    final notice = AppNotice._(this, bar);
    if (_retired) {
      notice._complete(SnackBarClosedReason.remove);
      return notice;
    }
    if (ongoing) {
      _ongoing?._complete(SnackBarClosedReason.remove);
      _ongoing = notice;
    } else {
      _transient?._complete(SnackBarClosedReason.remove);
      _transient = notice;
    }
    _schedule();
    return notice;
  }

  void _finish(AppNotice notice, SnackBarClosedReason reason) {
    if (identical(_ongoing, notice)) _ongoing = null;
    if (identical(_transient, notice)) _transient = null;
    notice._complete(reason);
    _schedule();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final messenger = ScaffoldMessenger.of(context);
    if (!identical(_messenger, messenger)) {
      _messenger = messenger;
      _renderedBar = null;
      _schedule();
    }
  }

  void _schedule() {
    if (_retired || _scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (mounted && !_retired) _render();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _render() {
    final notice = _transient ?? _ongoing;
    if (identical(notice, _rendered) && identical(notice?._bar, _renderedBar)) {
      return;
    }
    final generation = ++_generation;
    _removeShown?.call();
    _removeShown = null;
    _rendered = null;
    _renderedBar = null;
    final messenger = _messenger;
    if (notice == null || messenger == null || !messenger.mounted) return;
    _rendered = notice;
    _renderedBar = notice._bar;
    final handle = messenger.showSnackBar(notice._bar);
    var removed = false;
    _removeShown = () {
      if (removed) return;
      removed = true;
      if (messenger.mounted) messenger.removeCurrentSnackBar();
    };
    unawaited(
      handle.closed.then((reason) {
        removed = true;
        if (!mounted || _retired || generation != _generation) return;
        _removeShown = null;
        _rendered = null;
        _renderedBar = null;
        _finish(notice, reason);
      }),
    );
  }

  @override
  Widget build(BuildContext context) =>
      _NotificationScope(owner: this, child: widget.child);

  @override
  void dispose() {
    _retired = true;
    _generation++;
    _ongoing?._complete(SnackBarClosedReason.remove);
    _transient?._complete(SnackBarClosedReason.remove);
    final removeShown = _removeShown;
    WidgetsBinding.instance.addPostFrameCallback((_) => removeShown?.call());
    WidgetsBinding.instance.ensureVisualUpdate();
    super.dispose();
  }
}

class _NotificationScope extends InheritedWidget {
  const _NotificationScope({required this.owner, required super.child});

  final AppNotificationsState owner;

  @override
  bool updateShouldNotify(_NotificationScope oldWidget) =>
      oldWidget.owner != owner;
}
