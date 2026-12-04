import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../application/playback_session.dart';
import '../domain/playback_queue.dart';
import '../domain/playback_state.dart';
import 'playback_failure_text.dart';

class PlaybackFeedback extends StatefulWidget {
  const PlaybackFeedback({
    required this.session,
    required this.anchorKey,
    required this.openQueue,
    required this.child,
    super.key,
  });
  final PlaybackSession session;
  final GlobalKey anchorKey;
  final VoidCallback openQueue;
  final Widget child;

  @override
  State<PlaybackFeedback> createState() => _PlaybackFeedbackState();
}

class _PlaybackFeedbackState extends State<PlaybackFeedback>
    with WidgetsBindingObserver {
  bool _scheduled = false;
  Object? _seen;
  int _revision = 0;
  Rect? _anchorRect;
  ScaffoldMessengerState? _messenger;
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _visible;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.session.addListener(_schedule);
    widget.session.playback.addListener(_schedule);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.of(context);
    _schedule();
  }

  @override
  void didUpdateWidget(PlaybackFeedback oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) {
      oldWidget.session.removeListener(_schedule);
      oldWidget.session.playback.removeListener(_schedule);
      widget.session.addListener(_schedule);
      widget.session.playback.addListener(_schedule);
      _seen = null;
    }
    _schedule();
  }

  @override
  void didChangeMetrics() => _schedule();

  void _schedule() {
    if (widget.session.snapshot.loading ||
        widget.session.playback.snapshot.phase == PlaybackPhase.loading) {
      _seen = null;
    }
    if (!mounted || _scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (mounted) _update();
    });
  }

  void _update() {
    final session = widget.session;
    final queue = session.snapshot;
    final state = session.playback.snapshot;
    final strings = AppLocalizations.of(context);
    Object? identity;
    String? text;
    var retry = false;
    if (!session.isRetiring) {
      if (queue.failure != null) {
        identity = ('collection', queue.failure);
        text = queue.failure == QueueFailure.limit
            ? strings.queueLimitReached
            : strings.queueUnavailable;
        retry = queue.failure == QueueFailure.load;
      } else if (state.failure != null &&
          !queue.failedIds.contains(queue.currentId)) {
        identity = (state.track, state.failure);
        text = playbackFailureText(strings, state.failure!);
        retry = true;
      } else if (queue.skippedCount > 0) {
        identity = (queue.lastSkipped, queue.skippedCount, queue.exhausted);
        text = queue.exhausted
            ? strings.audioPlaybackFailed
            : strings.skippedTracks(queue.skippedCount);
      }
    }

    final messenger = _messenger;
    if (messenger == null) return;
    if (identity == null) {
      _seen = null;
      if (_visible != null) {
        _revision++;
        messenger.removeCurrentSnackBar();
        _visible = null;
      }
      return;
    }
    final anchor = widget.anchorKey.currentContext?.findRenderObject();
    final scaffold = Scaffold.of(context).context.findRenderObject();
    if (anchor is! RenderBox ||
        !anchor.hasSize ||
        scaffold is! RenderBox ||
        !scaffold.hasSize) {
      return;
    }
    final offset =
        anchor.localToGlobal(Offset.zero) - scaffold.localToGlobal(Offset.zero);
    final rect = offset & anchor.size;
    if (identity == _seen && (_visible == null || rect == _anchorRect)) return;
    _seen = identity;
    _anchorRect = rect;
    final revision = ++_revision;
    if (_visible != null) messenger.removeCurrentSnackBar();
    final width = math.min(480.0, rect.width);
    final handle = messenger.showSnackBar(
      SnackBar(
        content: Text(text!, maxLines: 2, overflow: TextOverflow.ellipsis),
        action: SnackBarAction(
          label: retry ? strings.retry : strings.viewQueue,
          onPressed: retry
              ? () => unawaited(session.retry())
              : widget.openQueue,
        ),
        behavior: SnackBarBehavior.floating,
        persist: false,
        duration: const Duration(seconds: 5),
        margin: EdgeInsets.fromLTRB(
          math.max(0, rect.left),
          0,
          math.max(0, scaffold.size.width - rect.left - width),
          math.max(0, scaffold.size.height - rect.top + 12),
        ),
      ),
    );
    _visible = handle;
    unawaited(
      handle.closed.then((_) {
        if (!mounted || revision != _revision) return;
        _visible = null;
        session.dismissNotice();
      }),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;

  @override
  void dispose() {
    widget.session.removeListener(_schedule);
    widget.session.playback.removeListener(_schedule);
    WidgetsBinding.instance.removeObserver(this);
    final messenger = _messenger;
    if (_visible != null) {
      scheduleMicrotask(() {
        if (messenger?.mounted ?? false) messenger!.removeCurrentSnackBar();
      });
    }
    super.dispose();
  }
}
