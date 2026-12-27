import 'playback_state.dart';

enum PlaybackRepeatMode { off, all, one }

/// Stable identity of the list that started this queue. Its display name may change.
extension type const QueueSource(String key) {}

enum CollectionAction { start, pause, resume, replay, opening, unavailable }

enum QueueFailure { load, limit }

class QueueEntry {
  const QueueEntry({required this.id, required this.track});

  final int id;
  final PlaybackTrack track;
}

class QueueSnapshot {
  const QueueSnapshot({
    this.entries = const [],
    this.currentId,
    this.shuffle = false,
    this.repeat = PlaybackRepeatMode.off,
    this.loading = false,
    this.failure,
    this.failedIds = const {},
    this.skippedCount = 0,
    this.lastSkipped,
    this.exhausted = false,
  });

  static const maxEntries = 100000;

  final List<QueueEntry> entries;
  final int? currentId;
  final bool shuffle;
  final PlaybackRepeatMode repeat;
  final bool loading;
  final QueueFailure? failure;
  final Set<int> failedIds;
  final int skippedCount;
  final PlaybackTrack? lastSkipped;
  final bool exhausted;
}
