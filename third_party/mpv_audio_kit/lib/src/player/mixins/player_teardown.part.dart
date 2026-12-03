// Copyright © 2026 & onwards, Alessandro Di Ronza <ales.drnz@gmail.com>.
// All rights reserved.
// Use of this source code is governed by BSD 3-Clause license that can be found in the LICENSE file.

part of '../player.dart';

/// The teardown of [Player.dispose], in the order its doc gives, in one
/// place: the steps before the first await (refuse new calls, continue the
/// pending hooks, end the live sources), the release of the OS media
/// session, then the core, the pipelines and the streams.
mixin _TeardownModule on _PlayerBase, _MediaSessionModule {
  bool _stopRequested = false;
  bool _coreDestroyed = false;
  Future<void>? _entryReleaseFuture;

  @override
  Future<void> _disposeImpl() async {
    // New calls are refused from the first line, as the teardown order
    // in [_PlayerBase.dispose] says.
    _disposed = true;
    // Before the first await: a hook timer firing during the session
    // release would drop its id without continuing it (it skips the FFI
    // call once disposed), and mpv would wait on that hook at shutdown.
    // Every pending hook continues now, so the `quit` that follows finds
    // no operation held by this client. (The event isolate exits anyway,
    // on its stop flag, and mpv_terminate_destroy completes the hooks of
    // the removed client; the continue keeps the core from waiting on them
    // meanwhile.) An event is pending only once bring-up delivered it, so
    // the handle exists here.
    for (final (mpvId, name) in _hooks.takeAll()) {
      _continueMpvHook(mpvId, name);
    }
    // Before the quit: an ended source wakes a reader blocked on it.
    _entries.endLive();
    // Release the OS media session BEFORE tearing libmpv down. After
    // the steps below the FFI handle is gone: leaving the native
    // session published would surface a stale lockscreen entry
    // pointing at a dead Player, and incoming commands (play from
    // the lockscreen) would land on disposed state.
    try {
      await _releaseMediaSession();
    } catch (_) {
      // Best effort: session teardown must never block disposal.
    }

    // The session retains a handle handed over by the init worker even
    // when main-side setup failed. It also owns cleanup if dispose
    // interrupted bring-up before any pipeline was constructed.
    try {
      await _ready;
    } catch (_) {}

    if (!_coreDestroyed) {
      if (!_stopRequested) {
        if (_bringUpCompleted) {
          _session.untrack();
          await _waveformPipeline.dispose();
          await _spectrumPipeline.dispose();
          await _loudnessMeterPipeline.dispose();
          await _loudnessScanPipeline.dispose();
          // The event pump can stop before quit's reply; close() settles
          // the pending request. Destruction below joins the core itself.
          unawaited(_calls.command(['quit']));
        }
        _session.requestStop();
        if (_bringUpCompleted) await _filterTapPipeline.dispose();
        _stopRequested = true;
      }
      final exited = await _session.stop();
      // stop() disconnects replies even when the worker's exit timed out.
      // Retire pending client calls, while keeping the handle for retry.
      _session.close();
      if (!exited) {
        throw TimeoutException(
          'The mpv event worker has not exited; dispose can be retried.',
        );
      }
      if (!await _session.settleHookAdds(const Duration(seconds: 2))) {
        throw TimeoutException(
          'The mpv hook workers have not exited; dispose can be retried.',
        );
      }
      // No worker can still access the handle. A loader/spawn failure is
      // propagated; no background fallback can outlive this operation.
      await _session.terminateDestroy();
      _coreDestroyed = true;
    }

    // Retain the future if a non-native release fails: it must not be
    // silently skipped on retry, nor may a native destroy run twice.
    await (_entryReleaseFuture ??= _releaseEntries());
    await _disposeSessionController();
    await _closeStreams();
  }

  Future<void> _releaseEntries() async {
    await Future.wait(_entries.takeAll().map((release) => release()));
  }

  /// Tears down the media-session controller before the backing reactives
  /// close: its subscriptions need live streams to cancel cleanly, and its
  /// final `disable()` call to native needs the controller still wired.
  /// The release of the media session at the start of the teardown already
  /// tore the controller down, but we double-check for safety in case a
  /// future code path skips that step.
  Future<void> _disposeSessionController() async {
    final controller = _mediaSessionController;
    _mediaSessionController = null;
    if (controller == null) return;
    try {
      await controller.dispose();
    } catch (_) {
      // Best effort: never block disposal on session teardown.
    }
  }
}
