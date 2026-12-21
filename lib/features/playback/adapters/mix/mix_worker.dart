import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import '../../domain/playback_state.dart';
import '../../application/playback_backend.dart';
import 'playback_mixer.dart';

typedef _Start = ({
  PlaybackTrack track,
  Duration start,
  MixOptions options,
  SendPort replies,
});
typedef _Prepare = ({int displayed, MixTarget? next});

/// One outstanding block per output. Pausing or a full sink stops requests,
/// so a slow UI cannot accumulate a backlog of decoded samples.
final class MixWorker {
  MixWorker._(this._onRejected);

  static Future<MixWorker> open(
    PlaybackTrack track,
    Duration start,
    MixOptions options,
    void Function(int) onRejected,
  ) async {
    final worker = MixWorker._(onRejected);
    final replies = worker._replies;
    replies.listen(worker._receive);
    try {
      await Isolate.spawn<_Start>(
        _run,
        (
          track: track,
          start: start,
          options: options,
          replies: replies.sendPort,
        ),
        onExit: replies.sendPort,
        onError: replies.sendPort,
        debugName: 'playback-mix',
      );
    } catch (_) {
      replies.close();
      rethrow;
    }
    await worker._ready.future;
    if (worker._failure != null) {
      await worker.close();
      throw worker._failure!;
    }
    return worker;
  }

  final void Function(int) _onRejected;
  final _replies = ReceivePort();
  final _ready = Completer<void>();
  final _exited = Completer<void>();
  SendPort? _commands;
  Completer<MixBlock?>? _pull;
  PlaybackBackendException? _failure;
  bool _closing = false;

  void configure(MixOptions options) => _commands?.send(options);

  void prepare(int displayed, MixTarget? next) =>
      _commands?.send((displayed: displayed, next: next));

  Future<MixBlock?> read() {
    if (_closing) return Future.value();
    if (_failure != null) return Future.error(_failure!);
    assert(_pull == null);
    final result = _pull = Completer<MixBlock?>();
    _commands!.send(true);
    return result.future;
  }

  void _receive(Object? message) {
    switch (message) {
      case SendPort():
        _commands = message;
        _ready.complete();
      case final MixBlock block:
        _complete(block);
      case false:
        _complete(null);
      case int():
        if (!_closing) _onRejected(message);
      case PlaybackFailure():
        _failure = PlaybackBackendException(message);
      case null:
        _commands = null;
        _replies.close();
        if (!_closing) {
          _failure ??= const PlaybackBackendException(
            PlaybackFailure.operation,
          );
        }
        if (!_ready.isCompleted) _ready.complete();
        _complete(null);
        _exited.complete();
    }
  }

  void _complete(MixBlock? block) {
    final pull = _pull;
    _pull = null;
    if (pull == null) return;
    if (_failure != null && !_closing) {
      pull.completeError(_failure!);
    } else {
      pull.complete(block);
    }
  }

  Future<void> close() {
    if (!_closing) {
      _closing = true;
      _commands?.send(null);
    }
    return _exited.future;
  }
}

void _run(_Start request) {
  final commands = ReceivePort();
  final replies = request.replies;
  Timer? retry;
  PlaybackMixer? mixer;

  void stop([Object? error]) {
    retry?.cancel();
    commands.close();
    if (error != null) {
      replies.send(switch (error) {
        FileSystemException() => PlaybackFailure.missingFile,
        FormatException() => PlaybackFailure.invalidMedia,
        _ => PlaybackFailure.operation,
      });
    }
    mixer?.close();
  }

  var idleDelayMs = 1;
  void pull() {
    try {
      final buffered = mixer!.bufferedFrames;
      final block = mixer.pull();
      if (block != null) {
        idleDelayMs = 1;
        replies.send(block);
      } else if (mixer.ended) {
        replies.send(false);
      } else {
        // A small pipe may need many reads to verify the overlap. Yield to
        // control messages between batches, but only sleep on an empty read.
        final progressed = mixer.bufferedFrames > buffered;
        final delay = progressed
            ? Duration.zero
            : Duration(milliseconds: idleDelayMs);
        idleDelayMs = progressed ? 1 : (idleDelayMs * 2).clamp(1, 4);
        retry = Timer(delay, pull);
      }
    } catch (error) {
      stop(error);
    }
  }

  try {
    mixer = PlaybackMixer(
      request.track,
      request.start,
      request.options,
      replies.send,
    );
    commands.listen((Object? message) {
      try {
        switch (message) {
          case final MixOptions options:
            mixer!.configure(options);
          case final _Prepare offer:
            mixer!.prepare(offer.displayed, offer.next);
          case true:
            pull();
          case null:
            stop();
        }
      } catch (error) {
        stop(error);
      }
    });
    replies.send(commands.sendPort);
  } catch (error) {
    stop(error);
  }
}
