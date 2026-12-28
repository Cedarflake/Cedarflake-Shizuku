import 'dart:async';
import 'dart:io';

import 'package:mpv_audio_kit/mpv_audio_kit.dart' as mpv;

import '../../application/audio/playback_audio.dart';
import '../../application/ports/playback_backend.dart';
import '../../domain/playback_dynamics.dart';
import '../../domain/playback_state.dart';
import '../files/local_audio_resources.dart';
import '../files/local_playback_file.dart';
import '../mix/mpv_mix_stream.dart';
import 'mpv_audio_processing.dart';
import 'mpv_playback_dynamics.dart';
import 'mpv_prepared_queue.dart';

class MpvPlaybackBackend
    implements
        PlaybackBackend,
        PlaybackDynamicsSource,
        MixedPlaybackBackend,
        PreparedPlaybackBackend {
  MpvPlaybackBackend._()
    : _player = mpv.Player(
        configuration: mpv.PlayerConfiguration(
          autoPlay: false,
          initialVolume: 0,
          // WindowsWaveOutput already monitors endpoints independently.
          observeAudioDevices: !Platform.isWindows,
          resumePlayback: false,
        ),
      ) {
    _subscriptions.addAll([
      _player.stream.audioParams
          .map((params) => params.sampleRate)
          .distinct()
          .listen((hz) {
            if (hz != null && hz > 0) _emit(PlaybackUpdate(sampleRate: hz));
          }),
      _player.stream.audioOutputState.listen((state) {
        if (state == mpv.AudioOutputState.failed) {
          _failOpen(PlaybackFailure.output);
        }
      }),
      _player.stream.position.listen((value) {
        if (_mix case final mix?) {
          mix.onPosition(value);
        } else {
          _emit(PlaybackUpdate(position: value));
        }
      }),
      _player.stream.duration.listen((value) {
        if (mixing) return;
        _emit(PlaybackUpdate(duration: value));
        _checkReady();
      }),
      _player.stream.seekable.listen((value) {
        if (!mixing) _emit(PlaybackUpdate(seekable: value));
      }),
      _player.stream.buffering.listen((value) {
        // mpv reports every replacement PCM pipe as a file load. A mixer
        // seek replaces the pipe, not the song the listener is playing.
        if (!mixing) _emit(PlaybackUpdate(buffering: value));
      }),
      _player.stream.completed.listen((value) {
        if (_mix case final mix?) {
          if (value) mix.completed();
          return;
        }
        // A very short final entry can park before its first restart.
        if (value) _queue.restarted();
        _emit(PlaybackUpdate(completed: value));
      }),
      _player.stream.playbackState.listen((_) => _checkReady()),
      _player.stream.playing.listen((value) {
        if (_mix?.ready ?? true) _emit(PlaybackUpdate(playing: value));
      }),
      _player.stream.endFile.listen((event) {
        if (mixing && event.reachedNaturalEnd) return;
        if (event.reachedNaturalEnd) {
          _queue.ended();
        } else if (event.error < 0) {
          if (_queue.crossing) {
            _queue.ended();
          } else {
            _failOpen(
              event.error == mpv.MpvError.mpvErrorAoInitFailed
                  ? PlaybackFailure.output
                  : PlaybackFailure.invalidMedia,
            );
          }
        }
      }),
      _player.stream.seekCompleted.listen((_) => _queue.restarted()),
    ]);
  }

  static void registerLicenses() => mpv.registerLibmpvLicenses();

  static Future<PlaybackBackend> create({String? audioDriver}) async {
    if (!canOpenAudio()) {
      throw const PlaybackBackendException(PlaybackFailure.unavailable);
    }
    MpvPlaybackBackend? backend;
    try {
      mpv.MpvAudioKit.ensureInitialized();
      backend = MpvPlaybackBackend._();
      await backend._player.initialized;
      if (audioDriver != null) {
        await backend._player.setAudioDriver(audioDriver);
      }
      await useLocalAudio(backend._player);
      backend._dynamics = MpvPlaybackDynamics(
        backend._player.stream.tap(
          mpv.AudioFilter.aformat,
          side: mpv.TapSide.pre,
        ),
      );
      return backend;
    } catch (_) {
      await backend?.close();
      throw const PlaybackBackendException(PlaybackFailure.unavailable);
    }
  }

  final mpv.Player _player;
  MpvAudioProcessing? _processing;
  late final _queue = MpvPreparedQueue(_player, _handoff, _failOpen);
  late PlaybackTrack _activeTrack;

  MpvMixStream? _mix;
  @override
  bool get mixing => _mix != null;
  @override
  bool get canTransition => _mix?.canTransition ?? false;
  @override
  bool get transitioning => _mix?.transitioning ?? _queue.transitioning;

  @override
  Future<void> configure(PlaybackOptions options) => _command(() async {
    // Only the first configuration chooses the source. ReplayGain and
    // limiting must follow that source even while the preference differs.
    final processing = _processing ??= MpvAudioProcessing(
      _player,
      mixing: options.crossfade.enabled,
    );
    await processing.apply(options);
    if (processing.mixing && _mix == null) {
      await _player.setRawProperty('cache', 'no');
      await _player.setRawProperty('demuxer-readahead-secs', '0');
      _mix = MpvMixStream(_player, options, _emit, () => _dynamics?.reset());
    } else {
      _mix?.configure(options);
    }
  });

  @override
  Future<void> prepare(
    PlaybackSuccessor? successor, {
    SuccessorLookup? following,
    bool defer = false,
  }) =>
      _mix?.prepare(successor, following: following) ??
      _queue.prepare(successor, defer: defer);

  MpvPlaybackDynamics? _dynamics;
  @override
  Stream<PlaybackDynamics> get dynamics =>
      _dynamics?.stream.map((value) => _mix?.remap(value) ?? value) ??
      const Stream.empty();
  final _updates = StreamController<PlaybackUpdate>.broadcast();
  final List<StreamSubscription<Object?>> _subscriptions = [];
  Completer<void>? _opened;
  bool _closing = false;
  bool _closed = false;
  Future<void>? _closeOperation;

  @override
  Stream<PlaybackUpdate> get updates => _updates.stream;

  void _emit(PlaybackUpdate update) {
    if (_closing || _closed) return;
    if (_queue.crossing && update.failure == null) return;
    _updates.add(update);
  }

  void _handoff(PlaybackSuccessor? next) {
    if (_closing || _closed) return;
    _dynamics?.reset();
    if (next == null) {
      _updates.add(
        const PlaybackUpdate(completed: true, playing: false, buffering: false),
      );
      return;
    }
    _activeTrack = next.track;
    final state = _player.state.playback;
    _emit(
      PlaybackUpdate(
        advanced: next,
        sampleRate: _player.state.file.audioParams.sampleRate,
        duration: state.duration,
        position: state.position,
        seekable: state.seekable,
        playing: state.playing,
        buffering: _player.state.network.buffering,
        completed: false,
      ),
    );
  }

  void _checkReady() {
    if (_opened case final opened?) {
      if (!opened.isCompleted &&
          _player.state.file.path.isNotEmpty &&
          _player.state.playback.duration > Duration.zero) {
        opened.complete();
      }
    }
  }

  void _failOpen(PlaybackFailure failure) {
    if (!(_opened?.isCompleted ?? true)) {
      _opened!.completeError(PlaybackBackendException(failure));
    }
    _emit(PlaybackUpdate(failure: failure));
  }

  @override
  Future<void> open(
    PlaybackTrack track, {
    Duration start = Duration.zero,
  }) async {
    _activeTrack = track;
    if (_mix case final mix?) {
      await _command(() async {
        await _player.setRawProperty('audio-fallback-to-null', 'no');
        await mix.open(track, start: start);
      });
      return;
    }
    _opened = Completer<void>();
    _opened!.future.ignore();
    await _command(() async {
      await _player.initialized;
      await _player.setRawProperty('audio-fallback-to-null', 'no');
      final String uri;
      try {
        uri = await localPlaybackUri(
          track.path,
          expectedKey: track.identity?.fileKey,
        );
      } on FileSystemException {
        throw const PlaybackBackendException(PlaybackFailure.missingFile);
      } on FormatException {
        throw const PlaybackBackendException(PlaybackFailure.invalidMedia);
      }
      if (_closing || !canOpenAudio()) {
        throw const PlaybackBackendException(PlaybackFailure.unavailable);
      }
      await _player.open(mpv.Media(uri), play: false);
      _checkReady();
      await _opened!.future;
      if (start > Duration.zero) {
        final length =
            track.measuredDuration ?? _player.state.playback.duration;
        await _seek(start > length ? length : start);
      }
      _emit(
        PlaybackUpdate(
          duration: _player.state.playback.duration,
          seekable: _player.state.playback.seekable,
        ),
      );
    });
  }

  Future<void> _command(Future<void> Function() operation) async {
    if (_closing) {
      throw const PlaybackBackendException(PlaybackFailure.unavailable);
    }
    try {
      await operation().timeout(const Duration(seconds: 10));
    } on PlaybackBackendException {
      rethrow;
    } catch (_) {
      throw const PlaybackBackendException(PlaybackFailure.operation);
    }
  }

  @override
  Future<void> setPlaying(bool playing) => _command(
    () =>
        _mix?.setPlaying(playing) ??
        (playing ? _player.play() : _player.pause()),
  );

  @override
  Future<void> setVolume(double volume) =>
      _command(() => _player.setVolume(volume.clamp(0, 1) * 100));

  @override
  Future<void> seek(Duration position) => _command(() async {
    if (_mix case final mix?) {
      await mix.seek(position);
      return;
    }
    final state = _player.state.playback;
    if (!_queue.crossing &&
        (state.position - position).abs() < const Duration(milliseconds: 10)) {
      return;
    }
    try {
      final reopen = await _queue.beginSeek();
      if (reopen) await open(_activeTrack);
      if (!reopen || position != Duration.zero) await _seek(position);
      if (reopen && state.playWhenReady) await _player.play();
    } finally {
      _queue.finishSeek();
    }
  });

  Future<void> _seek(Duration position) async {
    final completion = Completer<void>();
    _dynamics?.reset();
    final subscription = _player.stream.seekCompleted.listen((_) {
      if (!completion.isCompleted) completion.complete();
    });
    try {
      await _player.seek(position, exact: true);
      await completion.future.timeout(const Duration(seconds: 5));
    } finally {
      _dynamics?.reset();
      await subscription.cancel();
    }
  }

  @override
  Future<void> close() {
    if (_closed) return Future<void>.value();
    return _closeOperation ??= _close();
  }

  Future<void> _close() async {
    _closing = true;
    try {
      final pending = _queue.close();
      for (final subscription in _subscriptions) {
        await subscription.cancel();
      }
      _subscriptions.clear();
      await _dynamics?.close();
      if (!(_opened?.isCompleted ?? true)) {
        _opened!.completeError(
          const PlaybackBackendException(PlaybackFailure.unavailable),
        );
      }
      await _mix?.close();
      await _player.dispose();
      await pending;
      await _updates.close();
      _closed = true;
    } finally {
      _closeOperation = null;
    }
  }
}
