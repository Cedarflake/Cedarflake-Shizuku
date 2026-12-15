import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

class AppNotifications extends StatefulWidget {
  const AppNotifications({required this.child, super.key});

  final Widget child;

  static AppNotificationsState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_NotificationScope>()!.owner;

  @override
  AppNotificationsState createState() => AppNotificationsState();
}

enum AppNoticeKind { message, ongoing, suggestion }

class AppNotice {
  AppNotice._(this._owner, this._bar);

  AppNotificationsState? _owner;
  final SnackBar _bar;
  final _completion = Completer<SnackBarClosedReason>();

  Future<SnackBarClosedReason> get closed => _completion.future;

  void close() => _owner?._finish(this, SnackBarClosedReason.hide);

  void _complete(SnackBarClosedReason reason) {
    _owner = null;
    if (!_completion.isCompleted) _completion.complete(reason);
  }
}

class AppNotificationsState extends State<AppNotifications> {
  ScaffoldMessengerState? _messenger;
  final _notices = <AppNoticeKind, AppNotice>{};
  AppNotice? _rendered;
  VoidCallback? _removeShown;
  int _generation = 0;
  bool _scheduled = false;
  bool _retired = false;

  EdgeInsets _insets = const EdgeInsets.fromLTRB(16, 0, 16, 16);

  void _alignTo(RenderBox anchor, {required bool above}) {
    final host = context.findRenderObject()! as RenderBox;
    final offset = anchor.localToGlobal(Offset.zero, ancestor: host);
    final insets = EdgeInsets.fromLTRB(
      math.max(0, offset.dx),
      0,
      math.max(0, host.size.width - offset.dx - anchor.size.width),
      above ? math.max(0, host.size.height - offset.dy + 12) : 16,
    );
    if (insets != _insets) setState(() => _insets = insets);
  }

  AppNotice show(SnackBar bar, {AppNoticeKind kind = AppNoticeKind.message}) {
    final notice = AppNotice._(this, bar);
    if (_retired) {
      notice._complete(SnackBarClosedReason.remove);
      return notice;
    }
    _notices[kind]?._complete(SnackBarClosedReason.remove);
    _notices[kind] = notice;
    _schedule();
    return notice;
  }

  void _finish(AppNotice notice, SnackBarClosedReason reason) {
    _notices.removeWhere((_, item) => identical(item, notice));
    notice._complete(reason);
    _schedule();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final messenger = ScaffoldMessenger.of(context);
    if (!identical(_messenger, messenger)) {
      _messenger = messenger;
      _rendered = null;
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
    final notice =
        _notices[AppNoticeKind.message] ??
        _notices[AppNoticeKind.ongoing] ??
        _notices[AppNoticeKind.suggestion];
    if (identical(notice, _rendered)) return;
    // A suggestion waits for other notices but never replays after interruption.
    if (_rendered != null && _rendered == _notices[AppNoticeKind.suggestion]) {
      _notices
          .remove(AppNoticeKind.suggestion)!
          ._complete(SnackBarClosedReason.remove);
    }
    final generation = ++_generation;
    _removeShown?.call();
    _removeShown = null;
    _rendered = null;
    final messenger = _messenger;
    if (notice == null || messenger == null || !messenger.mounted) return;
    _rendered = notice;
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
        _finish(notice, reason);
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width - _insets.horizontal;
    final padding =
        _insets +
        EdgeInsets.symmetric(horizontal: math.max(0, (width - 480) / 2));
    return _NotificationScope(
      owner: this,
      child: SnackBarTheme(
        data: SnackBarTheme.of(
          context,
        ).copyWith(behavior: SnackBarBehavior.floating, insetPadding: padding),
        child: widget.child,
      ),
    );
  }

  @override
  void dispose() {
    _retired = true;
    _generation++;
    for (final notice in _notices.values) {
      notice._complete(SnackBarClosedReason.remove);
    }
    _notices.clear();
    final removeShown = _removeShown;
    WidgetsBinding.instance.addPostFrameCallback((_) => removeShown?.call());
    WidgetsBinding.instance.ensureVisualUpdate();
    super.dispose();
  }
}

/// The active playback bar determines placement even for a notice already on screen.
class AppNotificationAnchor extends StatefulWidget {
  const AppNotificationAnchor({
    required this.active,
    required this.child,
    this.above = true,
    super.key,
  });

  final bool active;
  final bool above;
  final Widget child;

  @override
  State<AppNotificationAnchor> createState() => _AppNotificationAnchorState();
}

class _AppNotificationAnchorState extends State<AppNotificationAnchor> {
  bool _scheduled = false;

  void _schedule() {
    if (!widget.active || _scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted || !widget.active) return;
      final anchor = context.findRenderObject();
      if (anchor is RenderBox && anchor.attached && anchor.hasSize) {
        AppNotifications.of(context)._alignTo(anchor, above: widget.above);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    _schedule();
    return NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) {
        _schedule();
        return false;
      },
      child: SizeChangedLayoutNotifier(child: widget.child),
    );
  }
}

class _NotificationScope extends InheritedWidget {
  const _NotificationScope({required this.owner, required super.child});

  final AppNotificationsState owner;

  @override
  bool updateShouldNotify(_NotificationScope oldWidget) =>
      oldWidget.owner != owner;
}
