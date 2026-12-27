import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:mpv_audio_kit/mpv_audio_kit.dart' as mpv;

import '../../application/ports/playback_backend.dart';
import '../../domain/playback_state.dart';
import 'mix_input.dart';
import 'playback_mixer.dart';

typedef _Start = ({
  PlaybackTrack track,
  Duration start,
  MixOptions options,
  SendPort replies,
});
typedef _Prepare = ({int displayed, MixTarget? next});

/// Location of a metadata change in the continuous output stream.
typedef MixMarker = ({
  int frame,
  bool requestNext,
  int token,
  int cursor,
  int length,
  int? blending,
  bool overlapping,
});

/// The session prepares one successor at a time. Its audio can cross the
/// midpoint while Flutter is busy. Only timestamps travel back to the UI.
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

  StreamController<MixMarker>? _markers;
  int _written = 0;
  int get writtenFrames => _written;

  void setPlaying(bool value) => _commands?.send((playing: value));

  /// Read the first block before committing a native player to this input.
  Future<MixBlock?> read() {
    if (_closing) return Future.value();
    if (_failure != null) return Future.error(_failure!);
    assert(_pull == null && _markers == null);
    final result = _pull = Completer<MixBlock?>();
    _commands!.send(true);
    return result.future;
  }

  /// The worker retains the last block read and writes it exactly once.
  Stream<MixMarker> feed(mpv.PcmWorkerWriter output) {
    if (_closing) return const Stream.empty();
    if (_failure != null) return Stream.error(_failure!);
    assert(_pull == null && _markers == null);
    final markers = _markers = StreamController<MixMarker>();
    _commands!.send(output);
    return markers.stream;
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
      case final MixMarker marker:
        _markers!.add(marker);
      case (frames: final int frames):
        _written = frames;
        unawaited(_markers!.close());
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
        final markers = _markers;
        if (markers != null && !markers.isClosed) {
          if (!_closing) markers.addError(_failure!);
          unawaited(markers.close());
        }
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

  var rate = request.options.rate;
  var fastestRate = rate;
  final outputClock = Stopwatch();
  var playing = false;
  var parked = false;
  var written = 0;
  int? requesting;
  var reachedEnd = false;
  mpv.PcmWorkerWriter? writer;
  MixBlock? held;
  MixBlock? last;

  void write(MixBlock block) {
    final previous = last;
    if (previous == null ||
        block.token != previous.token ||
        block.blending != previous.blending ||
        block.overlapping != previous.overlapping ||
        block.length != previous.length) {
      final requestNext =
          block.token != 0 &&
          block.token != previous?.token &&
          block.length - block.cursor <= mixRate;
      if (requestNext) requesting = block.token;
      replies.send((
        frame: written,
        requestNext: requestNext,
        token: block.token,
        cursor: block.cursor,
        length: block.length,
        blending: block.blending,
        overlapping: block.overlapping,
      ));
    }
    writer!.write(Uint8List.sublistView(block.samples));
    last = block;
    written += block.samples.length ~/ 2;
  }

  var idleDelayMs = 1;
  Duration readDelay(int before) {
    // Yield between batches, but only sleep when the pipe was empty.
    final progressed = mixer!.bufferedFrames > before;
    final delay = progressed
        ? Duration.zero
        : Duration(milliseconds: idleDelayMs);
    idleDelayMs = progressed ? 1 : (idleDelayMs * 2).clamp(1, 4);
    return delay;
  }

  void pull() {
    try {
      final buffered = mixer!.bufferedFrames;
      // mpv already buffers 100 ms of output. Keep a short native reserve
      // in front of it, independent of how often the UI reports position.
      if (writer != null &&
          writer!.bufferedFrames >= (mixRate * rate * .08).ceil()) {
        if (!playing) {
          parked = true;
          return;
        }
        // Keep draining short decoder reads while the output is full.
        final delay = mixer.readAhead()
            ? readDelay(buffered)
            : const Duration(milliseconds: 20);
        retry = Timer(delay, pull);
        return;
      }
      // Estimate a lower bound for preparation only. Counting pauses and
      // charging every frame at the fastest rate can only reduce the lead.
      final block = mixer.pull(
        outputLead: writer != null && playing
            ? mixTime((written / fastestRate).floor()) - outputClock.elapsed
            : null,
      );
      if (block != null) {
        idleDelayMs = 1;
        if (writer == null) {
          held = block;
          replies.send(block);
        } else {
          write(block);
          retry = Timer(Duration.zero, pull);
        }
      } else if (mixer.ended) {
        // A complete clip can be shorter than one native buffer. Its marker
        // asks for the next occurrence. Defer EOF, never the available PCM.
        if (requesting != null) {
          reachedEnd = true;
        } else {
          replies.send(writer == null ? false : (frames: written));
        }
      } else {
        retry = Timer(readDelay(buffered), pull);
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
            rate = options.rate;
            if (rate > fastestRate) fastestRate = rate;
            mixer!.configure(options);
          case (playing: final bool value):
            playing = value;
            if (playing && parked) {
              parked = false;
              pull();
            }
          case final mpv.PcmWorkerWriter output:
            mpv.MpvAudioKit.ensureInitialized(hotRestartCleanup: false);
            writer = output;
            outputClock.start();
            write(held!);
            held = null;
            pull();
          case final _Prepare offer:
            mixer!.prepare(offer.displayed, offer.next);
            if (requesting == offer.displayed) {
              requesting = null;
              if (reachedEnd) {
                reachedEnd = false;
                pull();
              }
            }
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
