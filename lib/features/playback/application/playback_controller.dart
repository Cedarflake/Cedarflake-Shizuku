import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/playback_state.dart';
import '../domain/playback_dynamics.dart';
import 'ports/playback_backend.dart';
import 'audio/output_recovery.dart';
import 'audio/playback_audio.dart';
import 'audio/playback_volume.dart';
import 'ports/wave_output.dart';

enum _PlaybackStep {
  open,
  switchOutput,
  configure,
  volume,
  seek,
  transport,
  settled,
}

class PlaybackController extends ChangeNotifier {
  PlaybackController(
    this._create, {
    double initialVolume = 0.7,
    VolumePreferenceStore? volumeStore,
    AudioPreferenceStore? audioStore,
    OutputDeviceSource? devices,
  }) : audio = PlaybackAudio(store: audioStore, devices: devices),
       _volumeSettings = PlaybackVolume(
         initialLevel: initialVolume,
         store: volumeStore,
       ) {
    audio.addListener(_audioChanged);
  }

  final PlaybackAudio audio;
  OutputRecovery? _route;
  Future<RouteOutcome>? _replacement;
  PlaybackOptions? _appliedOptions;
  bool _parkedAtEnd = false;
  PlaybackSuccessor? _successor;
  ValueChanged<PlaybackSnapshot>? _advance;
  VoidCallback? _decline;
  SuccessorLookup? _following;

  MixedPlaybackBackend? get _output => switch (_backend) {
    final MixedPlaybackBackend output => output,
    _ => null,
  };

  bool get _waitingForMix =>
      audio.crossfade.enabled && _output?.mixing == false;

  bool get canTransition =>
      !_inactive &&
      _loadedGeneration == _generation &&
      _wantPlaying &&
      _phase == PlaybackPhase.playing &&
      _seek == null &&
      audio.crossfade.enabled &&
      (_output?.canTransition ?? false);

  void prepare(
    PlaybackSuccessor? next,
    ValueChanged<PlaybackSnapshot> onAdvance, {
    VoidCallback? onDeclined,
    SuccessorLookup? following,
  }) {
    if (_inactive) return;
    if (_successor == next && _output?.mixing != true) return;
    _following = following;
    _successor = next;
    _advance = next == null ? null : onAdvance;
    _decline = onDeclined;
    if (_loadedGeneration == _generation) _prepare();
  }

  void _prepare() {
    if (_backend case final PreparedPlaybackBackend prepared) {
      final next = _successor;
      final defer =
          _waitingForMix && next != null && !next.continuous && !next.manual;
      unawaited(
        prepared.prepare(next, following: _following, defer: defer).catchError((
          Object error,
        ) {
          if (!_inactive &&
              identical(_backend, prepared) &&
              _successor == next) {
            _decline?.call();
          }
          debugPrint('Unable to prepare the next track: $error');
        }),
      );
    }
  }

  void _audioChanged() {
    if (_inactive) return;
    _route?.observe(audio.outputId.value);
    _notify();
    unawaited(_schedule());
  }

  final Future<PlaybackBackend> Function() _create;
  PlaybackBackend? _backend;
  StreamSubscription<PlaybackUpdate>? _subscription;
  StreamSubscription<PlaybackDynamics>? _dynamicsSubscription;
  final _dynamics = ValueNotifier<PlaybackDynamics?>(null);
  ValueListenable<PlaybackDynamics?> get dynamics => _dynamics;
  // Views subscribe to the part they display. Full snapshot observers still
  // receive every update, including device and command acknowledgments.
  final _controls =
      ValueNotifier<
        ({
          PlaybackTrack? track,
          PlaybackPhase phase,
          PlaybackFailure? failure,
          bool buffering,
          bool missingOutput,
          bool playWhenReady,
          bool canSeek,
        })?
      >(null);
  Listenable get controls => _controls;
  final _clock = ValueNotifier<(Duration, Duration, Duration?, int, double)?>(
    null,
  );
  late final Listenable timeline = Listenable.merge([_controls, _clock]);
  late final _volumeControls = ValueNotifier((
    level: _volume,
    enabled: !_inactive,
  ));
  Listenable get volumeControls => _volumeControls;

  // An empty device list alone can also mean automatic routing. Require a
  // confirmed output interruption before asking the listener to connect one.
  bool get missingOutput =>
      (_failure == PlaybackFailure.output ||
          (_replacement != null && _wantPlaying)) &&
      audio.output?.devices.isEmpty == true;

  PlaybackTrack? _track;
  PlaybackPhase _phase = PlaybackPhase.idle;
  PlaybackFailure? _failure;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  Duration? _seek;
  bool _seekable = false;
  bool _buffering = false;
  bool _wantPlaying = false;
  bool _playing = false;
  // Acknowledged transport commands are independent of transient output events.
  bool _appliedPlaying = false;
  bool _completed = false;
  bool _deferred = false;
  final PlaybackVolume _volumeSettings;
  double get previewVolume => _volumeSettings.unmutedLevel;
  double get _volume => _volumeSettings.level;
  double? _appliedVolume;
  int _generation = 0;
  int _loadedGeneration = -1;
  int _seekRevision = 0;
  int _retainedRevision = -1;
  Duration? get _userSeek => _retainedRevision == _seekRevision ? null : _seek;
  int _completedSeeks = 0;
  Future<void>? _work;
  Future<void>? _retirement;
  bool _retiring = false;
  bool _disposed = false;
  bool _releaseFailed = false;

  PlaybackSnapshot get snapshot => PlaybackSnapshot(
    track: _track,
    phase: _phase,
    position: _position,
    duration: _duration,
    volume: _volume,
    rate: audio.rate,
    buffering: _buffering,
    playWhenReady: _wantPlaying,
    seekable: _seekable,
    pendingSeek: _userSeek,
    completedSeeks: _completedSeeks,
    failure: _failure,
  );

  bool get isRetiring => _retiring;
  bool get _inactive => _retiring || _disposed;

  // A verified metadata-only edit leaves the loaded file and its clock intact.
  void updateMetadata(PlaybackTrack previous, PlaybackTrack current) {
    if (_inactive ||
        !identical(_track, previous) ||
        current.path != previous.path) {
      return;
    }
    _track = current;
    _notify();
  }

  /// Rebuild the paused controls without opening a file or an output device.
  void restorePaused(
    PlaybackTrack track,
    Duration position,
    Duration duration,
  ) {
    if (_inactive || _track != null) return;
    _deferred = true;
    _phase = PlaybackPhase.paused;
    _track = track;
    _position = position;
    _duration = duration;
    _seekable = duration > Duration.zero;
    _notify();
  }

  Future<void> playTrack(PlaybackTrack track, {bool resume = false}) {
    if (_inactive) return Future<void>.value();
    _route?.cancel();
    _route = null;
    _replacement = null;
    final start =
        resume && (_duration == Duration.zero || _position < _duration)
        ? _position
        : Duration.zero;
    final sameDeferredTrack = _deferred && resume && identical(track, _track);
    _deferred = false;
    _generation++;
    if (!sameDeferredTrack) {
      _successor = null;
      _advance = null;
      _decline = null;
      _following = null;
    }
    _track = track;
    _phase = PlaybackPhase.loading;
    _failure = null;
    _position = start;
    if (!resume) _duration = Duration.zero;
    _seek = start > Duration.zero ? start : null;
    _retainedRevision = ++_seekRevision;
    _seekable = false;
    _buffering = false;
    _wantPlaying = true;
    _playing = false;
    _completed = false;
    _parkedAtEnd = false;
    _notify();
    return _schedule();
  }

  /// Media commands can override autoplay before the paused open completes.
  Future<void> setPlayOnOpen(bool play) {
    if (_inactive || _phase != PlaybackPhase.loading || _wantPlaying == play) {
      return Future.value();
    }
    _wantPlaying = play;
    _notify();
    return _schedule();
  }

  Future<void> togglePlaying() {
    if (_inactive || !snapshot.canControl) return Future<void>.value();
    if (_deferred) return playTrack(_track!, resume: true);
    if ((_parkedAtEnd || _phase == PlaybackPhase.completed) && _seek == null) {
      _parkedAtEnd = false;
      _seek = Duration.zero;
      _seekRevision++;
      _wantPlaying = true;
    } else {
      _wantPlaying = !_wantPlaying;
      if (!_wantPlaying) _route?.cancel();
    }
    _notify();
    return _schedule();
  }

  Future<void> seek(Duration position) {
    if (_inactive || !snapshot.canSeek) return Future<void>.value();
    _parkedAtEnd = !_wantPlaying && position >= _duration;
    if (_parkedAtEnd) {
      // A native seek to EOF can publish completion and advance the queue.
      // Keep a paused endpoint local until replay or another seek.
      _position = _duration;
      _phase = PlaybackPhase.paused;
      _completedSeeks++;
      _completed = false;
      _seek = null;
      _seekRevision++;
      _notify();
      return _schedule();
    }
    _seek = Duration(
      microseconds: position.inMicroseconds.clamp(0, _duration.inMicroseconds),
    );
    if (_deferred) {
      _position = _seek!;
      _seek = null;
      _completedSeeks++;
    }
    _seekRevision++;
    _notify();
    return _schedule();
  }

  Future<void> seekBy(Duration offset) => seek((_seek ?? _position) + offset);

  Future<void> setVolume(double volume) {
    if (_inactive || !volume.isFinite) return Future<void>.value();
    _volumeSettings.setLevel(volume);
    _notify();
    return _schedule();
  }

  Future<void> toggleMute() {
    if (_inactive) return Future<void>.value();
    return setVolume(_volume > 0 ? 0 : _volumeSettings.unmutedLevel);
  }

  Future<void> retry() => _track != null && !_inactive
      ? playTrack(_track!, resume: _failure == PlaybackFailure.output)
      : Future<void>.value();

  void _retainPosition() {
    // Reopening an output must not look like a user seek to the queue.
    if (_seek != null) return;
    _seek = _position;
    _retainedRevision = ++_seekRevision;
  }

  void _settlePosition(Duration destination) {
    if (_userSeek != null) _completedSeeks++;
    _position = destination;
    _seek = null;
  }

  Future<void> _schedule() {
    if (_deferred) return Future<void>.value();
    if (_work case final work?) return work;
    final completion = Completer<void>();
    _work = completion.future;
    unawaited(_drain(completion));
    return completion.future;
  }

  bool _current(int generation) =>
      !_inactive && generation == _generation && _failure == null;

  // Decide again after each await. In particular, a seek can finish after
  // a mute, a mode change or a newer seek was requested on the paused output.
  _PlaybackStep _nextStep({_PlaybackStep? previous}) {
    if (_loadedGeneration != _generation) return _PlaybackStep.open;
    // A drag can keep issuing volume updates. A requested stop cannot wait
    // for the drag to end. Starting audio still waits for the latest settings.
    if (_appliedPlaying && !_wantPlaying) return _PlaybackStep.transport;
    // Buffering may look paused. Only a confirmed pause permits replacement.
    if (_backend case MixedPlaybackBackend output
        when output.mixing != audio.crossfade.enabled &&
            !_appliedPlaying &&
            (!_completed && !_parkedAtEnd || _seek != null) &&
            _successor?.manual != true &&
            !output.transitioning) {
      return _PlaybackStep.switchOutput;
    }
    if (_appliedOptions != audio.options) return _PlaybackStep.configure;
    // Alternate a drag and a queued seek so neither can starve the other.
    // An explicit mute must still take effect before seeking or resuming.
    if (previous == _PlaybackStep.volume && _seek != null && _volume > 0) {
      return _PlaybackStep.seek;
    }
    if (_appliedVolume != _volume) return _PlaybackStep.volume;
    if (_seek != null) return _PlaybackStep.seek;
    if (_appliedPlaying != _wantPlaying) return _PlaybackStep.transport;
    return _PlaybackStep.settled;
  }

  Future<void> _drain(Completer<void> completion) async {
    _PlaybackStep? previous;
    try {
      while (!_inactive && !_deferred && _track != null) {
        if (_failure != null) {
          if (!_releaseFailed && _backend != null) {
            try {
              await _release();
            } catch (_) {
              // Keep ownership for an explicit retry.
            }
          }
          if (_failure != null) break;
          continue;
        }
        final generation = _generation;
        try {
          final step = _nextStep(previous: previous);
          previous = step;
          switch (step) {
            case _PlaybackStep.open:
              await _open(generation, _track!);
            case _PlaybackStep.switchOutput:
              _retainPosition();
              _generation++;
            case _PlaybackStep.configure:
              final options = audio.options;
              final changedMode =
                  _appliedOptions?.crossfade.enabled !=
                  options.crossfade.enabled;
              await _backend!.configure(options);
              if (!_current(generation)) continue;
              _appliedOptions = options;
              if (changedMode &&
                  _output?.mixing == false &&
                  _successor != null) {
                _prepare();
              }
            case _PlaybackStep.volume:
              final volume = _volume;
              await _backend!.setVolume(volume);
              if (_current(generation)) _appliedVolume = volume;
            case _PlaybackStep.seek:
              final revision = _seekRevision;
              _completed = false;
              final destination = _clampPosition(_seek!);
              await _backend!.seek(destination);
              if (!_current(generation) || revision != _seekRevision) continue;
              _settlePosition(destination);
              _commitPosition();
            case _PlaybackStep.transport:
              final playing = _wantPlaying;
              await _backend!.setPlaying(playing);
              if (!_current(generation)) continue;
              _appliedPlaying = playing && !_completed;
              _updateReadyPhase();
            case _PlaybackStep.settled:
              _notify();
              if (_current(generation) &&
                  _nextStep() == _PlaybackStep.settled) {
                return;
              }
          }
        } catch (error) {
          if (_current(generation)) {
            _fail(
              error is PlaybackBackendException
                  ? error.failure
                  : PlaybackFailure.operation,
            );
          }
        }
      }
    } finally {
      _work = null;
      if (_deferred || _failure != null) _notify();
      completion.complete();
    }
  }

  // A lost mixed output can have a manual destination. If the user disables
  // fades before configuration, ask the session to select it directly.
  void _selectPendingDirectly() {
    if (_successor?.manual == true && !audio.crossfade.enabled) {
      _decline?.call();
    }
  }

  Future<void> _open(int generation, PlaybackTrack track) async {
    await _release();
    if (!_current(generation)) return;
    final pending = _replacement;
    final outcome = pending == null ? null : await pending;
    if (!_current(generation)) return;
    _replacement = null;
    _route = null;
    if (outcome != null) {
      if (!_wantPlaying) {
        _settlePosition(_seek ?? _position);
        _deferred = true;
        _buffering = false;
        return;
      }
      // A pause cancels automatic recovery. A later explicit Play
      // can arrive before the old output has finished closing.
      if (outcome == RouteOutcome.expired || audio.outputId.value == null) {
        _settlePosition(_seek ?? _position);
        _fail(PlaybackFailure.output);
        return;
      }
    }
    _selectPendingDirectly();
    if (!_current(generation)) return;
    final backend = await _create();
    _backend = backend;
    if (!_current(generation)) return;
    _playing = false;
    // A replacement backend may never publish a buffering change.
    // Its first update must not inherit the retired output's stall.
    _buffering = false;
    _appliedPlaying = false;
    _appliedVolume = null;
    _appliedOptions = null;
    _listen(backend, generation);
    if (!_current(generation)) return;
    final initialVolume = _volume;
    await backend.setVolume(initialVolume);
    if (!_current(generation)) return;
    _appliedVolume = initialVolume;
    if (audio.output case final output?) await output.ready;
    if (!_current(generation)) return;
    _selectPendingDirectly();
    if (!_current(generation)) return;
    final options = audio.options;
    // The device can disappear during configuration or the paused open.
    // A replacement must open successfully before it can request another one.
    if (pending == null) _route = OutputRecovery(options.effectiveId);
    await backend.configure(options);
    if (!_current(generation)) return;
    _appliedOptions = options;
    final revision = _seekRevision;
    final start = _seek ?? Duration.zero;
    _completed = false;
    await backend.open(track, start: start);
    if (!_current(generation)) return;
    if (revision == _seekRevision && _seek != null) {
      _settlePosition(_clampPosition(start));
    }
    _route ??= OutputRecovery(audio.outputId.value);
    _loadedGeneration = generation;
    _commitPosition(opening: true);
    if (_current(generation) && _successor != null) _prepare();
  }

  void _commitPosition({bool opening = false}) {
    _updateReadyPhase();
    // Keep the initial pause internal. Once a seek or EOF is confirmed,
    // listeners must see it before a slow or failing write on this output.
    if (opening && _phase != PlaybackPhase.completed) return;
    if (_nextStep() != _PlaybackStep.settled) _notify();
  }

  void _listen(PlaybackBackend backend, int generation) {
    _subscription = backend.updates.listen(
      (update) => _receive(update, generation),
      onError: (Object error) => _receive(
        const PlaybackUpdate(failure: PlaybackFailure.output),
        generation,
      ),
    );
    if (backend case final PlaybackDynamicsSource source) {
      _dynamicsSubscription = source.dynamics.listen(
        (value) {
          if (!_inactive &&
              generation == _generation &&
              _phase == PlaybackPhase.playing &&
              _wantPlaying &&
              !_buffering &&
              _seek == null &&
              (value.position - _position).abs() <
                  const Duration(milliseconds: 500)) {
            _dynamics.value = value;
          }
        },
        onError: (Object _) {
          if (!_inactive && generation == _generation) {
            _dynamics.value = null;
          }
        },
        onDone: () {
          if (!_inactive && generation == _generation) {
            _dynamics.value = null;
          }
        },
      );
    }
  }

  Duration _clampPosition(Duration target) =>
      _duration > Duration.zero && target > _duration ? _duration : target;

  void _receive(PlaybackUpdate update, int generation) {
    if (_inactive || generation != _generation || _failure != null) return;
    if (update.failure case final failure?) {
      _fail(failure);
      unawaited(_schedule());
      return;
    }
    if (update.rejected case final rejected?) {
      if (_successor == rejected) _decline?.call();
      return;
    }
    if (update.advanced case final next?) {
      if (_successor != next || _advance == null) return;
      final previous = snapshot;
      final handoff = _advance!;
      _successor = null;
      _advance = null;
      _decline = null;
      _track = next.track;
      _completed = false;
      _parkedAtEnd = false;
      _seekRevision++;
      _seek = null;
      _position = update.position ?? Duration.zero;
      _duration =
          next.track.measuredDuration ?? update.duration ?? Duration.zero;
      _seekable = update.seekable ?? false;
      _playing = update.playing ?? _wantPlaying;
      _buffering = update.buffering ?? false;
      if (_output?.mixing != true) _dynamics.value = null;
      _updateReadyPhase();
      handoff(previous);
      if (generation != _generation || _inactive) return;
    }
    if (update.sampleRate case final hz?) audio.setSourceRate(hz);
    if (update.duration case final duration?) {
      _duration = _track?.measuredDuration ?? duration;
    }
    if (update.position case final position?) {
      if (_seek == null && !_parkedAtEnd) _position = position;
    }
    if (update.buffering case final buffering?) _buffering = buffering;
    if (update.seekable case final seekable?) _seekable = seekable;
    if (update.playing case final playing?) _playing = playing && !_parkedAtEnd;
    if (update.completed case final completed?) {
      if (_phase != PlaybackPhase.completed || _seek != null || completed) {
        _completed = completed && !_parkedAtEnd;
      }
    }
    if (_phase != PlaybackPhase.loading) _updateReadyPhase();
    _notify();
  }

  void _updateReadyPhase() {
    if (_completed && _seek == null) {
      _phase = PlaybackPhase.completed;
      _wantPlaying = false;
      _playing = false;
      _appliedPlaying = false;
      _position = _duration;
    } else {
      _phase = _playing ? PlaybackPhase.playing : PlaybackPhase.paused;
    }
  }

  void _fail(PlaybackFailure failure) {
    final canRecover =
        failure == PlaybackFailure.output && !_completed && !_releaseFailed;
    final replacement = canRecover
        ? _route?.waitForReplacement(playing: _wantPlaying)
        : null;
    if (replacement != null) {
      // Ignore the retired output's late events, including a spurious EOF.
      // Retain the current position and honor a pause during recovery.
      _replacement = replacement;
      _generation++;
      _retainPosition();
      _phase = PlaybackPhase.paused;
      _buffering = _wantPlaying;
      _playing = false;
      _notify();
      return;
    }
    // A cancelled autoplay may still be opening at a newly requested time.
    final pausedOpen = !_wantPlaying && _loadedGeneration != _generation;
    if ((failure == PlaybackFailure.output || pausedOpen) && _seek != null) {
      _position = _clampPosition(_seek!);
    }
    _failure = failure;
    _phase = PlaybackPhase.failed;
    _wantPlaying = false;
    _playing = false;
    _seek = null;
    _buffering = false;
    _notify();
  }

  Future<void> _release() async {
    final dynamics = _dynamicsSubscription;
    final updates = _subscription;
    _dynamicsSubscription = null;
    _subscription = null;
    try {
      await Future.wait<void>([
        if (dynamics != null) Future.sync(dynamics.cancel),
        if (updates != null) Future.sync(updates.cancel),
      ]);
    } finally {
      await _closeBackend();
    }
  }

  Future<void> _closeBackend() async {
    try {
      await _backend?.close();
      _backend = null;
      _loadedGeneration = -1;
      _releaseFailed = false;
    } catch (_) {
      _releaseFailed = true;
      rethrow;
    }
  }

  Future<void> retire() {
    if (_retirement case final retirement?) return retirement;
    // Closing is observable. A listener may synchronously join this shutdown.
    final completion = Completer<void>();
    _retirement = completion.future;
    _retiring = true;
    _route?.cancel();
    _route = null;
    _replacement = null;
    audio.removeListener(_audioChanged);
    _volumeSettings.flush();
    _phase = PlaybackPhase.closing;
    _wantPlaying = false;
    _generation++;
    _notify();
    completion.complete(_retire());
    return completion.future;
  }

  Future<void> _retire() async {
    try {
      try {
        await audio.retire();
      } finally {
        await _work;
        await _release();
      }
    } catch (_) {
      _retirement = null;
      rethrow;
    }
  }

  void _notify() {
    if (!_disposed) {
      audio.setCrossfadePending(
        !_inactive &&
            _failure == null &&
            _loadedGeneration == _generation &&
            _appliedPlaying &&
            _waitingForMix,
      );
      if (_phase != PlaybackPhase.playing ||
          !_wantPlaying ||
          _seek != null ||
          _buffering) {
        _dynamics.value = null;
      }
      _controls.value = (
        track: _track,
        phase: _phase,
        failure: _failure,
        buffering: _buffering,
        missingOutput: missingOutput,
        playWhenReady: _wantPlaying,
        canSeek: snapshot.canSeek,
      );
      _clock.value = (
        _position,
        _duration,
        _userSeek,
        _completedSeeks,
        audio.rate,
      );
      _volumeControls.value = (level: _volume, enabled: !_inactive);
      notifyListeners();
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _controls.dispose();
    _clock.dispose();
    _volumeControls.dispose();
    _dynamics.dispose();
    unawaited(
      retire().whenComplete(audio.dispose).catchError((
        Object error,
        StackTrace stack,
      ) {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            library: 'playback',
          ),
        );
      }),
    );
    super.dispose();
  }
}
