import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../../../../audio/audio_file.dart';
import '../../../../audio/local_file_key.dart';

/// One budget for all roots in a worker. Linux attaches inotify as the
/// existing scan visits each directory, without a second recursive walk.
class SourceWatches {
  SourceWatches(
    this.dataDirectory, {
    this.limit = 4096,
    this.retry = const Duration(minutes: 1),
  });

  final String dataDirectory;
  final int limit;
  final Duration retry;
  final _roots = <String, DirectoryWatches>{};
  int _count = 0;

  Stream<String?> watch(String root) {
    if (!Platform.isLinux) {
      return Directory(root).watch(recursive: true).where(_relevant).map(_hint);
    }
    final source = DirectoryWatches._(this);
    _roots[root] = source;
    source._events.onListen = () => source.observe(root);
    source._events.onCancel = () {
      if (_roots[root] == source) _roots.remove(root);
      return source._close();
    };
    return source._events.stream;
  }

  DirectoryWatches? begin(String root) {
    final source = _roots[root];
    source?._visited.clear();
    return source;
  }

  bool _excluded(String path) =>
      p.equals(dataDirectory, path) || p.isWithin(dataDirectory, path);

  bool _relevant(FileSystemEvent event) =>
      !_excluded(event.path) &&
      (event is! FileSystemModifyEvent || isAudioPath(event.path));

  String? _hint(FileSystemEvent event) =>
      event is FileSystemDeleteEvent ||
          event is FileSystemMoveEvent ||
          event.isDirectory ||
          !isAudioPath(event.path)
      ? null
      : event.path;
}

class DirectoryWatches {
  DirectoryWatches._(this._owner);

  final SourceWatches _owner;
  final _events = StreamController<String?>();
  final _watched =
      <
        String,
        ({String? key, StreamSubscription<FileSystemEvent> subscription})
      >{};
  final _visited = <String>{};
  final _retiring = <Future<void>>{};
  Timer? _retry;
  bool _closed = false;

  void _degraded() {
    // An inotify quota error must neither spin nor leave a healthy root
    // subscription hiding incomplete child coverage.
    _retry ??= Timer(_owner.retry, () {
      _retry = null;
      if (!_closed) _events.add(null);
    });
  }

  void observe(String path) {
    if (_closed || _owner._excluded(path)) return;
    final previous = _watched[path];
    if (previous == null && _owner._count >= _owner.limit) {
      _degraded();
      return;
    }
    final key = localFileKey(path);
    if (key == null) _degraded();
    _visited.add(path);
    if (previous != null) {
      if (previous.key == key) return;
      _remove(path);
    }
    late final StreamSubscription<FileSystemEvent> subscription;
    bool current() => !_closed && _watched[path]?.subscription == subscription;
    void lost({required bool failed}) {
      if (!current()) return;
      _watched.remove(path);
      _owner._count--;
      if (failed) {
        _degraded();
      } else {
        _events.add(null);
      }
    }

    try {
      subscription = Directory(path).watch().listen(
        (event) {
          if (!current()) return;
          // A renamed inode can share its descriptor with the old spelling
          // until reconciliation retires that subscription.
          if (_owner._relevant(event)) {
            final hint = _owner._hint(event);
            _events.add(hint == null ? null : p.join(path, p.basename(hint)));
          }
        },
        onError: (Object _) => lost(failed: true),
        onDone: () => lost(failed: false),
        cancelOnError: true,
      );
      _watched[path] = (key: key, subscription: subscription);
      _owner._count++;
    } on FileSystemException {
      _degraded();
    }
  }

  void _remove(String path) {
    final entry = _watched.remove(path);
    if (entry == null) return;
    _owner._count--;
    final closing = entry.subscription.cancel().onError<FileSystemException>((
      _,
      _,
    ) {
      if (!_closed) _degraded();
    });
    _retiring.add(closing);
    unawaited(closing.whenComplete(() => _retiring.remove(closing)));
  }

  void finish() {
    for (final path in _watched.keys.toList()) {
      if (!_visited.contains(path)) _remove(path);
    }
    _visited.clear();
  }

  Future<void> _close() async {
    _closed = true;
    _retry?.cancel();
    _visited.clear();
    finish();
    await Future.wait(_retiring.toList());
  }
}
