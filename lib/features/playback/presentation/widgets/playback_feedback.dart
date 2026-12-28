import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../app/presentation/app_notifications.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/playback_session.dart';
import '../../domain/playback_queue.dart';
import '../../domain/playback_state.dart';
import 'playback_failure_text.dart';

class PlaybackFeedback extends StatefulWidget {
  const PlaybackFeedback({
    required this.session,
    required this.openQueue,
    required this.child,
    super.key,
  });
  final PlaybackSession session;
  final VoidCallback openQueue;
  final Widget child;

  @override
  State<PlaybackFeedback> createState() => _PlaybackFeedbackState();
}

class _PlaybackFeedbackState extends State<PlaybackFeedback> {
  bool _scheduled = false;
  Object? _seen;
  int _revision = 0;
  AppNotificationsState? _notifications;
  AppNotice? _visible;

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_schedule);
    widget.session.playback.controls.addListener(_schedule);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _notifications = AppNotifications.of(context);
    _schedule();
  }

  @override
  void didUpdateWidget(PlaybackFeedback oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) {
      oldWidget.session.removeListener(_schedule);
      oldWidget.session.playback.controls.removeListener(_schedule);
      widget.session.addListener(_schedule);
      widget.session.playback.controls.addListener(_schedule);
      _seen = null;
    }
    _schedule();
  }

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
    Future<void> Function()? retry;
    var waitingForOutput = false;
    if (!session.isRetiring) {
      if (queue.failure != null) {
        identity = ('collection', queue.failure);
        text = queue.failure == QueueFailure.limit
            ? strings.queueLimitReached
            : strings.queueUnavailable;
        if (queue.failure == QueueFailure.load) retry = session.retryCollection;
      } else if (state.failure != null &&
          !queue.failedIds.contains(queue.currentId)) {
        final missingOutput = session.playback.missingOutput;
        // A reconnect must not replace a retry button under the pointer.
        identity = (state.track, state.failure);
        text = missingOutput
            ? strings.noAudioOutput
            : playbackFailureText(strings, state.failure!);
        retry = session.retry;
      } else if (session.playback.missingOutput && state.buffering) {
        identity = (state.track, 'waitingForOutput');
        text = strings.waitingForAudioOutput;
        waitingForOutput = true;
      } else if (queue.skippedCount > 0) {
        identity = (queue.lastSkipped, queue.skippedCount, queue.exhausted);
        text = queue.exhausted
            ? strings.audioPlaybackFailed
            : strings.skippedTracks(queue.skippedCount);
      }
    }

    final notifications = _notifications;
    if (notifications == null) return;
    if (identity == null) {
      _seen = null;
      if (_visible != null) {
        _revision++;
        _visible!.close();
        _visible = null;
      }
      return;
    }
    if (identity == _seen) return;
    _seen = identity;
    final revision = ++_revision;
    final bar = SnackBar(
      content: Text(text!, maxLines: 2, overflow: TextOverflow.ellipsis),
      action: waitingForOutput
          ? null
          : SnackBarAction(
              label: retry != null ? strings.retry : strings.viewQueue,
              onPressed: () {
                if (!mounted || revision != _revision) return;
                if (retry != null) {
                  unawaited(retry());
                } else {
                  widget.openQueue();
                }
              },
            ),
      behavior: SnackBarBehavior.floating,
      persist: false,
      duration: const Duration(seconds: 5),
    );
    _visible?.close();
    final handle = notifications.show(bar);
    _visible = handle;
    unawaited(
      handle.closed.then((_) {
        if (!mounted || revision != _revision) return;
        _visible = null;
        if (!waitingForOutput) session.dismissNotice();
      }),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;

  @override
  void dispose() {
    widget.session.removeListener(_schedule);
    widget.session.playback.controls.removeListener(_schedule);
    _revision++;
    _visible?.close();
    super.dispose();
  }
}
