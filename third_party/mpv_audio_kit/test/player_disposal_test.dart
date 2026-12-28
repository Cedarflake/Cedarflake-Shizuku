// Copyright 2026 Cedarflake Shizuku contributors.
// Use of this source code is governed by the BSD 3-Clause license in LICENSE.

import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mpv_audio_kit/mpv_audio_kit.dart';
import 'package:mpv_audio_kit/src/backend/mpv_session.dart';
import 'package:mpv_audio_kit/src/internals/core_events.dart';
import 'package:mpv_audio_kit/src/internals/library_loader.dart';
import 'package:mpv_audio_kit/src/mpv_bindings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'device list opt-out keeps output selection and failure reporting',
    () async {
      Future<Set<String>> properties(PlayerConfiguration config) async {
        final session = _Session();
        final player = Player.testSession(
          session: session,
          configuration: config,
        );
        try {
          await player.initialized;
          return session.observed;
        } finally {
          await player.dispose();
        }
      }

      final defaults = await properties(const PlayerConfiguration());
      expect(
        defaults,
        containsAll([
          'audio-device-list',
          'audio-device',
          'audio-output-state',
        ]),
      );
      final separate = await properties(
        const PlayerConfiguration(observeAudioDevices: false),
      );
      expect(separate, defaults.difference({'audio-device-list'}));
    },
  );

  test(
    'concurrent disposal joins native destruction and succeeds once',
    () async {
      final session = _Session()..destroyGate = Completer<void>();
      final player = Player.testSession(session: session);
      await player.initialized;
      var streamClosed = false;
      final subscription = player.stream.position.listen(
        (_) {},
        onDone: () => streamClosed = true,
      );
      final first = player.dispose();
      final second = player.dispose();
      expect(identical(first, second), isTrue);
      await session.destroyEntered.future;
      var disposed = false;
      unawaited(
        first.then((_) {
          disposed = true;
        }),
      );
      await Future<void>.delayed(Duration.zero);
      expect(disposed, isFalse);
      expect(streamClosed, isFalse);
      session.destroyGate!.complete();
      await first;
      await player.dispose();
      expect(session.destroyCalls, 1);
      expect(session.quitCalls, 1);
      expect(session.requestStopCalls, 1);
      await subscription.cancel();
    },
  );

  test(
    'unconfirmed worker exit fails and preserves an explicit retry',
    () async {
      final session = _Session()..stopResults.addAll([false, true]);
      final player = Player.testSession(session: session);
      await player.initialized;
      await expectLater(player.dispose(), throwsA(isA<TimeoutException>()));
      await Future<void>.delayed(Duration.zero);
      expect(session.stopCalls, 1);
      expect(session.destroyCalls, 0);
      expect(session.closed, isTrue);
      await player.dispose();
      expect(session.stopCalls, 2);
      expect(session.destroyCalls, 1);
      expect(session.requestStopCalls, 1);
      expect(session.quitCalls, 1);
    },
  );

  test('unsettled hook workers prevent destruction until retry', () async {
    final session = _Session()..hookResults.addAll([false, true]);
    final player = Player.testSession(session: session);
    await player.initialized;
    await expectLater(player.dispose(), throwsA(isA<TimeoutException>()));
    expect(session.destroyCalls, 0);
    await player.dispose();
    expect(session.destroyCalls, 1);
    expect(session.hookWaitCalls, 2);
  });

  test(
    'destroy failure propagates and retry cannot repeat successful free',
    () async {
      final session = _Session()..destroyFailures = 1;
      final player = Player.testSession(session: session);
      await player.initialized;
      final failed = player.dispose();
      await expectLater(failed, throwsA(isA<StateError>()));
      expect(session.destroyed, isFalse);
      final retried = player.dispose();
      expect(identical(retried, failed), isFalse);
      await retried;
      await player.dispose();
      expect(session.destroyCalls, 2);
      expect(session.successfulDestroys, 1);
      expect(session.requestStopCalls, 1);
      expect(session.quitCalls, 1);
    },
  );

  test(
    'close failure retains the session and blocks native destruction',
    () async {
      final session = _Session()..closeFailures = 1;
      final player = Player.testSession(session: session);
      await player.initialized;
      await expectLater(player.dispose(), throwsA(isA<StateError>()));
      expect(session.destroyCalls, 0);
      await player.dispose();
      expect(session.destroyCalls, 1);
      expect(session.requestStopCalls, 1);
    },
  );

  test(
    'disposal during initialization uses the same joined retry path',
    () async {
      final session = _Session()
        ..startGate = Completer<void>()
        ..stopResults.addAll([false, true]);
      final player = Player.testSession(session: session);
      final closing = player.dispose();
      final expectedFailure = expectLater(
        closing,
        throwsA(isA<TimeoutException>()),
      );
      session.startGate!.complete();
      await expectedFailure;
      expect(session.destroyCalls, 0);
      expect(session.quitCalls, 0);
      expect(session.trackCalls, 0);
      await player.dispose();
      expect(session.destroyCalls, 1);
      expect(session.requestStopCalls, 1);
    },
  );

  test(
    'failed initialization still requires a confirmed worker exit',
    () async {
      final session = _Session()
        ..startError = const PlayerInitException('failed before handover')
        ..stopResults.addAll([false, true]);
      final player = Player.testSession(session: session);
      await expectLater(
        player.initialized,
        throwsA(isA<PlayerInitException>()),
      );
      await expectLater(player.dispose(), throwsA(isA<TimeoutException>()));
      expect(session.destroyCalls, 0);
      await player.dispose();
      expect(session.requestStopCalls, 1);
      expect(session.destroyCalls, 1);
    },
  );

  test('off-main library-load failure reaches the caller', () async {
    // Loading fails before FFI; this deliberately invalid address is never
    // dereferenced. A swallowed loader error would incorrectly pass dispose.
    final missing =
        '${Directory.systemTemp.path}${Platform.pathSeparator}'
        'shizuku-missing-mpv-library-bcb8301a${Platform.pathSeparator}missing.dll';
    expect(File(missing).existsSync(), isFalse);
    await expectLater(
      terminateDestroyOffMain(
        Pointer<MpvHandle>.fromAddress(1),
        libraryPath: missing,
      ),
      throwsA(anything),
    );
  });
}

final class _Session implements MpvSession {
  late final Set<String> observed;
  Completer<void>? startGate;
  Completer<void>? destroyGate;
  final destroyEntered = Completer<void>();
  Object? startError;
  final stopResults = <bool>[];
  final hookResults = <bool>[];
  int stopCalls = 0;
  int requestStopCalls = 0;
  int hookWaitCalls = 0;
  int quitCalls = 0;
  int trackCalls = 0;
  int destroyCalls = 0;
  int successfulDestroys = 0;
  int destroyFailures = 0;
  int closeFailures = 0;
  bool closed = false;
  bool destroyed = false;

  @override
  Future<void> start(
    CoreRecipe recipe,
    void Function(MpvIsolateEvent event) onEvent,
  ) async {
    observed = {for (final spec in recipe.observes) spec.name};
    final gate = startGate;
    if (gate != null) await gate.future;
    final error = startError;
    if (error != null) throw error;
  }

  @override
  void track() => trackCalls++;

  @override
  void untrack() {}

  @override
  void requestStop() {
    if (destroyed) throw StateError('requestStop used a freed handle');
    requestStopCalls++;
  }

  @override
  Future<bool> stop() async {
    if (destroyed) throw StateError('stop used a freed handle');
    stopCalls++;
    return stopResults.isEmpty ? true : stopResults.removeAt(0);
  }

  @override
  Future<bool> settleHookAdds(Duration bound) async {
    hookWaitCalls++;
    return hookResults.isEmpty ? true : hookResults.removeAt(0);
  }

  @override
  void close() {
    if (closeFailures > 0) {
      closeFailures--;
      throw StateError('client close failed');
    }
    closed = true;
  }

  @override
  Future<void> terminateDestroy() async {
    if (destroyed) throw StateError('double free');
    destroyCalls++;
    if (!destroyEntered.isCompleted) destroyEntered.complete();
    final gate = destroyGate;
    if (gate != null) await gate.future;
    if (destroyFailures > 0) {
      destroyFailures--;
      throw StateError('destroy isolate failed before native release');
    }
    successfulDestroys++;
    destroyed = true;
  }

  @override
  Future<(int, Object?)> command(List<String> args) async {
    if (destroyed) throw StateError('command used a freed handle');
    if (args.first == 'quit') quitCalls++;
    return (0, null);
  }

  @override
  Future<int> setProperty(String name, String value) async => 0;

  @override
  Future<int> setNodeProperty(String name, Object? value) async => 0;

  @override
  Future<(int, Object?)> getProperty(String name, int format) async =>
      (0, null);

  @override
  String errorString(int code) => '$code';

  @override
  Future<void> settleWrites() async {}

  @override
  Future<void> hookAdd(String name, int priority) async {}

  @override
  void hookContinue(int id) {}

  @override
  void requestLogMessages(String level) {}

  @override
  void onReply(int id, int error, Object? result) {}

  @override
  void onGetReply(int id, int error, Object? value) {}
}
