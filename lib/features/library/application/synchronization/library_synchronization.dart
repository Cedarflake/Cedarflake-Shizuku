import 'dart:async';

import '../../domain/library_snapshot.dart';

/// The catalog worker owns this coordinator. Observer input is a hint only:
/// a missed event or ambiguous directory change requests an authoritative pass.
class LibrarySynchronization {
  LibrarySynchronization({
    required this.watch,
    required this.available,
    required this.tryStart,
    Duration healthInterval = const Duration(seconds: 10),
  }) {
    _health = Timer.periodic(healthInterval, (_) => _checkHealth());
  }

  final Stream<String?> Function(String path) watch;
  final bool Function(SourceSummary source) available;
  final bool Function(int id, Set<String>? paths) tryStart;
  final _roots = <int, _Root>{};
  final _retiring = <Future<void>>{};
  late final Timer _health;
  Timer? _timer;
  bool _closed = false;

  void update(Iterable<SourceSummary> sources, {bool startup = false}) {
    if (_closed) return;
    final retained = <int>{};
    for (final source in sources) {
      if (source.state == SourceScanState.stopped) continue;
      final id = source.id;
      retained.add(id);
      var root = _roots[id];
      if (root != null && root.source.path != source.path) {
        _detach(root);
        root = null;
      }
      if (root == null) {
        root = _roots[id] = _Root(source);
        _attach(root);
        if (startup) _queue(root, null);
      } else {
        root.source = source;
        if (source.state == SourceScanState.unavailable) {
          _detach(root);
        } else if (source.state == SourceScanState.scanning &&
            root.subscription == null) {
          _attach(root);
        }
      }
    }
    for (final id in _roots.keys.toList()) {
      if (!retained.contains(id)) _detach(_roots.remove(id)!);
    }
  }

  void _checkHealth() {
    for (final root in _roots.values) {
      if (!available(root.source)) {
        _detach(root);
        if (root.source.state != SourceScanState.unavailable) {
          _queue(root, null);
        }
      } else if (root.subscription == null) {
        _attach(root);
        _queue(root, null);
      } else if (root.source.state == SourceScanState.failed) {
        _queue(root, null);
      }
    }
  }

  void _attach(_Root root) {
    if (!available(root.source)) return;
    final generation = ++root.generation;
    void disconnected() {
      if (_closed || generation != root.generation) return;
      root.subscription = null;
      _queue(root, null);
    }

    root.subscription = watch(root.source.path).listen(
      (path) {
        if (generation == root.generation) _queue(root, path);
      },
      onError: (Object _) => disconnected(),
      onDone: disconnected,
      cancelOnError: true,
    );
  }

  void _detach(_Root root) {
    root.generation++;
    final subscription = root.subscription;
    root.subscription = null;
    if (subscription == null) return;
    final closing = subscription.cancel();
    _retiring.add(closing);
    unawaited(closing.whenComplete(() => _retiring.remove(closing)));
  }

  void invalidate(int id) {
    final root = _roots[id];
    if (root != null) _queue(root, null);
  }

  void _queue(_Root root, String? path) {
    if (_closed) return;
    if (path == null || root.paths.length >= 256) {
      root.full = true;
      root.paths.clear();
    } else if (!root.full) {
      root.paths.add(path);
    }
    _timer ??= Timer(const Duration(milliseconds: 350), _flush);
  }

  void _flush() {
    _timer = null;
    for (final root in _roots.values.toList()) {
      if (!root.full && root.paths.isEmpty) continue;
      if (!tryStart(root.source.id, root.full ? null : root.paths)) {
        _timer = Timer(const Duration(milliseconds: 350), _flush);
        return;
      }
      root.paths = {};
      root.full = false;
      // Continuous writes in one folder must not starve the next source.
      _roots.remove(root.source.id);
      _roots[root.source.id] = root;
    }
  }

  Future<void> close() async {
    _closed = true;
    _health.cancel();
    _timer?.cancel();
    for (final root in _roots.values) {
      _detach(root);
    }
    _roots.clear();
    await Future.wait(_retiring.toList());
  }
}

class _Root {
  _Root(this.source);

  SourceSummary source;
  StreamSubscription<String?>? subscription;
  int generation = 0;
  Set<String> paths = {};
  bool full = false;
}
