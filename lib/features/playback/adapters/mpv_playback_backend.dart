import 'dart:async';
import 'dart:io';

import 'package:mpv_audio_kit/mpv_audio_kit.dart' as mpv;

import '../../../audio/ima_wave.dart';
import '../application/playback_backend.dart';
import '../domain/playback_state.dart';
import '../domain/playback_dynamics.dart';
import 'mpv_playback_dynamics.dart';

class MpvPlaybackBackend implements PlaybackBackend, PlaybackDynamicsSource {
  MpvPlaybackBackend._()
    : _player = mpv.Player(
        configuration: const mpv.PlayerConfiguration(
          autoPlay: false,
          initialVolume: 0,
          resumePlayback: false,
        ),
      ) {
    _subscriptions.addAll([
      _player.stream.audioOutputState.listen((state) {
        if (state == mpv.AudioOutputState.failed) {
          _failOpen(PlaybackFailure.output);
        }
      }),
      _player.stream.position.listen(
        (value) => _emit(PlaybackUpdate(position: value)),
      ),
      _player.stream.duration.listen((value) {
        _emit(PlaybackUpdate(duration: value));
        _checkReady();
      }),
      _player.stream.seekable.listen(
        (value) => _emit(PlaybackUpdate(seekable: value)),
      ),
      _player.stream.buffering.listen(
        (value) => _emit(PlaybackUpdate(buffering: value)),
      ),
      _player.stream.completed.listen(
        (value) => _emit(PlaybackUpdate(completed: value)),
      ),
      _player.stream.playbackState.listen((_) => _checkReady()),
      _player.stream.playing.listen(
        (value) => _emit(PlaybackUpdate(playing: value)),
      ),
      _player.stream.error.listen((error) {
        if (error is! mpv.EndFileError) return;
        final failure = error.isAudioOutputError
            ? PlaybackFailure.output
            : PlaybackFailure.invalidMedia;
        _failOpen(failure);
      }),
    ]);
  }

  static void registerLicenses() => mpv.registerLibmpvLicenses();

  static Future<PlaybackBackend> create() async {
    MpvPlaybackBackend? backend;
    try {
      mpv.MpvAudioKit.ensureInitialized();
      backend = MpvPlaybackBackend._();
      await backend._player.initialized;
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
  MpvPlaybackDynamics? _dynamics;
  @override
  Stream<PlaybackDynamics> get dynamics =>
      _dynamics?.stream ?? const Stream.empty();
  final _updates = StreamController<PlaybackUpdate>.broadcast();
  final List<StreamSubscription<Object?>> _subscriptions = [];
  Completer<void>? _opened;
  bool _closing = false;
  bool _closed = false;
  Future<void>? _closeOperation;

  @override
  Stream<PlaybackUpdate> get updates => _updates.stream;

  void _emit(PlaybackUpdate update) {
    if (!_closing && !_closed) _updates.add(update);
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
  Future<void> open(String path) async {
    if (!await File(path).exists()) {
      throw const PlaybackBackendException(PlaybackFailure.missingFile);
    }
    _opened = Completer<void>();
    _opened!.future.ignore();
    await _command(() async {
      await _player.initialized;
      // A dedicated, unconstrained stage isolates this tap from offline players.
      await _player.updateAudioEffects(
        (effects) => [...effects, const mpv.AformatEffect()],
      );
      await _player.setRawProperty('audio-fallback-to-null', 'no');
      final uri = await localPlaybackUri(path);
      if (_closing) {
        throw const PlaybackBackendException(PlaybackFailure.unavailable);
      }
      await _player.open(mpv.Media(uri), play: false);
      _checkReady();
      await _opened!.future;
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
  Future<void> setPlaying(bool playing) =>
      _command(playing ? _player.play : _player.pause);

  @override
  Future<void> setVolume(double volume) =>
      _command(() => _player.setVolume(volume.clamp(0, 1) * 100));

  @override
  Future<void> seek(Duration position) => _command(() async {
    if ((_player.state.playback.position - position).abs() <
        const Duration(milliseconds: 10)) {
      return;
    }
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
  });

  @override
  Future<void> close() {
    if (_closed) return Future<void>.value();
    return _closeOperation ??= _close();
  }

  Future<void> _close() async {
    _closing = true;
    try {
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
      await _player.dispose();
      await _updates.close();
      _closed = true;
    } finally {
      _closeOperation = null;
    }
  }
}
