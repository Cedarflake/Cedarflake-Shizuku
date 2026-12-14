import 'package:path/path.dart' as p;

import '../domain/library_snapshot.dart';
import 'library_gateway.dart';

enum LibraryWork {
  idle,
  importing,
  reviewing,
  editingSource,
  retryingTrack,
  retryingIssues,
}

enum ScanPhase { scanning, reviewing, stopping }

typedef ScanProgress = ({ScanPhase phase, int count});

sealed class LibraryNotice {
  const LibraryNotice();
}

final class ScanFinished extends LibraryNotice {
  const ScanFinished(this.source);
  final SourceSummary source;
}

final class ReviewFinished extends LibraryNotice {
  const ReviewFinished(this.recovered);
  final int recovered;
}

final class LibraryProblem extends LibraryNotice {
  const LibraryProblem(this.failure);
  final LibraryFailure failure;
}

/// The command may return before the scan finishes, or a short scan may
/// finish before its first progress snapshot. Keep the target until both
/// the command and the latest snapshot have settled.
class LibraryActivity {
  LibraryWork work = LibraryWork.idle;
  bool stopping = false;
  ScanProgress? progress;
  LibraryFailure? failure;
  LibraryNotice? _notice;
  int? _sourceId;
  String? _path;

  void begin(LibraryWork operation, {String? path, int? sourceId}) {
    assert(work == LibraryWork.idle);
    work = operation;
    failure = null;
    _notice = null;
    _sourceId = sourceId;
    _path = path;
  }

  void fail(LibraryFailure error) {
    _sourceId = null;
    _path = null;
    if (failure != error) _notice = LibraryProblem(error);
    failure = error;
  }

  void recovered(int count) => _notice = ReviewFinished(count);

  LibraryNotice? takeNotice() {
    final result = _notice;
    _notice = null;
    return result;
  }

  void update(LibrarySnapshot snapshot) {
    final source = snapshot.sources
        .where((s) => s.state == SourceScanState.scanning)
        .firstOrNull;
    if (failure != null) {
      progress = null;
      return;
    }
    if (source != null) _sourceId = source.id;
    if (stopping) {
      progress = (phase: ScanPhase.stopping, count: 0);
    } else if (work == LibraryWork.reviewing) {
      progress = (phase: ScanPhase.reviewing, count: snapshot.pendingReviews);
    } else if (source != null || work == LibraryWork.importing) {
      progress = (phase: ScanPhase.scanning, count: source?.visited ?? 0);
    } else {
      progress = null;
      if (_sourceId == null && _path == null) return;
      final finished = snapshot.sources
          .where(
            (s) => _sourceId != null
                ? s.id == _sourceId
                : p.windows.equals(s.path, _path!),
          )
          .firstOrNull;
      _sourceId = null;
      _path = null;
      if (finished != null) _notice = ScanFinished(finished);
    }
  }
}
