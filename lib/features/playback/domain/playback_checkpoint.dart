import 'listening_progress.dart';
import 'playback_queue.dart';

/// Immutable queue membership. Reuse it across clock and selection changes.
class PlaybackOrder {
  const PlaybackOrder(this.entries, this.baseOrder);

  final List<QueueEntry> entries;
  final List<int> baseOrder;
}

/// Only this part changes when playback advances without editing the queue.
class PlaybackCursor {
  const PlaybackCursor({
    required this.active,
    required this.position,
    required this.duration,
    required this.detachedNext,
    required this.shuffle,
    required this.repeat,
    required this.history,
    required this.lastVisited,
    required this.priority,
    this.listening,
    this.origin,
    this.source,
  });

  static const historyLimit = 1000;

  final QueueEntry? active;
  final Duration position;
  final Duration duration;
  final int detachedNext;
  final bool shuffle;
  final PlaybackRepeatMode repeat;
  final List<int> history;
  final int? lastVisited;
  final List<int> priority;
  final ListeningProgress? listening;
  final String? origin;
  final QueueSource? source;
}

typedef PlaybackCheckpoint = ({PlaybackOrder order, PlaybackCursor cursor});
